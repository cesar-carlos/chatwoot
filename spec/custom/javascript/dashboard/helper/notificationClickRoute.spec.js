import { getLoginRedirectURL } from 'v3/helpers/AuthHelper';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { notificationClickRoute } from 'customDashboard/helper/notificationClickRoute';

const click = {
  name: 'inbox_conversation',
  params: { accountId: '2', conversation_id: '22' },
  query: { notification_recipient: '7' },
};
const user = {
  id: 7,
  accounts: [
    { id: 1, status: 'active' },
    { id: 2, status: 'active' },
  ],
};
const home = { name: 'home', params: { accountId: '1' } };
const destination = {
  name: 'inbox_conversation',
  params: click.params,
  replace: true,
};

describe('account-bound notification navigation', () => {
  beforeEach(() => sessionStorage.clear());

  it('opens the original conversation in the recipient account on a cold start', async () => {
    expect(await notificationClickRoute(click, true, user)).toEqual(
      destination
    );
    expect(await notificationClickRoute(destination, true, user)).toBeNull();
  });

  it('recovers the conversation once after login even when the default account differs', async () => {
    expect(await notificationClickRoute(click, false, {})).toBeNull();
    expect(await notificationClickRoute(home, true, user)).toEqual(destination);
    expect(await notificationClickRoute(home, true, user)).toBeNull();
  });

  it.each([
    { ...user, id: 8 },
    { ...user, accounts: [{ id: 1, status: 'active' }] },
    { ...user, accounts: [{ id: 2, status: 'suspended' }] },
  ])(
    'discards the conversation when the session does not match the recipient and an active membership',
    async current => {
      expect(await notificationClickRoute(click, true, current)).toEqual({
        path: '/app/',
        replace: true,
      });
      await notificationClickRoute(click, false, {});
      expect(await notificationClickRoute(home, true, current)).toEqual({
        path: '/app/',
        replace: true,
      });
      expect(await notificationClickRoute(home, true, user)).toBeNull();
    }
  );

  it('resolves the clicked account before applying the default account billing redirect', async () => {
    const loginUser = {
      ...user,
      account_id: 1,
      accounts: [
        {
          ...user.accounts[0],
          billing_provider: 'shopify',
          shopify_integration: true,
          subscription_status: 'pending',
        },
        user.accounts[1],
      ],
    };
    await notificationClickRoute(click, false, {});
    expect(getLoginRedirectURL({ user: loginUser })).toBe('/app/');
    expect(
      await notificationClickRoute({ query: {} }, true, loginUser)
    ).toEqual(destination);
    expect(getLoginRedirectURL({ user: loginUser })).toBe(
      '/app/accounts/1/settings/billing'
    );
  });

  it('returns to the dashboard after login when shared storage was unavailable at tap time', async () => {
    const route = {
      ...click,
      query: { ...click.query, notification_click: 'unavailable' },
    };
    await notificationClickRoute(route, false, {});
    expect(await notificationClickRoute(home, true, user)).toBeNull();
    expect(await notificationClickRoute(route, true, user)).toEqual(
      destination
    );
  });

  it('expires the login handoff and never replays the mark-read action after login', async () => {
    vi.useFakeTimers();
    try {
      await notificationClickRoute(click, false, {});
      vi.advanceTimersByTime(10 * 60 * 1000);
      expect(await notificationClickRoute(home, true, user)).toBeNull();
      await notificationClickRoute(click, false, {});
      await notificationClickRoute(
        { name: 'inbox_view', query: { notification_intent: 'nonce' } },
        false,
        {}
      );
      expect(await notificationClickRoute(home, true, user)).toBeNull();
    } finally {
      vi.useRealTimers();
    }
  });
});
