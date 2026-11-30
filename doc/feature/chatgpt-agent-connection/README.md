# Personal ChatGPT connection

## Status and supported scope

Implemented locally behind two independent installation gates. No production deploy or real OpenAI login has been performed. A registered hosted web client, plan-use permission and confirmation of shared-server processing and credential storage remain external prerequisites. Setting an environment flag is not provider authorization.

The profile settings page contains an account-scoped personal connection. Administrators select pilot attendants by name; the list defaults to empty. Every attendant authorizes their own connection. This does not replace Chatwoot authentication.

| Operation | Provider behavior |
| --- | --- |
| Editor rewrite, tone/spelling correction, conversation summary, follow-up | Uses the attendant's explicitly saved preference |
| Manual reply suggestions, including knowledge tools | Personal inference; tool-dependent API processing requires explicit consent |
| Conversation images, PDF and text attachments | Optional input to summaries/reply suggestions, only for confirmed model capabilities |
| Copilot turns and personal reply-suggestion jobs | Personal inference behind a separate background-approval gate; API tool dependencies require explicit consent |
| Customer-triggered bots/automations, audio/transcription, embeddings and indexing | Existing API behavior; not rerouted to an attendant subscription |

There is no automatic paid fallback. Disabling the feature or losing eligibility blocks tasks previously selected for ChatGPT. The profile still permits an explicit switch back to API. Disconnecting explicitly resets the preference to API. Reconnecting preserves the saved provider and model; an unavailable model requires a new explicit selection. A rejected refresh clears tokens but preserves the ChatGPT preference, so a subsequent task cannot silently incur API costs.

## Configuration and external gate

Before a real connection, obtain written confirmation of the allowed deployment and the registered OAuth client/callback/scopes from OpenAI:

- https://developers.openai.com/siwc/website
- https://openai.com/policies/sign-in-with-chatgpt-terms/
- https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations

Configure these only for an approved hosted deployment:

| Variable | Meaning/default |
| --- | --- |
| CHATGPT_WEB_ENABLED | false; exposes the feature when true |
| CHATGPT_WEB_APPROVED | false; separate confirmation gate for real outbound requests |
| CHATGPT_WEB_CLIENT_ID | Registered web client; never dynamic_agent_client |
| CHATGPT_WEB_CLIENT_SECRET | Required only for a confidential client |
| CHATGPT_WEB_TOKEN_AUTH_METHOD | none, client_secret_post, or client_secret_basic, matching registration |
| CHATGPT_WEB_REDIRECT_URI | Exact registered HTTPS URL ending in /auth/chatgpt/callback |
| CHATGPT_WEB_BACKGROUND_APPROVED | false; separate authorization for personal tasks executed by Rails jobs |
| CHATGPT_WEB_MODEL_CAPABILITIES | JSON object mapping exact model slugs to confirmed tools/images/files capabilities; defaults to {} |
| CHATGPT_WEB_SCOPES | Exact approved scopes; must include openid and chatgpt.tokens.use.direct; request offline_access for renewal |

Rails Active Record Encryption must have all three keys configured. Keep its keys in the deployment secret store and include them in the encrypted recovery package. Access and refresh tokens are never returned to Vue or persisted in browser storage. No DevKit, companion application, browser-session token, or borrowed client ID is used.

The OAuth authorization endpoint and public Responses API are fixed. Discovery is used only for revocation, restricted to the OpenAI authentication host. The implementation supports public clients and the two secret authentication methods above; eligibility and the registered protocol must be verified with the issued client before pilot activation.

## Interfaces and security

Account-scoped base: /api/v1/accounts/:account_id/chatgpt_connection

- GET: status, availability, subject, preferred provider/model and supported manual operations.
- POST: creates a short-lived authorization transaction and returns the OpenAI authorization URL.
- PATCH: accepts provider (api/chatgpt), model and boolean preferences (allow_api_dependencies/include_attachments). ChatGPT selection validates eligibility and the live model catalog.
- DELETE: clears local credentials and attempts remote revocation. A false revoked result must be shown to the user.
- GET /models: permitted model labels/slugs only.
- GET/PUT /pilot: administrator-only list and member selection; writes an array of current-account integer user IDs.
- GET /auth/chatgpt/callback: consumes the one-use transaction and secure browser binding, rechecks membership/pilot, exchanges the code and validates identity before storing credentials.

OAuth transactions have a 600-second TTL, PKCE S256, nonce and random state. Redis MULTI/GET/DEL preserves both atomic consumption and the application's Redis namespace. Identity validation covers RS256 signature, issuer, audience, authorized party, expiry, issued-at and nonce. No identity-only grant becomes an inference connection.

