// FORK: simulate successive deployments without changing the server or push subscription.
import { expect, test } from '@playwright/test';
import { accountIdFromUrl, loginViaUi } from '@utils/auth';

test.use({
  viewport: { width: 320, height: 740 },
  isMobile: true,
  hasTouch: true,
});

test('installed dashboard protects drafts, snoozes a release and reloads only on request', async ({
  page,
}, testInfo) => {
  testInfo.skip(
    process.env.PWA_E2E !== '1',
    'Use PWA_E2E=1 with a local test account'
  );
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'standalone', { value: true });
  });
  let version = '90.0.0';
  const response = await page.request.get('/pwa-version');
  expect(response.ok()).toBe(true);
  const loaded = (await response.json()).version;
  await page.route('**/pwa-version', route =>
    route.fulfill({ json: { version } })
  );
  await loginViaUi(
    page,
    process.env.TEST_USER_EMAIL || 'admin@chatwoot.com',
    process.env.TEST_USER_PASSWORD || 'Password123@#'
  );
  const account = accountIdFromUrl(page.url());
  const thread = process.env.TEST_CONVERSATION_ID || '1';
  await page.goto(`/app/accounts/${account}/conversations/${thread}`);
  const notice = page.getByRole('region', {
    name: /App update|Atualização do aplicativo/,
  });
  await expect(notice).toContainText(version);
  await expect
    .poll(() => notice.evaluate(el => el.scrollWidth <= el.clientWidth))
    .toBe(true);
  const editor = page.locator('.reply-box [contenteditable=true]').first();
  await expect(editor).toHaveText('');
  await expect(page.locator('.reply-box .right-wrap button')).toBeInViewport({
    ratio: 1,
  });
  await editor.fill('Unsent test draft');
  await expect(notice).toBeHidden();
  await expect(editor).toContainText('Unsent test draft');
  await editor.fill('');
  await expect(notice).toBeVisible();
  await notice.getByRole('button', { name: /Not now|Agora não/ }).click();
  await expect(notice).toBeHidden();
  await page.goto(
    `/app/accounts/${account}/profile/settings#profile-settings-notifications`
  );
  await expect(notice).toContainText(/Current PWA|PWA em uso/);
  await expect(notice).toContainText(loaded);
  await expect(notice).toContainText(version);
  version = '90.1.0';
  await page.evaluate(() => window.dispatchEvent(new Event('online')));
  await expect(notice).toContainText(version);
  const nextLoad = page.waitForEvent('domcontentloaded');
  await notice
    .getByRole('button', { name: /Update now|Atualizar agora/ })
    .click();
  await nextLoad;
  await expect(notice).toContainText(/Current PWA|PWA em uso/);
  version = '0.0.1';
  await page.evaluate(() => window.dispatchEvent(new Event('pageshow')));
  await expect(notice).toContainText(version);
  await expect(
    notice.getByRole('button', { name: /Update now|Atualizar agora/ })
  ).toHaveCount(0);
});
