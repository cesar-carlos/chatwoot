import { expect, test, type Page } from '@playwright/test';
import { accountIdFromUrl, loginViaUi } from '../../../utils/auth';

test.use({
  viewport: { width: 320, height: 740 },
  isMobile: true,
  hasTouch: true,
});

async function openConversation(page: Page) {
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
}

test('the installed PWA fits reply and private note controls without changing desktop shortcuts', async ({
  page,
}) => {
  await openConversation(page);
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

// Touch emulation has no on-screen keyboard. Keep the layout viewport intact
// and change only the visible area, including the browser's automatic pan.
async function setVisibleArea(page: Page, height: number, offsetTop = 0) {
  await page.evaluate(
    ({ height, offsetTop }) => {
      const viewport = window.visualViewport!;
      Object.defineProperties(viewport, {
        height: { configurable: true, value: height },
        offsetTop: { configurable: true, value: offsetTop },
      });
      viewport.dispatchEvent(new Event('resize'));
      viewport.dispatchEvent(new Event('scroll'));
    },
    { height, offsetTop }
  );
}

test('the first keyboard opening keeps the reply visible and respects history scrolling', async ({
  page,
}) => {
  const historyLoaded = page.waitForResponse(response =>
    /\/conversations\/\d+\/messages$/.test(new URL(response.url()).pathname)
  );
  await openConversation(page);
  await historyLoaded;
  const box = page.locator('.reply-box');
  const editor = box.locator('[contenteditable=true]').first();
  const timeline = page.locator('.conversation-panel');
  await expect(timeline.locator('[data-message-id]').first()).toBeVisible();
  await page.evaluate(() => document.fonts.ready.then(() => true));
  // Provide enough history even in a seeded conversation with one message.
  await timeline.evaluate(el => {
    const history = document.createElement('li');
    history.style.cssText = 'flex:none;height:1800px';
    el.prepend(history);
    el.scrollTop = el.scrollHeight;
  });
  const gap = () =>
    box.evaluate(
      el =>
        window.visualViewport!.height +
        window.visualViewport!.offsetTop -
        el.getBoundingClientRect().bottom
    );
  const distanceToEnd = () =>
    timeline.evaluate(el =>
      Math.abs(el.scrollHeight - el.scrollTop - el.clientHeight)
    );
  await editor.tap();
  await expect.poll(distanceToEnd).toBeLessThanOrEqual(1);
  // A late media preview can grow in the same frame as the keyboard opens.
  await timeline.evaluate(el => {
    window.visualViewport!.addEventListener(
      'resize',
      () => {
        const preview = document.createElement('li');
        preview.style.cssText = 'flex:none;height:56px';
        el.append(preview);
      },
      { once: true }
    );
  });
  await setVisibleArea(page, 470);
  await expect.poll(gap).toBeCloseTo(8, 0);
  const shortcuts = page.locator('.conversation-shortcuts');
  await expect(shortcuts).toBeVisible();
  await expect
    .poll(async () => {
      const actions = await shortcuts.boundingBox();
      const reply = await box.boundingBox();
      return actions!.y + actions!.height <= reply!.y;
    })
    .toBe(true);
  await expect.poll(distanceToEnd).toBeLessThanOrEqual(1);
  await setVisibleArea(page, 470, 140);
  await expect.poll(gap).toBeCloseTo(8, 0);
  await expect
    .poll(() =>
      timeline.evaluate(
        el =>
          el.closest('.conversation-details-wrap')!.getBoundingClientRect().top
      )
    )
    .toBe(140);
  await setVisibleArea(page, 740);
  await expect.poll(gap).toBeCloseTo(8, 0);
  await expect(shortcuts).toHaveCSS('flex-direction', 'column');
  await expect.poll(distanceToEnd).toBeLessThanOrEqual(1);
  await timeline.evaluate(el => {
    el.scrollTop = 450;
  });
  for (const height of [420, 320]) {
    await setVisibleArea(page, height);
    await expect.poll(gap).toBeCloseTo(8, 0);
    await expect.poll(() => timeline.evaluate(el => el.scrollTop)).toBe(450);
  }
  await expect(shortcuts).toBeHidden();
  await setVisibleArea(page, 740);
  await expect(shortcuts).toBeVisible();
  await expect.poll(gap).toBeCloseTo(8, 0);
  await expect.poll(() => timeline.evaluate(el => el.scrollTop)).toBe(450);
  expect(await page.evaluate(() => window.scrollY)).toBe(0);
});