Connections belong to account memberships with a unique index and cascading foreign key. Removing a membership removes its credential record. Refresh uses a database row lock so concurrent workers use one rotated session. Transient failures preserve credentials; terminal refresh errors clear credentials inside the same row lock and commit before raising. This prevents a delayed invalidation from deleting a concurrent renewed connection. Terminal errors require reconnection.

Responses uses store:false and stream:true, buffers text until completion, parses fragmented UTF-8 SSE, bounds response size and network time, and never follows redirects or retries inference automatically. Errors do not expose upstream response text. Existing editor JSON contracts are preserved, with an optional provider field identifying a successful personal response. Logs record provider/account/user and completion, not prompt text, tokens or an invented API monetary cost.

## Local validation

The initial review passed 181 Ruby examples and 6 Vue tests. The extended implementation adds contract coverage for tools, approval, inline attachments, personal Copilot turns, background gates and queued suggestions. See the validation record below for the latest results. All checks use local resources; no production access or deployment occurred.

Use a separate test database and Redis database/namespace. No production credentials are required. The development run used chatwoot_chatgpt_oauth_test and local Redis database 14. External HTTP requests are mocked; encryption, PostgreSQL locking, Redis transactions, Rails authorization and signed JWT verification execute locally.

Coverage includes account isolation, administrator gates, refused consent, replayed callbacks, missing plan permission, membership/pilot removal, model selection, refresh rotation/concurrency, terminal and transient errors, encrypted persistence, fragmented/truncated streams, no paid fallback and UI preference/disconnection behavior. Existing OSS and Enterprise editor tests are included in regression validation.

Run focused RSpec under spec/custom/requests/chatgpt*, spec/custom/services/custom/chatgpt_connection_service_spec.rb and spec/custom/lib/custom/llm/chatgpt_plan*, plus the existing Captain task/controller specs. Run Vitest for custom/app/javascript/dashboard/chatgpt/ChatgptConnection.spec.js, targeted Ruby/JS lint, Vite build, git diff --check and bin/fork-inventory.

## Deployment and rollback after enablement

1. Confirm registration, inference permission, allowed storage/runtime, eligible plans and token authentication method. Do not promise Go/Pro/Business eligibility solely from the subscription name.
2. Inspect the actual container deployment. Record its image digest, commit and configuration; verify encrypted database/configuration backups retained on the VPS, including encryption keys. Preserve active attachments and recovery images.
3. Apply the additive connection-table migration and deploy the tested immutable image with both gates false. Verify existing API, messaging and workers before exposing the new feature.
4. Configure registered credentials and sanitize proxy access logs for /auth/chatgpt/callback so OAuth query parameters are not logged. Rails filters code, state, nonce and token parameters; proxy logging must also be handled before real login.
5. Enable a named pilot group and verify real consent, inference, renewal and revocation using internal synthetic conversations. Monitor latency, errors and queues for 24 hours before any broader release.
6. Roll back by disabling CHATGPT_WEB_ENABLED; personal tasks then fail closed. If application behavior regresses, restore the previous image/configuration. Keep the additive table and new customer activity; do not automatically restore an old database or delete backups. Explicitly revoke compromised sessions if required.

The real login, provider acceptance, production deployment and pilot remain pending the external enablement. No simulated success is presented as proof of those approvals.

## Implementation map

| Layer | Files relative to repository root |
| --- | --- |
| Account-scoped HTTP interface | custom/app/controllers/custom/chatgpt_connections_controller.rb |
| One-use callback | custom/app/controllers/custom/chatgpt_callbacks_controller.rb |
| Credential lifecycle and inference | custom/app/services/custom/chatgpt_connection_service.rb |
| Encrypted membership connection | custom/app/models/custom/chatgpt_connection.rb |
| OAuth, identity, transport, stream and selection | custom/lib/custom/llm/chatgpt_plan/ |
| Personal task boundary | custom/app/controllers/custom/api/v1/accounts/captain/tasks_controller.rb |
| Captain extension | custom/lib/custom/captain/base_task_service.rb |
| Profile interface and API client | custom/app/javascript/dashboard/chatgpt/ |
| Additive database migration | db/migrate/20261130000000_create_chatgpt_connections.rb |

The existing task controller still authorizes conversation access before the custom provider context runs. The context is request-scoped and restored after errors. Automated jobs and global organization credentials are not redirected to a personal account. Membership deletion cascades at database level. The migration does not rewrite existing integration records.

## Review corrections — 2026-11-30

- Invalid token response shapes now return to the profile with a generic failure instead of an unhandled callback exception.
- Malformed revocation discovery and responses are handled without retaining local credentials or falsely claiming remote revocation succeeded. Missing refresh tokens on a connected session also report uncertain revocation.
- Terminal refresh invalidation remains serialized under the credential row lock, and reconnecting no longer changes an explicit ChatGPT preference to the paid API.
- Error response bodies have size and elapsed-time checks, matching successful response safeguards; upstream bodies remain absent from user-facing errors.
- Leaving the profile while an action is pending prevents its completion from starting another profile load or OAuth redirect. Account changes clear the previous pilot/member list before fetching the new account.

