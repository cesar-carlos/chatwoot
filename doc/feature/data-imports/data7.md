# Importação de contatos Data7

## Uso

Em **Configurações → Dados → Nova importação**, selecione **Data7**, envie o CSV e, opcionalmente, selecione ou crie uma ou mais etiquetas pelo seletor existente. A criação de etiqueta é imediata; cancelar o formulário não a exclui. Baixe o modelo sintético pelo formulário ou em `public/downloads/import-data7-sample.csv`.

A importação acontece em segundo plano. Consulte os detalhes para acompanhar linhas processadas, contatos criados/atualizados, grupos únicos, repetições, contatos sem alteração cadastral, avisos e erros. Nenhuma campanha, automação de contatos ou webhook de contato é acionado.

## Formato e validação

- UTF-8, com ou sem BOM; separador vírgula, ponto e vírgula, tabulação ou linha vertical (`|`), detectado automaticamente pelo cabeçalho.
- Colunas obrigatórias: **NomeCliente**, **Celular**, **Pais**, **EMail** (também aceita **Email**), em qualquer ordem. A grafia `Email` é normalizada para `EMail` antes de validar, recuperar linhas e mapear campos. As demais grafias continuam exatas; espaços externos são removidos. Cabeçalhos obrigatórios repetidos são inválidos, inclusive `Email` e `EMail` presentes juntos, mesmo com valores iguais ou vazios.
- Todas as outras colunas são ignoradas, inclusive uma coluna vazia final. A prévia mostra somente os quatro campos utilizados.
- **NomeCliente e Celular precisam estar preenchidos em cada linha.** A validação ocorre antes do agrupamento: outra linha com o mesmo telefone não recupera uma linha sem nome ou celular.
- `Pais` vazio ou desconhecido usa BR com aviso. Use códigos de país reconhecidos pelo Phonelib; siglas de estados não devem ser usadas como país. `MT`, por exemplo, representa Malta.
- `EMail` pode estar vazio. E-mail inválido é descartado com aviso; os demais campos válidos continuam sendo importados.
- Limites existentes: 50 MiB por arquivo, 250.000 registros e 1 MiB por campo.
- O CSV genérico mantém validação estrita de aspas e quantidade de campos. O layout de vendas conhecido do modelo Data7 permite somente as recuperações verificadas descritas abaixo. Fora desses padrões, todas as linhas devem ter a mesma quantidade de campos do cabeçalho, inclusive as colunas ignoradas. Delimitadores e quebras de linha dentro de um valor precisam estar entre aspas; aspas internas devem ser duplicadas.

A estrutura completa é validada antes de preparar itens ou escrever contatos. Ausência de coluna, codificação inválida, largura inconsistente ou CSV malformado sem recuperação comprovada interrompe o arquivo com mensagem de arquivo fora do padrão. Conteúdo inválido de uma linha gera rejeição individual e permite concluir as demais.

## Telefones, identidade e agrupamento

O Data7 remove pontuação usual, exige DDD para números brasileiros e normaliza para E.164. Sem DDI, usa o país informado (BR como padrão); o prefixo internacional explícito `+` tem precedência. Não inventa DDD nem concatena múltiplos números de uma célula.

Reutiliza `Whatsapp::PhoneNormalizers::BrazilPhoneNormalizer`: acrescenta o nono dígito somente nas faixas móveis antigas suportadas. Telefones fixos permanecem intactos. Linhas válidas com o mesmo telefone normalizado formam um grupo, inclusive quando estão em lotes distintos de preparação.

O grupo conserva o primeiro nome e o primeiro e-mail válido pela ordem do arquivo. Valores posteriores conflitantes são ignorados com aviso. Linhas repetidas são contabilizadas como ignoradas; não criam contatos adicionais.

A busca de contatos ocorre **somente pelo telefone e suas variantes, na mesma conta**. Nome e e-mail não são chaves de união Data7. Caso as variantes correspondam a contatos existentes diferentes, o grupo é rejeitado, sem mesclagem automática.

