import { EvolutionInbox } from '@components/ui';
import { EvolutionInboxApi } from '@components/api';
import { evolutionConfig, hasEvolutionCredentials } from '@utils/evolution-config';
import { accountIdFromUrl, loginViaUi } from '@utils/auth';
import { fake } from '@utils/test-data';
import { expect, test } from '@utils/fixture';

const TEST_EMAIL = process.env.TEST_USER_EMAIL || 'admin@chatwoot.com';
const TEST_PASSWORD = process.env.TEST_USER_PASSWORD || 'Password123@#';
const INVALID_API_KEY = '429683C4C977415CAAFCCE10F7D57E11';

test.describe('Evolution inbox UI', () => {
  test.describe.configure({ timeout: 120_000 });

  let accountId: string;

  test.beforeEach(async ({ page }) => {
    await loginViaUi(page, TEST_EMAIL, TEST_PASSWORD);
    accountId = accountIdFromUrl(page.url(), evolutionConfig.accountId);
  });

  test('renders Evolution form fields', async ({ page }) => {
    const evolutionInbox = new EvolutionInbox(page);
    await evolutionInbox.navigate(accountId);

    await expect(evolutionInbox.getPageTitle()).toBeVisible();
    await expect(evolutionInbox.inboxName).toBeVisible();
    await expect(evolutionInbox.baseUrl).toBeVisible();
    await expect(evolutionInbox.apiKey).toBeVisible();
    await expect(evolutionInbox.instanceName).toBeVisible();
    await expect(evolutionInbox.submitButton).toBeDisabled();
  });

  test('shows error for invalid API key', async ({ page }) => {
    // eslint-disable-next-line playwright/no-skipped-test -- requires external Evolution URL
    test.skip(
      !evolutionConfig.baseUrl,
      'Set EVOLUTION_BASE_URL in tests/playwright/.env'
    );

    const evolutionInbox = new EvolutionInbox(page);
    await evolutionInbox.navigate(accountId);
    await evolutionInbox.fillForm({
      inboxName: fake.inboxName(),
      baseUrl: evolutionConfig.baseUrl,
      apiKey: INVALID_API_KEY,
      instanceName: fake.evolutionInstanceName('e2e-ui-invalid'),
    });
    await evolutionInbox.submitButton.click();

    await expect(
      evolutionInbox.getErrorToast(
        /Could not create the Evolution inbox|Não foi possível criar a caixa de entrada Evolution|Unauthorized|Invalid|Failed/i
      )
    ).toBeVisible({ timeout: 60_000 });
  });

  test('creates inbox and shows QR step', async ({ page, api }) => {
    // eslint-disable-next-line playwright/no-skipped-test -- requires Evolution credentials
    test.skip(
      !hasEvolutionCredentials(),
      'Set EVOLUTION_BASE_URL and EVOLUTION_API_KEY in tests/playwright/.env'
    );

    const evolutionInbox = new EvolutionInbox(page);
    await evolutionInbox.navigate(accountId);
    await evolutionInbox.fillForm({
      inboxName: fake.inboxName(),
      baseUrl: evolutionConfig.baseUrl,
      apiKey: evolutionConfig.apiKey,
      instanceName: fake.evolutionInstanceName('e2e-ui'),
    });
    // FORK: the UI login returns void. Reuse only the creation request's
    // authentication headers for cleanup, even when a QR assertion fails.
    const [response] = await Promise.all([
      page.waitForResponse(
        res =>
          res.request().method() === 'POST' &&
          new URL(res.url()).pathname === `/api/v1/accounts/${accountId}/inboxes`
      ),
      evolutionInbox.submitButton.click(),
    ]);
    expect(response.ok()).toBe(true);
    const { id } = await response.json();
    expect(id).toBeTruthy();
    const { 'access-token': token, client, uid } = response.request().headers();
    try {
      await expect(evolutionInbox.getQrTitle()).toBeVisible({ timeout: 60_000 });
      await expect(evolutionInbox.getQrImage()).toBeVisible({ timeout: 60_000 });
    } finally {
      await new EvolutionInboxApi(api).delete(
        { 'access-token': token, client, uid },
        accountId,
        id
      );
    }
  });
});
