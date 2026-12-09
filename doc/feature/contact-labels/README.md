# Etiquetas de contatos e conversas

## Funcionamento

O catálogo de etiquetas pertence à conta: título, cor, descrição e exibição lateral. Contatos e conversas têm associações independentes em `tags`/`taggings` (`acts-as-taggable-on`). Classificar uma conversa não classifica automaticamente o contato. Automações aplicam etiquetas à conversa; campanhas selecionam contatos com qualquer etiqueta do público (OU). Não há classificação exclusiva ou pontuação implícita.

Administradores e funções personalizadas com `label_manage` gerenciam o catálogo. Os endpoints de associação mantêm autenticação, associação à conta e autorização existentes; esta alteração não amplia permissões.

## Edições concorrentes

O editor de contatos e o editor de conversas enviam operações incrementais aos endpoints POST existentes:

```json
{"label_changes":{"add":["cliente-vip"],"remove":["prospect"]}}
```

Ambas as listas são opcionais, mas ao menos uma chave deve estar presente; listas vazias são operações sem alteração. Cada item deve ser um título não vazio. Formatos inválidos, chaves desconhecidas e combinação com `labels` retornam 422. A normalização padrão do Rails de arrays nulos permanece aplicável. A resposta mantém `payload` com a lista completa persistida.

`Custom::Labelable#change_labels` recarrega o registro persistido e aplica diferença/união dentro de `with_lock`, usando bloqueio de linha do PostgreSQL. Adições preservam outras adições; remoções afetam apenas os títulos solicitados. Operações opostas sobre a mesma etiqueta seguem a ordem dos bloqueios; não há tentativa de adivinhar qual intenção humana aconteceu primeiro. Se o mesmo título estiver nas duas listas, a adição prevalece.

Automações, ações em lote legadas, ferramentas que usam `add_labels`, widget e renomeações usam o mesmo protocolo. A manutenção revisada e as importações usam o serviço silencioso `Custom::Contacts::SilentLabels`, também com bloqueio do contato, sem callbacks de atualização. Os métodos incrementais calculam etiquetas sobre o estado persistido e preservam alterações intencionais não salvas dos demais atributos, mantendo o contrato anterior de `add_labels`. Escritas diretas em `label_list`, SQL ou importações que não passam por esses métodos não recebem essa garantia.

O contrato externo legado `{"labels":[...]}` continua substituindo a lista inteira por compatibilidade. Integrações externas devem adotar `label_changes` quando desejam preservar edições concorrentes. Não existe sincronização automática contato/conversa nem migração de dados.

## Interface e falhas

- Contatos: carrega pelo ID recebido no componente, bloqueia edição durante carregamento/gravação e impede cliques duplicados. Falha ao carregar mostra aviso e botão para tentar novamente; edição permanece bloqueada até carregar com sucesso. Falha ao salvar mostra aviso e mantém a lista anteriormente confirmada.
- Conversas: mantém atualização otimista e fila por conta/conversa; calcula a diferença no momento de cada ação. Falhas são informadas, não repetidas automaticamente e não reaplicadas por uma edição posterior. A resposta final usa a lista confirmada pelo servidor. Uma operação enfileirada não migra para outra conta após navegação.
- Textos de erro/repetição em inglês e português brasileiro (`LABEL_EDIT`).

## Organização

- `custom/app/models/custom/labelable.rb`: operações incrementais compartilhadas.
- `custom/app/controllers/custom/label_concern.rb`: contrato e validação do endpoint.
- `custom/app/javascript/dashboard/composables/useContactLabelEditor.js`: estado e erros do editor de contatos.
- Pontos de extensão e adaptações upstream identificados com `FORK:`.

## Renomeação e exclusão

Renomear continua atualizando associações por job. Cada registro é bloqueado e conferido novamente antes da troca; uma etiqueta removida enquanto o job aguardava não é restaurada. A fila deve estar funcionando. Não foi transformado em processo síncrono. Exclusão do catálogo conserva o serviço existente e sua limpeza em segundo plano.

## Validação e publicação da edição incremental

Validação local: **117 exemplos RSpec** e **48 testes Vitest** aprovados, além de ESLint e RuboCop direcionados. Inclui dois workers PostgreSQL simultâneos por tipo de registro e regressões de Captain, automações e widget.

Testes simulados locais cobrem instâncias desatualizadas, adição/remoção, contrato incremental e legado, validação, autenticação/isolamento, falhas de interface, repetição e fila de edições. PostgreSQL/Redis usados são exclusivos de teste; nenhuma chamada a WhatsApp ou produção é necessária.

A edição incremental descrita nesta seção não requer migração, alteração de configuração nem novo serviço. A manutenção em lote abaixo exige sua própria migração aditiva. Publicação depende de autorização separada; rollback é restaurar a versão anterior da aplicação, sem restauração do banco.

## Etiquetas de importação

A tela Dados permite selecionar ou criar uma etiqueta para o lote de contatos das fontes disponíveis. A associação preserva etiquetas existentes e não emite callbacks de contatos. Consulte [importação de contatos](../data-imports/README.md#etiqueta-opcional-do-lote) para regras, permissões, retomadas e falhas.

## Manutenção em lote

O menu e a seleção da listagem oferecem adição, remoção e substituição revisadas, com acompanhamento assíncrono e permissão delegada de catálogo. Consulte [manutenção de etiquetas](maintenance.md) para uso, API, permissões, migração aditiva e recuperação. Implementação e correções publicadas na `main` do fork no commit [`923872c2f`](https://github.com/cesar-carlos/chatwoot/commit/923872c2f668ed9c4906011dd2d38c91d0dfdfed), em 09/12/2026. Essa publicação não incluiu deploy ou migração em produção.
