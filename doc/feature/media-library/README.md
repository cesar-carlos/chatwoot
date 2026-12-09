# Biblioteca de mídias

## Objetivo

Biblioteca de imagens e documentos reutilizáveis por conta, independente dos anexos de conversas. Implementação no overlay `custom/`, com pequenas entradas `FORK:` nas rotas, navegação e formulário de campanhas. Não muda a integração Evolution Go/Wavoip nem dispara campanhas.

## Uso

1. Administrador: **Configurações → Biblioteca de mídias**.
2. Enviar JPEG, PNG ou WebP de até 5 MiB, ou PDF de até 20 MiB.
3. Buscar pelo nome, visualizar imagens e copiar o link público para reutilizar em documentos e outros conteúdos.
4. Na campanha WhatsApp, selecionar um template com cabeçalho de imagem ou documento e usar **Escolher da biblioteca de mídias**. O seletor também permite upload.
5. A seleção preenche `processed_params.header.media_url` e, para PDF, `media_name`. O campo de URL externa continua disponível. Não há envio durante a seleção.

Templates de imagem aceitam apenas JPEG/PNG; WebP aparece apenas na biblioteca geral. Templates de documento selecionam PDF. Vídeos continuam usando o campo de URL existente; upload de vídeo não integra esta versão.

## Permissões e publicação

- Listagem, upload e exclusão exigem administrador autenticado da conta. Rotas de interface e menu seguem a mesma permissão.
- Todo acesso administrativo é filtrado pela conta atual; IDs de outra conta retornam 404 na exclusão.
- Arquivos enviados aqui são deliberadamente públicos para quem possuir o link. Não usar a biblioteca para documentos confidenciais.
- Links usam token aleatório de 32 caracteres, sem validade temporal, e a rota `/public/media/:token/:filename`. Não expõem IDs assinados do Active Storage.
- O endpoint público entrega o conteúdo pelo storage configurado, sem login, inclusive HEAD e requisições parciais. Imagens são inline; PDFs são downloads. Inclui `nosniff`, CSP restritiva e `Cache-Control: no-store`.
- Exclusão exige confirmação na interface e revoga imediatamente a rota pública; remoção física usa o purge assíncrono do Active Storage. Cópias já baixadas por destinatários ou provedores não podem ser revogadas.
- A exclusão pode quebrar campanhas agendadas ou documentos que ainda utilizem o link. Não há inventário universal de referências externas nem bloqueio de exclusão por referências.


## Interface

A biblioteca e o seletor nas campanhas compartilham uma grade responsiva, ajustada à largura disponível, com miniaturas de imagens e ícones para PDFs. Botões, campos, ícones e carregamento reutilizam os componentes de `components-next` e as cores semânticas dos temas claro e escuro.

O botão **Enviar arquivo** abre o seletor nativo. Copiar link é uma ação secundária; excluir usa um ícone com nome acessível do arquivo e mantém a confirmação antes da remoção. Nomes longos são truncados com título completo disponível. A paginação aparece somente quando necessária. Falha de carregamento não é apresentada como biblioteca vazia.

## API e persistência

`/api/v1/accounts/:account_id/media_library_items`:

| Método | Contrato |
| --- | --- |
| GET | `query` opcional (até 200 caracteres), `page` positivo, `format_filter` opcional IMAGE/DOCUMENT; retorna `items`, `total`, `page`; 25 itens por página, mais recentes primeiro |
| POST | multipart com `file` e `format_filter` opcional IMAGE/DOCUMENT; rejeita conteúdo incompatível com o template; retorna metadados e `public_url`, HTTP 201 |
| DELETE /:id | exclui o registro, revoga o link e agenda purge; HTTP 204 |

Metadados: `id`, `filename`, `content_type`, `byte_size`, `campaign_format`, `created_at`, `public_url`. Não aceita anexar blobs por ID nem importar URL externa. Formato é identificado pelo conteúdo via Marcel, sem confiar na extensão/MIME informado pelo navegador. Tipos ativos como HTML/SVG são rejeitados; a validação não substitui antivírus.

O arquivo é enviado ao storage antes de publicar o registro na biblioteca. Falhas de upload retornam HTTP 503 com mensagem traduzida, sem criar uma mídia pública inexistente; blobs parciais ou sem registro são encaminhados ao purge assíncrono. Não há repetição automática do upload. Após sucesso, o filtro de busca é limpo para mostrar o novo arquivo.

Migração aditiva `20261208190000_create_media_library_items`: tabela com conta, token único e timestamps. Cada registro possui `has_one_attached :file`. Usa a configuração Active Storage existente; não exige bucket público nem ACL pública. Os blobs são anexados ao registro e não seguem a retenção de anexos de mensagens.

