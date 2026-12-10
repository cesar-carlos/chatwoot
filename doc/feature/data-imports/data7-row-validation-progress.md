# Validação Data7 por registro — implementação em andamento

Esta alteração local ainda não está pronta para publicação.

Implementado: alias Email/EMail no leitor, rejeição individual de largura inconsistente e preservação de leitura antecipada quando a recuperação não reconhece uma continuação. Reutiliza os itens e exportação de rejeições existentes.

Validação local em 10/12/2026, somente leitura/normalização do arquivo fornecido:
- 18.321 registros lidos integralmente.
- 18.259 linhas com conteúdo válido, representando 14.856 telefones únicos e 3.403 repetições.
- 58 telefones inválidos e quatro estruturas de linha inválidas.
- 77 avisos de e-mail descartado.
- Arquivo inalterado; nenhum contato criado.

Esses números não substituem testes completos de persistência, agrupamento e integração.

Pendências do plano aprovado: aspas ambíguas e trechos não processados, localização física, relatório paginado e exportação completa, interface, reconciliação dos erros, grupos cujo principal falhou, regressões completas e atualização final da documentação principal. O teste de integração adicionado ainda precisa ser executado. Erros de sintaxe CSV ainda interrompem a preparação.