Em contatos encontrados, preenche apenas campos vazios e preserva nome, telefone, e-mail, país e localização existentes. E-mail já utilizado por outro contato da conta é descartado com aviso. Etiquetas existentes são preservadas e a etiqueta do lote é acrescentada silenciosamente. “Sem alteração” descreve os campos cadastrais, mesmo quando a etiqueta do lote foi acrescentada.

Reutiliza `PhoneImportLock` e a transação do escritor CSV para serializar variantes brasileiras concorrentes, inclusive entre Data7 e CSV/Intercom/Freshdesk. Não limpa duplicados antigos nem modifica o comportamento de correspondência dos outros provedores.

## Contratos e organização

- Transporte multipart existente: `source_provider=csv`, `file_format=data7`, `import_types[]=contacts`, `import_file`, nome opcional e `contact_label_id` opcional.
- `file_format` só aceita `data7` junto da fonte CSV. Formatos desconhecidos ou valores de tipo inválido retornam erro; fonte remota não aceita esse formato.
- `source_metadata.file_format` preserva a especialização em retomadas. A resposta JSON expõe `file_format`, sem criar um novo provider remoto ou enum.
- Preparação, normalização, leitura e escritor especializado: `custom/app/services/custom/data_imports/data7/`.
- Overlays Custom em preparação CSV, importador e exportador de rejeições; pontos de extensão upstream pequenos e marcados `FORK:`.
- UI reutiliza formulário, upload, prévia, API e seletor de etiquetas. `Data7Summary.vue` exibe os diagnósticos específicos. Traduções en/pt_BR.
- `stats.contacts`: total de linhas, imported, created, updated, unchanged, failed, skipped e processed. `stats.data7`: groups e warnings por motivo. O resultado final reconcilia `total = imported + failed + skipped`.
- CSV de erros conserva os quatro campos originais, número do registro e erro. Reutiliza a proteção de fórmulas da exportação existente e pode ser corrigido/reimportado selecionando Data7. A etiqueta deve ser selecionada novamente.
- Não importa atributos personalizados, valores de vendas/produtos, conversas ou dados das colunas extras.

## Verificação local

Testes em `spec/custom/services/custom/data_imports/data7/`, `spec/custom/requests/api/v1/accounts/data7_imports_spec.rb` e suíte compartilhada `phone_import_lock_spec.rb`. A regressão inclui os importadores existentes, API e contratos Enterprise. Testes Vue cobrem a seleção Data7, envio com etiqueta, prévia de quatro colunas e erros de cabeçalho.

Cobertura: campos obrigatórios, estruturas inválidas sem escrita parcial, agrupamento através de lotes, equivalência do nono dígito, fixos, número internacional, avisos, conflitos de identidade, preservação cadastral, reimportação, etiqueta, recuperação de erros e concorrência entre provedores. Todos os serviços externos são simulados; somente PostgreSQL e Redis locais descartáveis são usados.

Validação da recuperação concluída: **348 exemplos RSpec de regressão aprovados**, mais **1 teste local do arquivo real**, executando duas importações completas. Interface: **49 testes Vitest aprovados**. Os oito arquivos Ruby da recuperação passaram no RuboCop; `git diff --check` sem falhas. Na revisão final, o inventário foi regenerado com 849 marcadores `FORK:`, incluindo o estado de validação da prévia Data7. As advertências existentes de sourcemap de dependência e depreciação de Rack não impediram os testes.

Comandos de regressão, em ambiente de teste isolado:

```bash
eval "$(rbenv init -)"
bundle exec rspec spec/custom/services/custom/data_imports \
  spec/custom/requests/api/v1/accounts/data7_imports_spec.rb \
  spec/services/data_imports spec/requests/api/v1/accounts/data_imports_spec.rb \
  spec/enterprise/services/data_imports/importer_spec.rb
pnpm exec vitest run app/javascript/dashboard/routes/dashboard/settings/data/specs
```

Os dois containers locais descartáveis de PostgreSQL/Redis e o armazenamento/logs de teste foram removidos após a validação. Nenhum serviço de produção foi acessado.

### Recuperação segura do layout de vendas Data7

