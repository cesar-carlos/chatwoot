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

A equivalência é aplicada à busca de contatos existentes; não constitui garantia de exclusão mútua entre importações independentes criando, ao mesmo tempo, as duas formas de um telefone ainda inexistente. Os índices atuais garantem unicidade do valor exato, não das variantes. Cadastros antigos duplicados exigem revisão explícita; não são consolidados automaticamente.

Validação local: 148 exemplos RSpec aprovados (24 novos + 124 de regressão), sem chamadas reais aos provedores. Lint Ruby, git diff --check e inventário FORK conferidos.
