# PWA — estado atual e arquitetura

Revisão de 17/dez/2026 para o Chatwoot 4.21.0 (`upstream/develop` em `6c6f47b47`). Para as evidências de publicação, consulte o [README](./README.md#estado).

## Identificação da versão

O Vite incorpora [`custom/PWA_VERSION`](../../../custom/PWA_VERSION) ao painel durante o build. A partir da 1.2.0, a PWA instalada mostra a versão em uso e o SHA abreviado, quando disponível, em **Preferências → Notificações**. O número consultado no servidor aparece separadamente. O [histórico](./README.md#histórico-de-versões) registra as mudanças.

O painel autenticado e visível consulta `GET /pwa-version` ao iniciar, retomar, recuperar a conexão e a cada 15 minutos. A rota pública retorna apenas a versão da imagem, sem cache nem credenciais. A consulta expira em 10 segundos. Em caso de falha, é possível tentar novamente nas preferências. O navegador comum não exibe o aviso.

**Agora não** adia a versão por quatro horas na sessão atual. A pessoa ainda pode atualizar nas preferências. **Atualizar agora** consulta novamente o servidor e só recarrega a página se a versão continuar disponível e o trabalho estiver protegido. A PWA mantém o endereço atual. Não há recarga automática. Uma versão anterior à 1.2.0 precisa ser recarregada uma vez após o deploy inicial.

O manifesto mantém `id: "/"`. O navegador verifica o worker registrado em `/sw.js` com `updateViaCache: 'none'`. Mudar só o número no arquivo não ativa um novo worker. O aviso não limpa dados, não altera a inscrição Web Push e não força a ativação do worker em outras janelas.

## Manifesto e HTML

| Peça | Comportamento |
|------|---------------|
| Manifesto | `Custom::WebAppManifestsController` (público) e `Custom::WebAppManifestBuilder`; `application/manifest+json`, cache público de cinco minutos |
| URLs | `/manifest.webmanifest` é canônica; `/manifest.json` entrega o mesmo conteúdo. Não existe arquivo estático concorrente |
| Identidade | `id`, `start_url` e `scope` em `/`; `name` de `INSTALLATION_NAME`; `short_name` de `BRAND_NAME` (com fallback para o nome) |
| Instalação | `display: standalone`, `prefer_related_applications: false`, tema e fundo `#2781F6` |
| HTML | `vueapp.html.erb` declara manifesto, `theme-color`, Apple Touch, favicon e os dois metadados de web app independentemente de `DISPLAY_MANIFEST` |
| Service worker | `public/sw.js` importa `/notification-worker.js`, servido por `Custom::NotificationWorkersController` com `Cache-Control: no-cache` |

Não há cache offline, polling em segundo plano nem tentativa de manter o WebSocket ativo durante a suspensão.

### Ícones

| Configuração (Super Admin → Custom Branding) | Uso | Valor esperado por `bin/fork-pwa-verify` |
|---|---|---|
| `PWA_ICON_192_URL` | Manifesto, `any` 192 | `/brand-assets/pwa-se7e-v2-192.png` |
| `PWA_ICON_URL` | Manifesto, `any` 512; ícone do Push | `/brand-assets/pwa-se7e-v2-512.png` |
| `PWA_ICON_192_MASKABLE_URL` | Manifesto, `maskable` 192 | `/brand-assets/pwa-se7e-v2-192-maskable.png` |
| `PWA_ICON_MASKABLE_URL` | Manifesto, `maskable` 512 | `/brand-assets/pwa-se7e-v2-512-maskable.png` |
| `PWA_APPLE_TOUCH_ICON_URL` | `apple-touch-icon` 180×180 | `/brand-assets/pwa-se7e-v2-apple-touch-180.png` |
| `PWA_FAVICON_URL` | `rel="icon"` do HTML | `/brand-assets/pwa-se7e-v2-favicon.ico` |

Os padrões de `PWA_ICON_192_URL`/`PWA_ICON_URL` (`/android-icon-192x192.png`, `/favicon-512x512.png`) existem em `public/`. As quatro configurações opcionais vêm vazias. Sem os ícones maskable, o manifesto mantém uma entrada `any maskable` por tamanho; com eles, declara `any` e `maskable` separados.

Os maskables foram derivados dos ícones regulares: símbolo reduzido a 80% sobre o fundo `#006B98`, com os pixels claros dentro do círculo central de raio igual a 40% da largura (coberto por teste pixel a pixel). Os arquivos v2 usam URLs novas e não sobrescrevem as antigas, que podem estar em cache por cerca de um ano. O `public/apple-touch-icon.png` raiz, antes vazio, foi preenchido.

## Instalação

- **Chromium:** `usePwaInstallation` guarda `beforeinstallprompt` sem abrir UI. O botão **Instalar** só aparece com um prompt utilizável e chama `prompt()` por clique; cada evento é consumido uma única vez e eventos novos são preservados. O HTML do painel captura o evento mesmo antes de o Vue montar. `appinstalled` confirma a instalação naquela aba. Se o navegador voltar a oferecer a instalação, o novo evento permite reinstalar. Uma janela em modo standalone continua ocultando o botão.
- **iOS/iPadOS:** não há o evento; a interface ensina Safari → Compartilhar → Adicionar à Tela de Início (incluindo **Abrir como App**, quando disponível). O HTML anuncia um único Apple Touch Icon, inclusive com os metadados padrão habilitados. As instruções de instalação manual ficam disponíveis mesmo se a verificação dos ícones do manifesto falhar. Push fica desabilitado até abrir pelo ícone.
- **Navegadores integrados conhecidos** (Facebook, Instagram, Line, WebView): oferecem cópia do endereço da origem, sem parâmetros privados.
- **Validação do manifesto:** ao exibir o cartão de instalação no navegador, o painel verifica o manifesto e os PNGs 192/512 da mesma origem, com um `AbortController` de dez segundos para toda a operação. JSON/campos inválidos ou ícones ausentes são erros de configuração; rede, HTTP 5xx e timeout têm mensagens próprias e não são tratados como configuração inválida. **Verificar novamente** exige clique; não há polling.
- **Promoção mobile:** `PwaMobileInstallPromotion` exige autenticação, conta carregada/ativa, Android/iOS e ausência de standalone/instalação confirmada. A dispensa fica em `chatwoot:install-promotion:v1:<user_id>`, separada do convite Push e do opt-out. Armazenamento indisponível suprime a promoção; as preferências continuam acessíveis. Desktop recebe a mesma ajuda nas preferências.

## Push por dispositivo

- **Opt-in por usuário:** `chatwoot:push-enabled:v1:<uid>` guarda a escolha de quem está na sessão (`uid` do cookie `cw_d_session_info`, só neste aparelho). Sem `uid` legível, não há preferência. A chave antiga `chatwoot_push_enabled=true` ainda conta como opt-in; o `false` antigo é ignorado, porque misturava logout com recusa. Gravações novas usam só a chave por usuário. No carregamento, uma inscrição optada que sumiu é recriada e sincronizada. Operações são serializadas.
- **Rotação VAPID:** com chave nova, a inscrição antiga é removida remotamente (quando possível), cancelada localmente e recriada. A chave pública usada fica em `chatwoot:push-vapid:v1`. Se o navegador não expõe `applicationServerKey`, a inscrição é mantida quando não há registro ou quando o registro coincide; só uma chave gravada diferente força a recriação.
- **Worker correto:** o registro de `/sw.js` (com `updateViaCache: 'none'`) precisa estar ativo antes de `subscribe()`, com limite de dez segundos; `navigator.serviceWorker.ready` de outro escopo não basta.
- **Sessão e logout:** `pushSession` invalida a geração ao iniciar logout e cancela requisições; cada etapa assíncrona confere a sessão antes de inscrever, sincronizar, gravar opt-in ou publicar estado. A limpeza tenta remoção local e remota em paralelo, sem registrar worker novo, limitada a dez segundos; falhas não bloqueiam o logout nem expõem o endpoint. O logout preserva a preferência de Push. Só **desativar neste dispositivo** grava `false` na chave do usuário atual. Depois de sair e entrar de novo, a inscrição é recriada se essa chave (ou o `true` antigo) estiver presente.
- **Retomada:** ao voltar ao primeiro plano ou recuperar a conexão com o painel visível, `pushResume` revalida permissão e inscrição. Se a inscrição falhar durante a liberação da permissão, a próxima sincronização na mesma sessão pode completar a recuperação. A recuperação automática de uma permissão antes bloqueada exige que as duas observações sejam da mesma sessão.
- **Estado compartilhado:** `usePushDevice` concentra **Verificando / Ativando / Testando / Desativando** entre convite, preferências e diagnóstico. `getPushEnvironment` mantém o contrato `unsupported` e acrescenta `reason` (contexto inseguro, APIs ausentes, VAPID ausente).
- **Preferências por conta:** consultadas por conta, com erro/retry e gravação bloqueada até o sucesso. Dispositivo inscrito, consulta bem-sucedida e zero eventos Push geram um aviso com link para a seção de eventos; os eventos nunca são marcados automaticamente. **Escolher eventos** leva o foco à seleção. No celular, tocar no rótulo aciona a caixa da própria linha. Uma permissão de pop-up recusada mantém a opção desmarcada.

### Convite e ajuda de permissão

`usePwaPushInvitation` abre um convite na primeira abertura autenticada da PWA instalada (standalone, conta ativa, ambiente suportado), depois do onboarding, da consulta da inscrição e de outros diálogos. Oferece **Permitir notificações**, **Ativar neste dispositivo** ou **Como liberar notificações**, conforme a permissão real.

- A solicitação nativa só ocorre após clique. **Agora não**, Escape e fechamento externo não alteram preferências nem criam inscrição.
- `chatwoot:push-invitation:v1:<user_id>` guarda só a apresentação local; não vai ao servidor, não contém credenciais e não altera o opt-out. Limpar o armazenamento pode reapresentar o convite; armazenamento indisponível suprime o convite.
- Opt-out explícito na chave do usuário atual, ou inscrição ativa, suprimem o convite. O `false` antigo não suprime. Permissão negada mostra ajuda Chrome/Edge, Android, iOS/PWA ou genérica; o app não consegue desbloqueá-la.
- **Recuperação única:** na PWA, com conta ativa, permissão `granted`, status `unsubscribed`, chave antiga `false`, chave nova ausente e `chatwoot:push-recovery:v1:<user_id>` ainda vazio, o mesmo diálogo mostra `PUSH_RECOVERY_DESCRIPTION` (en/pt_BR). A chave de recuperação é gravada antes de abrir. **Agora não** não muda preferências. Ativar grava a chave nova `true`. Depois que a recuperação é apresentada, o convite comum também fica suprimido para esse usuário no aparelho.
- O painel observa as mudanças de permissão quando o navegador oferece essa API. Foco, visibilidade e **Já liberei, verificar novamente** também reavaliam a permissão. Bloqueado → concedido pode concluir a inscrição, respeitando opt-out. Permissão concedida só para Pop-up não cria inscrição Push.

### Teste neste dispositivo

O botão **Testar notificações neste dispositivo** fica nas preferências mesmo antes da ativação. Se a permissão estiver pendente, ele abre um diálogo com **Permitir notificações**. Esse toque abre o pedido nativo. Se a permissão estiver bloqueada, o diálogo mostra as instruções do aparelho e permite verificar novamente.

No Edge para computador, o cliente também pode copiar o endereço das configurações de notificações para uma nova aba do mesmo perfil. No iPhone, abre Ajustes → Notificações e volta pelo ícone do app.

Com o diálogo aberto, a volta ao app ou a confirmação no pedido nativo retoma o teste solicitado assim que a permissão e a inscrição forem confirmadas. O pedido pendente salvo expira em dez minutos. Na PWA instalada, reabrir o painel na mesma conta e sessão retoma o teste mesmo se o sistema tiver encerrado a janela. Em uma aba comum, a retomada ocorre na mesma aba e página de preferências. Cada conta pode ter seu próprio pedido pendente na PWA instalada. Fechar o diálogo cancela a retomada daquele pedido, inclusive em outra janela que esteja aguardando a mesma permissão.

O helper `pendingPushTest.js` vincula o teste pendente ao `uid` e ao `client` da sessão. Na PWA instalada usa `localStorage` por conta e na aba comum usa `sessionStorage` com o caminho das preferências. O logout limpa os pedidos pendentes. Sem armazenamento, o diálogo ainda funciona em memória. O envio imediato pode ocorrer sem `request_id`. A recuperação de um resultado no servidor depende de reutilizar o mesmo identificador.

`usePushDevice.test`/`inspect` revalidam ambiente, permissão e opt-out antes e depois de cada espera, confirmam a inscrição pelo helper e enviam usando esse endpoint. `PushDeviceDiagnostics` mostra:

| Resultado | Comportamento |
|---|---|
| Aceito | Pergunta **Recebi / Não recebi / Recebi som ou aviso, mas não apareceu banner** |
| **Não recebi** | Revalida permissão e inscrição e procura o identificador deste teste nas notificações ativas do app. Distingue aviso listado, aviso genérico após falha de exibição, aviso ausente e consulta indisponível. **Verificar este mesmo teste** repete a consulta local sem reenviar |
| **Som sem banner** | Revalida sem enviar; orienta categoria Android ou Banners/Foco/Resumo Agendado no iOS |
| Permissão negada, iOS fora da PWA, opt-out, inscrição não confirmada | Não envia; abre a ajuda correspondente |
| HTTP 401/403 · 404 · 409 · 422 · 429 · 502 · rede · timeout | Mensagens próprias (`pushDiagnostic`): sessão/autorização · reativar o dispositivo · teste em processamento · cadastro · aguardar · provedor · conexão. Falhas de transporte não são atribuídas à permissão |

Fechar o diálogo invalida a apresentação pendente: uma resposta tardia não o reabre. Um teste já aceito pelo provedor ainda pode chegar ao aparelho. Não há telemetria de confirmação de banner.

## Worker de notificação

`notificationWorker.js` (em `custom/`, sem credenciais nem chamadas autenticadas):

- **Payload:** JSON inválido ou sem título gera um aviso genérico sem conteúdo, em vez de Push silencioso (o WebKit exige apresentação visível e pode revogar a inscrição). Se a apresentação normal falha, tenta uma mínima (`display_failed`). O texto genérico é localizado no próprio worker, que não tem i18n: português se `navigator.language` começa com `pt`, inglês nos demais casos.
- **Navegação:** URLs externas ou inválidas viram a raiz da própria origem. O worker consulta a rota atual das janelas do painel. Se a conversa já estiver aberta para o destinatário, traz essa janela para o primeiro plano e preserva o rascunho. Para uma conversa, reutiliza uma janela da conta de destino ou da entrada do painel, conferindo o destinatário dos avisos identificados. Se as janelas pertencerem a outras contas ou não responderem, solicita a abertura da conversa em outra janela. Toques consecutivos abrem as conversas na ordem em que chegaram. A cada toque, o worker consulta novamente as janelas para localizar a conta e a conversa do aviso. O aviso genérico de falha de exibição preserva o destino quando os IDs e a URL da notificação conferem. Com a sessão expirada, cada aba aberta pelo toque guarda o vínculo antes da validação do cookie. Após o login em uma dessas abas, o painel retoma uma única vez a conversa do último toque daquele destinatário, inclusive quando as contas têm conversas com o mesmo número. O destino vale por dez minutos e exige que o usuário autenticado ainda tenha acesso à conta ativa. Uma resposta 401 atrasada em outra aba preserva a sessão recém-iniciada. Um login comum em outra aba segue para o painel. Se o armazenamento compartilhado estiver indisponível, o login também segue para o painel.
- **Ações:** **Abrir conversa** e **Marcar como lida** só aparecem em avisos reais (usuário, conta e notificação válidos, e URL da mesma conta), limitadas a `Notification.maxActions`. **Marcar como lida** cria uma intenção de uso único em memória, válida por 60 segundos. O evento do clique mantém o worker ativo enquanto o painel abre e consome a intenção. Uma janela de outra conta não consome a intenção. O frontend aguarda a sessão, consome a intenção com `postMessage` e confere o destinatário e a conta antes de chamar `POST /api/v1/accounts/:account_id/notification_actions/:notification_id/read`. O servidor restringe a consulta ao usuário atual e à conta, valida o acesso à notificação e à conversa e grava a leitura sob bloqueio. Sem login ou após expirar/reiniciar o worker, não há escrita. O painel processa cada intenção de leitura uma vez. Enquanto uma leitura está em andamento, o worker procura outra janela para o próximo toque. A ação abre a caixa de entrada para não marcar outras notificações via last-seen da conversa.
- **Leituras:** mensagens `notifications-read` fecham avisos exibidos ou ainda pendentes que correspondam ao recibo. A ação **Marcar como lida** atualiza o item carregado e o contador, preservando os filtros e a página da lista. Na leitura em lote, o painel aplica o recibo aos itens ainda não lidos da conta até o limite informado pelo servidor e consulta uma vez os avisos já exibidos. Cópias ainda em exibição também são fechadas se a leitura chegar antes de aparecerem, inclusive quando o aviso alternativo é exibido sem tag.

## Backend

### Canal usado pela Se7e

A PWA registra `browser_push` com as chaves do navegador. Rails e Sidekiq usam o par `VAPID_KEYS` da instalação. O Chrome pode fornecer um endpoint em `fcm.googleapis.com` para **Web Push**. Esse endereço é válido mesmo com `FIREBASE_PROJECT_ID` e `FIREBASE_CREDENTIALS` vazios. Classifique pelo tipo de inscrição, pois o domínio sozinho não identifica um aplicativo nativo.

O fork mantém suporte a `fcm` por compatibilidade. Com os dois campos vazios, `ENABLE_PUSH_RELAY_SERVER=true` permite encaminhar notificações de inscrições nativas ao Chatwoot Hub. Com `false`, esse caminho fica desativado. O Web Push continua independente do relay. Preserve o par VAPID em qualquer troca de imagem ou ajuste do relay. Veja o [registro operacional](../../scripts/production/README.md#pré-deploy-de-17-dez-2026).

### Cadastro e entrega de notificações

A versão 4.21.0 exige HTTPS e aceita apenas `fcm.googleapis.com`, `jmt17.google.com` e subdomínios de `push.services.mozilla.com`, `notify.windows.com` e `push.apple.com`. O validador do fork consulta `NotificationSubscription#supported_browser_push_endpoint?` antes de cadastrar ou renovar uma inscrição. Um provedor recusado gera HTTP 422 sem trocar o titular nem avançar `last_synced_at`.

O diagnóstico ignora uma inscrição antiga de provedor não aceito e retorna HTTP 502 com `accepted: false`. O envio normal descarta essa inscrição somente se o registro ainda corresponde à versão consultada. Nenhum desses caminhos faz uma chamada ao provedor recusado.

- **Cadastro (`POST /api/v1/notification_subscriptions`)**: aceita `browser_push`, `fcm` e, na edição Enterprise, `apns_voip`. Para o navegador, valida endpoint HTTPS absoluto com host, sem credenciais ou fragmento, chave P-256 não comprimida (ponto válido de 65 bytes) e segredo de 16 bytes; Base64 e Base64URL aceitos. O cadastro VoIP exige `device_id` e `push_token` válidos e permite renovar o token no mesmo aparelho. Uma inscrição de navegador ou VoIP com dados inválidos recebe `422` antes da gravação.
- **Exclusão (`DELETE`)**: aceita um `endpoint` ou um `push_token` do usuário atual. O endpoint remove a inscrição do PWA. No Enterprise, o token FCM ou VoIP remove o par de inscrições nativas daquele aparelho.
- **Teste (`POST /api/v1/notification_subscriptions/test`)** exige um endpoint válido do usuário autenticado. Aceita `request_id` opcional em formato UUID hexadecimal minúsculo. Entrada inválida retorna `422` e inscrição ausente retorna `404`. O teste não cria uma notificação da conta.
- **Repetição do teste** com identificador usa `browser-push-test-request:<user_id>:<request_id>` no Redis. O servidor reserva a chave antes do envio. Durante o processamento, uma repetição recebe `409`. Depois, devolve a resposta gravada por uma hora, sem reenviar. O aceite retorna `200` com `test_tag` e uma tentativa sem sucesso retorna `502`. A confirmação visual do usuário fica no cliente.
- **Limite por usuário** de três tentativas por janela fixa. O primeiro incremento de `browser-push-test:<user_id>` define expiração de 60 segundos. Os seguintes não prolongam o prazo. Acima de três, o servidor responde `429`. Uma resposta já em cache é consultada antes do contador.
- **Envio:** `Custom::Notification::DeliveryAccess` revalida vínculo com conta ativa, `NotificationPolicy#access?` e `ConversationPolicy#show?`; preferência ausente ou desativada descarta o envio antes de compor conteúdo. O payload preserva título, corpo, ícone, tag, URL, IDs de usuário/conta/notificação e rótulos das ações, com TTL de 24 horas e urgência alta. O serviço real e o diagnóstico usam o mesmo JSON, limitado a 3.900 bytes: só título (até 120 caracteres) e corpo são reduzidos, em UTF-8; metadados excessivos falham explicitamente.
- **Falhas do provedor:** a resposta de inscrição inválida ou expirada remove o cadastro apenas se ele ainda corresponde ao envio. Se o aparelho já sincronizou de novo, trocou as chaves ou mudou de usuário, a resposta anterior preserva o cadastro e seu diagnóstico; falha de autenticação (VAPID) **não** remove a inscrição; limite de taxa, rede e demais erros são registrados. Os logs trazem provedor classificado, HTTP/motivo de uma lista permitida e IDs, sem e-mail, conteúdo, tokens nem endpoint completo.
- **Estado da inscrição:** `notification_subscriptions` registra `last_synced_at` (o aparelho confirmou o cadastro), `last_push_at`, `last_push_status` (`accepted`, `failed`, `expired`) e `last_push_error` (classe, HTTP e motivo já classificado). `PushDeliveryRecorder` bloqueia a linha e compara usuário, identificador, atributos e `last_synced_at` com o cadastro usado no envio. O builder avança a sincronização em pelo menos um microssegundo nas renovações. Assim uma resposta antiga não sobrescreve o diagnóstico de uma nova inscrição.
- **Limpeza:** `Custom::Notification::PruneStaleSubscriptionsJob`, diário às 03h15 no fuso do agendador, fila `housekeeping`, remove `browser_push` quando `COALESCE(last_synced_at, created_at)` tem mais de 60 dias e não houve envio `accepted` nesse período. Um envio aceito pelo provedor atualiza `push_retention_at`. Uma falha posterior atualiza o diagnóstico e preserva essa data. Para inscrições anteriores à migração, a última tentativa com falha recebe o mesmo prazo uma única vez, contado da tentativa, pois o histórico anterior se perdeu. A exclusão de cada lote revalida as datas para preservar inscrições renovadas durante a limpeza. FCM não entra. O log traz só a contagem. No próximo uso, o painel pode recadastrar o aparelho com preferência local `true`, permissão concedida e ambiente compatível.
- **Super Admin:** a tabela de dispositivos mostra provedor, última sincronização e último envio (status, hora, erro resumido).
- **Regra de time sem agente:** evento **Uma conversa foi atribuída ao seu time e está sem agente atribuído**, com seleção Push independente por conta e desmarcada por padrão. Reutiliza inscrição, worker e payload; não altera instalação. Semântica e proteções de idempotência: [Pop-up — estado atual](../popup-notifications/current-state.md).

### Compatibilidade com outros canais

Os jobs de Push e remoção de duplicatas recebem o ID da notificação. `ResolveJobRecord` também aceita o objeto antigo e encerra o processamento se o ID já não existir. Credenciais Firebase inválidas no envio nativo são registradas sem expor o segredo, preservando a inscrição e a entrega aos demais dispositivos. O Web Push do painel usa VAPID. A exclusão por token nativo permanece isolada das inscrições de navegador.

## Extensão do fork

Os módulos em `custom/` estendem as classes Rails por `prepend_mod_with` e o painel carrega componentes pelo alias `customDashboard`. Consulte o [inventário de preservação](./implementation-plan.md#preservação-na-sincronização) para localizar os arquivos do fork, as integrações no código compartilhado e os testes de regressão.

## Comportamento por plataforma

| Plataforma | Instalação | Push |
|---|---|---|
| Chromium desktop/Android | Botão **Instalar** com o evento; senão, menu do navegador | Verificar a inscrição retornada pelo worker no perfil usado pela aba ou PWA |
| iOS/iPadOS 16.4+ | Safari → Compartilhar → Adicionar à Tela de Início | Somente após abrir pelo ícone (standalone) |
| Navegador integrado | Copiar endereço e abrir no Chrome/Safari | Instalar pelo Chrome/Safari antes de ativar |
