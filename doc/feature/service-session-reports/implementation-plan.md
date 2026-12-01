# Service Session Reports

Contrato do relatório personalizado do fork. O mínimo passou de 5 para 3 mensagens públicas do agente no ciclo, da abertura ao encerramento, em 1/dez/2026. Mensagens do cliente não entram na soma. A revisão de 1/dez/2026 também conta respostas pelo celular/WhatsApp, restringe agrupamentos ao filtro ativo e liga a listagem à conversa.

A implementação vive na branch local `codex/service-session-min-three`, baseada em `origin/main`. `origin/main` e a produção integrada em 30/nov/2026 ainda qualificam com 5 mensagens humanas (`MINIMUM_SUPPORT_INTERACTIONS = 5`). Integração, publicação e deploy desta revisão são etapas separadas. Nenhuma operação de produção faz parte desta atualização.

Escopo: apenas o relatório personalizado de sessões e seus endpoints `service_session_reports`. Os contadores e relatórios nativos do Chatwoot não recebem o mínimo de três mensagens nesta implementação.

## Atendimento realizado

Um atendimento realizado é um ciclo encerrado (`conversation_resolved`) com **pelo menos 3 mensagens públicas do agente** naquele ciclo, da abertura ao encerramento.

- Cada registro de mensagem válido do agente conta uma interação; não é exigido um par pergunta/resposta. Mensagens de vários atendentes podem compor o mínimo.
- A mensagem deve ser `outgoing`, não privada, com status `sent`, `delivered` ou `read`.
- Autoria humana: `sender_type = User` com `sender_id` preenchido, **ou** eco de celular/WhatsApp (`external_echo` / `phone_sent` em `content_attributes`), mesmo quando `sender_type` está vazio. Mensagem outgoing sem `User` e sem essas flags não conta.
- Mensagens **recebidas do cliente não entram na soma**.
- Notas internas, atividades, bots, automações, workflows, campanhas, encaminhamentos a terceiros, mensagens excluídas e envios com falha não contam. A boas-vindas automática não entra na soma.
- Áudio e nota de voz públicos do **agente** contam, mesmo sem texto na mensagem. Vários anexos no mesmo registro contam apenas uma mensagem.
- O mínimo está centralizado em `Qualification::MINIMUM_SUPPORT_INTERACTIONS`.
- Três mensagens reduzem contagens por simples abertura/fechamento, mas não comprovam a qualidade do atendimento e excluem atendimentos legítimos resolvidos com menos mensagens.

`sent` é o status registrado no Chatwoot: a qualificação não exige confirmação de entrega ou leitura pelo cliente. A identificação de envio automático depende dos metadados `automation_rule_id`, `conversation_workflow_rule_id` e `campaign_id`; o relatório não analisa o texto para detectar automações sem essas marcações. Registros com `message_type = template` também ficam fora, pois a consulta exige `outgoing`.

### Exemplos de contagem

| Situação | Atendimentos realizados | Fila aberta |
| --- | --- | --- |
| Ciclo encerrado com 2 mensagens do agente | 0 | Não |
| Ciclo encerrado com 3 mensagens do agente | 1 | Não |
| Ciclo encerrado com 2 textos e 1 áudio do agente | 1, atribuído ao responsável no encerramento | Não |
| Ciclo encerrado com 2 mensagens no Chatwoot e 1 resposta pelo celular | 1 | Não |
| Ciclo encerrado com 5 mensagens do cliente e 2 do agente | 0 | Não |
| Ciclo encerrado com 2 mensagens do agente e 10 automáticas | 0 | Não |
| Conversa aberta com 3 mensagens do agente | 0 enquanto não encerrar | Sim |
| Ciclo anterior qualificado, seguido de reabertura encerrada com apenas 2 novas mensagens do agente | Apenas o ciclo anterior, se seu encerramento estiver na janela | Não |

Atribuição por agente representa o responsável registrado no encerramento, não a distribuição de mensagens entre os autores.

## Limites do ciclo

A qualificação usa mensagens com `created_at >= event_start_time` e `created_at <= event_end_time`, estritamente posteriores ao encerramento anterior da mesma conversa e conta. O encerramento anterior é ordenado por `(event_end_time, id)`.

Essa fronteira vale com o lock de conversa única ligado ou desligado. Mensagens antigas não qualificam uma reabertura. Encerramentos duplicados no mesmo instante não reutilizam as mensagens do primeiro. Uma mensagem exatamente no instante do encerramento anterior pertence ao ciclo anterior.

O relatório consulta os registros existentes; não altera eventos, mensagens, callbacks, CSAT, rollups ou relatórios nativos. A nova qualificação também se aplica a períodos históricos quando consultados. Remoção de mensagens e alterações posteriores de status podem mudar a qualificação: não há snapshot permanente de auditoria nesta entrega.

