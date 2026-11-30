# Mensagens interativas — Evolution Go

O editor **Mensagem interativa**, abaixo do compositor de resposta, permite enviar
botões, listas com seções, carrosséis e enquetes em inboxes `evolution_go`.
Ele respeita a permissão de resposta da conversa, fica indisponível em notas
privadas e mantém o rascunho normal de texto. Erros de criação mantêm o formulário
preenchido. O rascunho interativo é salvo neste navegador, por usuário, conta, inbox e conversa; persiste ao navegar/recarregar e é removido após criar a mensagem ou ao usar **Descartar rascunho**. Não é sincronizado entre dispositivos. Campos inválidos mostram mensagens traduzidas após sair do campo ou tentar enviar. O envio remoto usa a fila e os estados de entrega existentes.

## Mídias e resultados de enquetes

O carrossel aceita subtítulo, URL ou upload de JPEG/PNG (até 5 MB) e MP4 (até 16 MB), limitado também por `MAXIMUM_FILE_UPLOAD_SIZE`. A prévia aparece antes do envio. O servidor identifica o MIME pelo conteúdo e vincula os arquivos à conversa no Active Storage. Os arquivos permanecem armazenados com a conversa mesmo se o rascunho for descartado; seguem a exclusão da conversa. Não é criada uma mensagem ao fazer upload.

`POST /api/v1/accounts/:account_id/conversations/:conversation_id/evolution_go_media`

Enviar multipart `file`. Retorna `{ "url": "https://...", "content_type": "image/png" }`. Exige acesso à conversa e permissão de resposta, inclusive a restrição de responder apenas conversas atribuídas. A URL assinada é utilizada em `header.imageUrl`/`header.videoUrl`. O endereço público do Chatwoot/armazenamento precisa estar acessível ao Evolution Go; um upload local não comprova essa conectividade.

Na mensagem de enquete enviada, os resultados são atualizados automaticamente quando chega um webhook `Message` com `pollUpdateMessage`. O voto referencia a mensagem original por `pollCreationMessageKey`; o Chatwoot verifica a inbox e o chat, sem criar uma nova mensagem de atendimento.

Como o Go descriptografa e grava o voto de forma assíncrona, o webhook agenda uma consulta de resultados após 5 segundos. Falhas da API ou resultados ainda indisponíveis têm até 3 tentativas, separadas por 5 segundos; ao esgotar, o erro é registrado e a última contagem válida é preservada. Não há reenvio da enquete. É necessário que o evento `Message` esteja habilitado na assinatura de webhooks e que o worker da fila `default` esteja ativo.

Os totais são consultados no Go, não incrementados a partir dos eventos. Webhooks repetidos não incrementam contagens localmente. As contagens por opção refletem o snapshot da origem. Quando `votes` está presente, o total conta somente votantes com alguma escolha; respostas sem esse campo mantêm o agregado legado. A consulta e a gravação são serializadas por mensagem; snapshots iguais não geram nova atualização. O snapshot é salvo em `content_attributes.evolution_go_poll_results` e distribuído pelo evento existente `message.updated`, atualizando atendimentos abertos e permanecendo disponível após recarregar a página. Mensagens apagadas não são atualizadas.

O botão **Atualizar resultados da enquete** continua disponível para consulta manual. Não há polling periódico. Eventos perdidos, falhas persistentes de gravação no Go ou resultados que o Go não consegue recuperar exigem nova consulta manual ou um novo evento; a funcionalidade não reconstrói votos criptografados no Chatwoot.

`GET /api/v1/accounts/:account_id/conversations/:conversation_id/evolution_go_polls/:message_id`

Exige acesso à conversa e localiza a mensagem dentro dela. Retorna, por exemplo, `{ "available": true, "total_votes": 2, "options": [{ "name": "Manhã", "count": 2 }, { "name": "Noite", "count": 0 }], "revision": 1 }`. O backend consulta `GET /polls/:pollMessageId/results` com o token da instância e converte os hashes SHA-256 das opções em nomes. Nomes/telefones dos votantes não são retornados ao navegador. Respostas incompatíveis geram erro; o 404 específico de votos ausentes retorna `{ "available": false }`, sem afirmar que o total é zero. A contagem reflete os registros disponíveis no Evolution Go.

## Recebimento, contagem e limitação conhecida

