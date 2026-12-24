import { test, expect } from '@playwright/test';
import { accountIdFromUrl, loginViaUi } from '@utils/auth';

const TEST_EMAIL = process.env.TEST_USER_EMAIL || 'admin@chatwoot.com';
const TEST_PASSWORD = process.env.TEST_USER_PASSWORD || '';
const WAVOIP_INBOX_ID = process.env.WAVOIP_INBOX_ID || '';

test.describe('Wavoip inbox settings', () => {
  test.describe.configure({ timeout: 120_000 });

  // FORK: check the configured test inbox only when credentials are available.
  test('shows webhook URL and device status on Calls tab', async ({
    page,
  }, testInfo) => {
    testInfo.skip(
      !WAVOIP_INBOX_ID || !TEST_PASSWORD,
      'Set WAVOIP_INBOX_ID and TEST_USER_PASSWORD in tests/playwright/.env'
    );
    await loginViaUi(page, TEST_EMAIL, TEST_PASSWORD);

    const accountId = accountIdFromUrl(page.url());
    await page.goto(
      `/app/accounts/${accountId}/settings/inboxes/${WAVOIP_INBOX_ID}`
    );

    // FORK: match the visible label inside the settings tab list.
    await page
      .getByRole('listitem')
      .getByText(/^\s*(Calls|Chamadas)\s*$/)
      .click();

    await expect(
      page.getByText(/^\s*(Webhook URL|URL do webhook)\s*$/)
    ).toBeVisible();
    await expect(page.getByText(/\/webhooks\/wavoip\//)).toBeVisible();
    await expect(
      page.getByText(/^\s*(Device status|Status do dispositivo)\s*$/)
    ).toBeVisible();
    await expect(
      page.getByText(/^\s*(Business phone number|Número comercial)\s*$/)
    ).toBeVisible();
  });
});
