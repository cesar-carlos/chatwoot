import { expect, test } from '@playwright/test';
import { accountIdFromUrl, loginViaUi } from '../../../utils/auth';

test.use({
  viewport: { width: 320, height: 740 },
  isMobile: true,
  hasTouch: true,
});

test('the installed PWA fits reply and private note controls without changing desktop shortcuts', async ({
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
  const account = accountIdFromUrl(page.url());
  const thread = process.env.TEST_CONVERSATION_ID || '1';
  await page.goto(`/app/accounts/${account}/conversations/${thread}`);
  const box = page.locator('.reply-box');
  const send = box.locator('.right-wrap button');
  const mode = box.getByRole('button', { name: /Reply|Responder/ });
  await expect(send).toHaveText(/^(Send|Enviar)$/);
  await expect(mode).toContainText(/Private note|Nota privada/);
  await page.evaluate(() => document.fonts.ready.then(() => true));

  for (const width of [320, 360, 390, 412]) {
    await page.setViewportSize({ width, height: 740 });
    await expect(send).toBeInViewport({ ratio: 1 });
    await expect
      .poll(() => box.evaluate(el => el.scrollWidth <= el.clientWidth))
      .toBe(true);
    const rows = await mode.evaluate(button =>
      Array.from(button.children)
        .slice(0, 2)
        .map(label => {
          const range = document.createRange();
          range.selectNodeContents(label);
          return range.getClientRects().length;
        })
    );
    expect(rows).toEqual([1, 1]);
  }

  await page.setViewportSize({ width: 320, height: 740 });
  await mode.tap();
  await expect(box).toHaveClass(/is-private/);
  await expect(send).toHaveText(/^(Add Note|Enviar)$/);
  await expect(send).toBeInViewport({ ratio: 1 });
  await mode.tap();
  await expect(box).not.toHaveClass(/is-private/);

  await page.setViewportSize({ width: 1366, height: 900 });
  await expect(send).toHaveText(/^(Send|Enviar) \(.*↵\)$/);
  await expect(mode).toContainText(/Private Note|Mensagem Privada/);
});