Exclusão de conta agenda exclusão dos registros pela associação do overlay. O endpoint público exige conta existente para impedir acesso durante a limpeza assíncrona.

## Operação e publicação futura

- Desenvolvimento e testes usam somente banco, Redis e storage locais com dados fictícios.
- Nenhuma alteração de produção ou publicação é parte desta implementação.
- Em uma implantação autorizada, aplicar a migração aditiva antes de disponibilizar a nova interface.
- Preservar banco e storage em conjunto nos backups. Redis/Sidekiq executam análise e purge de arquivos.
- URL pública usa `Rails.application.routes.default_url_options`, configurado por `FRONTEND_URL` em produção. Não depende do host da chamada administrativa/API. Configurar corretamente HTTPS/proxy e manter o domínio estável para links já copiados.
- Proxy deve permitir `/public/media/` sem autenticação adicional e upload multipart compatível com os limites, incluindo overhead do formulário.
- Arquivos não expiram automaticamente: acompanhar ocupação de disco e excluir apenas materiais dispensáveis. Não há quota por conta, scanner antivírus, versionamento ou substituição do conteúdo de um link nesta versão.
- Rollback: voltar à imagem anterior mantendo tabela/blobs. Links da biblioteca ficarão indisponíveis enquanto a rota não existir na imagem ativa; não remover dados para fazer rollback.

## Testes simulados

- `spec/custom/requests/media_library_spec.rb`: upload, isolamento, autorização, rejeição de MIME forjado/inputs inválidos/tamanho, busca, filtros, paginação, entrega pública, HEAD/ranges e revogação.
- `spec/custom/models/media_library_item_spec.rb`: anexos, limites, compatibilidade e tokens.
- `custom/app/javascript/dashboard/components/media_library/specs/`: requisições simuladas, concorrência/troca de conta, upload, cópia, erros e seleção no contrato das campanhas.
- Regressão de campanhas/provider sem chamadas reais ao WhatsApp.

### Validação local — 08/12/2026

- 17 exemplos RSpec específicos da biblioteca e 44 exemplos de regressão de campanhas/provider aprovados (61 exemplos distintos, sem falhas).
- 17 testes Vitest aprovados, incluindo componentes, requisições simuladas e previews/templates de campanhas.
- RuboCop e ESLint direcionados, `git diff --check` e inventário `bin/fork-inventory`.
- A migração foi aplicada no banco local `chatwoot_media_library_test`. Redis dedicado na porta local 56391; nenhum worker de produção ou chamada real ao WhatsApp.
- O schema preserva explicitamente a função `unaccent_immutable` do fork. O dump automático do Rails não conserva essa função; ela foi mantida na atualização do schema, e a carga do schema corrigido também foi validada.
- Cobertura pública exercita URLs reais com extensão, imagens PNG identificadas pelo conteúdo, PDFs, HEAD/ranges, exclusão do arquivo e remoção da conta.

Worktree Windows: `C:\Users\cesar\.codex\worktrees\media-library\chatwoot`; branch de desenvolvimento `codex/media-library`. Ambiente Linux de validação: `/home/cesar/projects/chatwoot-media-library`. A publicação do código na `main` do fork é separada do deploy: não executa migrações, não habilita o recurso em produção e não envia campanhas. A implantação exige autorização específica e a migração aditiva descrita acima.

### Revisão final — 08/12/2026

Correções verificadas por regressões simuladas:

- Busca por Enter fazia duas requisições pelo encaminhamento de eventos do componente Input. Agora há um único manipulador e o Enter não submete o formulário da campanha.
- Upload mantinha o filtro anterior e podia esconder o arquivo novo. O filtro é limpo apenas após upload bem-sucedido.
- Falha de busca deixava a contagem anterior na tela. Lista e contagem são invalidadas juntas.
- Link público podia usar o host interno da API. Agora usa a origem pública configurada no Rails.
- Falha no storage deixava registro publicado sem arquivo. O serviço `Custom::MediaLibraryUploadService` publica somente após upload e agenda limpeza de blobs sem registro.
- O seletor filtrava tipos apenas no navegador. Agora o POST também valida o formato do template, usando o MIME identificado no arquivo.

Validação desta revisão: 47 exemplos RSpec e 20 testes Vitest aprovados; RuboCop/ESLint direcionados e `git diff --check`. Os testes `spec/custom/requests/media_library_campaign_spec.rb` percorrem upload, parâmetros do template e processamento de campanha para imagem e PDF até a chamada Cloud API simulada. Nenhuma mensagem real foi enviada. O inventário `FORK:` permanece com 792 marcadores.
