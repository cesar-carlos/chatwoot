# Importação de contatos — equivalência de celulares brasileiros

## Objetivo

Em Configurações → Dados, CSV, Intercom e Freshdesk reconhecem celulares brasileiros com e sem o nono dígito, reutilizando o cadastro da mesma conta. Exemplo: `+556698765432` e `+5566998765432`.

## Regra e limites

- Reutiliza `Whatsapp::PhoneNormalizers::BrazilPhoneNormalizer.contact_candidates`, sem duplicar a regra brasileira.
- Aplica-se a números com DDI 55, DDD e formato internacional aceito pelo importador. Não infere DDI nem corrige pontuação.
- Mantém as faixas móveis antigas de oito dígitos começando por 6–9; fixos não recebem nono dígito.
- Preserva o telefone do contato encontrado, inclusive se estiver na forma antiga, evitando alterar o endereço utilizado pelos canais.
- Não mescla nem apaga contatos existentes. Se ambas as variantes já estiverem em cadastros diferentes, rejeita a linha/item.
- Também rejeita conflito entre a correspondência do telefone brasileiro e a correspondência por identificador/e-mail utilizada pelo importador.
- CSV verifica todos os identificadores preenchidos. Importadores externos mantêm sua prioridade identificador/e-mail fora da comparação das variantes brasileiras.
- O mapeamento de ID externo já existente em Intercom/Freshdesk continua tendo precedência; esta mudança não revalida vínculos antigos.
- Isolamento por conta preservado. Nome continua sem ser chave de identidade.
- Não altera o tratamento de números estrangeiros, importação de conversas, callbacks ou automações.
- Não exige a opção de caixa `merge_brazil_contacts`: esta tela importa contatos da conta, sem selecionar uma caixa.

## Arquitetura

A implementação fica em `custom/app/services/custom/data_imports/`:
`PhoneCandidates` adapta o normalizador existente; os overlays de `Csv::ContactWriter` e `Importer` aplicam a busca.
O CSV recebe apenas um ponto de extensão `FORK:`; o importador externo já possui esse ponto.

Erros seguem o fluxo existente: CSV registra a linha rejeitada e permite exportar os erros; Intercom/Freshdesk registram o item como falho. A mensagem de conflito é `The identifiers match different contacts.`.

## Testes

`spec/custom/services/custom/data_imports/phone_candidates_import_spec.rb` cobre as duas direções, reimportação, isolamento por conta, telefone fixo, número estrangeiro, variantes ambíguas e conflito com e-mail, nos três provedores.

Regressão: suítes existentes de importação CSV, Intercom e Freshdesk, com serviços externos simulados. Executar no ambiente de teste isolado, após `eval "$(rbenv init -)"`, usando `bundle exec rspec`.

## Operação e limitações

Não há migração, limpeza de cadastros ou alteração de configuração. Publicação é uma ação separada. Rollback utiliza a versão anterior da aplicação, sem restaurar o banco.

A equivalência usa `PhoneImportLock` para serializar importações concorrentes das variantes brasileiras na mesma conta. Os índices continuam garantindo unicidade do valor exato; o bloqueio compartilhado protege os caminhos de importação. Cadastros antigos duplicados exigem revisão explícita e não são consolidados automaticamente.

Validação local: 148 exemplos RSpec aprovados (24 novos + 124 de regressão), sem chamadas reais aos provedores. Lint Ruby, git diff --check e inventário FORK conferidos.

## Etiqueta opcional do lote

No formulário de Nova importação, selecione uma etiqueta existente ou use **Nova etiqueta**. Disponível para CSV, Data7, Intercom e Freshdesk quando a importação incluir contatos. O campo é opcional.

