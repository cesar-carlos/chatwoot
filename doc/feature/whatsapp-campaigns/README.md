# WhatsApp campaign delivery outcomes

## Scope

WhatsApp Cloud template campaigns can send without a conversation message. The provider omits reply context for these sends and preserves quoted-message context for normal conversation templates. No migration or provider credential changes are required.

## Processing versus delivery

`campaign_status` remains `active`, `processing` or `completed`. Completion means the recipient loop ended, not that every message was delivered. The campaign API adds `delivery_summary`, an aggregate of current recipient statuses, scoped to the authorized account. The list is aggregated in one query rather than one query per campaign. Non-WhatsApp campaigns, accounts without campaigns/analytics enabled, and installations without recipient tracking return null.

Cards display completed-with-failures, pending outcomes, skipped recipients or no sends recorded as appropriate. Successful processing retains the existing completed label; it is not a delivery receipt. The analytics page shows the same warning using its refreshed metrics and retains recipient errors and delivery counters. Missing summary data does not claim a failure or zero sends. Existing authorization and analytics access controls remain unchanged.

## Verification

- Provider specs mock HTTP and cover nil campaign messages and quoted templates.
- Custom request specs cover mixed results, account isolation, empty audiences and live chat compatibility.
- Frontend tests cover all-failed, partial failure, pending, skipped, empty and successful outcomes.
- Existing Enterprise campaign and analytics specs cover tracking and provider failures.

## Operations

Campaign templates with image or document headers can now select files from the account's [media library](../media-library/README.md). Selection fills the existing media URL and document name; external URLs remain supported. Deleting a library item revokes its link and may break pending campaigns that reference it. No campaign is sent by uploading or selecting media.

This fix does not retry existing recipients or reopen completed campaigns. Review failed recipients before any separately authorized resend. A provider-accepted message is not necessarily delivered; use delivery receipts. The scheduler still runs every five minutes. No production configuration, data or deployments are changed by this implementation.

### Local validation (2026-12-08)

98 RSpec examples and 24 Vitest tests passed with external HTTP mocked. Targeted RuboCop (6 files), ESLint, `git diff --check` and `bin/fork-inventory` were run. Tests used a dedicated local PostgreSQL database and Redis instance with fictitious data. No production access, deploy or resend was performed for this fix.

An empty recipient summary means no sends are recorded; it does not establish delivery history for campaigns predating recipient tracking. Records without the analytics capability keep the existing lifecycle label.
