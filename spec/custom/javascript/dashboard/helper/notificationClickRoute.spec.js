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

  it('opens the original conversation in the recipient account on a cold start', () => {
    expect(notificationClickRoute(click, true, user)).toEqual(destination);
    expect(notificationClickRoute(destination, true, user)).toBeNull();
  });

  it('recovers the conversation once after login even when the default account differs', () => {
    expect(notificationClickRoute(click, false, {})).toBeNull();
    expect(notificationClickRoute(home, true, user)).toEqual(destination);
    expect(notificationClickRoute(home, true, user)).toBeNull();
  });

  it.each([
    { ...user, id: 8 },
    { ...user, accounts: [{ id: 1, status: 'active' }] },
    { ...user, accounts: [{ id: 2, status: 'suspended' }] },
  ])(
    'discards the conversation when the session does not match the recipient and an active membership',
    current => {
      expect(notificationClickRoute(click, true, current)).toEqual({
        path: '/app/',
        replace: true,
      });
      notificationClickRoute(click, false, {});
      expect(notificationClickRoute(home, true, current)).toEqual({
        path: '/app/',
        replace: true,
      });
      expect(notificationClickRoute(home, true, user)).toBeNull();
    }
  );

  it('expires the login handoff and never replays the mark-read action after login', () => {
    vi.useFakeTimers();
    try {
      notificationClickRoute(click, false, {});
      vi.advanceTimersByTime(10 * 60 * 1000);
      expect(notificationClickRoute(home, true, user)).toBeNull();
      notificationClickRoute(click, false, {});
      notificationClickRoute(
        { name: 'inbox_view', query: { notification_intent: 'nonce' } },
        false,
        {}
      );
      expect(notificationClickRoute(home, true, user)).toBeNull();
    } finally {
      vi.useRealTimers();
    }
  });
});