- **EG-1 corrigido:** além dos formatos legados, `Message` com `interactiveResponseMessage` extrai o texto visível ou ID de Native Flow, incluindo o wrapper oneof do Go, e preserva a referência à mensagem original. JSON inválido não derruba o processamento; usa texto visível quando disponível. O evento separado `ButtonClick` continua ignorado para manter `Message` como fonte única do clique; é necessário receber `Message`.
- **EG-2 corrigido:** o total de votantes ativos deriva de `votes[].selectedOptions` quando presente: votos retirados não contam, e múltiplas escolhas contam apenas uma pessoa. Dados de votos malformados geram erro em vez de substituir o snapshot. Nomes/telefones continuam restritos ao backend.
- **EG-3 corrigido com Go F-034:** `senderTimestampMS` diferencia alterações no mesmo segundo; `voteMessageId` acompanha a escolha atual e o banco impede regressão por gravações atrasadas. O Chatwoot rejeita snapshots anteriores. A correção depende dos dois repositórios e ainda não foi implantada.

EG-1–EG-3 têm correções locais com regressões permanentes. Evidências e prioridades: [status.md](./status.md).

## API do Chatwoot

### Consistência e limites

A consulta manual também persiste o resultado e publica `message.updated`. Snapshots disponíveis incluem `revision`, incrementada quando os totais mudam; o editor ignora respostas com revisão anterior e preserva o último resultado válido quando uma consulta retorna indisponibilidade.

No webhook, a comparação usa `pollUpdateMessage.senderTimestampMS` e `votes[].votedAt`. Um horário posterior comprova estado mais novo; em horário igual, exige o mesmo `voteMessageId`. Sem milissegundos, compara segundos com a mesma exigência de ID em empate; sem votante/horário, usa o ID. Respostas antigas ou ambíguas seguem as mesmas três tentativas, preservando o último snapshot ao esgotar.

Go F-034 preserva milissegundos na coluna existente, atualiza o ID e as escolhas atomicamente e aceita somente horários posteriores. Empate exato de milissegundo com IDs diferentes não permite inferir ordem: mantém o primeiro registro persistido, sem afirmar que o outro foi consolidado. Sem `senderTimestampMS`, o mesmo limite pode ocorrer dentro do segundo. Dados anteriores à correção não recuperam precisão/ID retroativamente; disponibilize Go F-034 antes do consumidor em uma futura implantação autorizada.

Exemplo: o webhook espera o voto `vote-b` em `20:00:00.900Z` do mesmo votante.

| Resultado recebido do Go | Decisão do Chatwoot |
|--------------------------|---------------------|
| `vote-a` em `20:00:00.100Z` | Resultado anterior: tentar novamente |
| `vote-b` em `20:00:00.900Z` | Voto esperado: aceitar |
| Outro ID em `20:00:00.900Z` | Empate ambíguo: não confirmar como atualizado |
| `vote-c` em `20:00:00.950Z` | Estado posterior: aceitar, mesmo com webhook anterior fora de ordem |

`revision` é uma versão do snapshot persistido no Chatwoot, não um relógio do voto. Ela protege a interface contra respostas atrasadas; a confirmação da origem usa o horário e o ID do Go. Pré-requisitos para futura homologação: [validation-checklist.md](./validation-checklist.md).

Mensagens interativas nativas e os formatos legados `input_select`, `cards` e `article` não permitem edição como texto, tanto no editor quanto no backend. Ao trocar o tipo de mídia de um card, a URL e a prévia anteriores são limpas; selecione novamente a mídia correspondente.

Use o endpoint normal autenticado:

`POST /api/v1/accounts/:account_id/conversations/:conversation_id/messages`

```json
{
  "content": "Como podemos ajudar?",
  "message_type": "outgoing",
  "content_type": "text",
  "private": false,
  "content_attributes": {
    "evolution_go_interactive": {
      "type": "buttons",
      "title": "Atendimento",
      "buttons": [
        { "type": "reply", "displayText": "Vendas", "id": "sales" },
        { "type": "reply", "displayText": "Suporte", "id": "support" }
      ]
    }
  }
}
```

`content` é o texto principal ou a pergunta da enquete. Os exemplos abaixo
substituem somente `content_attributes.evolution_go_interactive`.
`in_reply_to` continua disponível como atributo irmão para responder a uma mensagem.
O destinatário é sempre resolvido pela conversa; não é aceito dentro do payload.

### Link, ligação e copiar código

```json
{
  "type": "buttons",
  "buttons": [
    { "type": "url", "displayText": "Site", "url": "https://example.org" },
    { "type": "call", "displayText": "Ligar", "phoneNumber": "+5511999999999" },
    { "type": "copy", "displayText": "Copiar cupom", "copyCode": "SAVE20" }
  ]
}
```

### Lista com seções

```json
{
  "type": "list",
  "buttonText": "Ver opções",
  "sections": [
    {
      "title": "Atendimento",
      "rows": [
        { "title": "Vendas", "description": "Conhecer produtos", "rowId": "sales" },
        { "title": "Suporte", "rowId": "support" }
      ]
    }
  ]
}
```

### Carrossel

