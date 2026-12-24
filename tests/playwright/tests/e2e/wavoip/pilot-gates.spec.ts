import { expect, test } from '@playwright/test';

// FORK: record manual confirmations, never infer success from a non-empty flag.
// See doc/feature/whatsapp-voice/wavoip-provider/operations-runbook.md.
const gates = [
  {
    title: 'W1 — live Wavoip CALL webhook (ops)',
    flag: 'WAVOIP_PILOT_W1_VERIFIED',
    evidence: 'Confirm the webhook URL and receipt in nginx and Sidekiq logs.',
  },
  {
    title: 'G0.4 — multi-tab acceptedElsewhere (manual)',
    flag: 'WAVOIP_PILOT_G04_VERIFIED',
    evidence: 'Accept in one session and check acceptedElsewhere in the other.',
  },
  {
    title: 'O1 — outbound bidirectional audio (manual)',
    flag: 'WAVOIP_PILOT_O1_VERIFIED',
    evidence: 'Confirm that the contact answered and both parties heard audio.',
  },
];

test.describe('WhatsApp Voice pilot gates', () => {
  for (const { title, flag, evidence } of gates) {
    test(title, () => {
      const confirmation = process.env[flag]?.trim();
      const info = test.info();
      info.skip(
        !confirmation,
        `${evidence} Set ${flag}=1 after manual verification.`
      );
      expect(confirmation, `Expected explicit confirmation via ${flag}=1`).toBe(
        '1'
      );
    });
  }
});
