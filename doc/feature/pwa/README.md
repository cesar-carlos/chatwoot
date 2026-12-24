# PWA e Web Push do painel

O painel pode ser instalado como PWA white-label e receber notificações do sistema com a página suspensa ou fechada. A implementação não tenta manter o Action Cable ativo em segundo plano: celulares podem suspender o WebSocket, e o painel reconecta e sincroniza ao voltar.

## Versionamento

A versão da PWA fica em [`custom/PWA_VERSION`](../../../custom/PWA_VERSION). Ela identifica o comportamento oferecido pelo fork aos aparelhos instalados. O Chatwoot tem sua própria versão, o SHA identifica o código da imagem e o sufixo `v2` identifica os ícones.

Antes de integrar uma mudança, inclusive uma sincronização oficial, aplique a [regra do fork](../../../.cursor/rules/fork-workflow.mdc#pwa-versioning) e consulte os [exemplos de classificação](./implementation-decision-tree.md#como-classificar-uma-mudança). Para identificar a versão de um ambiente, use o [SHA da imagem em execução](./implementation-plan.md#conferência-da-versão).

## Histórico de versões

Registre a mudança mais recente no topo. A data indica quando a versão foi definida no código. A seção [Estado](#estado) registra separadamente a publicação e a homologação.

| Versão PWA | Data | Impacto | O que muda para quem já instalou | Migração |
|---|---|---|---|---|
| `1.2.0` | 24/dez/2026 | Novo aviso de atualização na PWA instalada | O painel verifica se há uma versão mais recente. Você pode atualizar ou adiar e consultar a versão em Preferências. O aviso aguarda a conclusão de chamadas, gravações e respostas em andamento. | Nenhuma. Após o primeiro deploy, recarregue o painel uma vez para receber o mecanismo. Não é preciso reinstalar. |
| `1.1.1` | 24/dez/2026 | Correção do teclado e da rolagem no celular | A conversa na PWA instalada se ajusta à área visível já na primeira abertura do teclado. A barra de resposta acompanha a tela, os atalhos se adaptam ao espaço disponível e a leitura do histórico mantém a posição ao abrir e fechar o teclado. | Nenhuma. Recarregue o painel após a publicação. |
| `1.1.0` | 24/dez/2026 | Navegação móvel e editor de conversas | O menu lateral móvel fecha ao escolher um destino. Na PWA instalada em telas pequenas com toque, deslize para a direita sobre as mensagens para voltar à lista. O menu de três pontos reúne as ações de status. A barra de envio exibe “Enviar” e “Nota privada”. No navegador e na PWA, outra conversa abre em “Responder” quando permitido, com rascunhos públicos e privados separados. | Nenhuma. Recarregue o painel após a publicação. |
| `1.0.3` | 22/dez/2026 | Correção compatível na exibição de fotos | O painel evita avisos e notificações extras de álbuns e fotos HD do Evolution Go. A foto normal continua disponível se a atualização para HD falhar. | Nenhuma. Recarregue o painel após a publicação. |
| `1.0.2` | 21/dez/2026 | Correção compatível na atualização de contatos | O painel continua recebendo atualizações do contato durante a troca da foto do grupo, mesmo quando a imagem anterior já foi removida. As inscrições e preferências de Web Push continuam iguais. | Nenhuma. |
| `1.0.1` | 19/dez/2026 | Correção compatível no painel em tempo real | O painel aberto retira conversas após perda de acesso e atualiza conversas do time e menções privadas conforme as permissões. Web Push e preferências permanecem iguais. | Nenhuma. Recarregue o painel após a publicação. |
| `1.0.0` | 17/dez/2026 | Base inicial na candidata Chatwoot 4.21.0 | Documenta a instalação, o Web Push, as preferências por conta e as ações de notificação já existentes. A numeração não altera esses recursos. | Nenhuma pela adoção da versão. |

## Estado

Em 17/dez/2026, a [main do fork em `51f47f118`](https://github.com/cesar-carlos/chatwoot/commit/51f47f1189699b608aec18404eb7109a884e5633) incorporava a [develop oficial `6c6f47b47`](https://github.com/chatwoot/chatwoot/commit/6c6f47b476cb0bcb61e5244548f7fd57dd6a5fdf). A Se7e usa **somente a PWA** nos celulares. Em Android e iOS, validar Web Push com VAPID. Aplicativos nativos, credenciais próprias do Firebase e entrega pelo relay ficam fora dos critérios de homologação da PWA.

| Etapa | Evidência |
|---|---|
| Código integrado | A `main` inclui reinstalação, retomada do teste por conta, navegação após login, leitura por destinatário, retenção de inscrições renovadas e compatibilidade com o logout FCM/VoIP. |
| Produção 4.20.2 | Rails e Sidekiq em `315ceb93f`. O [smoke público](./implementation-plan.md#smoke-público) passou para esse SHA, incluindo manifesto, marca, ícones e workers. |
| Candidata 4.21.0 | Imagem de `51f47f118` validada em rede interna com banco restaurado. Essa imagem e a produção em `315ceb93f` antecedem o primeiro registro de versão da PWA. [Ensaio e pendências do deploy](../../scripts/production/README.md#pré-deploy-de-17-dez-2026). |
| Homologação | Recebimento confirmado em um Android na 4.20.2. Faltam os testes do release 4.21.0 no domínio e nos aparelhos, inclusive a PWA no iOS. |

### Entrega observada em Android

Em 17/dez/2026, os testes usaram a mesma inscrição de navegador na 4.20.2. Horários de Cuiabá.

| Hora | Condição e resultado |
|---|---|
| 11h40 | Serviço aceitou o envio. O usuário informou que o aviso não apareceu. |
| 11h42 | O aparelho sincronizou a inscrição e o usuário confirmou o recebimento com a PWA aberta. |
| 11h45 | Aviso visível na tela bloqueada com a PWA minimizada. |
| 11h46 | Aviso visível na tela bloqueada após remover a PWA dos recentes, sem forçar a parada. |

A sincronização manteve o mesmo endpoint. A causa da primeira ausência ficou indeterminada. Os testes usaram notificações de diagnóstico. Ainda é preciso validar uma mensagem real, o destino do clique e a ação de leitura. Veja [como repetir o teste](./implementation-plan.md#teste-de-entrega-no-celular).

Consulte o [inventário de preservação e as decisões da sincronização](./implementation-plan.md#preservação-na-sincronização).

## O que existe

| Recurso | Implementação |
|---------|---------------|
| Manifesto white-label | `/manifest.webmanifest` (canônico) e `/manifest.json` (alias), gerados por `Custom::WebAppManifestBuilder` |
| Metadados de instalação | Link do manifesto, `theme-color`, Apple Touch, favicon e `mobile-web-app-capable`/`apple-mobile-web-app-capable` presentes mesmo com `DISPLAY_MANIFEST=false` |
| Identidade | `INSTALLATION_NAME`, `BRAND_NAME`, `id: "/"` e `display: standalone` |
| Ícones | Seis URLs configuráveis no Super Admin; PNGs Se7e v2 distintos para `any` e `maskable` (192/512), Apple Touch 180 e favicon ICO em `/brand-assets/` |
| Instalação guiada | `beforeinstallprompt` no Chromium, instruções por plataforma, cartão de promoção mobile e diagnóstico de manifesto/ícones |
| Web Push | Opt-in por usuário, convite único na PWA, recuperação de quem ficou com o opt-out antigo, rotação VAPID, limpeza no logout sem gravar recusa e revalidação ao voltar ao app |
| Teste neste dispositivo | Usa o próprio endpoint. Permite três tentativas por janela fixa de 60 segundos por usuário. Distingue recebimento, ausência de aviso e som sem banner. |
| Clique e ações | Confere conta e destinatário, retoma o último toque após login e oferece **Abrir conversa** e **Marcar como lida** quando disponíveis |
| Pop-up | Canal separado: depende do painel aberto e da conexão em tempo real |
| Verificação do release | `bin/fork-pwa-verify` chama `bin/fork-pwa-smoke` com o SHA de `HEAD` e os seis ícones v2 |

## Requisitos do aparelho

- **Android:** Chrome atual, HTTPS e manifesto/ícones acessíveis na mesma origem.
- **iPhone/iPad:** iOS/iPadOS 16.4 ou superior; abrir no Safari, adicionar à Tela de Início e iniciar pelo ícone. Push só é habilitado na PWA instalada.
- **Push:** chaves VAPID válidas, permissão concedida por clique do usuário e inscrição ativa naquele navegador/PWA. Confirme a permissão e a inscrição no contexto em que o usuário recebe os avisos, especialmente no iOS.

## Limites que o aplicativo não controla

- O sucesso do diagnóstico significa que o serviço Push **aceitou** a mensagem. A exibição depende do sistema, das permissões e da política de energia.
- Android pode tocar som ou acender a tela e ocultar o banner flutuante, conforme a categoria do canal. No iOS, Banners, Foco e Resumo Agendado alteram a apresentação.
- A ausência de `beforeinstallprompt` não prova instalação nem incompatibilidade.
- O aviso `Banner not shown: beforeinstallpromptevent.preventDefault() called` é esperado: o convite fica no botão **Instalar**, que chama `prompt()` após o clique.
- Erros 404 em `/rails/active_storage/disk/` são falhas de entrega de uploads, não problemas de instalação da PWA.

## Documentos

- [Estado atual e arquitetura](./current-state.md)
- [Mapa do código, validação e publicação](./implementation-plan.md)
- [Decisões técnicas](./implementation-decision-tree.md)
- [Pendências e melhorias](./improvements-backlog.md)
- Histórico de validação de entregas anteriores: [Pop-up notifications — relatório de validação](../popup-notifications/validation-report.md)
