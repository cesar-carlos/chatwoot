# PWA — código, validação e publicação

Integração de 17/dez/2026 com o Chatwoot 4.21.0. Consulte o [estado da entrega](./README.md#estado) e o [comportamento esperado](./current-state.md).

## Preservação na sincronização

Preserve a funcionalidade de cada grupo. Nos arquivos compartilhados, integre os dois lados e mantenha apenas as adaptações necessárias do fork. As chaves nos caminhos agrupam alternativas, como em `{a,b}.js`. Os testes e os scripts de verificação também fazem parte do inventário.

### Arquivos próprios e extensões do fork

Caminhos a partir da raiz do repositório.

| Responsabilidade | Arquivos a preservar |
|---|---|
| Versionamento | `custom/PWA_VERSION`, histórico em `doc/feature/pwa/README.md` e regra em `.cursor/rules/fork-workflow.mdc` |
| Consulta de versão sem cache | `config/routes.rb`, `custom/app/controllers/custom/pwa_versions_controller.rb` e `spec/custom/controllers/custom/pwa_versions_controller_spec.rb` |
| Atualização e proteção do editor | `app/javascript/dashboard/{App.vue,components/widgets/conversation/ReplyBox.vue,components/widgets/conversation/specs/ReplyBox.spec.js,i18n/locale/{en,pt_BR}/settings.json}`, `custom/app/javascript/dashboard/{components/pwa/{PwaUpdateNotice,PwaDeviceSettings}.vue,composables/{usePwaUpdates,usePwaUpdateGuard}.js}`, `spec/custom/javascript/dashboard/composables/usePwaUpdates.spec.js` e `tests/playwright/tests/e2e/pwa-update.spec.ts` |
| Manifesto, configuração de marca e entrega do worker | `custom/app/builders/custom/web_app_manifest_builder.rb`, `custom/app/controllers/custom/{web_app_manifests,notification_workers}_controller.rb`, `custom/app/controllers/custom/super_admin/app_configs_controller.rb` |
| Captura dos eventos antes de montar o Vue | `app/views/layouts/_pwa_install_events.html.erb` |
| Ícones e compatibilidade com atalhos anteriores | `public/apple-touch-icon.png`, `public/brand-assets/pwa-icon-se7e-{192,512}.png`, `public/brand-assets/pwa-se7e-v2-{192,512,192-maskable,512-maskable,apple-touch-180}.png`, `public/brand-assets/pwa-se7e-v2-favicon.ico` |
| Cadastro, renovação e exclusão por usuário | `custom/app/controllers/custom/api/v1/notification_subscriptions_controller.rb`, `custom/app/builders/custom/notification_subscription_builder.rb`, `custom/app/services/custom/notification/browser_subscription_validator.rb` |
| Payload, teste com identificador e envio real | `custom/app/services/custom/notification/{browser_push_payload,browser_push_test_request,push_test_service,push_notification_service}.rb` |
| Diagnóstico, retenção e limpeza | `custom/app/services/custom/notification/{browser_push_log_context,push_delivery_recorder}.rb`, `custom/app/helpers/custom/super_admin/user_diagnostics_helper.rb`, `custom/app/jobs/custom/notification/prune_stale_subscriptions_job.rb` |
| Migrações de entrega e retenção | `db/migrate/20261024120000_fork_add_push_delivery_state_to_notification_subscriptions.rb`, `db/migrate/20261209160001_fork_add_push_retention_at_to_notification_subscriptions.rb` |
| Enfileiramento por ID e compatibilidade com jobs antigos | `custom/app/models/custom/notification.rb`, `custom/app/jobs/custom/notification/{push_notification_job,remove_duplicate_notification_job,resolve_job_record}.rb` |
| Acesso, listagem e leitura individual ou em lote | `custom/app/controllers/custom/api/v1/accounts/{notification_actions,notifications}_controller.rb`, `custom/app/finders/custom/notification_finder.rb`, `custom/app/policies/custom/{notification,conversation}_policy.rb`, `custom/app/services/custom/notification/{delivery_access,accessible_scope,bulk_read_service}.rb` |
| Visibilidade em tempo real e revogação após transferência | `custom/app/listeners/custom/action_cable_listener.rb`, `custom/app/services/custom/conversations/{event_recipient_service,cable_recipients}.rb` |
| Evento de time sem agente e elegibilidade de entrega | `custom/app/builders/custom/notification_builder.rb`, `custom/app/listeners/custom/{notification,base}_listener.rb`, `custom/app/models/custom/conversation.rb`, `custom/app/services/custom/notification/{team_assignment_eligibility,team_assignment_transition}.rb` |
| Isolamento do canal FCM e validação das credenciais | `custom/app/models/custom/installation_config.rb`, `custom/app/services/custom/notification/{fcm_service,firebase_credentials}.rb` |
| Verificações do fork | `bin/fork-pwa-smoke`, `bin/fork-pwa-verify`, `custom/vitest.pwa.config.ts`, `tests/playwright/tests/e2e/pwa-push.spec.ts` |

### Painel do fork

Caminhos relativos a `custom/app/javascript/dashboard/`.

| Responsabilidade | Arquivos a preservar |
|---|---|
| Instalação e promoção mobile | `components/pwa/{PwaInstallationCard,PwaInstallationHelp,PwaMobileInstallPromotion}.vue`, `composables/{usePwaInstallation,usePwaInstallPromotion}.js` |
| Layout móvel do cabeçalho e da barra de envio, gesto para voltar à lista de origem | `composables/useConversationSwipeBack.js` |
| Altura visível e deslocamento da conversa com o teclado móvel | `composables/useConversationViewport.js` |
| Ações de status no menu de três pontos | `helper/conversationStatusMenu.js` |
| Preferências, convite e diagnóstico | `components/pwa/{PwaDeviceSettings,PwaPushInvitation,PushDeviceDiagnostics,PushPermissionHelp}.vue`, `composables/{usePushDevice,usePwaPushInvitation}.js`, `helper/{pendingPushTest,pushDiagnostic,pushPermissionHelp}.js` |
| Cadastro, VAPID, sessão, retomada e logout | `api/notificationSubscription.js`, `helper/{pushHelper,pushSession,pushResume,pushLogout,serviceWorker}.js` |
| Exibição, clique, login e recibos | `helper/{notificationWorker,notificationActions,notificationClickRoute}.js`, `store/notificationReadActions.js` |
| Seleção de eventos e convivência com pop-up | `components/notifications/NotificationEventDescription.vue`, `helper/{notificationPermission,notificationPreferences,teamNotificationPreferences}.js`, `composables/usePopupNotifications.js`, `store/notificationSettingsActions.js` |

### Integrações no Chatwoot

Caminhos a partir da raiz. Incluem arquivos que carregam o overlay e contratos herdados que precisam continuar compatíveis.

| Contrato a conferir | Arquivos compartilhados |
|---|---|
| Rotas dos dois manifestos, worker, inscrição, teste e leitura autenticada | `config/routes.rb`, `app/controllers/dashboard_controller.rb`, `app/views/layouts/vueapp.html.erb`, `public/sw.js` |
| Marca e diagnóstico do Super Admin | `config/installation_config.yml`, `app/helpers/super_admin/user_diagnostics_helper.rb`, `app/views/super_admin/user_diagnostics/_push.html.erb`, `enterprise/app/controllers/enterprise/super_admin/app_configs_controller.rb` |
| Inicialização, convite, logout e retorno ao painel após login | `app/javascript/dashboard/App.vue`, `app/javascript/dashboard/api/{auth,notificationSubscription}.js`, `app/javascript/dashboard/routes/index.js`, `app/javascript/dashboard/store/modules/auth.js`, `app/javascript/v3/helpers/AuthHelper.js` |
| Permissões no perfil, âncoras de navegação, foco e nome acessível | `app/javascript/dashboard/routes/dashboard/settings/profile/{Index,NotificationPreferences,AudioNotifications}.vue`, `app/javascript/dashboard/components-next/dialog/Dialog.vue` |
| Navegação móvel, abertura de grupos e fechamento do menu ao selecionar um destino | `app/javascript/dashboard/components-next/sidebar/{Sidebar,SidebarGroup,SidebarGroupLeaf}.vue`, `tests/playwright/tests/e2e/ui/mobile-sidebar.spec.ts` |
| Cabeçalho compacto, retorno por gesto e acesso por teclado na PWA móvel | `app/javascript/dashboard/components/widgets/conversation/{ConversationBox,ConversationHeader,MessagesView}.vue`, `app/javascript/dashboard/composables/useConversationRoutePath.js`, `spec/custom/javascript/dashboard/composables/useConversationSwipeBack.spec.js`, `tests/playwright/tests/e2e/ui/mobile-conversation.spec.ts` |
| Ações de status da conversa, validação de atributos e atalhos | `app/javascript/dashboard/components/widgets/conversation/MoreActions.vue`, `app/javascript/dashboard/components/buttons/ResolveAction.vue`, `spec/custom/javascript/dashboard/helper/conversationStatusMenu.spec.js` |
| Barra de envio em telas pequenas da PWA, modos de resposta e atalhos do desktop | `app/javascript/dashboard/components/widgets/conversation/ReplyBox.vue`, `app/javascript/dashboard/components/widgets/WootWriter/{EditorModeToggle,ReplyBottomPanel,ReplyTopPanel}.vue`, tradução `CONVERSATION.MESSAGE_SEARCH.PRIVATE_NOTE` e `tests/playwright/tests/e2e/ui/mobile-composer.spec.ts` |
| Teclado virtual, rolagem e atalhos da conversa | `app/javascript/dashboard/components/widgets/conversation/{ConversationBox,MessagesView,ResizableEditorWrapper}.vue`, `app/javascript/dashboard/components-next/Conversation/SidepanelSwitch.vue`, `spec/custom/javascript/dashboard/composables/useConversationViewport.spec.js`, `app/javascript/dashboard/components/widgets/conversation/specs/ResizableEditorWrapper.spec.js` e `tests/playwright/tests/e2e/ui/mobile-composer.spec.ts` |
| Modo do editor por conversa, rascunhos separados e restrições de resposta | `app/javascript/dashboard/components/widgets/conversation/ReplyBox.vue` e `app/javascript/dashboard/components/widgets/conversation/specs/ReplyBox.spec.js` |
| Menções, nova verificação na fila e remoção local da conversa | `app/services/messages/mention_service.rb`, `app/jobs/action_cable_broadcast_job.rb`, `app/javascript/dashboard/helper/actionCable.js`, `app/javascript/dashboard/store/modules/conversations/index.js` |
| Recibos pelo Action Cable, contadores, eventos e ícone do time | `app/javascript/dashboard/helper/actionCable.js`, `app/javascript/dashboard/store/modules/notifications/{actions,mutations}.js`, `app/javascript/dashboard/store/modules/userNotificationSettings.js`, `app/javascript/dashboard/routes/dashboard/inbox/helpers/InboxViewHelpers.js` |
| Traduções do painel, ações do worker e mensagens do servidor | `app/javascript/dashboard/i18n/locale/{en,pt_BR}/{settings,inbox}.json`, `config/locales/{en,pt_BR}.yml`, `config/locales/notification_actions.{en,pt_BR}.yml` |
| Inscrições browser, FCM e VoIP, inclusive logout pareado | `app/controllers/api/v1/notification_subscriptions_controller.rb`, `app/builders/notification_subscription_builder.rb`, `app/models/notification_subscription.rb`, `enterprise/app/controllers/enterprise/api/v1/notification_subscriptions_controller.rb`, `enterprise/app/builders/enterprise/notification_subscription_builder.rb` |
| Preferências, histórico, autorização e leitura | `app/controllers/api/v1/accounts/{notification_settings,notifications}_controller.rb`, `app/finders/notification_finder.rb`, `enterprise/app/finders/enterprise/notification_finder.rb`, `app/policies/notification_policy.rb`, `app/views/api/v1/accounts/notifications/index.json.jbuilder`, `app/models/{notification,notification_setting}.rb` |
| Criação, entrega, jobs, agendamento e esquema | `app/builders/notification_builder.rb`, `app/listeners/{notification,base}_listener.rb`, `app/services/notification/{push_notification_service,push_test_service,fcm_service}.rb`, `app/jobs/notification/{push_notification_job,remove_duplicate_notification_job}.rb`, `config/schedule.yml`, `db/schema.rb` |

Mantenha `public/manifest.json` **ausente**. Um arquivo estático pode interceptar a rota dinâmica. Preserve os ícones padrão `public/android-icon-192x192.png` e `public/favicon-512x512.png`, mesmo que o ambiente use os arquivos Se7e. Confira o carregamento de `custom/` em `config/application.rb` e do alias `customDashboard` em `vite.shared.ts`, importado por `vite.config.ts`.

### Conflitos e mudanças de comportamento

A integração usou `origin/main` em `6f81b2d33` e `upstream/develop` em `6c6f47b47`, com ancestral comum `06e6bf2bd`. A tabela registra as verificações para os conflitos que atingiram o PWA ou seus testes.

| Arquivos com conflito textual | Conferência após a resolução |
|---|---|
| `app/finders/notification_finder.rb` | Integrar os métodos oficiais de acesso à conversa e manter o escopo Custom. Conferir lista, contagens, leitura e entrega para agentes com papel personalizado. |
| `app/javascript/dashboard/helper/actionCable.js` e `app/javascript/dashboard/helper/specs/actionCable.spec.js` | Manter recibos dirigidos ao destinatário. Uma leitura do contato não pode dispensar o aviso do agente. |
| `app/javascript/dashboard/i18n/locale/{en,pt_BR}/settings.json` e `config/locales/{en,pt_BR}.yml` | Comparar as chaves de instalação, teste, recuperação, eventos, diagnóstico e VoIP. Conservar também as novas traduções oficiais. |
| `config/routes.rb` e `db/schema.rb` | Exercitar as rotas do fork e verificar o esquema resultante das migrações de ambos os lados em banco isolado. |
| `spec/controllers/api/v1/notification_subscriptions_controller_spec.rb` | Manter a cobertura dos provedores suportados e do isolamento entre navegador, FCM, VoIP, usuários e aparelhos. |

**Provedores de Web Push.** O cadastro e a renovação validam o provedor antes de chamar o builder. Os métodos Custom `send_browser_push` e `test_browser_push` também verificam `supported_browser_push_endpoint?` para inscrições antigas. A cobertura inclui provedores aceitos e recusados, renovação concorrente e bloqueio da transferência entre usuários. O teste dos ícones usa libvips e converte os PNGs de 16 bits para sRGB antes de conferir o círculo seguro.

Conferir os controles de acesso do controller, a resposta JSON e o [finder Enterprise introduzido no upstream](https://github.com/chatwoot/chatwoot/blob/6c6f47b476cb0bcb61e5244548f7fd57dd6a5fdf/enterprise/app/finders/enterprise/notification_finder.rb). O fork contempla a permissão `conversation_team_unassigned_manage` em `AccessibleScope`. Testar um agente restrito a conversas sem responsável do próprio time e outro sem acesso. A lista, as contagens, o conteúdo, a leitura individual e em lote e a entrega devem respeitar o mesmo acesso.

O cliente Custom usa a URL de `app/javascript/dashboard/api/notificationSubscription.js`. Verifique se o painel continua usando o ciclo de inscrição do overlay. Uma segunda inicialização pelo helper original `app/javascript/dashboard/helper/pushHelper.js` poderia duplicar o fluxo.

### Como repetir a conferência

Siga o [fluxo do fork](../../../.cursor/rules/fork-workflow.mdc) em uma worktree isolada a partir de `origin/main`. O trabalho do fork fica na branch de integração. Após sincronização autorizada, `origin/develop` deve coincidir exatamente com `upstream/develop`. Use `bin/fork-sync-upstream` apenas com autorização para publicar esse espelho. Nunca envie alterações ao repositório oficial.

```bash
git fetch origin main
git fetch upstream develop
git rev-parse origin/main upstream/develop
git merge-base origin/main upstream/develop
git merge-tree --write-tree --name-only origin/main upstream/develop
```

O comando final devolve código 1 se houver conflitos e mantém o checkout intacto. Antes de integrar, rode `bin/fork-inventory` e guarde uma cópia de `doc/fork-divergences.txt` fora da worktree. Depois da resolução, repita o inventário, compare as entradas e revise `git diff --name-status origin/main` com a relação acima. Arquivos em `custom/`, assets e traduções podem não ter marcador `FORK:`. Compare também assinaturas, chamadas a `super` e validações herdadas.

Para recompor os maskables a partir dos PNGs regulares, na raiz do projeto, com ImageMagick:

```bash
convert -size 192x192 xc:'#006B98' \( public/brand-assets/pwa-se7e-v2-192.png -resize 80% \) -gravity center -composite public/brand-assets/pwa-se7e-v2-192-maskable.png
convert -size 512x512 xc:'#006B98' \( public/brand-assets/pwa-se7e-v2-512.png -resize 80% \) -gravity center -composite public/brand-assets/pwa-se7e-v2-512-maskable.png
```

## Validação automatizada

### Ambiente isolado

Execute os blocos Bash a partir da raiz da worktree. Use as versões de `.ruby-version` (3.4.13) e `.nvmrc` (24.22.1) desta revisão e as [instruções de desenvolvimento](../../../.cursor/rules/chatwoot-dev-commands.mdc). Antes de rodar Rails ou RSpec, confira se as credenciais, o `.env` e eventuais URLs de conexão apontam somente para serviços de teste. Use um banco descartável e uma instância Redis de teste. A carga do esquema substitui o conteúdo do banco de destino.

```bash
eval "$(rbenv init -)"
export RAILS_ENV=test POSTGRES_HOST=127.0.0.1 POSTGRES_PORT=5432
export POSTGRES_DATABASE=chatwoot_pwa_review_test REDIS_URL=redis://127.0.0.1:6379/14
# Apenas na preparação inicial do banco de teste vazio
bundle exec rails db:create db:schema:load
```

### Regressão Rails

Conserve os testes do fork e os testes compartilhados. Os arquivos abaixo cobrem o manifesto e os ícones, permissões de leitura, inscrições nativas e browser, repetição do diagnóstico, retenção e concorrência. Para verificar VoIP, execute com Enterprise disponível.

```bash
eval "$(rbenv init -)"
bundle exec rspec \
  spec/custom/builders/custom/{web_app_manifest,notification}_builder_spec.rb \
  spec/custom/builders/notification_subscription_builder_spec.rb \
  spec/custom/controllers/dashboard_controller_spec.rb \
  spec/custom/controllers/custom/{web_app_manifests,notification_workers,pwa_versions}_controller_spec.rb \
  spec/custom/controllers/custom/super_admin/app_configs_controller_spec.rb \
  spec/custom/controllers/custom/api/v1/notification_subscriptions_controller_spec.rb \
  spec/custom/controllers/custom/api/v1/accounts/{notification_history_access,team_notification_settings}_spec.rb \
  spec/custom/controllers/api/v1/accounts/notifications_controller_spec.rb \
  spec/custom/requests/{notification_delivery,super_admin/user_diagnostics_push_delivery}_spec.rb \
  spec/custom/jobs/custom/notification \
  spec/custom/services/custom/notification \
  spec/custom/services/notification/push_test_service_spec.rb \
  spec/custom/models/custom/{notification,team_notification,installation_config}_spec.rb \
  spec/custom/policies/custom/notification_policy_spec.rb \
  spec/custom/listeners/custom/notification_listener_spec.rb \
  spec/controllers/api/v1/{notification_subscriptions,accounts/notifications}_controller_spec.rb \
  spec/finders/notification_finder_spec.rb \
  spec/services/notification/{push_notification_service,fcm_service}_spec.rb \
  spec/enterprise/builders/notification_subscription_builder_spec.rb \
  spec/enterprise/controllers/api/v1/notification_subscriptions_controller_spec.rb
```

### Regressão do painel

Os filtros incluem os testes ao lado dos componentes e os de `spec/custom`. Preserve os casos de captura do prompt, ativação, logout, retomada, troca de conta, leitura, teclado e foco. Execute o Vitest com filtros para evitar disparar toda a suíte do dashboard.

```bash
pnpm exec vitest run --config custom/vitest.pwa.config.ts \
  custom/app/javascript/dashboard/api/specs/notificationSubscription.spec.js \
  custom/app/javascript/dashboard/components/pwa \
  custom/app/javascript/dashboard/composables/specs/{usePwaInstallation,usePopupNotifications}.spec.js \
  custom/app/javascript/dashboard/helper/specs \
  custom/app/javascript/dashboard/store/specs/notificationSettingsActions.spec.js \
  spec/custom/javascript/dashboard/components/{pwa,notifications} \
  spec/custom/javascript/dashboard/composables/{installationValidation,mobileInstallation,usePushDevice,usePwaPushInvitation,usePwaUpdates}.spec.js \
  app/javascript/dashboard/components/widgets/conversation/specs/ReplyBox.spec.js \
  spec/custom/javascript/dashboard/helper/{notificationClickRoute,notificationPermission,notificationWorkerRecovery,pushEnvironment,pushPermissionHelp,teamNotificationPreferences}.spec.js \
  spec/custom/javascript/dashboard/store/notificationReadActions.spec.js \
  app/javascript/dashboard/helper/specs/actionCable.spec.js \
  app/javascript/dashboard/routes/index.spec.js \
  app/javascript/dashboard/store/modules/specs/{auth/actions,notifications/actions,notifications/mutations,userNotificationSettings/actions}.spec.js
```

Com o painel de teste disponível, dependências do Playwright instaladas e usuário de teste configurado, execute o cenário de reinstalação sob demanda. O teste registra o worker e usa o painel real, mas simula permissão, `PushManager` e respostas de cadastro e exclusão. A entrega física requer homologação.

```bash
(cd tests/playwright && BASE_URL=http://localhost:3000 PWA_E2E=1 pnpm exec playwright test tests/e2e/pwa-push.spec.ts tests/e2e/pwa-update.spec.ts)
git diff --check origin/main
```

Use uma conversa de teste vazia para digitação em `TEST_CONVERSATION_ID`. O cenário de atualização simula versões distintas no navegador e confere o valor real da rota antes da simulação. Na homologação, confira duas imagens consecutivas na mesma origem e o retorno à anterior.

Registre SHA, ambiente, testes ignorados e resultados da execução atual. No merge, rode também RuboCop e ESLint nos arquivos alterados e compare o inventário de marcadores.

<details>
<summary>Histórico de outubro de 2026, anterior à revisão atual</summary>

### Resultado da revisão de 24/out/2026

| Verificação | Resultado |
|---|---|
| Vitest (24 arquivos de PWA/Push/notificações) | 224 testes passaram (inclui a localização do aviso genérico do worker e a regressão do logout) |
| RSpec (8 arquivos) | 31 exemplos passaram |
| RuboCop (spec e `bin/fork-pwa-smoke`) e ESLint (worker e specs alterados) | Sem ofensas |
| Build de produção, `bin/fork-pwa-smoke` e aparelhos | **Não executados** nesta revisão |

### Resultado de `fix/pwa-push-reinstall` (24/out/2026)

Números da branch `fix/pwa-push-reinstall` (preferência por usuário, convite de recuperação, chave VAPID, estado de entrega, limpeza e limite). A tabela acima é a revisão anterior do mesmo dia e não foi reexecutada.

| Verificação | Resultado |
|---|---|
| Vitest filtrado (4 arquivos: `browserPush`, `notificationLifecycle`, `usePwaPushInvitation`, `guidedPushPermission`) | 58 testes passaram |
| Regressão sem a correção | Com a chave antiga `false` tratada de novo como recusa, `ignores a legacy false flag that logout used to record` falha (`subscribe` não é chamado). Com a correção, o mesmo exemplo passa |
| RSpec isolado (`RAILS_ENV=test`, banco `chatwoot_pwa_push_reinstall_test`, Redis DB 14) | 44 exemplos, 0 falhas; 2 pendentes porque MFA não está configurado neste ambiente |
| RuboCop (19 arquivos) e ESLint (dashboard JS/Vue/config) | Sem ofensas |
| ESLint do Playwright | 1 aviso `playwright/no-skipped-test`; o spec fica de fora sem `PWA_E2E=1` |
| `git diff --check` | Sem erros |
| `bin/fork-inventory` | 691 marcadores. Novos: helper do Super Admin, duas linhas da view, `config/schedule.yml`, a migration e `bin/fork-pwa-verify` |
| Playwright `pwa-push.spec.ts` | Arquivo listado (1 teste). Não executado: exige `PWA_E2E=1` e o dashboard. Entrega real ao aparelho não foi verificada |
| `bin/fork-pwa-smoke` e aparelhos | **Não executados** |

O exemplo preexistente `spec/controllers/super_admin/user_diagnostics_controller_spec.rb:94` redireciona a segunda requisição para o login do Super Admin neste ambiente, inclusive sem o `include` do helper novo. A página de push com as colunas novas passou no request spec próprio.

Correção de 24/out/2026: o logout gravava `chatwoot_push_enabled=false`, tratado como recusa explícita; relatos de usuários indicavam Push funcionando só na primeira instalação. Os testes de regressão em `notificationLifecycle.spec.js` falham no código anterior. Não foi reproduzido em aparelho.

Na primeira execução, `usePwaInstallation.spec.js` falhava em 7 testes: o composable já chamava `window.matchMedia`, e o spec não o simulava. O spec foi corrigido; o código não mudou.

Evidências por release e dos candidatos anteriores: [relatório de validação](../popup-notifications/validation-report.md).

</details>

## Conferência da versão

1. **Na revisão**, compare com a `origin/main` atualizada e [classifique o impacto](./implementation-decision-tree.md#como-classificar-uma-mudança). Confira também os arquivos compartilhados que o Git integrou sem conflito. Sem impacto, mantenha a versão e justifique na revisão.
2. **Ao incrementar**, altere [`custom/PWA_VERSION`](../../../custom/PWA_VERSION) e acrescente a entrada correspondente ao [histórico](./README.md#histórico-de-versões) na mesma mudança. Confira uma única linha `MAJOR.MINOR.PATCH`, sem prefixo, sufixo ou zeros à esquerda. Para MAJOR, documente a transição dos clientes antigos, a migração dos dados e como voltar com segurança.
3. **Antes do build**, confira o arquivo no commit aprovado. Compare com a primeira entrada do histórico desse mesmo commit. A versão do Chatwoot vem de `package.json`. Guarde o SHA completo nas evidências externas ao commit.

   ```bash
   # Na cópia limpa do commit aprovado para a imagem
   sha=$(git rev-parse --verify HEAD)
   printf '%s\n' "$sha"
   git show "${sha}:custom/PWA_VERSION"
   git show "${sha}:doc/feature/pwa/README.md" | grep -A 8 '^## Histórico de versões'
   ```

4. **No ensaio e na troca autorizada**, compare `/app/.git_sha` e `/app/custom/PWA_VERSION` nas imagens de Rails e Sidekiq com os valores aprovados. Registre data, ambiente, versão do Chatwoot, versão da PWA, SHA completo, ID da imagem e resultado dos testes. Se algum valor divergir, interrompa a promoção e reconcilie a imagem. O [smoke](#smoke-público) continua obrigatório.
5. **No retorno à imagem anterior**, repita a conferência pelo SHA restaurado e valide a instalação existente. Preserve o histórico. Para commits anteriores à adoção da regra, registre “sem versão própria” e o SHA. Nunca deduza a versão da PWA pelo número do Chatwoot ou dos ícones.

## Publicação

O host do fork usa Docker Compose desde 29/nov/2026. Siga o [procedimento de produção e rollback](../../scripts/production/README.md#migração-do-fork-para-containers), o [Compose do fork](../../../docker-compose.fork-migration.yaml) e o [Dockerfile](../../../docker/Dockerfile). Integração, publicação, migrações, deploy e reinício dependem de autorização para cada ação.

1. Faça a [conferência da versão](#conferência-da-versão) e identifique a imagem anterior. Construa a imagem a partir de `git archive` do commit aprovado, passando o SHA completo em `--build-arg GIT_SHA`. Use a mesma imagem imutável para Rails e Sidekiq.
2. Confira as migrações em uma restauração isolada antes da troca. A de `20261024120000` adiciona `last_synced_at`, `last_push_at`, `last_push_status` e `last_push_error`. A de `20261209160001` adiciona `push_retention_at` e copia `last_push_at` das inscrições browser com estado `accepted` ou `failed` e data conhecida. Confira o histórico de migrações e aplique apenas as pendentes, com backup validado.
3. Preserve o ambiente privado do Compose, VAPID, `DISPLAY_MANIFEST`, os nomes e as [seis URLs de marca](./current-state.md#ícones). O bind mount padrão liga `/root/chatwoot/storage` a `/app/storage`. Confirme o mesmo armazenamento no rollback. Evite sobrescrever URLs antigas de ícones em cache.
4. Na janela autorizada, siga o [procedimento de manutenção](../../scripts/production/README.md#pré-deploy-de-17-dez-2026). Retenha os webhooks, bloqueie escritas, aguarde os jobs ativos e valide o backup final antes das migrações e da troca. Confira o SHA de Rails e Sidekiq, a saúde da API, as filas, a limpeza das inscrições e a revalidação de HTML, manifestos e workers no proxy.
5. Valide o domínio, um avatar antigo e um upload recente. Confirme a ativação do worker em aparelho real. Se necessário, siga o [rollback do ambiente](../../scripts/production/README.md#recuperação-e-rollback), preservando volumes e a imagem anterior.

### Smoke público

Use uma cópia limpa do commit da **imagem em execução**, com os arquivos do release em LF. `bin/fork-pwa-verify` lê `HEAD` com Git e passa o SHA completo, os nomes Se7e e os seis ícones v2 ao smoke. Um commit posterior que só altera documentação já produz divergência de SHA. A partir da raiz do checkout correto, execute a verificação padrão ou informe os parâmetros explicitamente.

```bash
eval "$(rbenv init -)"
bin/fork-pwa-verify https://chat.se7esistemassinop.com.br
```

```bash
eval "$(rbenv init -)"
bin/fork-pwa-smoke https://chat.se7esistemassinop.com.br \
  "$(git rev-parse HEAD)" 'Se7e Sistemas Webchat' 'Se7e Sistemas' \
  /brand-assets/pwa-se7e-v2-192.png \
  /brand-assets/pwa-se7e-v2-512.png \
  /brand-assets/pwa-se7e-v2-192-maskable.png \
  /brand-assets/pwa-se7e-v2-512-maskable.png \
  /brand-assets/pwa-se7e-v2-apple-touch-180.png \
  /brand-assets/pwa-se7e-v2-favicon.ico
```

A verificação compara o `GIT_SHA` do dashboard, o link do manifesto, os metadados (`mobile-web-app-capable`, `apple-mobile-web-app-capable`, `theme-color`, Apple Touch, favicon), igualdade entre os dois manifestos, cache público de cinco minutos, identidade white-label, as quatro entradas de ícone, formato/dimensões e bytes dos seis assets contra o release local. Também falha se `/sw.js` não importar `/notification-worker.js` ou divergir de `public/sw.js`, ou se `/notification-worker.js` não for `no-cache` ou divergir dos bytes do release.

## Teste de entrega no celular

1. Abra a PWA instalada pelo ícone. Confira a conta, o domínio, a permissão e a inscrição. Em Preferências, toque em **Testar notificações neste dispositivo** para validar o envio em primeiro plano.
2. Para os próximos testes, use o diagnóstico de Push do Super Admin em outro dispositivo. Selecione o usuário pelo e-mail exato e somente a inscrição `browser_push` do celular confirmado. Se houver dúvida sobre qual é a inscrição, resolva a identificação antes do envio.
3. Minimize a PWA e bloqueie a tela. Envie um teste identificado e registre se o aviso apareceu antes do desbloqueio. Repita com a PWA removida dos aplicativos recentes e a tela bloqueada. Evite **Forçar parada** e mantenha a sessão autenticada.
4. Registre data, fuso, SHA, plataforma, navegador, estado do aparelho, aceite do serviço e confirmação do usuário em campos separados. Omita e-mails, tokens, endpoints e conteúdo das conversas. Se o aviso faltar, siga o [diagnóstico de exibição](./implementation-decision-tree.md#entrega-e-banner).
5. Valide também um evento real controlado com Push habilitado na conta. Confira a conversa de destino e a leitura. O teste de dispositivo usa um aviso sintético e independe da seleção dos eventos.

## Homologação manual obrigatória

A matriz abaixo se aplica à PWA. O teste do aplicativo nativo está fora do escopo. As [confirmações de 17/dez](./README.md#entrega-observada-em-android) são da 4.20.2. Separe as evidências por SHA.

- **Atualização sem reinstalar.** Em Android e iOS, comece com a versão anterior instalada. Registre a escolha de Push e os eventos por conta. Atualize na mesma origem, preserve o `id` e o escopo, reabra pelo ícone e confira o worker ativo. Valide a entrega no perfil inscrito sem duplicar inscrições. Em outro perfil, confirme que a recusa explícita continua valendo. Não limpe os dados do site para fazer o teste passar.
- Android Chrome/PWA em primeiro plano, segundo plano e encerrada; tela desbloqueada e bloqueada; categorias de notificação diferentes.
- iOS/iPadOS 16.4+ instalado pelo Safari, aberto pelo ícone, fechado e com tela bloqueada; Banners, Foco e Resumo Agendado.
- iOS no Safari ou navegador embutido, confirmando instrução em vez de falso sucesso.
- Desktop, diagnóstico do Super Admin e notificação real de mensagem.
- Clique focando a PWA existente e abrindo a conversa certa; ações **Abrir conversa** e **Marcar como lida**; múltiplas abas.
- Suspender e retomar: reconexão do Action Cable, sincronização das mensagens e atualização da permissão alterada no sistema.
- Logout com Push ativo: o dispositivo não recebe mais notificações do usuário anterior. Troca de conta.
- **Reinstalação:** com Push funcionando, (a) sair, entrar de novo e conferir que o dispositivo volta a receber e que a chave de opt-out não foi gravada; (b) desinstalar a PWA sem sair, reinstalar e conferir; (c) desinstalar marcando e sem marcar a limpeza de dados do site (Chrome desktop/Android); (d) iOS: apagar o ícone, reinstalar pelo Safari e autorizar de novo; (e) usuário afetado pela versão anterior (chave antiga `false`, permissão ainda concedida) vê o convite de recuperação uma única vez, e **Agora não** não grava preferência. Em cada caso, usar **Testar neste dispositivo** e uma mensagem real. O Playwright `pwa-push.spec.ts` cobre ativar, sair e reinscrever com permissão, inscrição e API de cadastro simuladas; a entrega real ao aparelho continua manual.
- Chrome Android com manifesto/ícones válidos, mas sem `beforeinstallprompt`: mensagem de indisponibilidade, sem falso erro.
- Iniciar teste sem permissão, reabrir a PWA dentro de dez minutos na mesma conta e confirmar envio único. Repetir com conexão interrompida, cancelamento em outra janela, pedido expirado e outra conta. Verificar o aviso de zero eventos.
- Abrir avisos de contas diferentes com a sessão expirada. Confirmar que o login do destinatário retoma o último toque permitido. Verificar que a ação de leitura expirada não gera escrita e que um recibo encerra o aviso correspondente sem afetar os demais.
- Teclado, foco e leitor de tela nos diálogos e cartões; rolagem em telas pequenas.
- Na PWA instalada em um celular, abra o teclado no primeiro toque em Responder e em Nota privada. Confira se o editor e Enviar ficam acima do teclado sem arrastar a página. Repita no fim da conversa e durante a leitura do histórico. Verifique se os atalhos voltam ao fechar o teclado. O Playwright simula a área visível e o deslocamento da tela. A animação do teclado do sistema requer conferência no aparelho.

Atalhos antigos podem precisar ser removidos e instalados de novo. No Chrome Android, confirme também que o site não está instalado e que houve interação com a origem.

## Condição para encerrar o rollout

Registre as versões do Chatwoot e da PWA, o SHA da imagem, o smoke público, os resultados das suítes e as evidências em Android e iOS para o mesmo release. Até a conclusão dessas etapas, mantenha as [pendências](./improvements-backlog.md) abertas. O aceite do provedor e o retorno HTTP do painel não demonstram a exibição do banner.
