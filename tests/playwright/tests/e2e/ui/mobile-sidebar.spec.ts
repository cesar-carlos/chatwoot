import { expect, test } from '@playwright/test';
import { loginViaUi } from '../../../utils/auth';

test.use({
  viewport: { width: 390, height: 788 },
  isMobile: true,
  hasTouch: true,
});

test('mobile PWA keeps groups open and dismisses the sidebar on selection', async ({
  page,
}) => {
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'standalone', { value: true });
  });
  await loginViaUi(
    page,
    process.env.TEST_USER_EMAIL || 'admin@chatwoot.com',
    process.env.TEST_USER_PASSWORD || 'Password123@#'
  );

  const launcher = page.locator('#mobile-sidebar-launcher button:visible');
  const sidebar = page.locator('aside').filter({ has: page.locator('nav') });
  const campaigns = sidebar.locator(
    'a[role="button"][href$="/campaigns/live_chat"]'
  );
  const liveChat = sidebar.locator(
    'a:not([role])[href$="/campaigns/live_chat"]'
  );

  await launcher.tap();
  await expect(campaigns).toBeInViewport();
  const initialUrl = page.url();
  await campaigns.tap();
  await expect(liveChat).toBeInViewport();
  await expect(page).toHaveURL(initialUrl);

  await liveChat.tap();
  await expect(page).toHaveURL(/\/campaigns\/live_chat$/);
  await expect(sidebar).not.toBeInViewport();

  await launcher.tap();
  await liveChat.tap();
  await expect(sidebar).not.toBeInViewport();

  await launcher.tap();
  await sidebar.locator('a[href$="/campaigns/sms"]').tap();
  await expect(page).toHaveURL(/\/campaigns\/sms$/);
  await expect(sidebar).not.toBeInViewport();

  await launcher.tap();
  await sidebar.locator('a[role="button"][href*="/companies"]').tap();
  await expect(page).toHaveURL(/\/companies\?page=1$/);
  await expect(sidebar).not.toBeInViewport();

  await launcher.tap();
  await expect(
    sidebar.locator('a:not([role])[href*="/companies"]')
  ).toBeHidden();
  await sidebar.locator('a[role="button"][href$="/inbox-view"]').tap();
  await expect(page).toHaveURL(/\/inbox-view$/);
  await expect(sidebar).not.toBeInViewport();

  await launcher.tap();
  await sidebar.locator('a[href$="/search"]').tap();
  await expect(page).toHaveURL(/\/search$/);
  await expect(sidebar).not.toBeInViewport();
});
