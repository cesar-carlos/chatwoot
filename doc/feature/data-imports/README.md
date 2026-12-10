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

## Etiquetas opcionais do lote

No formulário de Nova importação, selecione uma ou mais etiquetas existentes ou use **Nova etiqueta**. Disponível para CSV, Data7, Intercom e Freshdesk quando a importação incluir contatos. O campo é opcional.

A criação usa a API de etiquetas existente e exige perfil de administrador ou função personalizada com `label_manage`. Essa permissão não concede acesso à importação: o usuário também precisa da autorização existente para importar. Consulte a [matriz de permissões de etiquetas](../contact-labels/maintenance.md#objetivo-e-acesso). É imediata: cancelar ou falhar a importação não apaga a etiqueta. Os nomes seguem as mesmas validações do cadastro de etiquetas. Falhas são exibidas no modal de criação, que permanece aberto para correção, com recarga do catálogo.

Todas as etiquetas selecionadas são adicionadas aos contatos novos, encontrados e reutilizados por mapeamento anterior. Não substitui etiquetas existentes nem as etiquetas por linha da coluna CSV `labels`; não classifica conversas. Os itens rejeitados não recebem as etiquetas. A atribuição usa as associações existentes, sem callbacks de Contact, webhooks ou automações de contatos.

### Contrato e execução

- `contact_label_ids` é um array opcional de até 100 IDs em criação/validação JSON; multipart usa campos repetidos `contact_label_ids[]`. IDs devem pertencer à mesma conta, ser inteiros positivos ou strings decimais válidas e acompanhar importação de contatos. Duplicatas são eliminadas; lista vazia significa sem classificação. O limite protege a validação e os bloqueios por item.
- O campo singular `contact_label_id` continua aceito para clientes anteriores. Enviar os dois formatos com ID singular preenchido retorna 422; tipos inválidos e etiquetas indisponíveis também retornam 422. Rails normaliza arrays de apenas null para array vazio no parsing HTTP.
- `source_metadata.contact_labels` guarda IDs e títulos originais, preservados em retomadas. O formato singular anterior continua sendo lido; a primeira etiqueta também é mantida em `contact_label` para compatibilidade.
- A resposta `contact_labels` lista todas as seleções com `id`, `original_title`, `title` atual e `deleted`; sem seleção retorna `[]`. `contact_label` continua retornando a primeira ou null. Os detalhes mostram todas, inclusive as excluídas posteriormente.
- Cada item bloqueia todas as etiquetas selecionadas em ordem de ID e o contato na transação antes de concluir. Atribuição é incremental e idempotente, compatível com os bloqueios de variantes brasileiras.
- Renomeações são resolvidas pelo ID. Exclusão interrompe a importação com erro explícito, sem recriação; reiniciar/retomar é rejeitado enquanto a configuração estiver inválida. Crie outra importação com uma etiqueta disponível.
- Falha de associação desfaz a escrita do contato/item naquela transação. Itens concluídos anteriormente são preservados.
- Nova importação do CSV de erros exige uma nova seleção. Não há atribuição retroativa nem edição de configuração de lotes concluídos.
- Uma etiqueta pode ser removida manualmente depois: os registros de itens, não a etiqueta, constituem o histórico da importação.

### Organização e verificação

Os serviços Custom `ContactLabel`, `SilentLabels` e o overlay de criação reutilizam catálogo e associações existentes; os importadores possuem apenas pontos de extensão. A interface reutiliza Dialog, Label, AddLabel, Input, Button e a API Labels, com composable próprio e traduções en/pt_BR.

Testes simulados cobrem os três provedores, API multipart/JSON, isolamento de conta, IDs inválidos, exclusão, renomeação, reimportação, rollback, contatos previamente mapeados, callbacks, criação e seleção na interface. As suítes anteriores de importação e nono dígito permanecem na regressão.

Sem migração ou configuração nova. Entrega local; publicação/deploy exigem autorização separada. Rollback mantém os contatos e etiquetas já gravados. Antes de voltar a uma versão que só reconhece uma etiqueta, conclua ou interrompa os lotes com múltiplas etiquetas: a versão antiga não aplica toda a seleção ao retomar esses lotes.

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

### Interface revisada — múltiplas etiquetas

- CSV, Data7, Intercom e Freshdesk usam o mesmo seletor quando há importação de contatos.
- Cada seleção aparece como etiqueta removível; adicionar outra preserva as anteriores. **Limpar** remove somente a seleção do formulário, sem alterar contatos ou excluir etiquetas.
- O seletor fecha após cada escolha, ao clicar fora ou pressionar Escape. Selecionar novamente o mesmo ID não duplica a seleção.
- **Nova etiqueta** abre um Dialog sobre a importação. Confirmar cria pelo endpoint existente, adiciona à seleção e fecha somente o modal de criação; cancelar preserva a importação. Durante a requisição, nova confirmação e fechamento ficam bloqueados.
- O modal principal mantém título e ações fora da área de rolagem. Há espaço para foco e barra fina, com cores nativas escuras no tema escuro. Opções de fonte quebram em duas colunas em telas pequenas; controles e textos quebram sem alargar o modal.
- A manutenção em lote de etiquetas continua usando seleção singular no mesmo componente. `multiple` é opt-in e não muda seus contratos.
- Sem migração de banco, chamadas reais a provedores ou alterações em produção nesta revisão.

Validação desta revisão (10/12/2026): 270 exemplos Rails na regressão ampla aprovados; após a revisão final, 41 exemplos de classificação/API e 6 de Data7 aprovados (incluindo um novo teste multipart). 68 testes Vitest aprovados; os 11 testes do seletor foram repetidos após o ajuste final do aviso de seleção indisponível. ESLint, RuboCop, `git diff --check` e inventário FORK (897 marcadores, cinco novos pontos documentados) conferidos. Verificação visual local com componentes reais e catálogo fictício: seleção múltipla, criação em modal e tela de 390 × 844 px. Nenhum deploy ou chamada a produção.

### Revisão de teclado e estado vazio — 10/12/2026

- Enter nos botões mantém a ativação nativa por teclado. Apenas Enter na busca de etiquetas é impedido de submeter a importação; no campo da nova etiqueta ele continua criando a etiqueta.
- Escape fecha a lista aberta e devolve foco ao botão de seleção. Com a lista fechada, não intercepta o fechamento do modal pai.
- O modo múltiplo aceita o valor inicial null/ausente como seleção vazia, sem erro de renderização.
- Os três casos foram reproduzidos por testes que falharam antes da correção. A revisão não altera o contrato da API nem exige migração.

Validação da revisão: 71 testes Vitest aprovados em 13 arquivos, ESLint e `git diff --check` sem erros; inventário com 898 marcadores FORK. Os testes Rails da entrega anterior permanecem como evidência do backend, que não foi alterado nesta revisão. Sem acesso à produção.
## Separadores CSV e Data7

Ambas as fontes detectam automaticamente vírgula (`,`), ponto e vírgula (`;`), tabulação e linha vertical (`|`). O arquivo continua com extensão `.csv`; a seleção de um separador no formulário não é necessária. Os cabeçalhos e as regras de identidade de cada fonte continuam iguais.

A detecção compara os nomes reconhecidos no primeiro registro lógico não vazio, respeitando aspas. O conteúdo dos contatos não decide o separador. Cabeçalhos ambíguos são rejeitados antes de importar; use o mesmo separador em todo o arquivo. CSV de uma coluna reconhecida continua aceito. Separadores, aspas duplas e quebras de linha dentro de valores precisam estar escapados conforme CSV (aspas duplas duplicadas dentro de campos entre aspas).

A prévia usa os mesmos quatro candidatos e critério de cabeçalho; arquivos ambíguos exibem o aviso existente sem mostrar uma associação duvidosa. A validação definitiva permanece no servidor. UTF-8 com BOM é aceito; a recuperação restrita de linhas Data7 permanece limitada ao layout de exportação documentado.

Implementação: `Custom::DataImports::Csv::Delimiter`, compartilhado pelos leitores CSV/Data7, e helper `csvDelimiter` na prévia. Sem migrações ou alterações em produção. A detecção foi integrada à seleção de múltiplas etiquetas e à revisão da manutenção de etiquetas, preservando os contratos dos quatro provedores.

Validação local (10/12/2026): 83 exemplos RSpec aprovados, incluindo leitura dos dois formatos, importação completa Data7 por separador, limites, BOM, aspas, campos multilinha e regressão de recuperação de linhas; 14 testes Vitest de prévia aprovados. ESLint, RuboCop, `git diff --check` e inventário FORK (895 marcadores) conferidos. PostgreSQL/Redis de teste isolados; nenhuma chamada ou alteração em produção.

## Consolidação e validação integrada — 10/12/2026

As melhorias de interface, múltiplas etiquetas, detecção dos quatro separadores e manutenção de etiquetas foram reunidas para publicação na `main` de `cesar-carlos/chatwoot`. Componentes compartilhados mantêm as correções de teclado, criação por modal e desbloqueio após falhas. Os contratos singulares existentes de etiquetas continuam compatíveis.

A versão integrada foi validada com **427 exemplos RSpec** (397 de provedores, classificações, Data7, separadores e manutenção; 30 do contrato legado da API de importação) e **100 testes Vitest em 16 arquivos**, todos aprovados. RuboCop nos 14 arquivos Ruby alterados, ESLint direcionado e `git diff --check` sem erros. Inventário revisado: **901 marcadores FORK**. Avisos existentes de depreciação do Rack, Browserslist, mocks Vue e source map de dependência não impediram os testes.

Testes executados somente em WSL, com PostgreSQL/Redis locais descartáveis e APIs externas simuladas. Nenhum arquivo real de clientes, credencial ou backup foi incluído nos commits. A publicação não executa deploy, migrações, reinícios ou envio de campanhas em produção. Esta consolidação não adiciona migrações.


### Data7: aceite por linha e relatório de resultados

Data7 importa linhas válidas mesmo quando outras apresentam conteúdo ou largura inválidos. Cabeçalhos/codificação/limites globais ainda bloqueiam o arquivo. Trechos com fronteiras ambíguas ficam não processados, sem associar dados por suposição. A tela de detalhes oferece resultados paginados, filtros e CSV; rejeitados continuam disponíveis no formato de correção/reimportação. Veja [regras, totais, API e retenção Data7](data7.md). CSV genérico, Intercom e Freshdesk mantêm suas regras anteriores.
