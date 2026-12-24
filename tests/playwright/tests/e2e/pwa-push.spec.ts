import { test, expect } from '@playwright/test';

import { loginViaUi } from '../../utils/auth';

const email = process.env.TEST_USER_EMAIL || 'admin@chatwoot.com';
const password = process.env.TEST_USER_PASSWORD || 'Password123@#';

// Real delivery to a phone stays a manual check. Headless Chromium cannot
// grant OS notification permission or reach the push service on all hosts.
// Simulate the granted permission and subscription; exercise the real dashboard and worker.
// Run on demand: PWA_E2E=1 pnpm exec playwright test tests/e2e/pwa-push.spec.ts
test.describe('PWA browser push reinstall', () => {
  // FORK: keep opt-in runs visible in the report without touching the dashboard.
  test('activates, signs out and subscribes again without an opt-out', async ({
    page,
    context,
  }, testInfo) => {
    testInfo.skip(
      process.env.PWA_E2E !== '1',
      'Set PWA_E2E=1 to test simulated push. Phone delivery is checked manually.'
    );
    await context.addInitScript(() => {
      Object.defineProperty(Notification, 'permission', {
        get: () => 'granted',
      });
      const subscriptionKey = 'e2e:push:subscribed';
      const countKey = 'e2e:push:count';
      const build = () => ({
        endpoint: 'https://push.example.test/e2e-device',
        options: {},
        getKey: () => new Uint8Array(16).buffer,
        unsubscribe: async () => {
          localStorage.removeItem(subscriptionKey);
          return true;
        },
      });
      if (!window.PushManager) return;
      Object.assign(PushManager.prototype, {
        async subscribe() {
          localStorage.setItem(
            countKey,
            String(Number(localStorage.getItem(countKey)) + 1)
          );
          localStorage.setItem(subscriptionKey, 'true');
          return build();
        },
        async getSubscription() {
          return localStorage.getItem(subscriptionKey) ? build() : null;
        },
      });
    });
    await page.route('**/api/v1/notification_subscriptions**', async route => {
      const method = route.request().method();
      if (method === 'POST' || method === 'DELETE') {
        await route.fulfill({
          status: 200,
          contentType: 'application/json',
          body: '{}',
        });
        return;
      }
      await route.continue();
    });

    await loginViaUi(page, email, password);
    await expect(page.locator('link[rel="manifest"]')).toHaveAttribute(
      'href',
      '/manifest.webmanifest'
    );

    const worker = await page.evaluate(async () => {
      const registration = await navigator.serviceWorker.register('/sw.js', {
        updateViaCache: 'none',
      });
      return Boolean(
        registration.active || registration.installing || registration.waiting
      );
    });
    expect(worker).toBe(true);

    const accountId = page.url().match(/\/app\/accounts\/(\d+)\//)?.[1];
    expect(accountId).toBeTruthy();
    await page.goto(
      `/app/accounts/${accountId}/profile/settings#profile-settings-notifications`
    );
    const notifications = page.locator('#profile-settings-notifications');
    await expect(notifications).toHaveCount(1);
    await notifications
      .getByRole('button', { name: 'Activate on this device' })
      .click();
    await expect
      .poll(() =>
        page.evaluate(() => Number(localStorage.getItem('e2e:push:count')))
      )
      .toBe(1);

    const preference = await page.evaluate(() => {
      const raw = document.cookie
        .split('; ')
        .find(item => item.startsWith('cw_d_session_info='))
        ?.slice('cw_d_session_info='.length);
      const uid = raw ? JSON.parse(decodeURIComponent(raw)).uid : null;
      const key = uid ? `chatwoot:push-enabled:v1:${uid}` : null;
      return {
        key,
        value: key ? localStorage.getItem(key) : null,
        legacy: localStorage.getItem('chatwoot_push_enabled'),
      };
    });
    expect(preference.value).toBe('true');
    expect(preference.legacy).not.toBe('false');

    await page.getByRole('button', { name: email }).click();
    await page.getByRole('button', { name: 'Log out' }).click();
    await expect
      .poll(
        async () =>
          (await context.cookies()).some(
            cookie => cookie.name === 'cw_d_session_info'
          ),
        {
          timeout: 60000,
        }
      )
      .toBe(false);
    await page.goto('/app/login', { waitUntil: 'domcontentloaded' });
    const afterLogout = await page.evaluate(key => {
      return {
        value: key ? localStorage.getItem(key) : null,
        legacy: localStorage.getItem('chatwoot_push_enabled'),
      };
    }, preference.key);
    expect(
      await page.evaluate(() => localStorage.getItem('e2e:push:subscribed'))
    ).toBeNull();
    expect(afterLogout.value).toBe('true');
    expect(afterLogout.legacy).not.toBe('false');

    await loginViaUi(page, email, password);
    await expect
      .poll(() =>
        page.evaluate(() => Number(localStorage.getItem('e2e:push:count')))
      )
      .toBe(2);
  });
});
