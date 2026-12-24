import { expect, test } from '@playwright/test';
import { accountIdFromUrl, loginViaUi } from '../../../utils/auth';

test.use({
  viewport: { width: 320, height: 740 },
  isMobile: true,
  hasTouch: true,
});

test('mobile PWA keeps conversation actions on one row and swipes back to the list', async ({
  page,
  context,
}) => {
  // The development seed creates one conversation in the first account.
  const thread = process.env.TEST_CONVERSATION_ID || '1';
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'standalone', { value: true });
  });
  await loginViaUi(
    page,
    process.env.TEST_USER_EMAIL || 'admin@chatwoot.com',
    process.env.TEST_USER_PASSWORD || 'Password123@#'
  );
  const account = accountIdFromUrl(page.url());
  await page.goto(`/app/accounts/${account}/conversations/${thread}`);
  const actions = page.locator('.header-actions-wrap');
  const timeline = page.locator('.conversation-panel');
  await expect(timeline).toBeVisible();
  await expect(actions).toBeInViewport({ ratio: 1 });
  const row = await actions.evaluate(element => {
    const contact = element.previousElementSibling!.getBoundingClientRect();
    const buttons = element.getBoundingClientRect();
    return {
      aligned: contact.bottom > buttons.top && contact.top < buttons.bottom,
      overlap: contact.right > buttons.left,
      endGap: window.innerWidth - buttons.right,
    };
  });
  expect(row.aligned).toBe(true);
  expect(row.overlap).toBe(false);
  expect(row.endGap).toBeLessThanOrEqual(16);

  await expect(actions.locator('.resolve-actions button')).toHaveCount(0);
  const more = actions.locator('button[aria-expanded]');
  await more.tap();
  const menu = actions.locator('.actions--container > .group > .absolute');
  await expect(menu).toBeInViewport({ ratio: 1 });
  await expect(menu.getByRole('button').first()).toHaveText(
    /^(Resolve|Resolver)$/
  );
  await more.tap();
  await expect(menu).toBeHidden();

  const session = await context.newCDPSession(page);
  const y = await timeline.evaluate(element => {
    const rect = element.getBoundingClientRect();
    return rect.top + rect.height / 2;
  });
  await session.send('Input.dispatchTouchEvent', {
    type: 'touchStart',
    touchPoints: [{ x: 12, y }],
  });
  await session.send('Input.dispatchTouchEvent', {
    type: 'touchMove',
    touchPoints: [{ x: 140, y }],
  });
  await session.send('Input.dispatchTouchEvent', {
    type: 'touchEnd',
    touchPoints: [],
  });
  await expect(page).toHaveURL(`/app/accounts/${account}/dashboard`);
});
