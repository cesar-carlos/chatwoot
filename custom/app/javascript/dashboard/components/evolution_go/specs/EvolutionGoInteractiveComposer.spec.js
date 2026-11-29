import { beforeEach, describe, expect, it, vi } from 'vitest';
import { shallowMount, flushPromises } from '@vue/test-utils';
import EvolutionGoInteractiveComposer from '../EvolutionGoInteractiveComposer.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const { dispatch, close, alert } = vi.hoisted(() => ({
  dispatch: vi.fn(),
  close: vi.fn(),
  alert: vi.fn(),
}));
vi.mock('vuex', () => ({
  useStore: () => ({
    dispatch,
    getters: { getCurrentAccountId: 1, getCurrentUser: { id: 7 } },
  }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: alert }));

const mountComposer = props =>
  shallowMount(EvolutionGoInteractiveComposer, {
    props: {
      conversationId: 42,
      inbox: { channel_type: 'Channel::Whatsapp', provider: 'evolution_go' },
      ...props,
    },
    global: {
      stubs: {
        Dialog: {
          name: 'Dialog',
          template: '<div><slot /></div>',
          methods: { open: vi.fn(), close },
        },
      },
    },
  });

describe('Evolution Go composer', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    localStorage.clear();
  });

  it('is unavailable for other providers and restricted replies', () => {
    expect(mountComposer({ disabled: true }).find('button-stub').exists()).toBe(
      false
    );
    expect(
      mountComposer({
        inbox: {
          channel_type: 'Channel::Whatsapp',
          provider: 'whatsapp_cloud',
        },
      }).text()
    ).toBe('');
  });

  it('keeps reply context and sends metadata through the existing store', async () => {
    dispatch.mockResolvedValueOnce(undefined);
    const wrapper = mountComposer({ replyTo: 12 });
    wrapper.vm.draft.content = 'When?';
    wrapper.vm.draft.type = 'poll';
    wrapper.vm.draft.options = ['Morning', 'Evening'];
    wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('createPendingMessageAndSend', {
      conversationId: 42,
      message: 'When?',
      private: false,
      contentAttributes: {
        in_reply_to: 12,
        evolution_go_interactive: {
          type: 'poll',
          options: ['Morning', 'Evening'],
          maxAnswer: 1,
        },
      },
    });
    expect(close).toHaveBeenCalledOnce();
    expect(wrapper.emitted('sent')).toHaveLength(1);
  });

  it('keeps the draft on API errors and does not retry automatically', async () => {
    dispatch.mockRejectedValueOnce({
      response: { data: { error: 'Invalid message' } },
    });
    const wrapper = mountComposer();
    wrapper.vm.draft.content = 'When?';
    wrapper.vm.draft.type = 'poll';
    wrapper.vm.draft.options = ['Morning', 'Evening'];
    wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledOnce();
    expect(wrapper.vm.draft.content).toBe('When?');
    expect(close).not.toHaveBeenCalled();
    expect(wrapper.emitted('sent')).toBeUndefined();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'CONVERSATION.EVOLUTION_GO_INTERACTIVE.ERRORS.SEND'
    );
  });

  it('does not send a malformed draft', async () => {
    const wrapper = mountComposer();
    wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('restores a draft after remount and isolates conversations', () => {
    const first = mountComposer();
    first.vm.draft.content = 'Saved locally';
    first.unmount();
    const other = mountComposer({ conversationId: 43 });
    expect(other.vm.draft.content).toBe('');
    other.unmount();
    const restored = mountComposer();
    expect(restored.vm.draft.content).toBe('Saved locally');
    restored.vm.clear();
    restored.unmount();
    expect(mountComposer().vm.draft.content).toBe('');
  });
});
