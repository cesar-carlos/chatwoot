// FORK: check the incoming card before and after dismissing it.
import { expect, test } from '@utils/wavoip-inbound';

test.describe('Wavoip inbound dismiss (gate F1)', () => {
  test.describe.configure({ timeout: 120_000 });

  test('agent dismiss removes the inbound widget without accepting', async ({
    inboundWidget,
  }) => {
    await expect(inboundWidget).toBeVisible({ timeout: 45_000 });
    await inboundWidget.locator('button:has(.i-ph-x-bold)').click();
    await expect(inboundWidget).toBeHidden({ timeout: 15_000 });
  });
});
