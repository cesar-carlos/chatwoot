# Popup visual — Documentação

> **Estado em 24/out/2026.** Todas as entregas descritas abaixo (confiabilidade mobile, regra de time, ativação guiada, instalação mobile e diagnóstico assistido) estão integradas na `main` e publicadas em `origin/main`. Seções chamadas "candidato", "sem merge/publicação" ou "não integrada" registram o histórico da época e não refletem o estado atual. Para o estado de publicação e as pendências, ver o [README da PWA](../pwa/README.md#estado). Evidências por entrega: [relatório de validação](./validation-report.md).

## Correções mobile e apresentação de banners — 02/out/2026

Candidato `fix/mobile-notification-reliability`, baseado no `origin/main` atualizado (`69554d4a89`). Preserva inscrição em erros de autenticação do provedor, limita o JSON Web Push a 3.900 bytes e acrescenta recuperação visível no worker. O teste oferece **Recebi som ou aviso, mas não apareceu banner**, com instruções específicas para Android, iOS e desktop. [Arquitetura](./current-state.md#correções-mobile-e-banners--02out2026), [validação](./validation-report.md#correções-mobile-e-banners--02out2026).

Som/tela bloqueada e banner flutuante são apresentações distintas do sistema operacional. **Pop-up notification** também usa a Notifications API; não é um banner HTML sobre outros aplicativos. O app não pode habilitar categorias Android, Banners do iOS ou ignorar Foco/Não Perturbe. A entrega não é garantida pela aceitação do provedor.

A main `69554d4a89` já foi publicada no fork. Na revisão, a produção ainda executava `f58ca95d4d`, sem os fluxos guiados mais recentes. Este candidato exige integração e novo build/deploy antes de aparecer no domínio; homologação em aparelhos continua necessária. As seções seguintes preservam os estados históricos das entregas anteriores.

## Nova regra de time — candidato de 02/out/2026

Implementada inicialmente em `feat/team-unassigned-notifications` e revisada em `fix/team-notification-hardening`, **incorporada à main local em 02/out/2026**, sem publicação, build ou deploy: **Uma conversa foi atribuída ao seu time e está sem agente atribuído**. A linha tem opções independentes de e-mail, Notificação do sistema e **Pop-up notification**, inicialmente desmarcadas; as preferências existentes são preservadas.

A revisão protege o histórico/sino e os contadores após perda de acesso, evita avisos duplicados por reprocessamento/concorrência e descarta eventos antigos mesmo na sequência time A → B → A. O nome do time é preservado desde a atribuição e a interface explica que esta regra não avisa a cada mensagem. Homologação em aparelhos reais continua pendente; [validação da revisão](./validation-report.md#revisão-de-segurança-e-idempotência--02out2026).

As duas branches pendentes foram incorporadas por fast-forward, sem conflitos. A auditoria por ancestralidade não encontrou outra branch local ou `origin/*` fora da main. As descrições de candidatos abaixo são histórico; [registro da integração](./validation-report.md#integração-das-notificações-por-time--02out2026).

O evento é `team_conversation_assignment`. Notifica membros autorizados do time quando uma conversa aberta é atribuída a ele sem agente/bot, ou quando o agente é retirado e a conversa permanece no time. Não é uma regra de todas as mensagens recebidas. Detalhes e exclusões: [estado atual](./current-state.md#regra-de-time-sem-agente--candidato-de-02out2026). [Validação](./validation-report.md#regra-de-time-sem-agente--02out2026).

## Integração na main local — 02/out/2026

Os candidatos guiados/mobile e a revisão assistida, até `063ee874a1`, foram incorporados à `main` local sem conflitos. As seções abaixo preservam o histórico. GitHub, build e deploy não foram realizados nesta etapa; homologação de aparelhos/acessibilidade continua pendente. [Evidências e auditoria](./validation-report.md#integração-na-main-local--02out2026).

## Revisão assistida do candidato

`fix/pwa-assisted-diagnostics-review` incorpora a instalação mobile/ativação guiada e corrige a reabertura do diagnóstico após fechamento. Progresso e motivos de ambiente indisponível são específicos. Inscrição sem eventos Push selecionados recebe orientação após consulta bem-sucedida da conta, sem alterar flags.

**Pop-up notification** permanece separado e inalterado. Sem merge/publicação/build/deploy nesta etapa; homologação em aparelhos continua pendente. [Arquitetura PWA](../pwa/current-state.md) e [validação](./validation-report.md#revisão-do-candidato--02out2026). Os candidatos abaixo são histórico incorporado.

## Novo candidato: instalação mobile e teste assistido

`feat/mobile-pwa-install-diagnostics` incorpora a ativação guiada anterior e melhora o diagnóstico por dispositivo, **sem merge/publicação/deploy**. Produção permanece no release documentado abaixo.

O teste verifica permissão e inscrição atuais; bloqueio abre instruções dentro do aplicativo. Após aceitação, **Recebi/Não recebi** distingue o resultado informado pelo usuário da aceitação pelo serviço. **Não recebi** não envia outro teste. Permissões do sistema e Foco/Não Perturbe não são universalmente consultáveis.

A instalação mobile é compartilhada com as preferências. **Pop-up notification** mantém seus eventos, preferências e dependência do painel aberto; instalar ou permitir Push não seleciona eventos automaticamente. Ver [PWA](../pwa/current-state.md) e [validação](./validation-report.md#instalação-mobile-e-teste-assistido--02out2026).

## Novo candidato: autorização facilitada

A branch `feat/guided-push-permission` acrescenta convite único na primeira abertura da PWA e botões de permitir/ativar/ajuda nas preferências. Integrada na `main` (ver o estado no topo). Fluxo e limites: [PWA](../pwa/README.md).

O convite ativa a inscrição Push somente por consentimento explícito. Não altera flags de Pop-up, Push ou e-mail. Conceder permissão pelo CTA de alertas locais continua sem inscrever automaticamente o dispositivo em Push.

Aviso visual do sistema quando chega um evento de notificação e o agente não está com aquela conversa aberta. Usa `ServiceWorkerRegistration.showNotification` quando há suporte a ações ou o construtor nativo falha; nos demais desktops usa `new Notification`.

**Estado:** correções integradas à `main`, publicadas no fork e implantadas no release `f58ca95d4d` · 01/out/2026. Web/worker e smoke público validados; homologação em aparelhos ainda pendente. Evidências em [validation-report.md](./validation-report.md).

| Área | Status |
|------|--------|
| Coluna “Pop-up notification” na tabela de preferências | ✅ desktop + mobile, rótulo fixo sem tradução |
| Persistência em `users.ui_settings` | ✅ por conta (`popup_notification_flags_by_account`) |
| Disparo no `notification.created` | ✅ omite só a conversa que já está aberta |
| Nova conversa com somente Pop-up marcado | ✅ o builder cria o evento mesmo sem e-mail/Push |
| Falha na exibição | ✅ aviso traduzido uma vez por sessão; não afirma que o SO exibiu o alerta |
| Permissão do navegador no primeiro checkbox ou CTA explícito | ✅ |
| Chamada de voz (`voice_call_incoming`) | ❌ sem checkbox (popup já existe no Wavoip) |
| Push com a aba fechada | ❌ continua na coluna Notificação |
| i18n | ✅ textos explicativos em en + pt_BR |

---

## Por onde começar

| Perfil | Documento |
|--------|-----------|
| **Visão / status** | Este README |
| **O que foi entregue no código** | [current-state.md](./current-state.md) |
| **Por que `ui_settings` e não uma flag de push** | [implementation-decision-tree.md](./implementation-decision-tree.md) |
| **Plano as-built + arquivos** | [implementation-plan.md](./implementation-plan.md) |
| **Próximos passos** | [improvements-backlog.md](./improvements-backlog.md) |

---

## Decisões fechadas

| Tópico | Decisão |
|--------|---------|
| Canal | Action Cable inicia o aviso; desktop usa `Notification` da página, mobile usa `showNotification` do service worker |
| Evento | `notification.created` (Action Cable), depois do gate de inbox |
| Quando mostrar | Janela oculta, ou visível numa conversa diferente |
| Persistência | `users.ui_settings.popup_notification_flags_by_account`, por conta, com rollback em erro |
| Padrão | Array vazio por conta — o agente marca o que quer |
| Janela visível | Usa conta e conversa normalizadas pelo router, incluindo inbox, equipe, etiqueta, visão personalizada, menções, participantes, não atendidas e inbox de notificações |
| Corpo | Texto da mensagem, sem repetir o nome que já está no título |
| Backend | Sem migration; APIs autenticadas de teste por dispositivo e leitura individual, além de leitura em lote com limite de ID; preferências Pop-up continuam em `ui_settings` |
| Voz | Sem checkbox; CTA explícito concede a permissão usada pelo popup Wavoip |
| Clique | Desktop foca a janela; o service worker prefere cliente da mesma conta e navega para a conversa |
| Leitura | `notification.updated` com `read_at` fecha só o ID correspondente; `notifications.read` fecha apenas IDs até o limite do lote. Leitura pelo contato não fecha avisos do agente |
| Ações | “Abrir conversa” e “Marcar como lida” em avisos persistentes reais, quando a plataforma permite; sem suporte, o clique comum abre a conversa |
| i18n | Textos explicativos em **en + pt_BR**; rótulo “Pop-up notification” fixo |
| Fork | Helper em `custom/` + `// FORK:` em `actionCable.js` e `NotificationPreferences.vue` |

---

## Fluxo (resumo)

```mermaid
flowchart LR
  msg[Mensagem criada] --> builder[NotificationBuilder]
  builder --> cable["Action Cable notification.created"]
  cable --> store[Store do sino]
  cable --> popup["Pop-up notification se o tipo estiver ligado e a conversa não estiver visível"]
```

---

## Problema de produto

A tabela de preferências só tinha e-mail e push. O som fica em outra seção e não mostra o conteúdo. O pop-up cobre o caso em que o painel está aberto, conectado e outra conversa está em exibição. Com o app do celular suspenso, o JavaScript para e este aviso não dispara; para receber com o app fechado é preciso ativar o Push neste dispositivo, liberar a permissão e selecionar os tipos de evento na coluna Push.

As preferências de Pop-up e de Push são independentes. A entrega visual também depende de permissão do navegador e da apresentação pelo sistema operacional; um aviso de falha aparece se a tentativa de exibição pelo painel falhar. A validação final em iOS/Android reais continua necessária antes de declarar a experiência móvel homologada.

---

*Última atualização: 01/out/2026*

O seletor mostra **Verificando** durante a consulta do dispositivo. Preferências só podem ser alteradas após carregamento bem-sucedido da conta; erros oferecem **Tentar novamente**. O teste neste dispositivo confirma aceitação pelo provedor, nunca exibição pelo aparelho. Consulte também [PWA](../pwa/README.md).

## Correções locais de Firebase e jobs excluídos — 10/dez/2026

Implementação em `codex/notification-data7-fixes`, sem publicação ou deploy.

- `Custom::Notification::FirebaseCredentials` valida JSON de conta de serviço e campos obrigatórios. Alterações de `FIREBASE_CREDENTIALS` no cadastro administrativo recebem erro traduzido quando inválidas. A limpeza do valor continua permitida; configurações legadas inválidas não impedem edições de outros parâmetros.
- O adaptador FCM valida antes do cache de tokens. JSON inválido gera `InvalidConfiguration`, sem chamada ao Google nem estado de falha transitória. A entrega registra erro seguro, preserva a inscrição e continua os demais dispositivos; não envia pelo relay como alternativa silenciosa. Falhas reais de rede continuam com o timeout/cooldown existente.
- Novos jobs de push e remoção de duplicadas recebem o ID da notificação. O worker busca o registro e encerra normalmente se já tiver sido removido. Jobs legados com GlobalID válido continuam aceitos; GlobalIDs já excluídos seguem o descarte existente de `ApplicationJob`. Não há limpeza ou reexecução automática das filas antigas.
- Mensagens de validação e logs não incluem credenciais nem a exceção original do parser JSON. A validação estrutural não comprova permissões, validade criptográfica ou autorização no Firebase.

**Atualização de 17/dez/2026.** Após backup, foram limpos os dois campos de Firebase direto. A Se7e utiliza apenas a [PWA com Web Push e VAPID](../pwa/README.md#estado). O relay permanece habilitado para inscrições nativas existentes. Um token legado retornou `UNREGISTERED`, resultado independente da entrega confirmada na PWA. Consulte o [estado de produção](../../scripts/production/README.md#pré-deploy-de-17-dez-2026). Não é necessária migração para esse ajuste.

Para reverter o código dos jobs, drene os jobs novos por ID antes de retornar à versão que espera objetos.

Validação local desta correção: 194 exemplos RSpec (notificações, configuração, jobs, contratos OSS/Enterprise e importação Data7) e 29 testes de interface aprovados; lint direcionado aprovado. APIs externas simuladas. A validação não envia notificações reais nem acessa produção.
