import { mount, flushPromises } from '@vue/test-utils';
import { beforeEach, describe, expect, it, vi } from 'vitest';
const api = vi.hoisted(() => ({
  environment: vi.fn(),
  ensure: vi.fn(),
  activate: vi.fn(),
  cookie: vi.fn(),
  route: vi.fn(),
  sendTest: vi.fn(),
  alert: vi.fn(),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRouter: () => ({
    push: api.route,
    currentRoute: { value: { name: 'home' } },
  }),
}));
vi.mock('shared/composables/useBranding', () => ({
  useBranding: () => ({ replaceInstallationName: value => value }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: api.alert }));
vi.mock('js-cookie', () => ({ default: { get: api.cookie } }));
vi.mock('customDashboard/helper/pushHelper', async () => {
  const actual = await vi.importActual('customDashboard/helper/pushHelper');
  return {
    ...actual,
    getPushEnvironment: api.environment,
    isPwaStandalone: () => true,
    ensurePushSubscription: api.ensure,
    requestAndSubscribe: api.activate,
    unsubscribePush: vi.fn(),
  };
});
vi.mock('customDashboard/api/notificationSubscription', () => ({
  testBrowserSubscription: api.sendTest,
}));
vi.mock('customDashboard/composables/usePwaInstallation', async () => {
  const { ref } = await import('vue');
  return {
    getInstallationPlatform: () => 'DESKTOP',
    isEmbeddedBrowser: () => false,
    usePwaInstallation: () => ({
      status: ref('installed'),
      promptInstall: vi.fn(),
      checkInstallability: vi.fn(),
    }),
  };
});
import PwaPushInvitation from 'customDashboard/components/pwa/PwaPushInvitation.vue';
import PwaDeviceSettings from 'customDashboard/components/pwa/PwaDeviceSettings.vue';
import {
  publishBrowserPushState,
  startBrowserPushResumeSync,
  stopBrowserPushResumeSync,
} from 'customDashboard/helper/pushResume';
import {
  beginPushLogout,
  startPushSession,
} from 'customDashboard/helper/pushSession';
import { pushInvitationKey } from 'customDashboard/composables/usePwaPushInvitation';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const subscribed = {
  status: 'subscribed',
  permission: 'granted',
  subscription: { endpoint: 'https://push.example.test/device' },
};
const user = { id: 7, accounts: [{ id: 2, status: 'active' }] };
const render = (component = PwaPushInvitation, props = {}) =>
  mount(component, {
    attachTo: document.body,
    props: {
      ...(component === PwaPushInvitation
        ? { user, accountId: 2, ready: true }
        : {}),
      ...props,
    },
    global: {
      stubs: {
        FluentIcon: true,
        OnClickOutside: {
          name: 'OnClickOutside',
          emits: ['trigger'],
          template: '<div><slot /></div>',
        },
        TeleportWithDirection: { template: '<div><slot /></div>' },
        Button: {
          props: ['label', 'disabled'],
          template:
            '<button type="button" :disabled="disabled">{{ label }}</button>',
        },
        ToggleSwitch: true,
      },
    },
  });
const action = (wrapper, key) =>
  wrapper.findAll('button').find(button => button.text().includes(key));

describe('guided notification permission UI', () => {
  beforeEach(() => {
    document.body.innerHTML = '';
    localStorage.clear();
    sessionStorage.clear();
    api.cookie.mockReturnValue(
      JSON.stringify({ uid: 'agent@example.com', client: 'test-client' })
    );
    startPushSession();
    api.environment.mockReturnValue({
      supported: true,
      permission: 'default',
      status: 'default',
    });
    api.activate.mockResolvedValue(subscribed);
    api.ensure.mockResolvedValue(subscribed);
    api.sendTest.mockResolvedValue({ data: { accepted: true } });
    Object.defineProperty(HTMLDialogElement.prototype, 'showModal', {
      configurable: true,
      value() {
        this.setAttribute('open', '');
      },
    });
    Object.defineProperty(HTMLDialogElement.prototype, 'close', {
      configurable: true,
      value() {
        this.removeAttribute('open');
        this.dispatchEvent(new Event('close'));
      },
    });
  });

  it('offers permission on first launch with an accessible dialog, not a native prompt', async () => {
    const wrapper = render();
    await flushPromises();
    expect(wrapper.get('dialog').attributes('aria-label')).toContain(
      'PUSH_INVITATION_TITLE'
    );
    expect(wrapper.get('dialog').attributes('open')).toBeDefined();
    expect(api.activate).not.toHaveBeenCalled();
    await action(wrapper, 'PUSH_ALLOW_ACTION').trigger('click');
    await flushPromises();
    expect(api.activate).toHaveBeenCalledOnce();
    await action(wrapper, 'PUSH_CHOOSE_EVENTS_ACTION').trigger('click');
    expect(api.route).toHaveBeenCalledWith({
      name: 'profile_settings_index',
      params: { accountId: 2 },
      hash: '#profile-settings-notification-events',
    });
    wrapper.unmount();
  });

  it('dismisses without subscribing and persists the invitation after native dialog closure', async () => {
    const wrapper = render();
    await flushPromises();
    wrapper.get('dialog').element.close();
    await flushPromises();
    expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
    expect(localStorage.getItem(pushInvitationKey(7))).toBe('shown');
    expect(localStorage.getItem('chatwoot_push_enabled')).toBeNull();
    expect(
      localStorage.getItem('chatwoot:push-enabled:v1:agent@example.com')
    ).toBeNull();
    expect(api.activate).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('Not now closes the invitation, while explicit retry remains available after failure', async () => {
    api.activate.mockRejectedValueOnce(new Error('delivery failure'));
    const wrapper = render();
    await flushPromises();
    await action(wrapper, 'PUSH_ALLOW_ACTION').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('PUSH_SUBSCRIPTION_ERROR');
    expect(action(wrapper, 'RETRY')).toBeDefined();
    await action(wrapper, 'PUSH_LATER_ACTION').trigger('click');
    await flushPromises();
    expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
    wrapper.unmount();
  });

  it('outside-click dismissal never asks for browser permission', async () => {
    const wrapper = render();
    await flushPromises();
    wrapper
      .findComponent(Dialog)
      .findComponent({ name: 'OnClickOutside' })
      .vm.$emit('trigger');
    await flushPromises();
    expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
    expect(api.activate).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('shows help instead of attempting a denied native permission request', async () => {
    api.environment.mockReturnValue({
      supported: true,
      permission: 'denied',
      status: 'denied',
    });
    const wrapper = render();
    await flushPromises();
    await action(wrapper, 'PUSH_HELP_ACTION').trigger('click');
    expect(api.activate).not.toHaveBeenCalled();
    expect(wrapper.text()).toContain('PUSH_RECHECK_ACTION');
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    await action(wrapper, 'PUSH_RECHECK_ACTION').trigger('click');
    await flushPromises();
    expect(api.ensure).toHaveBeenCalledWith({ recoverPermission: true });
    expect(wrapper.text()).toContain('PUSH_CHOOSE_EVENTS_ACTION');
    wrapper.unmount();
  });

  it('explains the one-time recovery invitation without changing preferences', async () => {
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    api.ensure.mockResolvedValue({
      status: 'unsubscribed',
      permission: 'granted',
    });
    localStorage.setItem('chatwoot_push_enabled', 'false');
    const wrapper = render();
    await flushPromises();
    expect(wrapper.text()).toContain('PUSH_RECOVERY_DESCRIPTION');
    expect(localStorage.getItem('chatwoot:push-recovery:v1:7')).toBe('shown');
    await action(wrapper, 'PUSH_LATER_ACTION').trigger('click');
    await flushPromises();
    expect(
      localStorage.getItem('chatwoot:push-enabled:v1:agent@example.com')
    ).toBeNull();
    wrapper.unmount();
  });

  it('settings provide a large explicit permission CTA', async () => {
    const wrapper = render(PwaDeviceSettings);
    expect(action(wrapper, 'PUSH_ALLOW_ACTION')).toBeDefined();
    await action(wrapper, 'PUSH_ALLOW_ACTION').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('PUSH_TEST_ACTION');
    wrapper.unmount();
  });

  it('opens permission from the test and sends only after permission and subscription are confirmed', async () => {
    const wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const dialog = wrapper.get('dialog[open]');
    expect(dialog.text()).toContain('PUSH_DIAGNOSTIC_DEFAULT');
    expect(api.activate).not.toHaveBeenCalled();
    expect(api.sendTest).not.toHaveBeenCalled();

    api.activate.mockImplementationOnce(() => {
      api.environment.mockReturnValue({
        supported: true,
        status: 'granted',
        permission: 'granted',
      });
      return Promise.resolve(subscribed);
    });
    await action(dialog, 'PUSH_ALLOW_ACTION').trigger('click');
    await flushPromises();
    expect(api.activate).toHaveBeenCalledOnce();
    expect(api.sendTest).toHaveBeenCalledOnce();
    expect(dialog.text()).toContain('PUSH_DIAGNOSTIC_ACCEPTED');
    wrapper.unmount();
  });

  it('resumes once on returning from settings even with repeated focus and visibility events', async () => {
    api.environment.mockReturnValue({
      supported: true,
      permission: 'denied',
      status: 'denied',
    });
    startBrowserPushResumeSync();
    const wrapper = render(PwaDeviceSettings);
    try {
      await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
      await flushPromises();
      expect(wrapper.get('dialog[open]').text()).toContain(
        'PUSH_TEST_AWAITING_PERMISSION'
      );
      api.ensure.mockResolvedValueOnce(api.environment());
      window.dispatchEvent(new Event('focus'));
      await flushPromises();
      expect(api.sendTest).not.toHaveBeenCalled();

      api.environment.mockReturnValue({
        supported: true,
        permission: 'granted',
        status: 'granted',
      });
      window.dispatchEvent(new Event('focus'));
      document.dispatchEvent(new Event('visibilitychange'));
      await flushPromises();
      window.dispatchEvent(new Event('focus'));
      await flushPromises();
      expect(api.sendTest).toHaveBeenCalledOnce();
      expect(api.sendTest).toHaveBeenCalledWith(
        subscribed.subscription.endpoint,
        expect.any(String)
      );
      expect(wrapper.get('dialog[open]').text()).toContain(
        'PUSH_DIAGNOSTIC_ACCEPTED'
      );
    } finally {
      wrapper.unmount();
      stopBrowserPushResumeSync();
    }
  });

  it('resumes from a fresh Home Screen window with the original ID even if the first response was lost', async () => {
    const prefs = render(PwaDeviceSettings, { accountId: 2 });
    await action(prefs, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const key = 'chatwoot:pending-push-test:v1:account:2';
    const { id } = JSON.parse(localStorage.getItem(key));
    prefs.unmount();
    sessionStorage.clear();

    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    let finish;
    api.sendTest.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    let home = render(PwaPushInvitation, { ready: false });
    await flushPromises();
    expect(api.sendTest).not.toHaveBeenCalled();
    await home.setProps({ ready: true });
    await flushPromises();
    expect(api.sendTest.mock.calls).toEqual([
      [subscribed.subscription.endpoint, id],
    ]);
    home.unmount();
    home = render();
    await flushPromises();
    finish({ data: { accepted: true } });
    await flushPromises();
    expect(api.sendTest.mock.calls).toEqual([
      [subscribed.subscription.endpoint, id],
      [subscribed.subscription.endpoint, id],
    ]);
    expect(home.get('dialog[open]').text()).toContain(
      'PUSH_DIAGNOSTIC_ACCEPTED'
    );
    expect(api.route).not.toHaveBeenCalled();
    expect(api.activate).not.toHaveBeenCalled();
    expect(localStorage.getItem(key)).toBeNull();
    home.unmount();
    home = render();
    await flushPromises();
    expect(api.sendTest).toHaveBeenCalledTimes(2);
    home.unmount();
  });

  it('keeps separate tests in two accounts and cancelling one leaves the other resumable', async () => {
    const first = render(PwaDeviceSettings, { accountId: 2 });
    await action(first, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const second = render(PwaDeviceSettings, { accountId: 3 });
    await action(second, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    second.get('dialog[open]').element.close();
    second.unmount();
    first.unmount();

    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    const home = render();
    await flushPromises();
    expect(home.get('dialog[open]').text()).toContain(
      'PUSH_DIAGNOSTIC_ACCEPTED'
    );
    expect(api.sendTest).toHaveBeenCalledOnce();
    home.unmount();
  });

  it('closes the waiting dialog when the same test is cancelled in another installed window', async () => {
    const prefs = render(PwaDeviceSettings, { accountId: 2 });
    await action(prefs, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const home = render();
    await flushPromises();
    expect(home.get('dialog[open]').text()).toContain(
      'PUSH_TEST_AWAITING_PERMISSION'
    );
    prefs.get('dialog[open]').element.close();
    window.dispatchEvent(
      new StorageEvent('storage', {
        storageArea: localStorage,
        key: 'chatwoot:pending-push-test:v1:account:2',
      })
    );
    await flushPromises();
    expect(home.find('dialog[open]').exists()).toBe(false);
    expect(api.sendTest).not.toHaveBeenCalled();
    prefs.unmount();
    home.unmount();
  });

  it('resumes a pending test saved by an older installed app with its original ID', async () => {
    const key = 'chatwoot:pending-push-test:v1';
    const id = crypto.randomUUID();
    localStorage.setItem(
      key,
      JSON.stringify({
        owner: JSON.stringify(['agent@example.com', 'test-client']),
        accountId: '2',
        id,
        expiresAt: Date.now() + 60000,
      })
    );
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    const home = render();
    await flushPromises();
    expect(api.sendTest.mock.calls).toEqual([
      [subscribed.subscription.endpoint, id],
    ]);
    expect(localStorage.getItem(key)).toBeNull();
    home.unmount();
  });

  it('keeps blocked permission guidance on the home screen and lets the client cancel there', async () => {
    api.environment.mockReturnValue({
      supported: true,
      permission: 'denied',
      status: 'denied',
    });
    const prefs = render(PwaDeviceSettings, { accountId: 2 });
    await action(prefs, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    prefs.unmount();
    const home = render();
    await flushPromises();
    expect(home.findAll('dialog[open]')).toHaveLength(1);
    expect(home.get('dialog[open]').text()).toContain('PUSH_DIAGNOSTIC_DENIED');
    home.get('dialog[open]').element.close();
    home.unmount();
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    const reopened = render();
    await flushPromises();
    expect(api.sendTest).not.toHaveBeenCalled();
    expect(api.activate).not.toHaveBeenCalled();
    reopened.unmount();
  });

  it.each(['other account', 'inactive membership', 'other session', 'expired'])(
    'does not resume a home screen request with %s',
    async scenario => {
      const prefs = render(PwaDeviceSettings, { accountId: 2 });
      await action(prefs, 'PUSH_TEST_ACTION').trigger('click');
      await flushPromises();
      prefs.unmount();
      api.environment.mockReturnValue({
        supported: true,
        permission: 'granted',
        status: 'granted',
      });
      const props = {};
      if (scenario === 'other account') {
        props.accountId = 3;
        props.user = { ...user, accounts: [{ id: 3, status: 'active' }] };
      }
      if (scenario === 'inactive membership')
        props.user = { ...user, accounts: [{ id: 2, status: 'inactive' }] };
      if (scenario === 'other session')
        api.cookie.mockReturnValue(
          JSON.stringify({ uid: 'agent@example.com', client: 'another' })
        );
      if (scenario === 'expired')
        vi.spyOn(Date, 'now').mockReturnValue(Date.now() + 11 * 60 * 1000);
      const home = render(PwaPushInvitation, props);
      try {
        await flushPromises();
        expect(home.find('dialog[open]').exists()).toBe(false);
        expect(api.sendTest).not.toHaveBeenCalled();
      } finally {
        home.unmount();
        vi.restoreAllMocks();
      }
    }
  );

  it('clears the durable request on logout before another home screen can resume it', async () => {
    const prefs = render(PwaDeviceSettings, { accountId: 2 });
    await action(prefs, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    prefs.unmount();
    beginPushLogout();
    expect(
      localStorage.getItem('chatwoot:pending-push-test:v1:account:2')
    ).toBeNull();
    startPushSession();
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    const home = render();
    await flushPromises();
    expect(api.sendTest).not.toHaveBeenCalled();
    home.unmount();
  });

  it('restores a reloaded page and reuses the same request ID after a lost response', async () => {
    let wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const key = 'chatwoot:pending-push-test:v1';
    const stored = sessionStorage.getItem(key);
    const { id } = JSON.parse(stored);
    // A document reload preserves the tab store and discards the old Vue instance.
    wrapper.unmount();
    sessionStorage.setItem(key, stored);
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    let finish;
    api.sendTest.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    wrapper = render(PwaDeviceSettings);
    await flushPromises();
    expect(api.sendTest).toHaveBeenCalledWith(
      subscribed.subscription.endpoint,
      id
    );
    const inFlight = sessionStorage.getItem(key);
    wrapper.unmount();
    sessionStorage.setItem(key, inFlight);
    wrapper = render(PwaDeviceSettings);
    await flushPromises();
    finish({ data: { accepted: true } });
    await flushPromises();
    expect(api.sendTest.mock.calls).toEqual([
      [subscribed.subscription.endpoint, id],
      [subscribed.subscription.endpoint, id],
    ]);
    expect(wrapper.get('dialog[open]').text()).toContain(
      'PUSH_DIAGNOSTIC_ACCEPTED'
    );
    expect(sessionStorage.getItem(key)).toBeNull();
    wrapper.unmount();
    wrapper = render(PwaDeviceSettings);
    await flushPromises();
    expect(api.sendTest).toHaveBeenCalledTimes(2);
    wrapper.unmount();
  });

  it.each(['expired', 'other session', 'other path'])(
    'discards a saved test on reload (%s)',
    async scenario => {
      const wrapper = render(PwaDeviceSettings);
      await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
      await flushPromises();
      const key = 'chatwoot:pending-push-test:v1';
      const saved = JSON.parse(sessionStorage.getItem(key));
      wrapper.unmount();
      if (scenario === 'expired') saved.expiresAt = Date.now() - 1;
      if (scenario === 'other path') saved.path = '/another-account';
      if (scenario === 'other session')
        api.cookie.mockReturnValue(
          JSON.stringify({ uid: 'agent@example.com', client: 'new-login' })
        );
      sessionStorage.setItem(key, JSON.stringify(saved));
      api.environment.mockReturnValue({
        supported: true,
        permission: 'granted',
        status: 'granted',
      });
      const reloaded = render(PwaDeviceSettings);
      await flushPromises();
      expect(api.sendTest).not.toHaveBeenCalled();
      expect(reloaded.find('dialog[open]').exists()).toBe(false);
      expect(sessionStorage.getItem(key)).toBeNull();
      reloaded.unmount();
    }
  );

  it('forgets the pending test when the client closes the dialog before granting permission', async () => {
    const wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    wrapper.get('dialog[open]').element.close();
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    publishBrowserPushState(subscribed);
    await flushPromises();
    expect(api.sendTest).not.toHaveBeenCalled();
    expect(wrapper.find('dialog[open]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('preserves an explicit device opt-out after notification permission is granted', async () => {
    localStorage.setItem('chatwoot:push-enabled:v1:agent@example.com', 'false');
    const wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    publishBrowserPushState({ status: 'unsubscribed', permission: 'granted' });
    await flushPromises();
    expect(wrapper.get('dialog[open]').text()).toContain(
      'PUSH_DIAGNOSTIC_OPT_OUT'
    );
    expect(api.activate).not.toHaveBeenCalled();
    expect(api.sendTest).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('cancels a resumed test when the dialog closes during subscription verification', async () => {
    const wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    let finish;
    api.ensure.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    publishBrowserPushState({ status: 'unsubscribed', permission: 'granted' });
    await flushPromises();
    expect(api.ensure).toHaveBeenCalledWith({ recoverPermission: true });
    wrapper.get('dialog[open]').element.close();
    finish(subscribed);
    await flushPromises();
    publishBrowserPushState(subscribed);
    await flushPromises();
    expect(api.sendTest).not.toHaveBeenCalled();
    expect(wrapper.find('dialog[open]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('opens installation instructions from the test in an iOS browser tab', async () => {
    api.environment.mockReturnValue({
      supported: false,
      permission: 'default',
      status: 'requires_install',
    });
    const wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const dialog = wrapper.get('dialog[open]');
    expect(dialog.text()).toContain('PUSH_DIAGNOSTIC_REQUIRES_INSTALL');
    expect(action(dialog, 'PUSH_ALLOW_ACTION')).toBeUndefined();
    expect(api.activate).not.toHaveBeenCalled();
    expect(api.sendTest).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('opens settings guidance from the test for blocked permission and rechecks on return', async () => {
    api.environment.mockReturnValue({
      supported: true,
      permission: 'denied',
      status: 'denied',
    });
    const wrapper = render(PwaDeviceSettings);
    await action(wrapper, 'PUSH_TEST_ACTION').trigger('click');
    await flushPromises();
    const dialog = wrapper.get('dialog[open]');
    expect(dialog.text()).toContain('PUSH_DIAGNOSTIC_DENIED');
    expect(api.activate).not.toHaveBeenCalled();
    expect(api.sendTest).not.toHaveBeenCalled();
    api.environment.mockReturnValue({
      supported: true,
      permission: 'granted',
      status: 'granted',
    });
    await action(dialog, 'PUSH_RECHECK_ACTION').trigger('click');
    await flushPromises();
    expect(dialog.text()).toContain('PUSH_DIAGNOSTIC_ACCEPTED');
    expect(api.sendTest).toHaveBeenCalledOnce();
    expect(action(wrapper, 'PUSH_RECHECK_ACTION')).toBeUndefined();
    wrapper.unmount();
  });
});
