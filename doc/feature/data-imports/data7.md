# Importação de contatos Data7

## Uso

Em **Configurações → Dados → Nova importação**, selecione **Data7**, envie o CSV e selecione ou crie as etiquetas desejadas. O modelo sintético está no formulário e em `public/downloads/import-data7-sample.csv`.

A importação é executada em segundo plano. As linhas válidas são aceitas individualmente; as inválidas ficam no relatório para correção. Etiquetas são acrescentadas aos contatos criados e aos existentes encontrados, preservando as anteriores. Criar uma etiqueta é imediato; cancelar a importação não a exclui. Nenhuma campanha, automação de contatos ou webhook de contato é disparado.

## Formato e validação por registro

- UTF-8, com ou sem BOM. Vírgula, ponto e vírgula, tabulação e linha vertical (`|`) são detectados pelo cabeçalho.
- Cabeçalhos obrigatórios: **NomeCliente**, **Celular**, **Pais**, **EMail**. **Email** é um alias de EMail. Espaços externos são removidos; as outras grafias continuam exatas. A ordem é livre. Cabeçalhos obrigatórios repetidos, inclusive Email e EMail juntos, são recusados.
- Somente esses quatro campos cadastram dados. Outras colunas são ignoradas, mas sua estrutura deve permitir localizar os campos com segurança. Não são importados vendas, produtos, conversas ou atributos extras.
- **NomeCliente e Celular são obrigatórios em cada registro**. Uma repetição válida não recupera uma linha sem nome ou telefone.
- Pais vazio/desconhecido usa BR com aviso. Use códigos de país; MT representa Malta, não Mato Grosso.
- E-mail vazio é aceito. E-mail inválido ou múltiplo na mesma célula é descartado com aviso, sem rejeitar o contato. E-mail ocupado por outro telefone também é descartado. Nenhum contato é unido por e-mail.
- Limites: 50 MiB por arquivo, 250.000 entradas identificáveis e 1 MiB por campo. Campo excedente rejeita a linha quando seus limites são conhecidos.
- Valores com delimitador ou quebra de linha devem estar entre aspas; aspas internas devem ser duplicadas. Nomes corretamente escapados e campos multilinha válidos são preservados fora do layout de vendas restrito.

### Falhas de arquivo, de linha e de trecho

| Caso | Resultado |
|---|---|
| Cabeçalho ausente, repetido ou inválido; separador indetectável; codificação inválida; limite de arquivo/registros excedido | Arquivo recusado antes de preparar itens ou gravar contatos |
| Nome ausente, telefone inválido, largura incompatível, campo excedente ou marcador de reimportação inválido | Linha rejeitada; linhas seguintes com fronteiras seguras continuam |
| E-mail inválido, país padrão ou valores conflitantes em duplicados | Aviso; contato ainda pode ser importado |
| Aspas/sintaxe que tornam as fronteiras ambíguas | Preserva registros válidos anteriores; registra o intervalo físico até o fim como **trecho não processado**, sem adivinhar contatos |

A preparação primeiro valida os requisitos globais e armazena resultados por registro. Só depois começa a escrita transacional dos contatos. Erros de linha não derrubam o lote. Não se procura uma linha aparentemente válida dentro de um trecho ambíguo, pois ela pode pertencer a um campo multilinha.

`row_number` identifica a entrada lógica; `line_start` e `line_end` incluem a linha do cabeçalho na contagem física. Um trecho não processado é **uma entrada de diagnóstico**, não um contato nem uma contagem estimada de registros. Arquivos antigos podem não ter localização física; a UI usa o número lógico como alternativa.

## Telefones, identidade e agrupamento

O Data7 remove pontuação usual, exige DDD para telefones brasileiros e normaliza para E.164. O país informado orienta números sem DDI; BR é o padrão. Prefixo explícito `+` tem precedência. Não inventa DDD nem concatena múltiplos números.

Reutiliza `Whatsapp::PhoneNormalizers::BrazilPhoneNormalizer`, acrescentando o nono dígito somente nas faixas móveis antigas suportadas. Fixos permanecem intactos. Linhas válidas com o mesmo telefone normalizado são agrupadas, inclusive entre lotes de preparação.

O grupo conserva os primeiros valores válidos; completa campos vazios e registra conflitos posteriores como avisos. Cada repetição aponta para `duplicate_of`, o registro principal. Repetições só são consideradas agrupadas com sucesso quando o principal foi importado. Se ele falhar, também recebem rejeição com referência ao principal e aparecem na exportação de erros. Retomadas mantêm esse agrupamento, sem escrever duplicados como contatos independentes.

A busca usa **telefone e variantes na mesma conta**. Nome e e-mail não são chaves de união. Se as variantes correspondem a contatos existentes diferentes, o grupo é rejeitado sem mesclagem automática.

Em contatos encontrados, apenas campos vazios são preenchidos. Nome, telefone, e-mail, país e localização existentes são preservados. “Cadastro existente preservado” descreve os campos cadastrais, mesmo quando uma etiqueta foi acrescentada.

