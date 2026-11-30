import { ref } from 'vue';
import { shallowMount, flushPromises } from '@vue/test-utils';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import InteractiveMediaUpload from '../InteractiveMediaUpload.vue';
import InteractivePollResults from '../InteractivePollResults.vue';
import InteractiveInput from '../InteractiveInput.vue';
import InteractiveCarouselEditor from '../InteractiveCarouselEditor.vue';
import { newDraft, interactivePayload } from '../interactiveDraft';
import { uploadInteractiveMedia, getPollResults } from '../interactiveApi';
const context = vi.hoisted(() => ({}));

vi.mock('../interactiveApi', () => ({
  uploadInteractiveMedia: vi.fn(),
  getPollResults: vi.fn(),
}));
vi.mock('vuex', () => ({
  useStore: () => ({ getters: { getCurrentAccountId: 1 } }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/components-next/message/provider', () => ({
  useMessageContext: () => ({
    id: ref(9),
    conversationId: ref(42),
    sourceId: ref('poll-id'),
    contentAttributes: context.attributes,
  }),
}));

const mountUpload = () =>
  shallowMount(InteractiveMediaUpload, {
    props: {
      accountId: 1,
      conversationId: 42,
      mediaType: 'imageUrl',
      modelValue: '',
    },
  });
const pickFile = async (wrapper, type) => {
  const input = wrapper.get('input');
  Object.defineProperty(input.element, 'files', {
    value: [new File(['data'], 'file', { type })],
    configurable: true,
  });
  await input.trigger('change');
  await flushPromises();
};

describe('interactive tools', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    context.attributes = ref({});
  });

  it('uploads to the captured conversation and returns the media URL', async () => {
    uploadInteractiveMedia.mockResolvedValueOnce({
      data: { url: 'https://example.org/image.png' },
    });
    const wrapper = mountUpload();
    await pickFile(wrapper, 'image/png');
    expect(uploadInteractiveMedia).toHaveBeenCalledWith(
      1,
      42,
      expect.any(File)
    );
    expect(wrapper.emitted('update:modelValue')[0]).toEqual([
      'https://example.org/image.png',
    ]);
    expect(wrapper.emitted('uploading')).toEqual([[true], [false]]);
  });

  it('rejects unsupported files before upload', async () => {
    const wrapper = mountUpload();
    await pickFile(wrapper, 'application/pdf');
    expect(uploadInteractiveMedia).not.toHaveBeenCalled();
    expect(wrapper.get('[role="alert"]').text()).toContain('ERRORS.MEDIA');
  });

  it('preserves the URL and unlocks the editor on upload failure', async () => {
    uploadInteractiveMedia.mockRejectedValueOnce(new Error('offline'));
    const wrapper = mountUpload();
    await pickFile(wrapper, 'image/png');
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    expect(wrapper.emitted('uploading').at(-1)).toEqual([false]);
    expect(wrapper.get('[role="alert"]').text()).toContain('ERRORS.UPLOAD');
  });

  it('loads poll totals only on demand and keeps the last snapshot on failure', async () => {
    getPollResults.mockResolvedValueOnce({
      data: {
        available: true,
        total_votes: 2,
        revision: 2,
        options: [{ name: 'Morning', count: 2 }],
      },
    });
    const wrapper = shallowMount(InteractivePollResults);
    expect(getPollResults).not.toHaveBeenCalled();
    await wrapper.find('button-stub').trigger('click');
    await flushPromises();
    expect(getPollResults).toHaveBeenCalledWith(1, 42, 9);
    expect(wrapper.text()).toContain('Morning: 2');
    getPollResults.mockRejectedValueOnce(new Error('offline'));
    await wrapper.find('button-stub').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Morning: 2');
    expect(wrapper.get('[role="alert"]').text()).toContain('ERRORS.RESULTS');
  });

  it('renders persisted counts and updates them from message websocket metadata', async () => {
    context.attributes.value = {
      evolution_go_poll_results: {
        available: true,
        total_votes: 1,
        revision: 1,
        options: [{ name: 'Morning', count: 1 }],
      },
    };
    const wrapper = shallowMount(InteractivePollResults);
    expect(wrapper.text()).toContain('Morning: 1');
    context.attributes.value = {
      evolution_go_poll_results: {
        available: true,
        total_votes: 2,
        revision: 2,
        options: [{ name: 'Morning', count: 2 }],
      },
    };
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Morning: 2');
    expect(getPollResults).not.toHaveBeenCalled();
  });

  it('does not overwrite a websocket update with an older in-flight manual response', async () => {
    let complete;
    getPollResults.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          complete = resolve;
        })
    );
    const wrapper = shallowMount(InteractivePollResults);
    await wrapper.find('button-stub').trigger('click');
    context.attributes.value = {
      evolution_go_poll_results: {
        available: true,
        total_votes: 2,
        revision: 2,
        options: [{ name: 'Morning', count: 2 }],
      },
    };
    await wrapper.vm.$nextTick();
    complete({
      data: {
        available: true,
        total_votes: 1,
        revision: 1,
        options: [{ name: 'Morning', count: 1 }],
      },
    });
    await flushPromises();
    expect(wrapper.text()).toContain('Morning: 2');
  });

  it('shows translated field errors after blur', async () => {
    const wrapper = shallowMount(InteractiveInput, {
      props: { path: 'buttons.0.value' },
      global: {
        provide: {
          evolutionGoValidation: {
            submitted: ref(false),
            errors: ref({ 'buttons.0.value': 'URL' }),
          },
        },
      },
    });
    const input = wrapper.findComponent({ name: 'Input' });
    expect(input.props('message')).toBe('');
    input.vm.$emit('blur');
    await wrapper.vm.$nextTick();
    expect(input.props('message')).toContain('ERRORS.URL');
  });

  it('keeps newer manual counts when an unrelated update carries older metadata', async () => {
    const old = {
      available: true,
      revision: 1,
      total_votes: 1,
      options: [{ name: 'Morning', count: 1 }],
    };
    context.attributes.value = { evolution_go_poll_results: old };
    const wrapper = shallowMount(InteractivePollResults);
    getPollResults.mockResolvedValueOnce({
      data: {
        available: true,
        revision: 2,
        total_votes: 2,
        options: [{ name: 'Morning', count: 2 }],
      },
    });
    await wrapper.find('button-stub').trigger('click');
    await flushPromises();
    context.attributes.value = JSON.parse(
      JSON.stringify({ evolution_go_poll_results: old })
    );
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Morning: 2');
    getPollResults.mockResolvedValueOnce({ data: { available: false } });
    await wrapper.find('button-stub').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Morning: 2');
  });

  it('clears the previous media when switching between image and video', async () => {
    const draft = newDraft();
    draft.type = 'carousel';
    draft.cards[0].mediaUrl = 'https://example.org/image.png';
    const wrapper = shallowMount(InteractiveCarouselEditor, {
      props: { modelValue: draft.cards, accountId: 1, conversationId: 42 },
    });
    await wrapper.find('select').setValue('videoUrl');
    expect(draft.cards[0].mediaUrl).toBe('');
    expect(interactivePayload(draft).cards[0].header).not.toHaveProperty(
      'videoUrl'
    );
  });
});
