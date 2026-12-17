# PWA — pendências e melhorias

## Pendências operacionais e de validação

Revisão de 17/dez/2026 para a integração do Chatwoot 4.21.0 (`6c6f47b47`). O [estado da entrega](./README.md#estado) distingue a versão integrada, a imagem observada e os testes em aparelhos.

| Prioridade | Ação | Evidência para encerrar |
|---|---|---|
| P0 | Validar a imagem de implantação | Registrar SHA da imagem, executar o Playwright com simulações e verificar o estado das migrações em uma restauração isolada antes da implantação. Consultar o [inventário e os testes de regressão](./implementation-plan.md#preservação-na-sincronização). |
| P0 | Conferir o domínio público | Registrar o SHA real de Rails e Sidekiq, o resultado de `bin/fork-pwa-verify` no checkout correspondente, a ativação do worker e a leitura de uploads anteriores e recentes. |
| P0 | Validar Android e iOS | Em cada plataforma, documentar instalação, Push real com app fechado e tela bloqueada, abertura da conversa correta e leitura individual. Registrar modelo, versão do sistema, navegador, data e SHA. |
| P0 | Validar retomada e isolamento | Conferir reconexão do painel, teste pendente por conta, envio único, cancelamento em outra janela, login expirado e dois toques seguidos em contas diferentes. |
| P0 | Homologar reinstalação e logout | Cumprir a [matriz manual](./implementation-plan.md#homologação-manual-obrigatória), inclusive recusa explícita, convite de recuperação do valor legado, troca de usuário e preservação de outros aparelhos. |
| P1 | Reproduzir o relato de iPhone sem banner | Dentro da PWA, conferir inscrição, eventos da conta, Banners, Foco e Resumo Agendado. Distinguir aceite pelo provedor, presença na lista e exibição observada. |
| P1 | Conferir acessibilidade | Testar teclado, foco, leitor de tela, rótulos de eventos e rolagem em telas pequenas. |
| P1 | Monitorar entrega | Comparar resultados de envio e descarte, fila `housekeeping`, última sincronização, retenção e erros resumidos do Super Admin. Omitir tokens, endpoints e conteúdo nas evidências. |

## Descartado

- Localizar o aviso genérico do worker pelo idioma do perfil. O worker não tem acesso ao perfil, e persistir o idioma aumenta a complexidade de um texto que quase nunca aparece. Continua `navigator.language` (português se começa com `pt`, inglês nos demais).

## Fora do escopo

- Experiência offline: exige projeto próprio de cache, autenticação e atualização.
- Métrica de conversão do botão de instalação, se houver necessidade de produto.
- Diagnóstico de permissões por fabricante Android, se surgirem incidentes reproduzíveis.

Não adicionar polling em segundo plano, Firebase para a PWA ou tentativa de manter o WebSocket vivo durante a suspensão: não substituem o Web Push e aumentam consumo de bateria e complexidade. Também não planejar flags JS de prioridade como garantia de banner: categorias Android, Banners e Foco do iOS pertencem ao sistema.