`PhoneImportLock` e a transação existente serializam variantes brasileiras concorrentes, inclusive entre Data7 e outros importadores. Não há limpeza de duplicados antigos nem alteração das regras do CSV genérico, Intercom ou Freshdesk.

## Relatório e correção pelo usuário

Nos detalhes da importação, **Resultados por linha de origem** oferece:

- Paginação de 50 entradas, filtros Todos, Importados, Rejeitados, Agrupados, Pendentes, Com avisos e Trechos não processados.
- Intervalo físico, nome/telefone mapeados com segurança, resultado, referência ao principal, motivo e avisos.
- Atualização manual e atualização pelo progresso existente; respostas antigas são ignoradas e requisições canceladas ao sair.
- **Baixar resultados**: CSV do filtro atual, com todas as páginas, para auditoria. Não é o arquivo recomendado para reimportar.
- **Baixar rejeitados**: formato existente de reimportação Data7, acrescido de registro/linhas/motivo. Corrija os dados, selecione Data7 e as etiquetas novamente.

Quando a estrutura é ambígua, os quatro campos ficam vazios na exportação de rejeitados. Consulte o intervalo no arquivo original para reconstruir os registros; o sistema não associa valores por suposição. Relatórios CSV preservam a proteção contra fórmulas de planilhas.

Linhas inválidas e trechos não processados levam a `completed_with_errors`. Avisos isolados permitem `completed`. Falhas operacionais de execução permanecem `failed`, com retomada pelo mecanismo existente. Retomar não corrige o conteúdo de um arquivo imutável: para corrigir dados, envie uma nova importação.

### Totais

- `stats.contacts`: total, imported, created, updated, unchanged, failed, skipped e processed.
- Ao concluir: `total = imported + failed + skipped`; created/updated/unchanged detalham imported.
- Uma entrada de trecho não processado participa de total/failed/processed uma única vez. **Não representa a quantidade desconhecida de contatos daquele trecho**.
- `stats.data7_unprocessed`: quantidade de intervalos não processados.
- `stats.data7.groups`: telefones únicos válidos na preparação, inclusive grupos posteriormente rejeitados por conflitos no banco.
- `stats.data7.warnings`: contagens por motivo. Um registro pode ter mais de um aviso.
- Erros por item são contados uma vez, mesmo que exista um log associado. Falhas globais sem item são contabilizadas separadamente.

## Recuperação restrita do layout de vendas

`RowRecovery` reconhece a sequência completa dos 41 cabeçalhos do modelo, incluindo a coluna vazia final. Email é normalizado para EMail antes desse reconhecimento. Outros layouts não recebem reparação por posições presumidas.

- Um ou dois e-mails extras são consolidados somente se todos forem completos e os campos de controle confirmarem o alinhamento; conserva o primeiro.
- Uma quebra após e-mail só é reunida quando há os fragmentos esperados de 21 e 22 campos e os controles confirmam a associação. Se a seguinte não é uma continuação comprovada, ela volta à leitura; não é descartada nem usada para completar outro contato.
- Um campo excedente no sufixo de produtos pode ser ignorado quando o prefixo até Pais está validado, sem deslocar nome/celular/e-mail.
- Colunas numéricas de controle, marcadores S/F/C, município, UF e Pais=BR verificam alinhamento; não são importadas nem usadas como identidade. CodCliente não é chave de vínculo.
- Nesse layout, a leitura é física. Aspas literais podem ser toleradas somente no sufixo ignorado. Multilinha ambíguo ou aspas no prefixo produzem trecho não processado; não podem absorver outro cliente.

Avisos de recuperação: `email_columns_recovered`, `email_line_break_recovered`, `ignored_suffix_columns`. A prévia nunca expõe colunas extras ou valores posicionais de linhas desalinhadas. Cabeçalhos errados têm aviso de formato; linhas suspeitas têm aviso de validação no servidor.

## API, organização e permissões

Criação multipart existente: `source_provider=csv`, `file_format=data7`, `import_types[]=contacts`, `import_file`, nome opcional e `contact_label_ids[]`. O campo singular `contact_label_id` continua compatível; não envie ambos. O formato é preservado em `source_metadata` e retomadas. Data7 não cria provider ou enum novo.

Novo endpoint: `GET /api/v1/accounts/:account_id/data_imports/:id/row_results`.

- JSON: `rows`, `total`, `page`, `per_page=50`. `page` inteiro positivo em string; `result` aceita somente os filtros documentados acima (`all`, `imported`, `failed`, `skipped`, `pending`, `warnings`, `unprocessed`). Parâmetros inválidos retornam 422.
- `.csv` exporta o filtro inteiro. Colunas: row_number, line_start, line_end, status, outcome, contact_id, duplicate_of, name, phone, email, warnings, error.
- Mesma autorização `DataImportPolicy#show?`, associação de conta e permissões de importação existentes, incluindo papel personalizado `contact_manage`. IDs externos à conta não são encontrados; outros formatos retornam 404.
- Após expiração dos artefatos, retorna 410 e a interface não oferece o relatório. A limpeza existente de 30 dias também remove `original_fields` e `row_error` Data7, além de fields e mensagens. Mantém contagens, localização e resultado sem os dados de origem.