As durações gravadas nos eventos continuam seguindo `Custom::Conversations::ResolutionCycle`: com lock desligado, começam em `conversation.created_at`; com lock ligado, no maior valor entre criação, último `conversation_opened` e `evolution_pending_since`. A proteção contra reutilização de mensagens é adicional e não reescreve durações históricas.

Veja o [contrato de histórico único por canal](../conversation-single-history-per-channel/implementation-plan.md). O lock controla reutilização e métricas gravadas; não habilita nem desabilita o mínimo de interações deste relatório. `session_started_at` nas sessões encerradas continua refletindo `event_start_time` do evento, não o instante da terceira mensagem nem a fronteira adicional do encerramento anterior.

## Fila operacional

Conversas `open` e `pending` permanecem visíveis, mesmo sem mensagens humanas. Elas não entram no total de atendimentos realizados.

O início usado na listagem e no aging permanece em `MetricsHelper::OPEN_SESSION_STARTED_AT_SQL`:

- Lock desligado: criação da conversa.
- Lock ligado: maior valor entre criação, último `conversation_opened` e `evolution_pending_since`.

`evolution_pending_since` cobre o ciclo Evolution iniciado pelo primeiro inbound após a resolução, enquanto a conversa ainda está pendente.

## Indicadores e compatibilidade

| Campo | Contrato atual |
| --- | --- |
| `open_sessions_count` | Sessões abertas cujo início cai na janela; sem mínimo de interações |
| `closed_sessions_count` | Ciclos qualificados encerrados na janela |
| `total_sessions` | Igual a `closed_sessions_count`: atendimentos realizados; não soma a fila aberta |
| `avg_session_duration`, `p95_session_resolution_time` | Durações gravadas nos encerramentos qualificados |
| `avg_first_response_time`, `p95_first_response_time` | Primeiro evento `first_response` dentro de cada ciclo qualificado encerrado na janela; a resposta pode ser anterior ao início do filtro de datas |
| `reopen_rate` | Fração dos encerramentos qualificados que têm um encerramento anterior, mesmo fora da janela ou não qualificado; entre 0 e 1, arredondado em quatro casas; zero sem amostra |
| `open_sessions_avg_age_seconds`, `open_sessions_p95_age_seconds` | Snapshot da fila atual com filtros de entidade, sem janela de datas e sem mínimo de mensagens; a UI deixa isso explícito |
| `open_sessions_aging_buckets` | Contagens acumuladas com idade maior que 24h, 72h e 7d |

Médias e percentis sem amostra retornam `null`; a UI mostra N/D. Sem evento de primeira resposta naquele ciclo, o relatório não aproveita a resposta de um ciclo anterior nem inventa uma medida.

`business_hours=true` usa `value_in_business_hours` nas durações, médias e percentis. Não altera contagens, qualificação, proporção de reabertura ou aging.

**Mudança de contrato:** `total_sessions` antes somava abertas e encerradas. `reopen_rate` antes dividia eventos de reabertura por encerramentos independentes, podendo superar 100%. Consumidores externos destes endpoints devem adotar as definições acima junto com a atualização do frontend.

## API e acesso

Base: `GET /api/v2/accounts/:account_id/service_session_reports`.

| Endpoint | Resultado |
| --- | --- |
| `summary` | Objeto com os indicadores acima |
| `open`, `closed` | `{ sessions, page, per_page, total_count, total_pages }` |
| `by_agent`, `by_inbox`, `by_team`, `by_label` | Array de `{ id, name, open_sessions_count, closed_sessions_count, avg_session_duration }` |

Autorização: administrador ou papel Enterprise com `report_manage`, via `ReportPolicy#view?`. Agente sem permissão recebe 401. Todas as consultas partem da conta autorizada. A rota frontend exige `FEATURE_FLAGS.REPORTS` e permissão de administrador ou `report_manage`; não há flag exclusiva.

Parâmetros:

- `since`, `until`: segundos Unix inteiros não negativos, opcionais. Datas inválidas, formatos estruturados e valores fora do limite suportado retornam 422. Quando ambos são enviados, início deve ser menor ou igual ao fim e a janela não pode exceder `6.months`. Um limite isolado continua permitido.
- `business_hours`: booleano ou string `true`/`false`.
- `inbox_id`, `team_id`: IDs inteiros positivos.
- `user_ids`, `label_ids`: CSV de IDs positivos; a interface oferece um valor por tipo. Tokens vazios, inválidos e arrays são rejeitados com 422.
- `page`: inteiro positivo, padrão 1, máximo 2.147.483.647.
- `per_page`: inteiro positivo, padrão 25, limitado a 100.

