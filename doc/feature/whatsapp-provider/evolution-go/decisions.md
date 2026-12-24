# Decisões fechadas — Provider Evolution Go

Decisões de implementação registradas para evitar retrabalho. **Status:** aprovado para implementação (jun/2026). Confirmar payloads no E2E com instância do operador ([validation-checklist.md](./validation-checklist.md)).

---

## 1. Rota webhook

| Decisão | Valor |
|---------|-------|
| **Rota** | `POST /webhooks/evolution_go/:instance_name` |
| **Controller** | `Custom::Webhooks::EvolutionGoController` |
| **Job** | `Webhooks::WhatsappEventsJob` (prepend) |

**Motivo:** distinto de `/webhooks/evolution/:instance_name` (Evolution API Node) — evita colisão se operador rodar ambos.

**URL registrada no connect:**

```
https://{FRONTEND_URL}/webhooks/evolution_go/{instance_name}
```

Configurar em `ConnectionService#connect` via body `webhookUrl` — **não** existe `POST /webhook/set`.

---

## 2. Autenticação do webhook

| Decisão | Valor |
|---------|-------|
| **Método primário** | Query `?token=` com secret gerado no create do inbox |
| **Método secundário** | Header `Authorization: Bearer {webhook_token}` — implementado em `EvolutionGoController` |
| **Envelope `apikey`** | **Não disponível** no body Go — diferente da Evolution API |

```ruby
# EvolutionGoController#authenticate_webhook!
def authenticate_webhook!
  channel = find_channel_by_instance_name(params[:instance_name])
  return head :not_found unless channel

  secret = channel.provider_config['webhook_token'].to_s.strip
  query_token = params[:token].to_s.strip
  bearer = request.headers['Authorization'].to_s.remove(/^Bearer /i).strip
  provided = query_token.presence || bearer

  return head :unauthorized unless secret.present? &&
    provided.present? && ActiveSupport::SecurityUtils.secure_compare(provided, secret)

  @channel = channel
end
```

Registrar URL completa: `#{FRONTEND_URL}/webhooks/evolution_go/#{name}?token=#{webhook_token}`

---

## 3. Resolução do channel no job

| Decisão | Valor |
|---------|-------|
| **Lookup** | `provider = 'evolution_go'` e `provider_config->>'instance_name' = :instance_name` |
| **Regra** | **1 instância Go = 1 inbox** |

Índice recomendado (migration fork):

```ruby
add_index :channel_whatsapp, "(provider_config->>'instance_name')",
          unique: true,
          where: "provider = 'evolution_go'",
          name: 'index_channel_whatsapp_evolution_go_instance_name'
```

`phone_number` obrigatório após `GET /instance/status` → `data.myJid`.

---

## 4. Autenticação REST — duas chaves

| Decisão | Valor |
|---------|-------|
| **`global_api_key`** | Operações admin: create, list, delete |
| **`instance_token`** | Connect, QR, status, send |
| **Wizard** | Operador informa `base_url` + `global_api_key`; após create, persiste `instance_token` |

Alternativa: operador cria instância no painel Go e cola `instance_token` no wizard (modo "instância existente").

---

## 5. Formato `sendText` — path e body

| Decisão | Valor |
|---------|-------|
| **Path** | `POST /send/text` — confirmado OpenAPI oficial |
| **Body** | `{ "number": "...", "text": "..." }` |
| **Header** | `apikey: instance_token` |
| **Quoted** | `{ quoted: { messageId, participant } }` — schema Go, não Baileys `quoted.key` |

