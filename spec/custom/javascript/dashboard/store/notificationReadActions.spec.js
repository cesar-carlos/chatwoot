import { createStore } from 'vuex';
import { describe, expect, it, vi } from 'vitest';
import {
  notificationReadActions,
  notificationReadMutations,
} from 'customDashboard/store/notificationReadActions';
import { closeReadPopupNotifications } from 'customDashboard/composables/usePopupNotifications';

vi.mock('customDashboard/composables/usePopupNotifications', () => ({
  closeReadPopupNotifications: vi.fn(),
}));

describe('notification read receipts from other dashboards', () => {
  it('dismisses and applies the receipt only for the signed-in recipient', async () => {
    const unReadCount = vi.fn();
    const store = createStore({
      getters: {
        getCurrentUser: () => ({ id: 7 }),
        getCurrentAccountId: () => 1,
      },
      modules: {
        notifications: {
          namespaced: true,
          state: { records: { 9: { id: 9, account_id: 1, read_at: null } } },
          actions: { ...notificationReadActions, unReadCount },
          mutations: notificationReadMutations,
        },
      },
    });
    const receipt = {
      user_id: 7,
      account_id: 1,
      through_notification_id: 9,
      read_at: '2026-12-09T12:00:00Z',
    };
    await store.dispatch('notifications/applyReadReceipt', {
      ...receipt,
      user_id: 8,
    });
    expect(closeReadPopupNotifications).not.toHaveBeenCalled();
    expect(unReadCount).not.toHaveBeenCalled();
    expect(store.state.notifications.records[9].read_at).toBeNull();

    await store.dispatch('notifications/applyReadReceipt', receipt);
    expect(closeReadPopupNotifications).toHaveBeenCalledExactlyOnceWith(
      receipt
    );
    expect(unReadCount).toHaveBeenCalledOnce();
    expect(store.state.notifications.records[9].read_at).toBe(receipt.read_at);
  });
});