Valores opcionais ausentes, `null` ou string vazia são tratados como não informados. O maior timestamp aceito é `253402300799`; IDs e `per_page` aceitam no máximo `9223372036854775807` antes do limite efetivo de página. Strings booleanas `1`/`0` não substituem `true`/`false`. As fronteiras de data são inclusivas. O limite de `6.months` usa a duração ActiveSupport em segundos; não calcula seis meses de calendário a partir da data inicial.

Erros de validação retornam 422 com `{ "error": "mensagem traduzida" }`: `errors.reports.invalid_filters`, `errors.reports.invalid_date_range` ou `errors.reports.date_range_too_long`. Um ID válido de outra conta não amplia o escopo da consulta; filtros sem correspondência não retornam suas sessões.

Exemplo de leitura em ambiente local/staging já configurado, usando um token de usuário autorizado e datas Unix:

```bash
curl --get "$BASE_URL/api/v2/accounts/$ACCOUNT_ID/service_session_reports/summary" \
  --header "api_access_token: $TOKEN" \
  --data-urlencode "since=$SINCE" \
  --data-urlencode "until=$UNTIL" \
  --data-urlencode "business_hours=false"
```

Para conferir a listagem correspondente, substituir `summary` por `closed` e enviar `page=1&per_page=25`. `total_count` deve coincidir com `closed_sessions_count` do resumo para os mesmos filtros e dados estáveis; `total_sessions` também deve ter esse valor.

Abertas ordenam por início do ciclo e ID, ambos decrescentes. Encerradas ordenam por `event_end_time` e ID, ambos decrescentes, para estabilizar a paginação.

A listagem encerrada usa o agente e a inbox gravados no evento, alinhados ao agrupamento. Contato e time continuam sendo os atuais da conversa. Etiquetas também representam a classificação atual. O ID recebido é `Label.id` da conta, convertido para o título associado ao tag; não é `taggings.tag_id`.

O filtro de etiquetas usa subconsulta para não multiplicar eventos nem distorcer médias quando uma conversa tem várias etiquetas. No agrupamento por etiqueta, a mesma sessão pode aparecer em várias linhas; somar essas linhas não produz um total único.

O agrupamento por agente lista membros atuais e agentes presentes nos eventos históricos ou na fila filtrada. Mantém agentes removidos da conta e acrescenta uma linha sem agente (`id: 0`) quando necessário. Se um evento ainda aponta para um usuário que não existe, esse ID permanece na linha e o nome fica indisponível. Times incluem uma linha sem time (`id: 0`, nome traduzido) quando há sessões correspondentes. Sem filtro de entidade, as entidades atuais podem aparecer com contagens zeradas. Com filtro de agente, caixa, time ou etiqueta, o agrupamento lista só a entidade filtrada (e IDs históricos daquele recorte). As linhas saem ordenadas por sessões encerradas, depois abertas. Os agrupamentos não têm paginação. O agrupamento por time não junta `conversations` de novo quando o filtro de time já fez esse join.

## Interface e CSV

Menu Reports → Service Sessions, com abas Summary, Open, Closed, By Agent, By Inbox, By Team e By Label. Textos EN e pt_BR explicam a qualificação e diferenciam fila aberta de atendimentos realizados. Abertas e encerradas mostram o `display_id` com link para a conversa. Os cartões de aging da fila explicam que a janela de datas não se aplica.

Filtros e paginação permanecem na URL. O composable `useServiceSessionReports` reutiliza `useAbortableRequest`, cancela consultas anteriores e ignora respostas obsoletas inclusive quando o transporte termina após o cancelamento. Filtros novos limpam os resultados anteriores; falhas não permitem exportar dados de uma página antiga. Troca de conta invalida o cache.

CSV é gerado no navegador: abertas/encerradas exportam a página atual, incluindo o `display_id`; agrupamentos exportam a lista carregada; resumo não exporta. Timestamps são Unix. Aspas, separadores e quebras de linha são escapados; valores que poderiam executar fórmulas são neutralizados.

## Implementação e testes

Backend:

- `custom/app/builders/v2/reports/service_sessions/`: escopos, qualificação, validação de filtros e agregações.
- `custom/app/controllers/api/v2/accounts/service_session_reports_controller.rb`: autorização e fronteira da API.
- `spec/custom/builders/v2/reports/service_sessions/` e `spec/custom/controllers/api/v2/accounts/service_session_reports_controller_spec.rb`.
- `spec/support/service_session_helpers.rb`: mensagens históricas simuladas, sem callbacks de envio.

Frontend:

- `ServiceSessionReportsIndex.vue`, `dashboard/api/serviceSessionReports.js`.
- `custom/app/javascript/dashboard/composables/useServiceSessionReports.js`.
- `custom/app/javascript/dashboard/helpers/serviceSessionCsv.js`.
- Regressões em `spec/custom/javascript/dashboard/` e testes existentes do filtro de relatórios.

