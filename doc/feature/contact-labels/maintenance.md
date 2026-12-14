# Manutenção de etiquetas dos contatos

## Situação da entrega

A [entrega inicial de 09/12/2026](https://github.com/cesar-carlos/chatwoot/commit/923872c2f668ed9c4906011dd2d38c91d0dfdfed) foi atualizada em [10/12/2026](https://github.com/cesar-carlos/chatwoot/commit/315ceb93ff0d6f03862fee1af83b6d38fd132435). Em novas revisões de remoção ou substituição, o total inclui apenas contatos com a etiqueta de origem. A publicação do código na `main` não confirma a implantação no servidor.

## Objetivo e acesso

Em Contatos, o menu de três pontos e a barra de seleção abrem **Gerenciar etiquetas dos contatos**. A manutenção adiciona, remove ou substitui associações de etiquetas em lote. Não exclui contatos, não envia mensagens, não dispara campanhas e não emite eventos/webhooks de alteração de contato.

| Perfil | Manutenção das associações | Criar/editar/renomear/excluir no catálogo |
| --- | --- | --- |
| Administrador | Sim | Sim |
| Atendente padrão | Sim | Não |
| Função personalizada com `contact_manage` | Sim | Somente se também tiver `label_manage` |
| Função personalizada com `label_manage` | Somente se também tiver `contact_manage` | Sim |

Funções personalizadas substituem as permissões do atendente padrão, conforme o contrato existente. A nova opção **Gerenciar etiquetas** (`label_manage`) não é concedida automaticamente a nenhuma função. Ela não concede exportação, importação nem exclusão de contatos. API, rotas, navegação e seletor de criação usam a mesma concessão. A criação de etiquetas na importação reutiliza essa permissão.

## Como usar

1. Abra Contatos e, opcionalmente, selecione contatos entre páginas ou aplique busca/filtros.
2. Abra **Gerenciar etiquetas dos contatos**.
3. Escolha adicionar, remover ou substituir. Selecione uma etiqueta de origem e/ou destino, conforme a operação. A lista fecha após a escolha; a etiqueta aparece como badge removível. Quem gerencia o catálogo pode clicar em **Nova etiqueta**, preencher o nome no modal separado e confirmar. Cancelar esse modal preserva a seleção anterior.
4. Escolha selecionados, todos os resultados da visualização atual ou toda a listagem da conta. “Todos” não significa apenas a página carregada.
5. Clique em **Revisar contatos**. Confira operação, etiquetas, alcance, total revisado e quantidade prevista de alterações.
6. Confirme. A tela distingue entrada na fila de conclusão efetiva e mostra alterados, sem alteração, ignorados, falhas e pendentes.
7. Pode fechar o diálogo: o trabalho confirmado continua. Reabra e consulte **Operações recentes** para acompanhar. A interface exibe os últimos 20 registros, sem paginação do histórico; atendentes veem seus próprios registros e administradores podem consultar todos da conta. Apenas o solicitante confirma/retoma sua operação.

A criação no seletor é imediata: cancelar a revisão não exclui a etiqueta criada. Uma nova revisão abandona somente a visualização anterior, sem executar revisões ainda não confirmadas nem cancelar trabalhos já confirmados.

## Regras de associação

- Adicionar preserva as outras etiquetas e não duplica associações.
- Remover retira exclusivamente a etiqueta escolhida do contato. O cadastro da etiqueta e suas associações com conversas permanecem.
- Substituir exige origem e destino diferentes. Só altera contatos que ainda possuem a origem no momento da execução. Se já possuem destino, apenas remove a origem.
- Mudanças concorrentes em outras etiquetas são preservadas por bloqueio da linha do contato. Operações opostas sobre a mesma etiqueta seguem a ordem dos bloqueios.
- O catálogo é separado: **renomear/excluir em Configurações → Etiquetas continua afetando contatos e conversas**. Os avisos nessas telas explicam o alcance.

## Seleção e revisão

A seleção respeita a precedência real da tela: busca, ativos, etiqueta lateral, segmento/filtros ou listagem completa. Reutiliza `Contacts::FilterService` e a seleção existente de exportação; busca/ativos conservam a semântica dos endpoints atuais. A listagem completa segue `resolved_contacts`, inclusive o comportamento de `crm_v2` para visitantes ocultos.

Para **remover ou substituir**, a preparação cruza o alcance escolhido com os contatos que possuem a etiqueta de origem, diretamente na consulta SQL. Somente esses contatos entram no lote e no total revisado; contatos sem a etiqueta não geram itens nem são percorridos pelo worker. A operação de adicionar mantém o comportamento existente. A otimização se aplica a novas revisões; operações já preparadas conservam seu conjunto de IDs. Por exemplo, em uma seleção de 10.000 contatos com apenas 200 portadores da etiqueta, a revisão e o processamento incluem somente os 200.

Os IDs são persistidos em uma única instrução `INSERT SELECT` na preparação. Nenhuma mudança de etiquetas ocorre nessa fase. A revisão expira **30 minutos após ficar pronta**. Novos contatos encontrados depois não entram no lote. Contatos que só recebem a etiqueta de origem depois da preparação também ficam de fora; é necessária uma nova revisão para incluí-los. Se um contato do lote perder a origem antes da execução, permanece contabilizado como sem alteração. Alterações nas etiquetas entre revisão e execução podem mudar a quantidade efetivamente alterada; a quantidade prevista não é promessa de resultado fixo. Um contato excluído após preparação é contabilizado como ignorado.

IDs explícitos de outra conta, escopos contraditórios, filtros inválidos, etiquetas inexistentes e tipos incorretos são rejeitados. Falhas não fazem a seleção recair em “todos”. Mudar o formulário ou o contexto durante a preparação invalida a resposta anterior na interface. Trocar de conta/fechar desmonta o diálogo e interrompe o acompanhamento local.

## API e processamento

Base autenticada: `/api/v1/accounts/:account_id/contact_label_operations`.

| Método | Rota | Função |
| --- | --- | --- |
| GET | base | Últimas 20 operações autorizadas |
| POST | base | Validar solicitação e enfileirar preparação; retorna 202 |
| GET | `/:id` | Consultar revisão, contadores e resultado |
| POST | `/:id/confirm` | Confirmar revisão válida; repetição não duplica execução |
| POST | `/:id/resume` | Retomar preparação/execução sem progresso há mais de 5 minutos |

Exemplo de substituição:

```json
{
  "operation": "replace",
  "source_label_id": 10,
  "destination_label_id": 11,
  "selection": { "mode": "selected", "ids": [101, 102] }
}
```

Operações: `add`, `remove`, `replace`. Enviar somente o ID aplicável nas operações de adicionar/remover. Seleções: `selected` + `ids`, `search` + `q`, `label` + `label` (título), `filtered` + `payload` (contrato atual de filtros), `active` ou `all`. IDs devem ser inteiros positivos. Não enviar paginação ou ordenação como alcance.

Resposta inclui `id`, `user_id`, `operation`, `selection`, `label_snapshot`, `status`, `expected_changes`, `total`, `counts`, datas, `stalled`, `error_code` e uma amostra de até 20 falhas individuais. Erros de entrada retornam 422. Autenticação/autorização preservam a resposta padrão do projeto (401); IDs ausentes na conta retornam 404.

Estados: `preparing` → `ready` → `queued` → `processing` → `completed` / `completed_with_errors`. A confirmação pode retornar `expired`; perda de acesso, etiqueta renomeada/excluída ou seleção indisponível terminam em `failed` com motivo seguro.

Os jobs de preparação e execução usam a fila **`low`**, que deve estar habilitada nos workers. Cada job de execução processa até **500 contatos** e agenda a continuação quando necessário. A alteração e o resultado individual são gravados na mesma transação; itens concluídos não são reaplicados em entregas repetidas ou retomadas. O bloqueio da operação serializa workers duplicados. Exceções de validação individuais revertem aquele contato, registram falha e permitem continuar. Falhas de infraestrutura seguem o mecanismo de retry da fila; o botão de retomada recupera trabalhos parados sem apagar resultados.

A associação do solicitante e as permissões atuais são conferidas durante cada item. As etiquetas são identificadas por ID e título revisado, bloqueadas durante a gravação; renomeação/exclusão interrompe o restante sem desfazer contatos já processados. Falhas exibidas não incluem dados sensíveis das exceções. A exclusão no catálogo também adquire o bloqueio da etiqueta antes de registrar o instante de corte da limpeza, incluindo associações que acabaram de ser confirmadas por uma manutenção concorrente.

O serviço silencioso de associações é compartilhado com importações. O contrato externo legado `bulk_actions` permanece disponível e não ganha implicitamente os novos escopos; a interface de contatos usa o novo fluxo revisado.

## Acompanhamento, falhas e retomada

A interface consulta a operação a cada dois segundos enquanto estiver em `preparing`, `queued` ou `processing`. Uma falha nessa consulta interrompe o acompanhamento automático e apresenta aviso; use **Atualizar** para recuperar. Isso não cancela o job no servidor. Falhas ao consultar o histórico são independentes e não interrompem o acompanhamento da operação. O histórico exibe carregamento, resultado vazio ou erro; mudanças nos campos da revisão não descartam sua consulta em andamento nem apagam seu erro. Respostas de consultas anteriores não substituem o último resultado solicitado.

| Situação | Comportamento e próximo passo |
| --- | --- |
| Revisão pronta há 30 minutos ou mais | A interface bloqueia confirmação. A API grava `expired` ao tentar confirmar; uma consulta isolada pode ainda retornar `ready` com `expires_at` vencido. Faça nova revisão. |
| Operação ativa sem atualização há mais de 5 minutos | O solicitante, ainda autorizado, pode retomar. Verifique também a fila `low`; o botão não corrige indisponibilidade dos workers. |
| `completed_with_errors` | Os itens válidos já foram aplicados. Corrija a causa e faça uma nova revisão do alcance desejado; retomar não repete itens falhos de uma operação encerrada. |
| `failed` com `access_revoked` | A associação/permissão do solicitante deixou de permitir a manutenção. Resultados anteriores permanecem. Um usuário autorizado deve criar nova revisão. |
| `failed` com `label_changed` | Etiqueta removida ou renomeada após a revisão. Selecione etiquetas atuais e faça nova revisão. |
| `failed` com `invalid_selection` | A seleção não pôde ser processada. Revise os parâmetros e crie outra solicitação. |
| Item `skipped` | O contato foi excluído após a preparação (`contact_deleted`); não é recriado. |
| Item `failed` | A alteração daquele contato foi revertida (`contact_update_failed`), e os demais podem continuar. |

`total` é o número de IDs congelados, e `counts` contabiliza todos os estados dos itens. Chaves sem ocorrências podem não aparecer em `counts`; a interface as mostra como zero. A amostra `failures` contém até 20 pares `[contact_id, error_code]` de itens falhos, não um relatório completo para download. Uma operação interrompida pode manter itens `pending` sem executá-los, mesmo já estando em `failed`.

A retomada é limitada aos estados ativos e não exige que o worker anterior tenha terminado; bloqueios e resultados persistidos evitam reaplicar itens concluídos. Não há cancelamento de jobs confirmados, desfazer automático, reexecução de falhas individuais ou paginação adicional do histórico nesta entrega. Os 20 registros exibidos são um limite de consulta, não uma política de exclusão de dados.

## Estrutura, migração e recuperação

Comportamento em `custom/`: modelos de operação/item, política, controlador, seleção, preparação, execução, jobs, componentes e composable. Pontos upstream mínimos estão marcados `FORK:`. `label_manage` entra na lista validada das funções personalizadas, com traduções `en`/`pt_BR`.

Migração aditiva `20261209160000_create_contact_label_operations`: cria duas tabelas e índices; não altera contatos, etiquetas, credenciais ou dados existentes. Itens mantêm o ID do contato após exclusão para permitir contabilização. O histórico acompanha o ciclo de vida da conta; não há limpeza automática nesta entrega.

O código já foi publicado; deploy e migração em produção continuam dependendo de autorização específica. Ao implantar futuramente, aplicar a migração antes de disponibilizar endpoints e workers novos. Para rollback, concluir/interromper operacionalmente os jobs novos antes de retornar à imagem anterior; não remover as tabelas nem restaurar backup sobre atendimentos novos. Voltar a versão da aplicação não desfaz classificações já efetuadas. Uma nova operação deve ser revisada para corrigir classificações; não existe desfazer automático.

## Validação local

Testes simulados cobrem API, isolamento, permissões delegadas, escopos, expiração, confirmação duplicada, perda de acesso, etiquetas renomeadas/excluídas, entrega repetida, lotes, rollback por contato, falhas parciais, preservação de conversas, concorrência PostgreSQL, silêncio dos eventos e os fluxos do diálogo. Regressões incluem importações e editores incrementais existentes.

Nenhum teste requer chamadas reais a WhatsApp, Evolution Go ou produção. Resultados finais de testes/lint são registrados na entrega; não tratar código publicado como implantação automática.

### Resultado da revisão de 09/12/2026

- 228 exemplos RSpec aprovados, incluindo importações, etiquetas incrementais, funções personalizadas e concorrência PostgreSQL.
- 85 testes Vitest aprovados na regressão; os 17 testes diretamente relacionados ao diálogo/seletor/composable foram repetidos após o ajuste final da expiração e passaram.
- RuboCop em 28 arquivos Ruby e ESLint direcionado sem erros; `git diff --check` aprovado.
- Inventário atualizado: 871 marcadores `FORK:`; alterações revisadas nos pontos de entrada, permissão, schema e componentes.
- Migração aplicada somente no banco local descartável `chatwoot_labels_test`. Naquela execução de testes, não houve chamadas a APIs reais, publicação no GitHub ou acesso à produção; a publicação posterior está registrada no início deste documento.

Avisos existentes de Rack (nome de status depreciado), Browserslist/source map de dependência e mocks Vue das importações não impediram os testes.

### Revisão final adicional de 09/12/2026

Foram corrigidas três condições de concorrência e recuperação:

- Jobs duplicados: a gravação de uma falha confere novamente o estado sob bloqueio. Uma falha atrasada da preparação não substitui uma revisão pronta; uma falha atrasada da execução não substitui um resultado concluído por outro worker.
- Histórico: respostas antigas são descartadas quando uma atualização mais recente já foi solicitada. O erro do histórico tem estado separado do acompanhamento da operação, não interrompe seu polling e é limpo ao atualizar o histórico novamente.
- Seleção durante a preparação: alterações de contexto ou IDs selecionados invalidam também a requisição ainda sem resposta. A resposta obsoleta não habilita confirmação; o usuário deve revisar a seleção atual. Operações já confirmadas continuam no servidor.

Validação desta revisão: 230 exemplos RSpec aprovados; 88 testes Vitest na regressão, seguidos por 13 testes direcionados após a correção adicional de seleção (incluindo uma nova regressão). ESLint, RuboCop dos arquivos Ruby alterados e `git diff --check` aprovados. Foram usados exclusivamente PostgreSQL/Redis locais descartáveis e respostas simuladas. Durante essa revisão não houve acesso, migração ou alteração em produção, nem push ou deploy. O push autorizado ocorreu posteriormente, conforme a seção Situação da entrega.

### Revisão local da interface em 10/12/2026

Esta revisão foi consolidada com as melhorias de importação e detecção de separadores para publicação na `main` do fork, após validação integrada local. Não alterou banco, serviços ou dados de produção. Publicação no GitHub não executa deploy.

- Reutiliza o seletor compartilhado revisado na importação: badges com remoção individual, fechamento da lista após a escolha, foco devolvido ao botão e Escape que fecha primeiro a lista. Enter na busca não envia a revisão; os botões mantêm sua ativação por teclado.
- **Nova etiqueta** abre o componente Dialog existente. Falhas permanecem visíveis no modal, com possibilidade de corrigir/repetir. Criar exige `administrator` ou `label_manage`; a etiqueta de origem só permite selecionar itens existentes.
- Cada operação mantém uma etiqueta por papel (origem/destino). Não muda o contrato da API nem transforma substituição em múltiplos pares.
- O diálogo reserva espaço para a barra de rolagem, adapta botões/contadores em telas estreitas e mantém Fechar fora da área rolável. A margem herdada do formulário do Dialog foi removida para evitar a faixa branca abaixo do modal de criação.
- Seletores ficam temporariamente inertes enquanto a solicitação de revisão está em andamento; erro libera os controles. Seleções/contexto externos ainda invalidam revisões antigas, conforme o contrato existente.
- Corrigido o descarte indevido do histórico quando o formulário mudava durante seu carregamento. O estado de carregamento acompanha a requisição mais recente, independentemente da revisão.

Validação local: 50 exemplos RSpec e 45 testes Vitest aprovados, incluindo regressão do seletor na importação, permissões, escopos, concorrência, processamento em lote, falhas e expiração. Conferência visual com APIs fictícias em desktop e em 390 × 844, verificando seleção, fechamento automático e criação em modal separado. ESLint direcionado e `git diff --check` aprovados; inventário de marcadores revisado. Nenhuma chamada a produção ou envio de campanha.

A publicação conjunta foi validada novamente com **427 exemplos RSpec e 100 testes Vitest**, todos aprovados. Veja o [registro da consolidação](../data-imports/README.md#consolidação-e-validação-integrada--10122026) para escopo, lint e limites operacionais.

## Referências de implementação e testes

- [Seleção e validação](../../../custom/app/services/custom/contacts/label_selection.rb), [preparação](../../../custom/app/services/custom/contacts/label_operation_preparation.rb) e [execução](../../../custom/app/services/custom/contacts/label_operation_execution.rb).
- [Política de acesso](../../../custom/app/policies/contact_label_operation_policy.rb) e [API](../../../custom/app/controllers/api/v1/accounts/contact_label_operations_controller.rb).
- [Diálogo](../../../custom/app/javascript/dashboard/components/ContactLabelMaintenance.vue) e [acompanhamento de requisições](../../../custom/app/javascript/dashboard/composables/useContactLabelMaintenance.js).
- [Migração aditiva](../../../db/migrate/20261209160000_create_contact_label_operations.rb).
- [Regressões de processamento](../../../spec/custom/services/custom/contacts/label_operation_execution_spec.rb), [concorrência](../../../spec/custom/services/custom/contacts/silent_label_change_concurrency_spec.rb) e [contrato da API](../../../spec/custom/requests/api/v1/accounts/contact_label_operations_spec.rb).

Para repetir testes, siga as [regras de ambiente local](../../../.cursor/rules/chatwoot-dev-commands.mdc), inicialize o rbenv antes de Ruby/Bundler e use banco e Redis exclusivos de teste. Os resultados acima registram as execuções de cada revisão; não equivalem a uma validação em produção.

## Otimização da seleção — 10/12/2026

O filtro de origem é aplicado em SQL antes de criar os itens de remoção/substituição, reutilizando a seleção e o mecanismo de etiquetas existentes. Sem novas migrações, dependências, mudanças de permissões ou marcadores upstream.

Validação local: **65 exemplos RSpec aprovados**, cobrindo os serviços de etiquetas, a API de manutenção e a política Enterprise de contatos. Inclui elegibilidade, escopos, isolamento entre contas, etiquetas de conversas, lote vazio, edição concorrente e totais da revisão/resultado. RuboCop direcionado e `git diff --check` aprovados. A validação descrita é local; a implantação em produção exige autorização e procedimento separados.
