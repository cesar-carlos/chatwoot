// FORK: assert the call card itself after Sidekiq and Action Cable delivery.
import { expect, test } from '@utils/wavoip-inbound';

test.describe('Wavoip inbound call widget', () => {
  test.describe.configure({ timeout: 120_000 });

  test('shows FloatingCallWidget after inbound caller/receiver webhook', async ({
    inboundWidget,
  }) => {
    await expect(inboundWidget).toBeVisible({ timeout: 45_000 });
  });
});