Backend em `custom/app/services/custom/data_imports/data7/`; overlays Custom de importador, exportador, controlador e limpeza. Frontend em `custom/app/javascript/dashboard/{api,composables,components}`. Pontos upstream mínimos marcados FORK. Reutiliza tabelas, jobs, bloqueios, políticas e componentes existentes; não adiciona migração ou dependência.

## Verificação local

Testes sintéticos cobrem cabeçalhos/alias/quatro separadores, conteúdo inválido, largura divergente, aspas ambíguas, multiline válido, limites, lookahead, nono dígito, agrupamento, principal rejeitado, retomada, etiquetas, exportação segura, paginação, isolamento, permissões, expiração e falhas de UI. O CSV genérico mantém sua regressão e contrato anterior.

```bash
eval "$(rbenv init -)"
bundle exec rspec spec/custom/services/custom/data_imports/data7 \
  spec/custom/requests/api/v1/accounts/data7_imports_spec.rb \
  spec/custom/requests/api/v1/accounts/data7_results_spec.rb \
  spec/custom/jobs/internal/expire_data_operation_files_job_spec.rb \
  spec/services/data_imports/csv spec/custom/services/custom/data_imports/csv
pnpm exec vitest run custom/app/javascript/dashboard/components/specs/Data7Results.spec.js \
  app/javascript/dashboard/routes/dashboard/settings/data/specs/CsvPreview.spec.js
```

O arquivo real é usado apenas em teste local isolado. Dados de clientes não entram nos fixtures, commits ou documentação. Os resultados da validação completa estão abaixo.

### Validação por linha em 10/12/2026 — cliente teste.csv

Execução local completa, com PostgreSQL/Redis descartáveis e serviços externos simulados. O teste usa transações por contato, como o importador, e dois bancos separados para a suíte sintética e o arquivo real.

- **404 exemplos RSpec** de regressão aprovados: importadores compartilhados, Data7, nono dígito/concorrência, etiquetas, API, políticas Enterprise, retomada e retenção.
- **70 testes Vitest** aprovados: formulário, prévia, navegação, detalhes, ciclo KeepAlive, filtros, paginação, exportação e falhas simuladas.
- **1 teste adicional do arquivo real**, com duas importações completas, aprovado. O hash do arquivo foi comparado antes/depois; nenhuma alteração foi feita no original.
- RuboCop: 18 arquivos Ruby sem infrações; ESLint direcionado e `git diff --check` aprovados. Inventário: 904 marcadores FORK, três pontos novos, nenhum removido.
- Advertências existentes de sourcemap de dependência, Browserslist e depreciação Rack não impediram os testes.

| Resultado | Primeira importação | Reimportação |
|---|---:|---:|
| Registros examinados | 18.321 | 18.321 |
| Contatos criados | 14.856 | 0 |
| Contatos existentes preservados | 0 | 14.856 |
| Repetições agrupadas | 3.403 | 3.403 |
| Linhas rejeitadas | 62 | 62 |
| Trechos não processados | 0 | 0 |

As rejeições são 58 telefones inválidos e quatro linhas com largura inconsistente. Avisos por execução: 77 e-mails inválidos descartados, 687 e-mails já usados por outro telefone, 3.384 conflitos de nome entre repetições e 67 conflitos de e-mail. Avisos podem se sobrepor; não são rejeições adicionais.

O teste confere nome/telefone de cada item importado contra o contato vinculado, contagem do relatório e dos rejeitados, aplicação da primeira etiqueta e de uma segunda etiqueta em todos os contatos na reimportação. Os IDs dos contatos permanecem iguais e não há novos cadastros na segunda execução. Os dados do arquivo não são usados como fixtures publicados.

### Validação histórica em 09/12/2026: D:\modelo.csv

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

Esta entrega não executa deploy, migrações, campanhas ou alterações na produção. Publicação na main e implantação são ações separadas. Não há migração de banco nem credenciais novas.

Antes de voltar à versão anterior, finalize ou interrompa os jobs Data7 em andamento. O novo código produz metadados de rejeição por linha e intervalo que workers antigos não interpretam corretamente. Contatos e etiquetas já gravados devem ser preservados; não restaurar backup sobre dados novos nem excluir contatos automaticamente. O rollback não recria dados de origem já removidos pela retenção.

## Validação da integração com notificações — 10/dez/2026

A integração das branches de validação por linha e correções de notificações preserva o alias `Email`/`EMail`, os quatro separadores, a recuperação segura e o relatório por registro. Os testes anteriores de recusa integral por largura foram adequados ao contrato atual: rejeitar a linha inválida e importar as válidas. O teste de recuperação com alias verifica o campo de avisos no novo resultado do leitor, que também inclui localização física.

Validação conjunta em ambiente local isolado: **546 exemplos RSpec e 70 testes Vitest aprovados**, RuboCop em 36 arquivos sem infrações, ESLint direcionado e `git diff --check` aprovados. Inventário revisado: seis novos pontos de extensão, nenhum marcador removido. Nenhuma migração, deploy, envio de campanha ou alteração de produção foi executada nesta integração.
