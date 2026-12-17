# PWA — pendências e melhorias

## Pendências operacionais e de validação

Base de 17/dez/2026 em `origin/main` (`899a39708`). O [estado da entrega](./README.md#estado) distingue a versão integrada, a imagem observada e os testes em aparelhos. A correção de reinstalação já integra a imagem observada. Não há necessidade de publicar a antiga branch isoladamente.

| Prioridade | Ação | Evidência para encerrar |
|---|---|---|
| P0 | Conferir a integração com `upstream/develop` | Comparar o [inventário](./implementation-plan.md#preservação-na-sincronização), resolver os conflitos e testar as restrições de provedores do upstream no cadastro, envio e diagnóstico. Verificar acesso, contagens e leitura com perfis personalizados. |
| P0 | Validar o candidato integrado | Registrar SHA, versões, resultados de RSpec e Vitest, Playwright com simulações e estado das duas migrações em ambiente isolado. Exercitar renovação concorrente e retenção após falha. |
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
