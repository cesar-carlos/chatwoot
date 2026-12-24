# PWA — pendências e melhorias

## Pendências operacionais e de validação

Em 17/dez/2026, o escopo móvel da Se7e passou a considerar somente a PWA. [Resultados no Android](./README.md#entrega-observada-em-android) registrados na 4.20.2. O envio para apps nativos e a criação de credenciais Firebase próprias ficam fora desta lista.

| Prioridade | Ação | Evidência para encerrar |
|---|---|---|
| P0 | Reconfirmar a imagem na janela | O [ensaio isolado](../../scripts/production/README.md#pré-deploy-de-17-dez-2026) validou as dez migrações e o smoke da imagem de `51f47f118`, anterior ao versionamento. Para a nova candidata, [conferir as versões e o SHA](./implementation-plan.md#conferência-da-versão), repetir o ensaio e verificar a integridade após a transferência. Manter os [testes de regressão](./implementation-plan.md#preservação-na-sincronização), inclusive Playwright simulado. |
| P0 | Conferir o domínio na 4.21.0 | O smoke público passou na 4.20.2. Repetir com o SHA implantado, conferir Rails e Sidekiq, a ativação do worker e a leitura de uploads antigos e recentes. |
| P0 | Validar a PWA em Android e iOS | Repetir o [teste em três estados](./implementation-plan.md#teste-de-entrega-no-celular) na 4.21.0. Registrar instalação, modelo, versão do sistema, navegador, data e SHA. Conferir abertura da conversa e leitura individual em ambas as plataformas. |
| P0 | Validar retomada e isolamento | Conferir reconexão do painel, teste pendente por conta, envio único, cancelamento em outra janela, login expirado e dois toques seguidos em contas diferentes. |
| P0 | Homologar atualização, reinstalação e logout | Cumprir a [matriz manual](./implementation-plan.md#homologação-manual-obrigatória), primeiro sem reinstalar. Conferir recusa explícita, convite de recuperação do valor legado, troca de usuário e preservação de outros aparelhos. |
| P1 | Reproduzir o relato de iPhone sem banner | Dentro da PWA, conferir inscrição, eventos da conta, Banners, Foco e Resumo Agendado. Distinguir aceite pelo provedor, presença na lista e exibição observada. |
| P1 | Conferir acessibilidade | Testar teclado, foco, leitor de tela, rótulos de eventos e rolagem em telas pequenas. |
| P1 | Monitorar entrega | Comparar resultados de envio e descarte, fila `housekeeping`, última sincronização, retenção e erros resumidos do Super Admin. Omitir tokens, endpoints e conteúdo nas evidências. |

## Versão no aparelho

A 1.2.0 implementa a [consulta de versão e o aviso](./current-state.md#identificação-da-versão) no código do fork. A homologação em aparelhos físicos continua pendente.

| Prioridade | Ação | Evidência para encerrar |
|---|---|---|
| P1 | Homologar em Android e iOS | Conferir versão carregada, SHA e versão do servidor. Testar a retomada com rascunho, chamada, gravação e envio em andamento. Conferir adiamento, retomada pelas preferências e ausência de aviso por troca isolada de SHA. |
| P1 | Validar a atualização pelo aviso | Testar duas versões em sequência e o retorno à anterior. Conferir o worker ativo, o opt-out, os eventos por conta e a entrega Web Push sem reinstalação ou inscrições duplicadas. |

## Descartado

- Localizar o aviso genérico do worker pelo idioma do perfil. O worker não tem acesso ao perfil, e persistir o idioma aumenta a complexidade de um texto que quase nunca aparece. Continua `navigator.language` (português se começa com `pt`, inglês nos demais).

## Fora do escopo

- Experiência offline: exige projeto próprio de cache, autenticação e atualização.
- Métrica de conversão do botão de instalação, se houver necessidade de produto.
- Diagnóstico de permissões por fabricante Android, se surgirem incidentes reproduzíveis.

Não adicionar polling em segundo plano, Firebase para a PWA ou tentativa de manter o WebSocket vivo durante a suspensão: não substituem o Web Push e aumentam consumo de bateria e complexidade. Também não planejar flags JS de prioridade como garantia de banner: categorias Android, Banners e Foco do iOS pertencem ao sistema.