```json
{
  "type": "carousel",
  "cards": [
    {
      "header": { "title": "Produto A", "imageUrl": "https://example.org/a.jpg" },
      "body": { "text": "Descrição do produto A" },
      "buttons": [{ "type": "reply", "displayText": "Quero este", "id": "product_a" }]
    },
    {
      "body": { "text": "Saiba mais sobre nossos produtos" },
      "buttons": [{ "type": "url", "displayText": "Abrir catálogo", "url": "https://example.org/catalog" }]
    }
  ]
}
```

O contrato novo usa tipos de botão em minúsculas tanto em mensagens quanto em
cards. O Go aceita esses tipos sem diferenciar maiúsculas. `header` e `buttons`
são opcionais no card; `body` deve ser um objeto com `text` preenchido. Mídia pode
ser `imageUrl` ou `videoUrl`, nunca ambas. O Go precisa conseguir baixar a URL.
Não use caminhos de arquivos locais ou URLs privadas de produção no ambiente local.

### Enquete

```json
{
  "type": "poll",
  "options": ["Manhã", "Tarde", "Noite"],
  "maxAnswer": 1
}
```

Pelo menos duas opções diferentes são obrigatórias. Quando informado, `maxAnswer`
deve ser inteiro entre 1 e a quantidade de opções. O histórico mostra a pergunta
e as opções; os resultados são atualizados por webhook e também podem ser consultados pelo botão de atualização.

## Validação e compatibilidade

- Formatos inválidos retornam **422 antes de persistir/enfileirar** a mensagem.
- Metadados interativos são aceitos somente em texto público de saída no Evolution Go.
  Não podem acompanhar anexos, contato compartilhado ou encaminhamento.
- Respostas rápidas: até três, com IDs únicos; não misturar com URL/call/copy.
  A mesma regra vale dentro de cada card; cards diferentes podem usar famílias diferentes.
- Rótulos de botão: até 20 caracteres. Títulos/rodapés: até 60. Seções e títulos
  de opções: até 24. Descrições de opções: até 72. IDs de rows devem ser únicos na lista.
- URLs devem ser HTTP(S) absolutas sem credenciais. Campos desconhecidos,
  tipos incorretos e destinos vazios são rejeitados; não há truncamento neste contrato.
- Rodapé opcional deve ser omitido quando vazio (`footerText` em listas, `footer` nos demais).
- Assinatura, conversão de Markdown, quote, delay, resolução de JID e claim do ID
  remoto continuam usando o fluxo existente. Não há retry automático de envio.
- Os contratos legados `input_select`, `cards` e `article` continuam funcionando
  com seus campos e regras anteriores. Outros providers não ativam esta extensão.
- Pix e publicação de status não fazem parte desta implementação.

Contrato consultado: `evolution-go/docs/wiki/guias-api/api-interactive.md`,
`api-messages.md` e `docs/fork/CAROUSEL-NATS.md`. O último corrige exemplos antigos
que mostravam `body` como string e misturavam REPLY/CTA em um card.

Aceitação pela API não garante renderização em todos os clientes WhatsApp.
A documentação do Go registra homologação móvel de uma lista com uma opção e
um carrossel com dois cards na release `0.7.3-cesar.3`; outras combinações,
Android/iOS/Web e botões URL/call/copy precisam de homologação própria.
Os testes do Chatwoot usam HTTP simulado e não enviam mensagens reais. A consulta de resultados é coberta pelo contrato local `docs/swagger.json` e pelos modelos/handler de `pkg/poll` do Go; o funcionamento com uma instância real ainda requer homologação.


### Revisão do recebimento — 2026-11-30

- Corrigida a leitura dos wrappers protobuf oneof do Go para Native Flow e carrosséis, incluindo os botões dos cards. Os rótulos usam `display_text` dos parâmetros do botão, em vez do nome técnico (`quick_reply`, por exemplo).
- Respostas legadas reconhecem `Response.SelectedDisplayText`, `selectedButtonID`, `selectedRowID` e `selectedID`, preservando os formatos anteriores.
- Mensagens interativas, listas, botões, templates e enquetes preservam `contextInfo` com referência à mensagem citada.
- Parâmetros de botões com JSON inválido ou que não represente um objeto não interrompem o recebimento; o texto disponível continua sendo apresentado.
- O recebimento continua como texto legível, sem recriar os controles clicáveis ou anexos dos cards. Respostas continuam chegando pelo evento `Message`; `ButtonClick` isolado não é consumido.
- Validação: 113 exemplos RSpec aprovados, incluindo 13 novos cenários de normalização e um de persistência/reentrega. Oito cenários reproduziram falhas antes da correção. Payloads simulados do Go cobrem wrappers view-once, IDs, contexto, JSON não-objeto e processamento de enquetes; RuboCop e `git diff --check` aprovados. Nenhuma chamada ao WhatsApp real ou alteração em produção.