`RowRecovery` reconhece a sequência completa dos 41 cabeçalhos do modelo, incluindo a coluna vazia final. Outros layouts continuam aceitando os quatro cabeçalhos em qualquer ordem quando o CSV é válido, mas não recebem reparação por posições presumidas.

- Um ou dois e-mails extras separados por `;` são consolidados somente se todos os fragmentos forem e-mails completos e os campos de controle confirmarem o alinhamento. Conserva o primeiro e-mail.
- Uma linha quebrada após e-mail só é reunida com a seguinte quando existem exatamente os fragmentos de 21 e 22 campos esperados, ambos com e-mail completo, e a composição passa pelas mesmas verificações. A linha seguinte que inicia outro contato não é consumida como contato recuperado; a estrutura ambígua aborta a preparação.
- Um campo excedente no sufixo de produtos é ignorado somente quando o prefixo até `Pais` continua validado, sem mover posições de nome, celular ou e-mail.
- O perfil recuperável valida colunas numéricas de controle, marcadores `S/F/C`, município, UF brasileira e `Pais=BR`. Essas colunas são usadas apenas para verificar alinhamento; não são cadastradas nem usadas como identidade. Nenhum vínculo é feito por `CodCliente`.
- Terminações CRLF/LF são normalizadas. O layout conhecido é lido por linha física. Aspas CSV corretamente escapadas são preservadas, inclusive nos nomes. Se a leitura estrita da linha falhar, a tolerância às aspas literais só é permitida nas colunas ignoradas de produtos; aspas ambíguas no prefixo do contato são rejeitadas. Campos entre aspas atravessando linhas físicas são rejeitados nesse layout, impedindo que uma descrição absorva registros de outros clientes. A única reunião de linhas permitida é a continuação de e-mail explicitamente validada. Fora desse layout, o parser permanece estrito.
- O leitor conserva a largura real de cada registro, sem preencher silenciosamente campos ausentes. Nenhum contato é gravado antes da validação completa do arquivo.

Os avisos `email_columns_recovered`, `email_line_break_recovered` e `ignored_suffix_columns` ficam nos itens e no resumo, com traduções en/pt_BR. A numeração dos itens e erros de conteúdo representa registros lógicos: duas linhas reunidas correspondem a um registro. Erros de sintaxe CSV no layout de vendas informam a linha física real, contando cabeçalho e linhas vazias. Arquivos ambíguos ou padrões diferentes são rejeitados, em vez de tentar adivinhar a associação.

### Arquivo fornecido: D:\modelo.csv

Verificação local em 09/12/2026, sem alterar o arquivo:

- 2.063.768 bytes; SHA-256 `3a90f287e1925744f67f39bb33a551619f7e7b54338f07bda11365dce80b2f79`.
- A leitura inicial apresentava 8.188 fragmentos: 8.125 com 41 campos, 40 com 42, 7 com 43, 8 com 21 e 8 com 22.
- Recuperação: 46 registros com e-mails extras, 8 com quebra de linha no e-mail e 1 com campo excedente de produto. Vinte descrições de produto contêm aspas literais, sem importação desses valores.
- Resultado estrutural: **8.180 registros lógicos**. Todos têm país BR após alinhamento; 5.583 não têm celular e são rejeitados pelas regras de conteúdo.
- Primeira importação: **618 contatos criados**, **1.778 linhas repetidas agrupadas** e **5.784 rejeitadas**. Reconciliação: 618 + 1.778 + 5.784 = 8.180.
- Rejeições: 5.583 sem celular, 13 sem DDD/formato brasileiro completo e 188 com telefone inválido segundo o Phonelib.
- Segunda importação: **zero novos contatos**, 618 cadastros preservados sem alterações; mesmos totais de repetição e rejeição. Todos os contatos importados receberam a etiqueta de teste.
- Avisos de conteúdo: quatro e-mails inválidos descartados e seis e-mails já pertencentes a outro telefone descartados. Não houve mesclagem por e-mail.
- A rejeição integral registrada na versão inicial foi substituída pela recuperação restrita. A simulação não é uma alteração no arquivo original nem uma autorização para ignorar erros arbitrários de estrutura.