As regressões cobrem mínimo 0/2/3/4 do agente, exclusão de mensagens do cliente, áudio do agente sem texto, eco de celular/WhatsApp sem `sender_type = User`, exclusão da boas-vindas automática, mensagens inelegíveis, múltiplos atendentes, reabertura com ambos os locks, encerramentos duplicados, isolamento por conta, agente histórico, filtros inválidos, permissões, etiquetas com IDs diferentes dos tags, paginação, primeira resposta por ciclo, agrupamento restrito ao filtro de agente/caixa/time, ordenação por sessões encerradas, join único no agrupamento por time, link `#display_id` na listagem, concorrência de requisições e CSV.

Nenhuma nova migration é necessária. Há índices existentes compatíveis com os filtros de mensagens por conversa/conta/tipo/data e de eventos por conversa/nome/data e conta/nome/data. Seu uso efetivo depende do plano escolhido pelo PostgreSQL; não foi comprovado com volume representativo nesta revisão. A existência do índice não substitui essa validação.

A coluna `current_session_opened_at` continua sem uso; sua remoção pertence à migration histórica `20261024143000`, não a esta mudança.

## Validação e próximos ambientes

Nenhuma API real de WhatsApp ou operação de produção é necessária para esta regra.

Resultado da implementação original em 29/nov/2026 (commit `e9f977eaa`, mínimo 5):

- RSpec: 71 exemplos, zero falhas, cobrindo builders e endpoints do relatório.
- Vitest: 47 testes, zero falhas, incluindo a tela montada, API, concorrência, filtros e CSV.
- RuboCop e ESLint dos arquivos alterados sem violações; `zeitwerk:check` aprovado.
- Build Vite aprovado; permanecem os avisos preexistentes de tamanho dos chunks e base Browserslist desatualizada.
- `git diff --check` aprovado; inventário com 752 marcadores `FORK:` (quatro comentários adicionados nessa revisão).

Resultado da revisão de 1/dez/2026 (mínimo 3, ecos de celular, filtros de agrupamento e link da conversa):

- RuboCop dos arquivos alterados e `git diff --check` sem violações.
- Specs novas/ajustadas para o mínimo 3, eco de celular, filtro de agrupamento, join de time e `#display_id`.
- A suíte RSpec/Vitest completa desta branch não rodou nesta revisão: o PostgreSQL de teste não estava acessível no WSL. Reexecutar os comandos abaixo antes da integração.

### Reproduzir a validação simulada

Em uma cópia Linux com dependências instaladas, confirmar previamente banco, Redis, storage e credenciais exclusivamente de teste conforme as [regras de desenvolvimento](../../../.cursor/rules/chatwoot-dev-commands.mdc). Não apontar estes comandos para produção.

```bash
eval "$(rbenv init -)"
RAILS_ENV=test VITE_RUBY_AUTO_BUILD=false bundle exec rspec \
  spec/custom/builders/v2/reports/service_sessions \
  spec/custom/controllers/api/v2/accounts/service_session_reports_controller_spec.rb

pnpm exec vitest run \
  spec/custom/javascript/dashboard/components/serviceSessionReports.spec.js \
  spec/custom/javascript/dashboard/composables/useServiceSessionReports.spec.js \
  spec/custom/javascript/dashboard/helper/serviceSessionReportsApi.spec.js \
  spec/custom/javascript/dashboard/helper/serviceSessionCsv.spec.js \
  app/javascript/dashboard/routes/dashboard/settings/reports/helpers/reportFilterHelper.spec.js \
  --minWorkers=1 --maxWorkers=2
```

### Aceite em staging

Antes de um deploy autorizado, validar em staging:

- Resolução com 2 mensagens do agente não conta; com 3 (texto, áudio ou resposta pelo celular/WhatsApp) conta em resumo, listagem, agrupamentos e CSV.
- Mensagens do cliente não entram na soma, mesmo em volume alto.
- Uma nova reabertura precisa de 3 novas mensagens do agente; notas, automações e falhas não ajudam a atingir o mínimo.
- Filtro de agente, caixa, time ou etiqueta restringe as abas agrupadas à entidade escolhida; sem filtro, entidades atuais ainda podem aparecer zeradas.
- Abertas e encerradas mostram `#display_id` com navegação para a conversa; o CSV da página inclui essa coluna.
- Aging da fila aberta ignora a janela de datas; os cartões exibem o aviso correspondente.
- A fila aberta continua visível, inclusive com zero mensagens humanas.
- Filtros de conta, agente, caixa, time, etiqueta, período e horário comercial; agentes sem permissão continuam bloqueados.
- Comparar resultados históricos com a produção atual (mínimo 5) e com este contrato (mínimo 3); conferir consumidores externos.
- Executar `EXPLAIN (ANALYZE, BUFFERS)` com volume representativo, especialmente resumo com período amplo e filtros por etiquetas.
- Conferir interface e CSV nos dois idiomas.
