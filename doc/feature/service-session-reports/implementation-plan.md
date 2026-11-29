# Service Session Reports

Contrato do relatório personalizado do fork, revisado em 29/nov/2026.

A regra de qualificação e as correções desta revisão estão na branch local `codex/service-session-qualification`, baseada em `origin/main` (`cc67d6c8c`). Integração na main, publicação e deploy são etapas separadas. Nenhuma operação de produção faz parte desta revisão.

## Atendimento realizado

Um atendimento realizado é um ciclo encerrado (`conversation_resolved`) com **pelo menos 5 mensagens públicas enviadas por atendentes humanos ao cliente dentro daquele ciclo**.

- Cada registro de mensagem válido conta uma interação; não é exigido um par pergunta/resposta. Mensagens de vários atendentes podem compor o mínimo.
- A mensagem deve ser `outgoing`, não privada, com `sender_type = User`, `sender_id` preenchido e status `sent`, `delivered` ou `read`.
- Notas internas, mensagens recebidas, atividades, bots, automações, workflows, campanhas, encaminhamentos a terceiros, mensagens excluídas e envios com falha não contam.
- Mídias enviadas como mensagens públicas humanas também podem contar. Vários anexos no mesmo registro contam apenas uma mensagem.
- Ecos externos sem autoria humana identificada não qualificam o ciclo. O relatório não tenta inferir autoria.
- O mínimo está centralizado em `Qualification::MINIMUM_SUPPORT_INTERACTIONS`.
- Cinco mensagens reduzem contagens por simples abertura/fechamento, mas não comprovam a qualidade do atendimento e excluem atendimentos legítimos resolvidos com menos mensagens.

## Limites do ciclo

A qualificação usa mensagens com `created_at >= event_start_time` e `created_at <= event_end_time`, estritamente posteriores ao encerramento anterior da mesma conversa e conta. O encerramento anterior é ordenado por `(event_end_time, id)`.

Essa fronteira vale com o lock de conversa única ligado ou desligado. Mensagens antigas não qualificam uma reabertura. Encerramentos duplicados no mesmo instante não reutilizam as mensagens do primeiro. Uma mensagem exatamente no instante do encerramento anterior pertence ao ciclo anterior.

O relatório consulta os registros existentes; não altera eventos, mensagens, callbacks, CSAT, rollups ou relatórios nativos. A nova qualificação também se aplica a períodos históricos quando consultados. Remoção de mensagens e alterações posteriores de status podem mudar a qualificação: não há snapshot permanente de auditoria nesta entrega.

As durações gravadas nos eventos continuam seguindo `Custom::Conversations::ResolutionCycle`: com lock desligado, começam em `conversation.created_at`; com lock ligado, no maior valor entre criação, último `conversation_opened` e `evolution_pending_since`. A proteção contra reutilização de mensagens é adicional e não reescreve durações históricas.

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
| `reopen_rate` | Fração dos encerramentos qualificados que têm um encerramento anterior; entre 0 e 1; zero sem amostra |
| `open_sessions_avg_age_seconds`, `open_sessions_p95_age_seconds` | Snapshot da fila atual com filtros de entidade, sem janela de datas e sem mínimo de mensagens |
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

Abertas ordenam por início do ciclo e ID, ambos decrescentes. Encerradas ordenam por `event_end_time` e ID, ambos decrescentes, para estabilizar a paginação.

A listagem encerrada usa o agente e a inbox gravados no evento, alinhados ao agrupamento. Contato e time continuam sendo os atuais da conversa. Etiquetas também representam a classificação atual. O ID recebido é `Label.id` da conta, convertido para o título associado ao tag; não é `taggings.tag_id`.

O filtro de etiquetas usa subconsulta para não multiplicar eventos nem distorcer médias quando uma conversa tem várias etiquetas. No agrupamento por etiqueta, a mesma sessão pode aparecer em várias linhas; somar essas linhas não produz um total único.

O agrupamento por agente lista membros atuais e agentes presentes nos eventos históricos ou na fila filtrada. Mantém agentes removidos da conta e acrescenta uma linha sem agente (`id: 0`) quando necessário. Se o usuário histórico foi excluído, o ID do evento permanece e o nome fica indisponível. Times incluem uma linha sem time (`id: 0`, nome traduzido) quando há sessões correspondentes.

## Interface e CSV

Menu Reports → Service Sessions, com abas Summary, Open, Closed, By Agent, By Inbox, By Team e By Label. Textos EN e pt_BR explicam a qualificação e diferenciam fila aberta de atendimentos realizados.

Filtros e paginação permanecem na URL. O composable `useServiceSessionReports` reutiliza `useAbortableRequest`, cancela consultas anteriores e ignora respostas obsoletas inclusive quando o transporte termina após o cancelamento. Filtros novos limpam os resultados anteriores; falhas não permitem exportar dados de uma página antiga. Troca de conta invalida o cache.

CSV é gerado no navegador: abertas/encerradas exportam a página atual; agrupamentos exportam a lista carregada; resumo não exporta. Timestamps são Unix. Aspas, separadores e quebras de linha são escapados; valores que poderiam executar fórmulas são neutralizados.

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

As regressões cobrem mínimo 0/4/5/6, exclusão de mensagens inelegíveis, múltiplos atendentes, reabertura com ambos os locks, encerramentos duplicados, isolamento por conta, agente histórico, filtros inválidos, permissões, etiquetas com IDs diferentes dos tags, paginação, primeira resposta por ciclo, concorrência de requisições e CSV.

Nenhuma nova migration é necessária. As consultas usam os índices existentes de mensagens por conversa/conta/tipo/data e de eventos por conversa/nome/data e conta/nome/data. O índice existente não substitui validação de desempenho em volume representativo.

A coluna `current_session_opened_at` continua sem uso; sua remoção pertence à migration histórica `20261024143000`, não a esta mudança.

## Validação e próximos ambientes

Testes executados em WSL, com banco `chatwoot_session_qualification_test` e Redis local DB 13. Nenhuma API real de WhatsApp ou operação de produção é necessária para esta regra.

Resultado da revisão local em 29/nov/2026:

- RSpec: 71 exemplos, zero falhas, cobrindo builders e endpoints do relatório.
- Vitest: 47 testes, zero falhas, incluindo a tela montada, API, concorrência, filtros e CSV.
- RuboCop e ESLint dos arquivos alterados sem violações; `zeitwerk:check` aprovado.
- Build Vite aprovado; permanecem os avisos preexistentes de tamanho dos chunks e base Browserslist desatualizada.
- `git diff --check` aprovado; inventário com 752 marcadores `FORK:` (quatro comentários adicionados nesta revisão).

Antes de um deploy autorizado, validar em staging:

- Resolução com 4 mensagens não conta; com 5 conta em resumo, listagem, agrupamentos e CSV.
- Uma nova reabertura precisa de 5 novas mensagens; notas, automações e falhas não ajudam a atingir o mínimo.
- A fila aberta continua visível, inclusive com zero mensagens humanas.
- Filtros de conta, agente, caixa, time, etiqueta, período e horário comercial; agentes sem permissão continuam bloqueados.
- Comparar resultados históricos considerando a mudança de contrato documentada; conferir consumidores externos.
- Executar `EXPLAIN (ANALYZE, BUFFERS)` com volume representativo, especialmente resumo com período amplo e filtros por etiquetas.
- Conferir interface e CSV nos dois idiomas.