Doc: [send-a-text-message](https://docs.evolutionfoundation.com.br/evolution-go/send-a-text-message)

---

## 6. `source_id` outbound

| Decisão | Valor |
|---------|-------|
| **Campo primário** | `response.dig('data', 'Info', 'ID')` — struct whatsmeow PascalCase |
| **Fallback** | `response.dig('data', 'messageId')` se presente |
| **Não usar** | `key.id` (formato Baileys/Evolution API Node) |
| **Claim** | `OutboundSourceClaim` grava o `source_id` na resposta do provedor. `OutboundSync` coordena a gravação com os ecos que chegam antes da resposta (§28). |

---

## 7. Echo `fromMe` / `SEND_MESSAGE`

| Decisão | Valor |
|---------|-------|
| **Default** | `ignore_from_me_echo: true` — drop echo events |
| **Opt-in** | When `false`, `SEND_MESSAGE` and `MESSAGE` with `fromMe: true` → `PhoneOutgoingSyncService` (outgoing, `phone_sent: true` + `external_echo: true` for native-app UI) |
| **Corrida com o agente** | Durante o envio, o eco aguarda nova tentativa. Sem envio ativo, `InflightAgentMessage` ainda pode associar uma única mensagem pendente sem `source_id`, com texto compatível, na janela de dois minutos. |
| **Contact** | `PeerContactInboxResolver` reuses existing conversations |

---

## 8. Janela 24h e templates

| Decisão | Valor |
|---------|-------|
| **Janela** | `MessageWindowService` prepend → `nil` para `evolution_go` |
| **Templates** | `send_templates_as_text: true` — viram `send_text` |
| **UI** | Ocultar features cloud-only |

Reusar prepend da Fase 0 com capability `unlimited_session: true`.

---

## 9. Grupos WhatsApp

| Decisão | Valor |
|---------|-------|
| **Default** | `ignore_groups: true` (nil/ausente = ignorar — predicado `!= false` no job, normalizer, phone sync, subscribe, import) |
| **Opt-in** | `ignore_groups: false`: conversa única por JID `@g.us`; nome via `POST /group/info`; participante em `evolution_go_participant_*` |
| **Subscribe** | Categoria `GROUP` → eventos `GroupInfo` / `JoinedGroup` (`data.JID`); job aceita `GROUP` / `GROUP_INFO` / `JOINED_GROUP`. `GROUP` entra em `MANAGED_EVENTS`: ao voltar `ignore_groups` para `true`, o sync **remove** `GROUP` e preserva eventos extras que o operador cadastrou |
| **Metadata** | Inline `warm_cache_from_name!` (`JoinedGroup.GroupName.Name` / `GroupInfo.Name.Name`) + `schedule_metadata_fetch!` (Redis NX, 5 min). API warm força refresh de avatar |
| **Naming** | Contato só sobrescreve com nome `*(GROUP)`; nunca seed com pushName do membro (fallback = prefixo do JID) |
| **Automação** | `Custom::AutomationRuleListener` + `AutomationEventDispatcher` ignoram `source_id` `@g.us` |
| **Auto-assignment** | `Custom::Conversation#should_run_auto_assignment?` + `AssignmentService#assignable?` ignoram `@g.us` |
| **Sync contact** | Menu: grupo → `GroupMetadataFetchJob`; 1:1 → `ContactEnrichmentJob` (`force: true`) |
| **UI** | Bubble: `useGroupMessageSender` (`evolution_go_participant_push_name`, fallback dígitos do JID) |
| **Reuso** | `GroupContactService`, `GroupParticipantService`, `GroupMetadataService` (Go vs Node subject) |
| **Fixtures** | `message_inbound_group*.json`, `webhook_group_info.json`, `webhook_joined_group.json` |

---

## 10. Provider key separado

| Decisão | Valor |
|---------|-------|
| **Key** | `evolution_go` — **não** `evolution` |
| **Motivo** | Contratos REST, eventos e auth incompatíveis — ver [differences-from-evolution-api.md](./differences-from-evolution-api.md) |

---

## 11. Reuso de código Evolution API

| Decisão | Valor |
|---------|-------|
| **ApiClient** | Classe nova `EvolutionGo::ApiClient` |
| **Normalizer** | Classe nova — mapear `MESSAGE` não `MESSAGES_UPSERT` |
| **Infra Fase 0** | Compartilhar registry + prepends |
| **Wizard Vue** | Componente `EvolutionGo.vue` + composables dedicados (`useEvolutionGoQrSession`, health, import) — `useGatewayWhatsappWizard` compartilhado **não** foi extraído; ver [frontend-wizard-spec.md](./frontend-wizard-spec.md) e [coordination-with-evolution-api.md](./coordination-with-evolution-api.md) |

---

## 12. Mutex e batch no job

Evolution Go envia **um evento por POST** (não batch `data[]` como Evolution API em alguns casos).

Prepend deve expor `contact_sender_id` compatível com payload **já normalizado**.

---

## 13. QR e ActionCable

| Decisão | Valor |
|---------|-------|
| **Canal** | `evolution_go:connection:{inbox_id}` |
| **Eventos** | `qrcode`, `connection` |
| **Fallback** | Polling `GET /instance/qr` + `GET /instance/status` a cada 3s |

---

## 14. Segredos no `provider_config`

| Campo | Tratamento |
|-------|------------|
| `global_api_key` | Write-only; GET masked |
| `instance_token` | Write-only; GET masked |
| `webhook_token` | Gerado no create; nunca expor em logs. A URL do health inclui o token para o operador. `instance_info` e logs do diagnóstico removem token, apikey e password |
| `proxy_password` | Write-only |

---

## 15. Licença Evolution Go

| Decisão | Valor |
|---------|-------|
| **Escopo fork** | Documentar pré-requisito; operador ativa licença no servidor Go |
| **Código Chatwoot** | Não implementar fluxo de licença — fora do escopo |

---

## 16. Defaults das regras (fork)

| Campo | Default |
|-------|---------|
| `sign_msg` | `false` |
| `ignore_groups` | `true` |
| Reabrir conversa | `inbox.lock_to_single_conversation: true` |
| `merge_brazil_contacts` | `true` |
| `send_templates_as_text` | `true` |

Detalhe: [business-rules-adaptation.md](./business-rules-adaptation.md)

---

## 17. Inbound `source_id`

| Decisão | Valor |
|---------|-------|
| **Campo primário** | `data.key.id` no webhook `MESSAGE` |
| **Outbound (envio)** | `data.Info.ID` — ver §6 |
| **Validação** | Confirmar ambos no E2E — são campos distintos |

---

## 18. Evento inbound canônico

| Decisão | Valor |
|---------|-------|
| **Evento** | `MESSAGE` (wire: `Message`; normalized via `EventNames`) |
| **Echo** | `SEND_MESSAGE` subscrito; processado quando `ignore_from_me_echo: false` |

---

## 19. Webhook no connect

| Decisão | Valor |
|---------|-------|
| **Config** | `webhookUrl` + `subscribe` no body de `POST /instance/connect` |
| **Persistir** | Array `subscribe` em `provider_config` para reconnect |

---

## 20. Status API — casing

| Decisão | Valor |
|---------|-------|
| **OpenAPI** | `Connected`, `LoggedIn`, `Name` (PascalCase) |
| **Implementação** | `ApiClient` aceita PascalCase e camelCase até E2E |

---

## 21. Wizard — proxy via backend

| Decisão | Valor |
|---------|-------|
| **Chamadas REST Go** | Sempre via **backend Chatwoot** (`ConnectionService`) — nunca `global_api_key` no browser |
| **Endpoints internos** | Ver [frontend-wizard-spec.md § API](./frontend-wizard-spec.md#api-dashboard-contrato) |
| **Motivo** | Segurança keys + CORS + licença Go no servidor |
| **Status** | **✅ Fechado** (jun/2026) |

---

## 22. Persistência `global_api_key`

| Decisão | Valor |
|---------|-------|
| **Persistir no channel** | **Sim** — write-only masked em `provider_config` |
| **Uso** | `DELETE /instance/delete/{id}`, `GET /instance/all`, reconnect admin |
| **Modo "instância existente"** | `global_api_key` opcional no wizard — obrigatório só para delete/list admin |
| **Alternativa rejeitada** | Só env vars servidor CW — quebra multi-tenant |

**Status:** **✅ Fechado** (jun/2026)

---

## 23. Reconnect e webhook

| Decisão | Valor |
|---------|-------|
| **Reconnect** | `POST /instance/connect` com `webhookUrl` + `subscribe` **sempre reenviados** |
| **Fonte** | `provider_config.webhook_token`, `instance_name`, array `subscribe` persistido |
| **Motivo** | Evolution Go não tem `POST /webhook/set` — connect é o único ponto de configuração |

`ConnectionService#reconnect!` deve montar URL: `#{FRONTEND_URL}/webhooks/evolution_go/#{name}?token=#{secret}`.

Detalhe operação: [troubleshooting.md § Reconnect](./troubleshooting.md).

---

## 24. `POST /instance/reconnect` vs connect

| Decisão | Valor |
|---------|-------|
| **Caminho canônico fork** | `POST /instance/connect` com `webhookUrl` + `subscribe` — ver §23 |
| **`POST /instance/reconnect`** | Existe no Postman; **não usar** no fork — não garante reconfiguração de webhook |
| **`ConnectionService#reconnect!`** | `disconnect` (opcional) → `connect` com URL + subscribe persistidos |
| **Spike** | Validar se `reconnect` preserva webhook; se sim, documentar como atalho ops — não substituir connect no código |

**Status:** **✅ Fechado** (22/jun/2026) — connect é único ponto de configuração webhook.

---

## 25. Download mídia inbound (Fase 2)

| Decisão | Valor |
|---------|-------|
| **Endpoint** | `POST /message/downloadmedia` only (body `{ message }`) |
| **`ApiClient`** | `download_media` — no `/message/downloadimage` fallback (absent from current swagger) |
| **Job queue** | `MediaDownloadJob` on `:default` |
| **Resposta Go** | `data.base64` = **data URL completa** (`data:<mime>;base64,...`) via `dataurl.String()` — **não** base64 puro |
| **Decode Chatwoot** | `MediaDecoder` deve strip do prefixo `data:...;base64,` antes de `Base64.decode64` |

**Bug jul/2026:** sem strip, blobs Active Storage ficam corrompidos (magic `75ab5a6a…`); PDF viewer mostra "Falha ao carregar documento PDF". Afeta documento, imagem, áudio, etc.

**Status:** **✅ Atualizado** (09/jul/2026) — fix em `MediaDecoder#strip_data_url_prefix`.

---

## 26. Normalização de casing — `ApiClient`

| Decisão | Valor |
|---------|-------|
| **Problema** | Evolution Go mistura PascalCase (whatsmeow `Info.ID`) e camelCase (REST `connected`) |
| **Helper** | `dig_field(hash, *keys)` — tenta variantes `key`, `Key`, camelize, Pascalize |
| **Uso** | `connection_status`, `advanced-settings` GET/PUT, `sync_phone_number!` |
| **PUT body** | Serializar com chaves do OpenAPI create (`rejectCall`, `ignoreGroups`); aceitar leitura Postman (`rejectCalls`) no GET |

Ver implementação sugerida em [spec-design.md § ApiClient](./spec-design.md).

**Status:** **✅ Fechado** (22/jun/2026)

---

## 27. Prepend collision — envelope Go vs Node

| Decisão | Valor |
|---------|-------|
| **Problema** | O prepend evolution Node detecta `evolution_envelope?` verificando `params[:event].present? && params[:instance_name ou :instance].present?`. Evolution Go usa o mesmo formato de envelope — sem isolamento, o prepend Node intercepta eventos Go e retorna `return` (não `super`), descartando-os silenciosamente |
| **Solução** | `EvolutionGoController#sanitized_job_payload` injeta `:evolution_go_instance_name` em vez de `:instance_name` e **remove** o campo `instance` do raw payload antes de enfileirar |
| **Detecção Go** | `evolution_go_envelope?(params)` usa `params[:evolution_go_instance_name].present?` — único e não ambíguo |
| **Status** | **✅ Fechado** (24/jun/2026) |

```ruby
# EvolutionGoController
def sanitized_job_payload
  raw = params.to_unsafe_hash.except('controller', 'action', 'instance_name', 'token')
  raw.delete('instance')   # remove campo ambíguo do envelope bruto
  raw
end

def process_payload
  Webhooks::WhatsappEventsJob.perform_later(
    sanitized_job_payload.merge(
      evolution_go_instance_name: params[:instance_name],
      channel_id: @channel.id
    )
  )
  head :ok
end
```

**Também necessário:** atualizar o prepend evolution Node para usar `return super(params)` (não `return`) no guard de canal não encontrado — evita descarte silencioso em caso de envelope desconhecido futuro.

---

## Histórico

| Data | Decisão |
|------|---------|
| jun/2026 | Levantamento completo; provider `evolution_go` separado; webhook auth por query token |
| jun/2026 | ADR §22 `global_api_key` fechado; §23 reconnect sempre reenvia webhook no connect |
| 22/jun/2026 | Audit Postman MCP; §24 reconnect vs connect; §25 download mídia; §26 casing ApiClient |
| 24/jun/2026 | ADR §27 prepend collision; fix EvolutionGoController envelope key; registry format |
| jul/2026 | §28–§31: echo sync, EventNames, latency, SSRF guard; §7/§18/§25 updated |
| 13/jul/2026 | §32: avatar backoff + quote participant com phone placeholder |
| 2/ago/2026 | §9 Grupos expandido: GroupInfo/JoinedGroup, schedule dedup, naming, automação/auto-assign, Sync contact branch |
| 16/jul/2026 | §33: message reactions chip + context menu |
| 16/jul/2026 | §33 addendum: `user:self`, timeout 15s, optimistic UI, Node parity, cleanup rake |
| 16/jul/2026 | §34: pseudo-forward de mensagem no Chatwoot (sem API Go) |
| 17/jul/2026 | §35: message edit — UI CW + anti-loop + plaintext protocol; addendum delete/enrichment 17/jul pm |
| 18/jul/2026 | §33 addendum: ChatJid prefere `@lid`; menu Reações expansível; optimistic `findStoreMessage` |
| 18/jul/2026 | Meta AI `richResponseMessage` + unwrap `botInvokeMessage` |
| 18/jul/2026 | §36 addendum: avatar `/user/avatar` LID-first; timeout → cooldown 30m (`avatar_timeout_at`), não 6h |
| 27/ago/2026 | §37: 1:1 LID vs PN — persistir addressing `@lid`; não dropar inbound LID-only; não inventar E.164 dos dígitos LID |
| 27/ago/2026 | §38: `MessageDedupLock` Evolution Go por inbox — dois canais da mesma conta podem persistir a mesma ID WhatsApp |
| 24/out/2026 | §6/§7/§28 claim + adoção de eco em voo; §9 prune de `GROUP`; §30 lotes de mark-read e merge só do delta; §31 pin de DNS no server check |

---

## 28. Phone echo sync (`SEND_MESSAGE`)

| Decisão | Valor |
|---------|-------|
| **Service** | `PhoneOutgoingSyncService` + `PeerContactInboxResolver` |
| **Setting** | `ignore_from_me_echo` (default `true`) |
| **Dedup** | `source_id` + `MessageDedupLock` **por inbox** (`inbox-{id}-{source_id}` — §38); release lock on early exit |
| **Claim do agente** | O provedor grava o ID em `process_response` (§6). A associação por texto continua disponível para uma pendência inequívoca. |
| **Concorrência** | `OutboundSync` usa um bloqueio consultivo compartilhado de sessão no PostgreSQL por `contact_inbox_id` durante o envio. A chamada HTTP ocorre sem abrir uma transação de banco. |
| **Eco antecipado** | Antes de reservar o ID no Redis, o eco tenta o bloqueio exclusivo de transação do mesmo contato. Se houver envio em curso, o job repete o processamento do webhook. O envio ao WhatsApp não é repetido. |
| **Após o envio** | O eco consulta novamente o ID primário e os secundários sem cache de consulta. Um envio genuíno pelo celular continua sendo sincronizado quando a caixa permite. |

O bloqueio de sessão requer que a conexão permaneça na mesma sessão PostgreSQL durante o envio. Ao mudar a configuração do pool de conexões, valide essa propriedade e execute `spec/custom/services/custom/whatsapp/evolution_go/outbound_sync_spec.rb`.

---

## 29. Event name normalization

| Decisão | Valor |
|---------|-------|
| **Module** | `Custom::Whatsapp::EvolutionGo::EventNames` |
| **Wire** | PascalCase (`Message`, `LoggedOut`) → SCREAMING_SNAKE (`MESSAGE`, `LOGGED_OUT`) |
| **Handlers** | Accept aliases: `LOGGEDOUT`, `QR_CODE`, `DELETE`, `RECEIPT`, etc. |

---

## 30. Latency & queue priority (jul/2026)

| Decisão | Valor |
|---------|-------|
| **Webhook enqueue** | `WhatsappEventsJob` on queue `:default` |
| **`last_webhook_at`** | Debounced 30s via Redis `EVOLUTION_GO_WEBHOOK_TOUCH_DEBOUNCE` |
| **Media / mark-read** | `MediaDownloadJob`, `MarkReadJob` on `:default`. Reply e open enfileiram o job; o HTTP não corre no request da conversa. O controller tira `base64` do webhook antes do Sidekiq; o arquivo vem de `POST /message/downloadmedia`. Na 5ª falha o job grava `evolution_go_media_failed` |
| **Lotes de leitura** | `READ_BATCH_SIZE` 20; no open, no máximo `MAX_UNREAD_IDS` 100. Lote com HTTP fora de 2xx interrompe os seguintes |
| **Defaults ausentes** | `ProviderConfig.enabled?` usa o default do fork quando a chave é `nil`. Flags ligadas por padrão (`ignore_from_me_echo`, `ignore_status`, `mark_read_on_open`, `mark_inbound_deleted`, `mark_inbound_edited`, markdown, `notify_send_errors_private`, `send_templates_as_text`, `merge_brazil_contacts`) ficam ligadas. O `PUT advanced-settings` envia esse boolean |
| **Dedup inbound** | Lock ocupado gera `LockAcquisitionError` (`WhatsappEventsJob` tenta de novo). Se o contato não foi criado, o lock é solto na hora. Contato bloqueado mantém o lock |
| **Histórico** | `HistorySyncProcessor` só conta registro que gravou ou alterou mensagem. `LockAcquisitionError` sobe para o job repetir o webhook |
| **ApiClient** | `RETRY_BACKOFF` 0.1s; `validate_provider_config` cache 60s |
| **Runtime config** | `ProviderConfigMerger` faz `jsonb \|\|` só com o **delta**. Connect/subscribe longos não regravam o snapshot (senão `last_webhook_at`, `import_status`, `connection_status` voltavam) |

---

## 31. SSRF guard — server check

| Decisão | Valor |
|---------|-------|
| **Module** | `Custom::Whatsapp::EvolutionGo::UrlSafetyGuard` |
| **Blocks** | Link-local / cloud metadata (`169.254.0.0/16`, etc.) |
| **Allows** | RFC1918, localhost (self-hosted setups) |
| **DNS** | Host sem resolução **falha fechado**. `server_ok` usa `PinnedHttpAdapter` e conecta no IP que o guard acabou de aceitar |
| **ApiClient** | `follow_redirects: false` on all requests |

---

## 32. Avatar enrichment backoff & quote participant (13/jul/2026)

| Decisão | Valor |
|---------|-------|
| **Avatar timeout** | `ApiClient::AVATAR_REQUEST_TIMEOUT` = 12s; `/user/avatar` **e** `/user/info` em `NON_RETRYABLE_PATHS` |
| **Backoff key** | `evolution_go_avatar_attempted_at` em `contact.additional_attributes` |
| **Cooldown** | `ContactEnrichmentService::AVATAR_RETRY_COOLDOWN` = 6h (falta de avatar não reenfileira a cada inbound) |
| **Force refresh** | `force: true` / `POST evolution_go_refresh_contacts` ignora cooldown |
| **Quote own message** | `quoted.participant` = JID do negócio; se `phone_number` é `+55000…`, extrair dígitos de `instance_name` (`channel_business_phone`) |
| **Quote peer message** | Usar `evolution_go_remote_jid` do peer; não usar remote_jid de mensagens `fromMe` (é o chat peer, não o sender) |

---

## 33. Message reactions — chip + context menu (16/jul/2026)

| Decisão | Valor |
|---------|-------|
| **Inbound UX** | Não criar mensagem; atualizar `content_attributes.reactions` na mensagem alvo + chip na bolha (`Base.vue`) |
| **Outbound UX** | Context menu item “Reactions” / “Reações” → painel com set curto `👍 ❤️ 😂 😮 😢 🙏` + remove; `POST …/messages/:id/evolution_go_react` |
| **Store** | `Custom::Whatsapp::ReactionsStore` (`BUSINESS_ACTOR_KEY = user:self`) — shared Go + Node |
| **Services (Go)** | `MessageReactionPayloadExtractor`, `MessageReactionSyncService`, `ReactSyncService`, `ApiClient#react` |
| **Services (Node)** | Paridade em `Custom::Whatsapp::Evolution::*` + `ApiClient#send_reaction` → `/message/sendReaction/:instance` |
| **Chat JID** | `ChatJid.for_message` prioriza `@lid` (attrs / contact / `identifier`) antes de PN `@s.whatsapp.net` — peers LID-mode |
| **Ator negócio** | Sempre `from: user`, `actor_key: user:self` (inbound `fromMe` e outbound dashboard); `actor_id` só informativo no outbound |
| **Remove** | `reaction` vazio ou `"remove"`; texto vazio no webhook |
| **Missing target** | Go: `mutation_stats.inbound_reaction_skipped`; Node: log `inbound_reaction_skipped` |
| **Placeholder** | Removido `[Reaction message]`; rake `evolution_go:cleanup_reaction_placeholders` (dry_run default) |
| **Timeout Go** | `REACT_REQUEST_TIMEOUT = 15s`; `/message/react` em `NON_RETRYABLE_PATHS` ([evolution-go#28](https://github.com/evolution-foundation/evolution-go/issues/28)) |
| **Lista** | Inbound bump `conversation.last_activity_at` **sem** unread |
| **Chip UX** | Highlight ring se `user:self`; clique remove reação do negócio; optimistic UI no menu |
| **Escopo** | `evolution_go` + `evolution` (Node) |

### Addendum pós-MVP (16/jul/2026)

- Unificar ator evita duplicar chip quando o agente reage no dashboard após echo `fromMe` do celular.
- Optimistic UI: snapshot → update local → POST → merge ou rollback + alert.
- E2E: validar `/message/react` na versão Go do operador e anotar em `evolution-target-version.txt`.

### Addendum 18/jul/2026 — LID + menu UX

- `ChatJid` prioriza `@lid` antes de PN stale em `evolution_go_remote_jid` (react/delete/edit). PN errado podia retornar HTTP 200 no Go sem grudar a reação no WA.
- Optimistic update usa a mensagem completa da store (`findStoreMessage`) — payload do context menu sem `sender` fazia a bolha pular L→R.
- Menu: item padrão “Reactions”/`Reações` (ícone emoji) expande painel com o set curto; emojis como `div` (não `<button>`) para não disparar `@blur` do `ContextMenu`.
- E2E local Contas-Receber / Pedidos: `/message/react` OK com LID (~0,2–1s).
- **27/ago/2026:** `ChatJid` já priorizava `@lid` no send; o inbound/echo ainda gravava PN stale. Persistência do addressing JID: **§37**.

---

## 34. Pseudo-forward de mensagem no Chatwoot (16/jul/2026)

| Decisão | Valor |
|---------|-------|
| **Por quê Chatwoot-only** | Evolution Go não expõe `/message/forward` nem flag `ContextInfo.Forwarded` |
| **Comportamento** | Reenviar cópia (texto + anexos) via `POST …/messages` no destino → `SendReplyJob` |
| **UX** | Context menu → modal (preview, recentes mesmo inbox, busca contato, multi-select até 5) |
| **Escopo** | Inbox `evolution_go` / `evolution`; mesmo inbox da origem |
| **Badge** | `content_attributes.forwarded` + chip “Forwarded” no dashboard; **sem** rótulo nativo no WhatsApp |
| **i18n** | EN + pt_BR (strings de fork) |
| **Implementação** | `useMessageForward.js` + `MessageForwardModal.vue` em `custom/`; overlay `MessageBuilder` via `super`; thin FORK no menu/`Message.vue`/`Base.vue`/`message.js` |
| **Docs feature** | [doc/feature/message-forward/](../../message-forward/) |

---

## 35. Message edit — inbound/outbound (17/jul/2026)

| Decisão | Valor |
|---------|-------|
| **API outbound** | `POST /message/edit` `{ chat, messageId, message }` — OpenAPI / `ApiClient#edit_message` (não `number`) |
| **Outbound CW → WA** | Opt-in `sync_edit_to_whatsapp` (default `false`) via `EditSyncService` + `EvolutionGoEditSync` em `after_update_commit` |
| **UI agente (17/jul)** | Context menu **Edit** quando `sync_edit_to_whatsapp` + outgoing + `source_id`; modal → `POST …/evolution_go_edit` → `MessageContentEditService` |
| **Inbound WA → CW** | `mark_inbound_edited` (default `true`) → `MessageEditSyncService`; sinais `IsEdit` / `messageType: "edit"` / type 14 / `typeName: MESSAGE_EDIT` |
| **ID original** | `protocolMessage.key.ID` (ou `secretEncryptedMessage.targetMessageKey.ID`) — **não** `Info.ID` |
| **Texto** | `editedMessage.conversation` ou `editedMessage.extendedTextMessage.text` (+ captions mídia) |
| **`Info.Edit`** | Só `"1"` / `true` = edit; revoke usa `"7"` e **não** dispara path de edit |
| **Envelope criptografado** | `secretEncryptedMessage` sem plaintext → **skip** (`encrypted_edit`); stub incompleto → `nil`. Residual Go [#62](https://github.com/evolution-foundation/evolution-go/issues/62) / [#92](https://github.com/evolution-foundation/evolution-go/issues/92) |
| **Orphan** | Qualquer edit sem mensagem no CW → skip + `inbound_edit_skipped` (**não** inventa `#{id}-edited`) |
| **UX conteúdo** | `content_attributes.edited` / `edited_at` + badge “Edited”; **sem** prefixo no texto (legado ainda stripped) |
| **Outbound agente** | `MessageContentEditService` → `EditSyncService(raise_errors: true)` **antes** de persistir; falha WA → erro no modal, CW inalterado |
| **Anti-loop** | Skip outbound **sempre** que `edited_via_evolution_go_webhook` estiver true; skip também se `@evolution_go_edit_synced_inline` |

**Addendum 17/jul/2026:** guard reforçado em `EvolutionGoEditSync` + UI edit (`MessageEditModal`, `useMessageEdit`, rota `evolution_go_edit`).

**Addendum (review):** agentes não recebem `provider_config` (segredos). Flags `sync_edit_to_whatsapp` / `sync_delete_to_whatsapp` expostas no JSON do inbox (top-level) para gateway providers — sem isso o menu Edit só aparecia para admin.

**Addendum (melhorias):** soft-fail removido no path do agente (sync WA first); prefixo legado removido do storage; caption de mídia editável quando `content` presente.

**Addendum (17/jul pm — alinhamento contrato Go):** `Info.Edit` restrito; revoke signals (`IsRevoke` / `messageType`); job consome revoke mesmo com `mark_inbound_deleted: false`; `DeleteSyncService` reverte soft-delete se API falhar; fixtures `message_edit.json` / `message_edit_api_echo.json` / `message_revoke.json` atualizadas.

---

## 36. Contact enrichment / refresh (17/jul/2026)

| Decisão | Valor |
|---------|-------|
| **Query `/user/info`** | Preferir `@lid` → JID store → **dígitos plain** (evitar `phone@s.whatsapp.net` BR com 9º dígito que devolve Users vazios). `user/check` falso no telefone não aborta quando a query já é um JID |
| **Avatar** | Preferir `PictureURL` do `/user/info`; skip re-download se `PictureID` igual e avatar attached; `/user/avatar` ainda aceita URL ou base64 |
| **Rate-limit** | 429 / `rate-overlimit` → short-circuit; **não** marcar `enriched_at` / cooldown avatar longo; `/user/info` e `/user/avatar` em `NON_RETRYABLE_PATHS` |
| **Refresh bulk** | `ContactsRefreshService`: stagger `ENQUEUE_SPACING = 3s`. O lock guarda um token; o release job só apaga se o token ainda for o dele. O TTL acompanha o ritmo (teto 24h) |
| **Import abort** | Toggles off mid-run → `Import::Runtime#abort_disabled_import!` → `import_status: idle` |

**Addendum 18/jul/2026 — avatar LID + timeout:**

| Decisão | Valor |
|---------|-------|
| **Query `/user/avatar`** | Mesma prioridade do info: `@lid` → PN `@s.whatsapp.net` → dígitos do JID; **um** fallback se a 1ª falhar |
| **Timeout de rede** | `Net::ReadTimeout` / `OpenTimeout` → **não** gravar `evolution_go_avatar_attempted_at` (6h); grava `evolution_go_avatar_timeout_at` com backoff **30 min** |
| **Espera entre consultas** | `finalize_avatar_miss!` aguarda os demais candidatos quando o LID não tem foto. Desde 24/dez/2026, [403 de privacidade confirmado](./api-reference.md#fotos-de-contatos-individuais) encerra a busca imediatamente, inclusive no modo manual. |
| **Cooldown 6h** | Apenas ausência de foto / privacidade (HTTP sem URL/base64), não falha transitória da Go |
| **Relatório prod** | [avatar-failures-report.md](./avatar-failures-report.md) (account 12) |

---

## 37. 1:1 LID vs PN — identidade e endereçamento (27/ago/2026)

Dois JIDs distintos. Misturá-los dropava inbound LID-only e enviava texto/mídia para PN morto (ACK no remetente, silêncio no destinatário).

| Decisão | Valor |
|---------|-------|
| **Phone JID** | `resolve_message_jid` / `phone_from_message_key` (igual hoje) → `wa_id`, `source_id`, merge BR com/sem 9 |
| **Addressing JID** | `remoteJid` se `@lid` ou `@g.us`; senão o primeiro `@lid` em `remoteJidAlt` → `evolution_go_remote_jid` + `contact.identifier` |
| **LID-only inbound** | `wa_id` / `from` = JID `@lid` completo (mesmo padrão de grupos `@g.us`). **Não dropa** |
| **Dígitos LID** | Nunca viram `phone_number` / E.164 (`+149215…`) |
| **Adapter 1:1** | Entre `SenderAlt`/`RecipientAlt`, preferir JID de telefone ao `@lid`. Grupos continuam sem `remoteJidAlt` |
| **Match de contato** | `whatsapp_lid_inbound?` → `PeerContactInboxResolver` (remote_jid, identifier, depois PN BR). Grupos têm prioridade |
| **Enrichment / echo** | LID sobe por cima de PN; PN **não** regride LID (`JidResolver.merge_addressing_jid`) |
| **Outbound** | `ChatJid` / `format_jid` **não mudam** prioridade — passam a acertar texto/mídia quando o addressing está persistido |
| **`source_id` LID-only** | `ContactInbox` aceita `@lid` só em inbox `evolution_go` (espelha `@g.us`) |
| **Escopo** | Só Evolution Go. Node (`Evolution::JidResolver#resolve_message_jid`) intocado |
| **Backfill** | Sem rake de “adivinhar LID”. Enrichment + próximo inbound/echo corrigem organicamente |

**Não é regra a preservar:** o drop LID-only 1:1 e o PN stale em `evolution_go_remote_jid` nunca foram ADR — lacuna. O addendum de jul/2026 em §33 cobriu só a **prioridade de envio** (`ChatJid`).

**Unique ID na sidebar:** o campo Unique ID do contato lê `contacts.identifier`. Em contato já existente por PN, o inbound/enrichment pode gravar só `additional_attributes.evolution_go_remote_jid` (`@lid`) e deixar `identifier` vazio. `ChatJid` usa o `evolution_go_remote_jid` — o envio está certo mesmo sem Unique ID visível.

---

## 38. Dedup lock por inbox (27/ago/2026)

Dois inboxes Evolution Go na **mesma conta** (dois WhatsApp conectados conversando) recebem a **mesma** `source_id` Baileys: eco `fromMe` no remetente + `MESSAGE` inbound no destinatário.

| Decisão | Valor |
|---------|-------|
| **Lock OSS** | `Whatsapp::MessageDedupLock` continua global por `source_id` (Cloud / Meta) |
| **Lock Evolution Go** | `Custom::Whatsapp::EvolutionGo::MessageDedupLock` — chave `inbox-{inbox_id}-{source_id}` |
| **Onde** | `IncomingMessageEvolutionGo#lock_message_source_id!` e `PhoneOutgoingSyncService#acquire_dedup_lock!` |
| **Por quê** | Lock global: o eco do remetente adquiria Redis (TTL 1 dia) e o inbound do outro inbox saía em ~20 ms **sem bolha e sem log** |
| **Lookup de mensagem** | `MessageLookup` busca pelo ID na mesma caixa. Em duplicações históricas, recibos, edições, exclusões e reações preferem o original ao registro `external_echo`. Um eco sem original continua elegível. Nenhum registro histórico é apagado. |
| **Deploy** | Reenviar mensagem de teste; lock antigo `alfred:MESSAGE_SOURCE_KEY::{id}` TTL 1 dia pode ser apagado no Redis |

Dois canais **não** compartilham o lock. Duplicata no **mesmo** inbox continua bloqueada.

---

## 39. Pareamento, importação e claim de eco (24/out/2026)

| Decisão | Valor |
|---------|-------|
| **Pairing vs QR** | `last_qr_code` com 8 caracteres (depois de tirar `\W`) é código de pareamento. O poll `include_qr` e o webhook `QRCODE` não substituem esse código. `pair!` zera `last_qr_base64`, e o payload de conexão omite a imagem enquanto o código está ativo. O modal não arma o refresh de QR de 45s com código na tela. **Reconnect** limpa o código e busca o QR |
| **Import crash** | O lock Redis é o guard de concorrência. Status `running` com lock livre significa worker morto: o retry e o connect retomam. `running` com lock ocupado não enfileira outro job. `completed` não dispara de novo |
| **Mensagens sem contatos** | `MessagesImporter` sem lista no Redis busca `GET /user/contacts` e os JIDs do inbox (`evolution_go_remote_jid`, identifier, grupo, `source_id`) e então chama `history-sync` |
| **Claim do send** | `OutboundSourceClaim` reserva o ID por caixa no Redis. A coordenação com o eco começa antes da chamada ao provedor (§28). |

---

## 40. Cards, article e input_select (24/out/2026)

O Chatwoot já tem os content types. A Evolution Go só entrega o formato do Swagger. Não há content_type novo nem compositor.

| Decisão | Valor |
|---------|-------|
| **Cards** | `POST /send/carousel`. `media_url` em `header.imageUrl`, ou `header.videoUrl` se a URL termina em `mp4`, `webm` ou `mov`. `description` é `body.text`. `postback` → `REPLY`. `link` → `URL` com o link no campo `id`. `displayText` corta em 20, como o botão de resposta |
| **Mistura no cartão** | Reply e CTA no mesmo cartão não renderizam no WhatsApp Web. A mensagem fica `failed` e nada é enviado |
| **Article** | Um `POST /send/link` por item. Texto introdutório e citação só no primeiro. O primeiro sucesso fica no `source_id`; os seguintes em `evolution_go_secondary_source_ids`, para o eco `fromMe` não abrir outra bolha |
| **Input select** | Até 3 itens sem `description` → botões `reply`. Com descrição, ou mais de 3, → lista. O corpo é o texto da mensagem. Título, botão da lista e seção usam `list_button_label` no locale da conta. Linha sem descrição não envia `description` |
| **Rodapé** | `INSTALLATION_NAME`, cortado em 60. Sem texto da mensagem, o corpo cai em `choose_option` |
| **Enquete, Pix, call, copy, status** | A API Go tem esses endpoints. O Chatwoot não tem content_type para eles, então não saem |
| **Entrada** | Lista, botões, carrossel e enquete viram texto. Voto sem nome de opção não cria bolha |
| **Dashboard** | Inbox Evolution Go mostra `cards` e `article` numa bolha só de leitura |
