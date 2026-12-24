// FORK: isolate each synthetic inbound call and end it even after a failed check.
import { expect, test as base, type Locator } from '@playwright/test';
import { Auth, WavoipWebhookApi } from '@components/api';
import { accountIdFromUrl, loginViaUi } from './auth';

export const test = base.extend<{ inboundWidget: Locator }>({
  inboundWidget: async ({ page, request, baseURL }, use, testInfo) => {
    const email = process.env.TEST_USER_EMAIL || 'admin@chatwoot.com';
    const password = process.env.TEST_USER_PASSWORD || '';
    const key = process.env.WAVOIP_WEBHOOK_KEY || '';
    const phone = process.env.WAVOIP_INBOX_PHONE || '';
    testInfo.skip(
      !key || !phone || !password,
      'Set WAVOIP_WEBHOOK_KEY, WAVOIP_INBOX_PHONE and TEST_USER_PASSWORD in tests/playwright/.env'
    );

    await loginViaUi(page, email, password);
    const accountId = accountIdFromUrl(page.url());
    const origin = baseURL || 'http://localhost:3000';
    const headers = await new Auth(request, origin).login(email, password);
    const availability = await request.post('/api/v1/profile/availability', {
      headers,
      data: {
        profile: { account_id: Number(accountId), availability: 'online' },
      },
    });
    expect(availability.status()).toBe(200);

    const webhook = new WavoipWebhookApi(request, origin);
    const numbers = {
      callerDigits: process.env.WAVOIP_TEST_PEER_PHONE || '+5566999050312',
      receiverDigits: phone,
    };
    const payload = webhook.buildInboundCallerReceiverPayload(numbers);
    await webhook.postCall(key, payload);
    try {
      await use(
        page.locator('.bg-n-call-widget').filter({
          has: page.getByText(/^(Incoming call|Chamada recebida)$/i),
        })
      );
    } finally {
      await webhook.postCall(
        key,
        webhook.buildEndedPayload({
          ...numbers,
          whatsappCallId: payload.whatsapp_call_id,
        })
      );
    }
  },
});

export { expect };
