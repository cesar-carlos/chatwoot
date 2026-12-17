# PWA e Web Push do painel

O painel pode ser instalado como PWA white-label e receber notificações do sistema com a página suspensa ou fechada. A implementação não tenta manter o Action Cable ativo em segundo plano: celulares podem suspender o WebSocket, e o painel reconecta e sincroniza ao voltar.

## Estado

Revisão de 17/dez/2026 sobre a [`origin/main` do fork](https://github.com/cesar-carlos/chatwoot/commit/899a397087b05f6bbbcdee382d3931100deed369) (`899a39708`, Chatwoot 4.20.2).

| Etapa | Evidência |
|---|---|
| Código integrado | A `main` inclui reinstalação, retomada do teste por conta, navegação após login, leitura por destinatário, retenção de inscrições renovadas e compatibilidade com o logout FCM/VoIP. |
| Imagem em produção | Na última consulta ao servidor, Rails e Sidekiq usavam `315ceb93f`. A [diferença até a revisão analisada](https://github.com/cesar-carlos/chatwoot/compare/315ceb93f...899a39708) é documental. O código do PWA é idêntico. |
| Verificação pública | Falta registrar o resultado do [smoke](./implementation-plan.md#smoke-público) com o SHA da imagem efetivamente em execução e os assets correspondentes. |
| Homologação | Falta evidência de instalação, recebimento e interação com Push real em Android e iOS com o aplicativo fechado. |

A revisão comparou código, scripts e testes existentes. A identificação da imagem não comprova a configuração do domínio, a atualização do worker nos aparelhos ou a exibição do banner.

Antes de integrar o Chatwoot oficial, consulte o [inventário de preservação e os conflitos de sincronização](./implementation-plan.md#preservação-na-sincronização).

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