These regression scenarios use synthetic credentials and mocked HTTP. Actual subscription eligibility, hosted credential storage permission, issued OAuth contracts, model capabilities and real provider behavior remain subject to OpenAI enablement and subsequent validation. This local review does not establish those permissions.

## Extended implementation

### Tool-enabled suggestions and Copilot

The isolated Chat/Provider/Protocol adapter reuses RubyLLM 2.1.1 for history, structured results, tool execution and approval handling. Only its transport is replaced. Function tools are grouped under the chatwoot namespace; hosted tools and unsupported Responses parameters are not introduced. A maximum of 20 model calls applies per chat. Tools execute only after a valid response.completed payload. Interrupted or failed streams cannot execute partial tool calls. Usage-limit failures are not retried through the paid API.

The existing Copilot permission scopes, lease handling, stop behavior and action approval workflows remain active. TurnTranscript now uses the protocol already negotiated by build_chat, so a personal model does not need to exist in the ordinary API model registry. The marked Enterprise changes preserve that negotiated protocol and prevent personal generations from being priced as API usage in generation telemetry; fork orchestration remains in custom/.

New turns persist ai_provider and chatgpt_account_user_id in their context. Worker arguments contain record IDs, never tokens. A queued personal turn retains its provider even if the user subsequently selects API. Each continuation verifies the original membership, pilot, encrypted connection, background approval and API dependency consent. Removing and recreating membership does not revive old personal turns. Existing runs without a provider snapshot keep their original API behavior.

Personal Copilot reply suggestions use Custom::ChatgptReplySuggestionJob/Service. They recheck conversation access and the latest public message before publishing, respect stopped requests and avoid duplicate answers. They are drafts and do not send replies to customers automatically. These suggestions use the editor suggestion pipeline; they do not run every scenario of the separate customer-facing Assistant AgentRunner.

Personal inference does not decrement Captain response credits. Its Copilot run retains total_cost_usd unchanged and sets cost_complete:false rather than estimating a subscription cost using API prices. Tools may still invoke API-funded search, translation or screening; the user must first save allow_api_dependencies:true. This is explicit hybrid processing, not an error fallback. Without this consent, tool-enabled editor suggestions and personal Copilot are blocked before tool-dependent execution.

### Images and documents

The optional include_attachments preference adds up to three recent public attachments from the authorized conversation to manual summaries and reply suggestions. Supported MIME types are image/png, image/jpeg, image/webp, application/pdf and text/plain; each file is limited to 5 MiB. Private-message attachments are excluded. Bytes come from the application's Active Storage association, not arbitrary client URLs, and are encoded inline; the unsupported OpenAI Files upload API is not used. Downloaded size is checked as well as stored metadata. Unsupported audio/video formats are excluded; there is no implicit transcription or image generation.

Images require a confirmed images capability and PDF/text files a files capability for the chosen model. Tool use requires tools. For example, after actual provider confirmation:

~~~dotenv
CHATGPT_WEB_MODEL_CAPABILITIES={"approved-model-slug":["tools","images","files"]}
~~~

This is an operator-maintained capability allowlist, not an automatic claim that every visible model supports every modality. The live account model catalog is still checked before inference. The profile exposes independent, default-off consent for attachment inclusion and API tool dependencies.

### Unsupported subscription operations

No subscription adapter was fabricated for audio/transcription, embeddings, indexing, customer-triggered robots or organization-wide automations. They retain their existing API/provider implementation. General automatic consumption of an attendant's subscription requires separate provider authorization and an ownership/consent design; the background gate here applies only to personal Copilot requests. Real hosted credential storage, background eligibility and the exact registered OAuth/model contract remain external prerequisites.

### Storage and rollback

The second additive migration adds a preferences JSONB column to chatgpt_connections with an empty default. The first migration and existing integration records remain unchanged. Rollback disables the gates and restores the previous image if needed; keep both additive migrations and do not restore a historical database over new messages. The entire feature is still local and disabled by default.

## Final local validation — 2026-11-30

- Main regression: 235 Ruby examples, zero failures.
- Final Copilot/accounting checks: 16 examples, zero failures (includes overlapping Copilot cases and the generation-recorder regressions).
- Profile component: 7 Vue tests, zero failures, including explicit attachment/API-dependency consent.
- Targeted RuboCop and ESLint passed. Vite production asset build passed in 44.64 seconds; existing large-chunk/Browserslist advisories remain.
- git diff --check passed and the fork marker inventory was regenerated.
- The preferences migration was applied only to chatwoot_chatgpt_oauth_test. HTTP was mocked; no real OpenAI calls, push, deployment, production migrations or restarts were performed.