Os testes locais verificam a importação completa, o vínculo de cada item importado com nome/telefone esperado, país BR, ausência de atributos adicionais, etiqueta e repetição sem criar contatos adicionais. Apenas resultados agregados são documentados; dados reais não entram nos fixtures ou no repositório.

## Publicação e rollback

Não requer migração de banco, dependência nova ou credencial externa. A publicação do código na main do fork é separada do deploy; nenhuma implantação ou migração em produção faz parte desta entrega. A versão anterior não reconhece `file_format=data7`: antes de rollback, encerre/cancele os jobs Data7 e não permita que o worker anterior processe esses arquivos como CSV comum. Contatos já importados e etiquetas permanecem no banco; não restaurar backup sobre dados novos nem excluir contatos automaticamente.

## Revisão final da recuperação

- Corrigida a possibilidade de um campo de produto entre aspas absorver linhas subsequentes. `SalesRows` analisa cada linha física e encerra a leitura explicitamente no EOF; campos multilinha desse layout são rejeitados antes da preparação dos itens.
- Nomes com aspas corretamente escapadas em CSV são aceitos. A tolerância de aspas malformadas continua limitada ao sufixo ignorado.
- A prévia não exibe valores posicionais quando as larguras divergem: mostra um aviso de validação pelo servidor. Cabeçalhos obrigatórios duplicados também são recusados na prévia. Não há implementação duplicada da recuperação no navegador.
- Testes sintéticos cobrem absorção de outro contato por produto multilinha, escapes válidos, EOF, linhas vazias, diagnóstico da linha física e prévia desalinhada.
- A revisão compara todos os quatro campos e avisos dos 8.180 registros do arquivo real com a extração anteriormente validada, usando hashes apenas para comparação local. Nenhum dado de cliente é publicado. As contagens esperadas permanecem 618 grupos de telefone e 5.784 rejeições de conteúdo.

Validação desta revisão: **353 exemplos RSpec** na suíte principal e **35 exemplos** na verificação final direcionada (inclui o teste adicional de linha física e a comparação do modelo), todos aprovados. Esses totais possuem testes em comum e não devem ser somados. **51 testes Vitest** aprovados. RuboCop/ESLint direcionados e `git diff --check` sem falhas; inventário FORK atualizado. O arquivo original não foi modificado, e a comparação integral preservou os quatro campos e avisos dos 8.180 registros. Banco, Redis, armazenamento e logs locais de teste removidos ao concluir. Sem publicação ou acesso à produção.

### Seleção de etiquetas na interface

Data7 usa o [seletor compartilhado da importação](README.md#etiquetas-opcionais-do-lote): permite escolher várias etiquetas existentes ou criar uma nova em modal. Todas são adicionadas aos contatos criados e aos cadastros existentes encontrados nas linhas válidas, preservando as etiquetas anteriores. A seleção não é lida das colunas extras do Data7, que continuam ignoradas. Cancelar a importação não exclui uma etiqueta já criada.

## Alias de e-mail e validação local — 10/dez/2026

A prévia e o backend aceitam `Email` e `EMail` com os quatro separadores. O mapeamento interno e os CSVs de rejeitados continuam usando `EMail`. A equivalência não autoriza cabeçalhos duplicados nem amplia as heurísticas de reparo de linhas.

A leitura local de `cliente teste.csv` aceitou o novo cabeçalho, mas identificou outro problema de formato: 18.321 registros, dos quais 51 têm mais colunas que o cabeçalho de cinco campos (quatro úteis e um vazio final). A primeira rejeição ocorre no registro 1089, linha física 1090, com seis campos. O arquivo foi apenas lido e nenhum contato foi criado; esses desalinhamentos continuam rejeitados para evitar associação incorreta. O conteúdo real não faz parte do repositório.

Validação conjunta com as correções de notificações: 194 exemplos RSpec e 29 testes Vitest aprovados; RuboCop e ESLint direcionados. Testes com dados fictícios cobrem ambos os nomes, quatro separadores, cabeçalhos simultâneos, recuperação existente, etiqueta e ausência de importação parcial. Sem migração, publicação ou deploy.