A criação usa a API de etiquetas existente e exige perfil de administrador ou função personalizada com `label_manage`. Essa permissão não concede acesso à importação: o usuário também precisa da autorização existente para importar. Consulte a [matriz de permissões de etiquetas](../contact-labels/maintenance.md#objetivo-e-acesso). É imediata: cancelar ou falhar a importação não apaga a etiqueta. Os nomes seguem as mesmas validações do cadastro de etiquetas. Falhas são exibidas no formulário, com recarga do catálogo.

A etiqueta é adicionada aos contatos novos, encontrados e reutilizados por mapeamento anterior. Não substitui etiquetas existentes nem as etiquetas por linha da coluna CSV `labels`; não classifica conversas. Os itens rejeitados não recebem a etiqueta. A atribuição usa as associações existentes, sem callbacks de Contact, webhooks ou automações de contatos.

### Contrato e execução

- `contact_label_id` é opcional em criação/validação, tanto em JSON quanto no multipart CSV. Deve identificar uma etiqueta da mesma conta e só pode acompanhar importação de contatos. Ausência/null mantém o comportamento anterior.
- `source_metadata.contact_label` guarda ID e título original, preservados em retomadas.
- A resposta `contact_label` contém `id`, `original_title`, `title` atual e `deleted`; importações sem seleção retornam null. Os detalhes mostram a seleção, inclusive se excluída posteriormente.
- Cada item bloqueia a etiqueta selecionada e o contato na transação antes de concluir. Atribuição é incremental e idempotente, compatível com os bloqueios de variantes brasileiras.
- Renomeações são resolvidas pelo ID. Exclusão interrompe a importação com erro explícito, sem recriação; reiniciar/retomar é rejeitado enquanto a configuração estiver inválida. Crie outra importação com uma etiqueta disponível.
- Falha de associação desfaz a escrita do contato/item naquela transação. Itens concluídos anteriormente são preservados.
- Nova importação do CSV de erros exige uma nova seleção. Não há atribuição retroativa nem edição de configuração de lotes concluídos.
- Uma etiqueta pode ser removida manualmente depois: os registros de itens, não a etiqueta, constituem o histórico da importação.

### Organização e verificação

Os serviços Custom `ContactLabel`, `SilentLabels` e o overlay de criação reutilizam catálogo e associações existentes; os importadores possuem apenas pontos de extensão. A interface reutiliza AddLabel, Input, Button e a API Labels, com composable próprio e traduções en/pt_BR.

Testes simulados cobrem os três provedores, API multipart/JSON, isolamento de conta, IDs inválidos, exclusão, renomeação, reimportação, rollback, contatos previamente mapeados, callbacks, criação e seleção na interface. As suítes anteriores de importação e nono dígito permanecem na regressão.

Sem migração ou configuração nova. Entrega local; publicação/deploy exigem autorização separada. Rollback pela versão anterior da aplicação mantém os contatos e etiquetas já gravados.

Validação inicial da etiqueta por lote: 216 exemplos RSpec e 15 testes Vitest aprovados; RuboCop, ESLint e git diff --check aprovados. Execução local isolada com provedores simulados, sem produção.

### Revisão final do formulário

- Abrir o seletor não submete o formulário: seu botão possui tipo explícito.
- Enter na busca de etiquetas não inicia a importação. No nome da nova etiqueta, Enter apenas solicita sua criação.
- Uma seleção ausente do catálogo impede a confirmação até ser substituída ou limpa.
- Alterar a etiqueta invalida a validação anterior da fonte e refaz a validação quando as credenciais estão preenchidas; respostas antigas não liberam o envio.
- Atribuição silenciosa e edição manual usam o mesmo bloqueio do contato. Um teste com duas conexões simultâneas verifica que nenhuma das etiquetas é perdida.

Validação da revisão: regressões Rails dos três provedores e API aprovadas, incluindo concorrência com edição manual; 18 testes Vitest aprovados. Lint direcionado, git diff --check e inventário FORK conferidos. Sem chamadas reais aos provedores ou à produção.

## Fonte Data7

A fonte CSV especializada **Data7** reutiliza upload, execução em segundo plano, etiqueta de lote e bloqueios existentes. Suas regras específicas de campos obrigatórios, agrupamento e preenchimento sem sobrescrita estão em [Importação Data7](data7.md), incluindo a recuperação restrita das linhas desalinhadas e os resultados de duas importações locais de `D:\modelo.csv`. As regras Data7 não substituem as regras do CSV genérico descritas acima.
