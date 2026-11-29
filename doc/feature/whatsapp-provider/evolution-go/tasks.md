# Tarefas — Provider Evolution Go

## Revisão de 29/nov/2026

Estado do worktree local, sem publicação ou implantação. Os IDs abaixo correspondem às [pendências confirmadas](./status.md).

- [x] **EG-1:** normalizar Native Flow via `Message`, incluindo wrapper Go e JSON inválido com texto visível. Preservar contexto; manter `ButtonClick` ignorado como evento separado.
- [x] **EG-2:** contar votantes com escolhas ativas quando `votes` está presente; cobrir retirada completa, múltiplas escolhas e dados malformados com regressões permanentes.
- [x] **EG-3:** Go F-034 preserva `senderTimestampMS`, atualiza o ID e impede regressão por upsert atrasado. Chatwoot compara milissegundos/ID; regressões cobrem mesmo segundo e eventos fora de ordem. Empate exato e ausência de precisão permanecem conservadores.
- [x] Incorporar regressões permanentes para EG-1–EG-3, incluindo testes Go com PostgreSQL descartável.
- [ ] Homologar os recursos em instância de teste dedicada, conforme [checklist](./validation-checklist.md).

Entregues localmente: editor/API interativa; upload/prévia e rascunhos; consulta manual persistida com revisão; atualização de votos por webhook com tentativas; bloqueio de edição textual de interativos; limpeza de mídia ao trocar imagem/vídeo; recuperação conservadora de blobs; ajuste do teste de “digitando”.

## Histórico de entregas

| ID | Tarefa | Status |
|----|--------|--------|
| I0 | Fase 0 — infra | ✅ |
| I1 | Fase 1 — MVP texto + QR + gates UI + health | ✅ |
| I1-fix | Correções revisão (prepend dev, CONNECTION, ignore_from_me_echo, server check) | ✅ |
| I2 | Fase 2 — mídia, READ_RECEIPT, settings, mark read | ✅ |
| I2b | Import contatos + enrichment + inbound delete/edit | ✅ |
| I2c | Outbound delete sync + settings save fix | ✅ |
| UX1 | UX settings (avisos, agrupamento, polling import, confirmações) | ✅ |
| UX2 | Diagnóstico + test webhook + `mutation_stats` | ✅ |
| UX3 | `convert_markdown_inbound`, proxy banner, i18n `mark_read_on_reply`, `sync_edit_to_whatsapp` | ✅ |
| I4 | Import histórico (`HISTORY_SYNC`, `MessagesImporter`, UI `import_messages`) | ✅ código · ⚠️ E2E |
| G1 | Grupos WhatsApp (`ignore_groups: false` → conversa por grupo) | ✅ código · ⚠️ E2E |
| E1 | Checklist E2E completo | ⚠️ pendente (operador) |
| I3 | Fase 3 — location/contact/sticker/input_select/cards/article + presence + reactions | ✅ |
| I5 | Editor/API de listas, reply/link/call/copy, carrosséis e enquetes; upload e resultados por webhook | ✅ local · EG-1–EG-3 corrigidos, dependência Go F-034 · Pix/status fora do escopo |

## I2 — Fase 2 (concluída)

| # | Entrega |
|---|---------|
| 2.1 | `send_attachment_message` → `POST /send/media` |
| 2.2 | Mídia inbound (`MediaDownloadJob` + `download_media`) |
| 2.3 | `READ_RECEIPT` → statuses |
| 2.4 | Quote reply `{ messageId, participant }` |
| 2.5 | `sync_settings!` (advanced-settings) + `sync_proxy!` (delete) |
| 2.6 | `MarkReadService` ao abrir conversa |
| 2.7 | `EvolutionGoSettingsPage` + proxy remove UI |

## UX / operações (jul/2026)

| # | Entrega |
|---|---------|
| UX-1 | i18n avisos (`SYNC_DELETE_WARNING`, `IMPORT_RUN_WARNING`, `PROXY_CREATE_ONLY`, `INBOUND_ONLY_NOTE`) |
| UX-2 | Defaults novos inboxes (`mark_inbound_*` true, `import_on_connect` false) |
| UX-3 | `useEvolutionGoImportStatus` — polling import |
| UX-4 | Confirmação import manual + delete com sync WhatsApp no context menu |
| UX-5 | `GET evolution_go_diagnostics` + painel em `EvolutionGoHealthPage` |
| UX-6 | `POST evolution_go_test_webhook` |
| UX-7 | `mutation_stats` (`inbound_delete_skipped`, `inbound_edit_skipped`) |
| UX-8 | `sync_edit_to_whatsapp` + `EditSyncService` (MVP; UI veio em UX-9b) | ✅ |
| UX-9a | Anti-loop reforçado (`edited_via_evolution_go_webhook` sempre skip outbound) | ✅ 17/jul/2026 |
| UX-9b | UI nativa editar outgoing (`evolution_go_edit` + modal; limpa flag webhook) — ADR §35 | ✅ 17/jul/2026 |
| UX-9c | Soft-fail→sync WA first; sem prefixo no texto (badge); flags edit/delete p/ agentes; caption editável | ✅ 17/jul/2026 |
| UX-9d | Alinhamento contrato Go: `Info.Edit` só `"1"`; revoke signals; sem invent-on-miss; delete API fail reverte | ✅ 17/jul/2026 |
| UX-10 | E2E edit: capturar fixture real plaintext **e** `secretEncryptedMessage`; confirmar skip sem unsupported | ⬜ |
| EN-1 | Enrichment: PictureURL/PictureID, digits query, `/user/info` non-retryable, refresh paced 3s, import abort | ✅ 17/jul/2026 |

> **Residual externo:** encrypted edit sem plaintext — [evolution-go#92](https://github.com/evolution-foundation/evolution-go/issues/92) / [#62](https://github.com/evolution-foundation/evolution-go/issues/62). Plaintext protocol já suportado no fork.

## I4 — Import histórico (código concluído)

| # | Entrega |
|---|---------|
| 4.1 | `ApiClient#history_sync` → `POST /chat/history-sync` |
| 4.2 | Handler `HISTORY_SYNC` + `HistorySyncProcessor` |
| 4.3 | `MessagesImporter` + fase `messages` no `Import::Runtime` |
| 4.4 | UI `import_messages` + `days_limit_import_messages` |

Ver [implementation-plan.md](./implementation-plan.md).

## G1 — Grupos WhatsApp (código concluído)

| # | Entrega |
|---|---------|
| G1.1 | `EvolutionGoPayloadAdapter` — group JID + participant |
| G1.2 | `EvolutionGoNormalizer` — `resolve_wa_id`, metadata, `evolution_go_participant_jid` |
| G1.3 | `IncomingMessageIdentifierHelper` — rota grupo para `evolution_go` |
| G1.4 | `ApiClient#group_info` + `GroupMetadataService` provider-aware |
| G1.5 | `PhoneOutgoingSyncService` — outbound para grupo |
| G1.6 | Fixture `message_inbound_group.json` + specs normalizer |
