import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import ChatgptConnection from './ChatgptConnection.vue';
import { connectionApi } from './connection';

vi.mock('./connection', () => ({ connectionApi: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: ref(1) }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref({ accounts: [{ id: 1, role: 'administrator' }] }),
}));

describe('Personal ChatGPT profile', () => {
  let api;
  beforeEach(() => {
    api = {
      status: vi.fn().mockResolvedValue({
        data: {
          enabled: true,
          ready: false,
          allowed: true,
          connected: false,
          provider: 'api',
        },
      }),
      pilot: vi.fn().mockResolvedValue({ data: { user_ids: [2] } }),
      savePilot: vi.fn().mockResolvedValue({}),
      save: vi.fn().mockResolvedValue({}),
      disconnect: vi.fn().mockResolvedValue({ data: { revoked: false } }),
      models: vi.fn().mockResolvedValue({
        data: { models: [{ slug: 'test', display_name: 'Test' }] },
      }),
    };
    connectionApi.mockReturnValue(api);
  });

  it('hides the integration while disabled', async () => {
    api.status.mockResolvedValue({ data: { enabled: false } });
    const wrapper = shallowMount(ChatgptConnection, {
      global: { stubs: { NextButton: false } },
    });
    await flushPromises();
    expect(wrapper.find('section').exists()).toBe(false);
    expect(api.pilot).not.toHaveBeenCalled();
  });

  it('shows pending approval and never offers a live login', async () => {
    const wrapper = shallowMount(ChatgptConnection, {
      global: { stubs: { NextButton: false } },
    });
    await flushPromises();
    expect(wrapper.text()).toContain('CHATGPT_CONNECTION.PENDING');
    expect(
      wrapper
        .findAllComponents(NextButton)
        .some(button => button.props('label') === 'CHATGPT_CONNECTION.CONNECT')
    ).toBe(false);
  });

  it('allows explicit selection of API without starting OAuth', async () => {
    api.status.mockResolvedValue({
      data: {
        enabled: true,
        ready: true,
        allowed: true,
        connected: true,
        provider: 'chatgpt',
        model: 'test',
      },
    });
    const wrapper = shallowMount(ChatgptConnection, {
      global: { stubs: { NextButton: false } },
    });
    await flushPromises();
    await wrapper.find('select').setValue('api');
    const button = wrapper
      .findAllComponents(NextButton)
      .find(item => item.props('label') === 'CHATGPT_CONNECTION.SAVE');
    await button.vm.$emit('click');
    await flushPromises();
    expect(api.save).toHaveBeenCalledWith({
      provider: 'api',
      model: 'test',
      preferences: {
        allow_api_dependencies: false,
        include_attachments: false,
      },
    });
  });

  it('reports uncertain remote revocation after disconnecting locally', async () => {
    api.status.mockResolvedValue({
      data: {
        enabled: true,
        ready: true,
        allowed: true,
        connected: true,
        provider: 'chatgpt',
      },
    });
    const wrapper = shallowMount(ChatgptConnection, {
      global: { stubs: { NextButton: false } },
    });
    await flushPromises();
    const button = wrapper
      .findAllComponents(NextButton)
      .find(item => item.props('label') === 'CHATGPT_CONNECTION.DISCONNECT');
    await button.vm.$emit('click');
    await flushPromises();
    expect(api.disconnect).toHaveBeenCalledOnce();
    expect(wrapper.text()).toContain('CHATGPT_CONNECTION.REVOKE_WARNING');
  });

  it('shows a load failure instead of silently hiding the connection', async () => {
    api.status.mockRejectedValue(new Error('network'));
    const wrapper = shallowMount(ChatgptConnection);
    await flushPromises();
    expect(wrapper.find('[role="alert"]').text()).toBe(
      'CHATGPT_CONNECTION.ERROR'
    );
  });
  it('does not reload or redirect after an action finishes on an unmounted profile', async () => {
    let finish;
    api.status.mockResolvedValue({
      data: { enabled: true, connected: true, provider: 'api' },
    });
    api.disconnect.mockImplementation(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    const wrapper = shallowMount(ChatgptConnection, {
      global: { stubs: { NextButton: false } },
    });
    await flushPromises();
    wrapper
      .findAllComponents(NextButton)
      .find(item => item.props('label') === 'CHATGPT_CONNECTION.DISCONNECT')
      .vm.$emit('click');
    wrapper.unmount();
    finish({ data: { revoked: true } });
    await flushPromises();
    expect(api.status).toHaveBeenCalledOnce();
  });
  it('saves attachment and billed-dependency consent only when explicitly selected', async () => {
    api.status.mockResolvedValue({
      data: {
        enabled: true,
        ready: true,
        allowed: true,
        connected: true,
        provider: 'chatgpt',
        model: 'test',
      },
    });
    const wrapper = shallowMount(ChatgptConnection, {
      global: { stubs: { NextButton: false } },
    });
    await flushPromises();
    const checkboxes = wrapper.findAll('input[type="checkbox"]');
    expect(checkboxes.every(input => !input.element.checked)).toBe(true);
    await checkboxes[0].setValue(true);
    await checkboxes[1].setValue(true);
    wrapper
      .findAllComponents(NextButton)
      .find(button => button.props('label') === 'CHATGPT_CONNECTION.SAVE')
      .vm.$emit('click');
    await flushPromises();
    expect(api.save).toHaveBeenCalledWith({
      provider: 'chatgpt',
      model: 'test',
      preferences: { allow_api_dependencies: true, include_attachments: true },
    });
  });
});
