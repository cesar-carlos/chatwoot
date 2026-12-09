import { mount, flushPromises } from '@vue/test-utils';
import { reactive } from 'vue';
import { createStore } from 'vuex';
import { describe, expect, it, vi } from 'vitest';
import NotificationPreferences from 'dashboard/routes/dashboard/settings/profile/NotificationPreferences.vue';
import NotificationEventDescription from 'customDashboard/components/notifications/NotificationEventDescription.vue';

const deviceStub = {
  name: 'PwaDeviceSettings',
  props: ['pushPreferencesReady', 'selectedPushFlags'],
  template: '<div />',
};
const render = (request, hash = '') => {
  const route = reactive({ hash });
  const store = createStore({
    state: { accountId: 1, flags: [] },
    getters: {
      getCurrentAccountId: state => state.accountId,
      'userNotificationSettings/getSelectedPushFlags': state => state.flags,
      'userNotificationSettings/getSelectedEmailFlags': () => [],
      getUISettings: () => ({}),
      'accounts/isFeatureEnabledonAccount': () => () => false,
    },
    mutations: {
      account: (state, accountId) => {
        state.accountId = accountId;
      },
      flags: (state, flags) => {
        state.flags = flags;
      },
    },
    actions: {
      'userNotificationSettings/get': async ({ commit }, accountId) => {
        commit('flags', await request(accountId));
      },
    },
  });
  const wrapper = mount(NotificationPreferences, {
    attachTo: document.body,
    global: {
      mocks: { $route: route },
      plugins: [store],
      stubs: {
        PwaDeviceSettings: deviceStub,
        TableHeaderCell: true,
        NextButton: true,
      },
    },
  });
  return {
    wrapper,
    store,
    route,
    device: () => wrapper.findComponent(deviceStub),
  };
};

describe('per-account event selection passed to the device', () => {
  it('includes the team event explanation in the desktop row and each mobile channel', async () => {
    const { wrapper } = render(vi.fn().mockResolvedValue([]));
    await flushPromises();
    const descriptions = wrapper
      .findAllComponents(NotificationEventDescription)
      .filter(component => component.props('description'));
    expect(descriptions).toHaveLength(4);
    descriptions.forEach(component => {
      expect(component.props('description')).toBe(
        'PROFILE_SETTINGS.FORM.NOTIFICATIONS.TYPES.TEAM_CONVERSATION_ASSIGNMENT_DESCRIPTION'
      );
    });
    wrapper.unmount();
  });
  it('associates each mobile label with its own visible-layout checkbox', async () => {
    const { wrapper } = render(vi.fn().mockResolvedValue([]));
    try {
      await flushPromises();
      const inputs = wrapper
        .findAll('input[type="checkbox"]')
        .map(input => input.element);
      expect(new Set(inputs.map(input => input.id)).size).toBe(inputs.length);
      wrapper.findAll('label[for]').forEach(label => {
        expect(label.element.control).toBe(
          label.element.parentElement.querySelector('input')
        );
      });
    } finally {
      wrapper.unmount();
    }
  });

  it('keeps a pop-up event unchecked when permission is denied', async () => {
    vi.stubGlobal('Notification', { permission: 'denied' });
    const { wrapper } = render(vi.fn().mockResolvedValue([]));
    try {
      await flushPromises();
      const input = wrapper.get(
        'input[value="popup_conversation_assignment"]'
      ).element;
      input.click();
      await flushPromises();
      expect(wrapper.vm.selectedPopupFlags).toEqual([]);
      expect(input.checked).toBe(false);
    } finally {
      wrapper.unmount();
      vi.unstubAllGlobals();
    }
  });

  it('focuses the event selection on arrival and on a same-page route change', async () => {
    const hash = '#profile-settings-notification-events';
    const { wrapper, route } = render(vi.fn().mockResolvedValue([]), hash);
    try {
      await flushPromises();
      const target = wrapper.get(hash).element;
      expect(document.activeElement).toBe(target);
      route.hash = '';
      wrapper.get('input').element.focus();
      await flushPromises();
      expect(document.activeElement).not.toBe(target);
      route.hash = hash;
      await flushPromises();
      expect(document.activeElement).toBe(target);
    } finally {
      wrapper.unmount();
    }
  });

  it('does not present unloaded preferences as an empty saved selection', async () => {
    let finish;
    const request = vi.fn(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    const { wrapper, device } = render(request);
    expect(device().props('pushPreferencesReady')).toBe(false);
    finish(['push_conversation_assignment']);
    await flushPromises();
    expect(device().props('pushPreferencesReady')).toBe(true);
    expect(device().props('selectedPushFlags')).toEqual([
      'push_conversation_assignment',
    ]);
    expect(
      wrapper
        .get('#profile-settings-notification-events')
        .attributes('tabindex')
    ).toBe('-1');
    wrapper.unmount();
  });
  it('keeps the empty selection unknown if loading fails', async () => {
    const { wrapper, device } = render(
      vi.fn().mockRejectedValue(new Error('offline'))
    );
    await flushPromises();
    expect(wrapper.vm.preferencesLoadError).toBe(true);
    expect(device().props('pushPreferencesReady')).toBe(false);
    wrapper.unmount();
  });
  it('hides guidance during saving and while a different account is loading', async () => {
    let finish;
    const request = vi
      .fn()
      .mockResolvedValueOnce([])
      .mockImplementationOnce(
        () =>
          new Promise(resolve => {
            finish = resolve;
          })
      );
    const { wrapper, store, device } = render(request);
    await flushPromises();
    expect(device().props('pushPreferencesReady')).toBe(true);
    wrapper.vm.notificationSettingsUpdating = true;
    await flushPromises();
    expect(device().props('pushPreferencesReady')).toBe(false);
    wrapper.vm.notificationSettingsUpdating = false;
    store.commit('account', 2);
    await flushPromises();
    expect(device().props('pushPreferencesReady')).toBe(false);
    finish(['push_conversation_mention']);
    await flushPromises();
    expect(device().props('pushPreferencesReady')).toBe(true);
    expect(device().props('selectedPushFlags')).toEqual([
      'push_conversation_mention',
    ]);
    expect(request).toHaveBeenLastCalledWith(2);
    wrapper.unmount();
  });
});
