# PWA — decisões de implementação

Decisões da integração de 17/dez/2026 com o Chatwoot 4.21.0 (`6c6f47b47`). [Arquitetura e detalhes da API](./current-state.md#backend).

## Separação de responsabilidades

```mermaid
flowchart TD
  A[Página do painel] --> B[Manifesto dinâmico white-label]
  A --> C[Instalação guiada]
  A --> D[Preferências]
  A --> J[Versão do painel instalado]
  J --> K[Atualizar ou adiar]
  D --> E[Push do sistema]
  D --> F[Pop-up com painel aberto]
  E --> G[Service worker]
  G --> H[Notificação e navegação da mesma origem]
  F --> I[Notification API e sessão ativa]
```

### Quando oferecer uma atualização

- No modo instalado, compare versões SemVer estáveis. Ignore mudança isolada de SHA, versão igual, regressão e resposta inválida.
- Adie o aviso durante chamadas, gravações, anexos, rascunhos, uso do Copilot e envio de mensagens. O editor mantém seus dados e as regras de rascunho por conversa e modo.
- Antes de recarregar, valide de novo a versão escolhida e o estado do trabalho. Se o servidor mudar ou a pessoa começar outra tarefa, aguarde uma nova escolha. A consulta periódica nunca inicia uma recarga.

Push e Pop-up não são equivalentes. Push usa inscrição, serviço do navegador e worker, e pode funcionar com a página fechada. Pop-up usa a página ativa e a conexão em tempo real. Por isso, conceder permissão a Pop-up não cria inscrição Push, e a permissão do dispositivo não substitui a seleção de eventos por conta.

## Como classificar uma mudança

Compare a integração completa com a última `origin/main`, incluindo alterações herdadas do Chatwoot. Aplique a primeira condição atendida conforme a [regra do fork](../../../.cursor/rules/fork-workflow.mdc#pwa-versioning). Os exemplos partem da mesma versão hipotética.

| Pergunta | Exemplo | Decisão |
|---|---|---|
| Uma instalação existente perde compatibilidade? | O servidor deixa de aceitar o formato de inscrição usado pela PWA anterior. | MAJOR, `1.2.3` → `2.0.0`. Planejar migração e retorno. |
| Há um recurso novo compatível? | Uma ação opcional permite abrir a caixa de entrada pela notificação. | MINOR, `1.2.3` → `1.3.0`. |
| Há uma correção compatível? | O clique volta a abrir a conversa certa ou um ícone cortado é corrigido. | PATCH, `1.2.3` → `1.2.4`. |
| O comportamento da PWA permanece igual? | Mudaram só documentação, testes, implementação interna ou funcionalidades alheias à PWA. | Manter `1.2.3` e registrar o motivo na revisão. |

Uma correção junto com um recurso compatível resulta em um único MINOR. Em caso de conflito entre branches, preserve as entradas já integradas e recalcule a próxima versão. A revisão da URL de um ícone segue a política de cache abaixo, independentemente do incremento escolhido.

## Manifesto e identidade

- O manifesto fica em `custom/` porque nome e ícones variam por instalação. `/manifest.webmanifest` é canônico; `/manifest.json` é só alias, sem arquivo estático concorrente.
- `id: "/"` preserva a identidade das instalações antigas. `prefer_related_applications: false` declara a preferência pela PWA.
- Link e metadados mínimos ficam fora de `DISPLAY_MANIFEST`, que continua controlando só os metadados padrão do Chatwoot.
- Ícones regulares são `any`; os adaptativos separados são `maskable`. Sem os maskable configurados, o manifesto preserva a entrada anterior `any maskable`, para não quebrar instalações existentes. Ícones novos usam URLs novas por causa do cache longo.
- `mobile-web-app-capable` e `apple-mobile-web-app-capable` ficam juntos para compatibilidade entre Chromium e Apple.

## Instalação

- Evento disponível e sem erro verificável → prompt só após clique, consumido antes de aguardar para não perder um evento novo. Sem evento → instruções; não inferir instalado nem incompatível. iOS não tem o evento; o fluxo nativo do Safari é ensinado. Navegador integrado → copiar o endereço e orientar Chrome/Safari.
- Consulta de instalação pendente → **Verificando**, sem consumir o prompt. Dez segundos sem conclusão → abortar requests, informar timeout e oferecer retry somente por clique.
- JSON, campos ou ícone inválidos → erro de configuração; rede ou HTTP 5xx → erro de conexão. Ambos bloqueiam a instalação direta até uma consulta válida, sem concluir que o navegador é incompatível.
- Manifesto válido não garante o evento: a decisão final é do navegador e do aparelho.
- Standalone ou `appinstalled` → ocultar a promoção. Dispensa persistida → não reapresentar automaticamente, sem esconder as preferências.

## Ciclo Push

- **Opt-in local e serializado.** Não transformar permissão já concedida em inscrição contra a escolha do usuário; cliques concorrentes não podem produzir inscrições duplicadas.
- **Registro correto antes de `subscribe()`**, com limite de dez segundos; `ready` de outro escopo não basta. Worker registrado com `updateViaCache: "none"`.
- **Sessão como fonte de cancelamento.** Logout invalida a geração e aborta requests; cada etapa assíncrona confere a sessão. Não usar apenas uma corrida de Promises, e não deixar a limpeza esperar numa fila. Falhas são sanitizadas e não impedem o logout. **Logout não é opt-out:** só desativar grava `false`, e só em `chatwoot:push-enabled:v1:<uid>`. O `false` antigo é ignorado, porque não distingue logout de recusa; o `true` antigo ainda vale como opt-in. A chave antiga não é apagada. Quem já ficou com o `false` antigo recebe um convite único de recuperação (`chatwoot:push-recovery:v1:<user_id>`) se a permissão segue concedida e o aparelho não está inscrito. **Agora não** não grava preferência. Se o navegador omite `applicationServerKey`, a inscrição só é recriada quando `chatwoot:push-vapid:v1` existe e difere da chave atual.
- **Retomada sem polling.** Revalidar permissão e inscrição ao voltar ao primeiro plano.
- **Convite próprio** só na primeira abertura autenticada da PWA instalada; solicitação nativa exclusivamente após clique; sem repetição após **Agora não**; armazenamento indisponível suprime o convite para não insistir. Inscrito ou opt-out → sem convite. Bloqueado → instruções, nunca promessa de desbloqueio. Retorno ao app reavalia o estado.
- **Ambiente indisponível com motivo.** HTTPS inseguro, APIs ausentes e VAPID ausente são motivos distintos dentro do contrato `unsupported`; não são permissões negadas.
- **Aviso de zero eventos** só com inscrição confirmada, consulta da conta bem-sucedida e nenhuma gravação em andamento. Nunca ativa eventos por conta própria.

## Teste do dispositivo

- Fluxo: leitura fresca de ambiente/permissão/opt-out → inscrição confirmada pelo helper → envio ao endpoint confirmado.
- Negada → ajuda; pendente → CTA que pede permissão; iOS fora da PWA → instalação; opt-out → ativação explícita; incompatível → limitação, não bloqueio. Se um teste aguarda apenas a permissão, o diálogo aberto retoma o pedido uma vez ao confirmar a liberação e a inscrição. Por até dez minutos, reabrir o PWA instalado restaura o pedido na conta e sessão de origem, inclusive na tela inicial. Uma aba comum pode restaurar o pedido ao recarregar as preferências no mesmo caminho. Ao retomar, o cliente reutiliza o `request_id` salvo. O servidor reserva a tentativa por usuário e identificador para evitar envio duplicado. A ativação fora do teste não dispara envio.
- Aceito → perguntar ao usuário. **Não recebi** → conferir novamente sem reenviar.
- `409` indica que o mesmo pedido está em processamento. `429` indica que o usuário excedeu três tentativas na janela fixa de 60 segundos iniciada no primeiro incremento. O contador é compartilhado entre aparelhos e contas do usuário.
- `404` exige reativação e novo clique. `401` e `403` indicam problema de sessão ou autorização. `422` indica dados inválidos, `502` indica falha no envio. Rede e timeout têm tratamento próprio.
- Diálogo fechado → invalidar a apresentação anterior; o envio já iniciado pode chegar, mas sua resposta não reabre o diálogo.
- Para pedidos com `request_id`, o Redis mantém a resposta por uma hora. O banco registra o estado de entrega da inscrição. A resposta do usuário sobre a exibição do banner permanece no frontend.

## Entrega e banner

1. Confirme o usuário pelo e-mail exato e o canal `browser_push`. Uma sessão no celular pode ser do navegador. Para identificar a inscrição correta entre vários dispositivos, prefira **Testar notificações neste dispositivo** dentro da PWA.
2. Se o provedor aceitou o envio e o aviso não apareceu, use **Não recebi** e **Verificar este mesmo teste** antes de reenviar. A consulta local procura o identificador do teste entre as notificações ainda ativas. Um aviso dispensado pode já ter saído da lista.
3. Se o aviso estiver listado, examine a categoria e a tela bloqueada no Android ou Banners, Foco e Resumo Agendado no iOS. Se estiver ausente, revalide permissão, inscrição e worker. Compare [os três estados da PWA](./implementation-plan.md#teste-de-entrega-no-celular).
4. Se o erro for `UNREGISTERED` em `fcm_via_hub`, trate a inscrição nativa separadamente. Preserve a inscrição Web Push e as chaves VAPID. O teste nativo não faz parte da operação da Se7e.

- Inscrição recusada por autenticação → preservar e diagnosticar; inválida ou expirada → gravar `expired` e remover na mesma transação somente se a inscrição ainda corresponde à usada no envio. Uma renovação preserva o registro e o diagnóstico atuais. Logs e `last_push_error` só com provedor, HTTP e motivo de uma lista permitida.
- **Limpeza após 60 dias.** Somente inscrições `browser_push` sem sincronização nem aceite recente são elegíveis. A data `push_retention_at` registra o aceite e sobrevive a uma falha posterior. A exclusão reavalia as datas em cada lote. A reinscrição automática exige permissão concedida e ambiente compatível.
- Texto longo → reduzir apenas título e corpo para caber em 3.900 bytes, preservando UTF-8, destino e destinatário. Metadados excessivos falham explicitamente.
- Payload inválido ou falha da apresentação normal → aviso genérico mínimo; falha final continua erro. Nada de Push silencioso nem repetição indefinida.
- Som ou aviso sem banner → orientação do sistema após conferência fresca. Nenhum reenvio ou pedido nativo automático.
- A urgência do Web Push não é a importância de uma categoria Android. A PWA não pode forçar banners, alterar Banners/Foco do iOS nem garantir apresentação.

## Segurança

- Usar a lista de provedores do modelo oficial no cadastro, na renovação, no diagnóstico e no envio. Os dois últimos caminhos também recebem inscrições antigas.
- Ocultar notificações sem acesso em toda a lista e nos contadores. Para papéis personalizados, conferir a caixa e o escopo da conversa, inclusive a permissão de visualizar conversas sem responsável da própria equipe.

- Revalidar acesso e preferências no job evita expor conteúdo após revogação; validar browser Push antes do builder evita dados inválidos e transferências parciais.
- Diagnóstico e leitura herdam autenticação/MFA; o teste só envia ao próprio endpoint browser e não cria notificação real.
- O worker não recebe credenciais nem chama APIs autenticadas. **Marcar como lida** usa um nonce de uso único de até 60 segundos; o frontend espera a sessão, consome a intenção e confere conta e destinatário. Sem login ou após expirar, não há escrita automática. A ação abre a caixa de entrada para não ler outras notificações via last-seen da conversa.
- No clique, URL externa ou inválida é substituída pela raiz da própria origem; só janelas `/app` da mesma origem são reutilizadas. O worker processa os toques em ordem. Após expiração da sessão, o login iniciado pelo toque retoma o último destino elegível daquele destinatário por até dez minutos. A intenção de leitura tem prazo próprio e não é armazenada para execução após login.
- Separar exclusão de navegador por `endpoint` e remoção nativa por `push_token`. No Enterprise, o logout de um aparelho remove o par FCM/VoIP correspondente. Preservar os demais aparelhos.

## Extensão do fork

Priorizar o overlay em `custom/` e conservar as integrações mínimas marcadas `FORK:`. Quando um método do fork substitui o original, comparar as duas implementações durante o merge, inclusive validações novas no Chatwoot oficial. Usar o [inventário de preservação](./implementation-plan.md#preservação-na-sincronização).

## Integração, disponibilidade e validação

O [ambiente em containers](../../scripts/production/README.md#migração-do-fork-para-containers) usa a mesma imagem do fork em Rails e Sidekiq. Preservar o volume de uploads montado em `/app/storage` também no rollback. Conferir um avatar antigo e um upload recente além do manifesto, ícones e worker.

O fluxo de conclusão tem três estados independentes:

```mermaid
flowchart LR
  A[Código no origin/main] --> B[Deploy e configuração]
  B --> C[Validação em aparelhos]
  C --> D[Funcionalidade homologada]
```

Um commit integrado não altera o domínio até uma nova imagem ser publicada, e respostas HTTP corretas não comprovam a entrega final do Push: o aceite exige testes reais em Android e iOS com o aplicativo suspenso ou fechado. Consulte o [estado da entrega](./README.md#estado).
