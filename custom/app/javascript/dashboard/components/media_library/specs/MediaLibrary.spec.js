import { mount, shallowMount, flushPromises } from '@vue/test-utils';
import { reactive } from 'vue';
import MediaLibrary from '../MediaLibrary.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const route = reactive({ params: { accountId: '1' } });
vi.mock('vue-router', () => ({ useRoute: () => route }));

describe('media library interface', () => {
  const item = {
    id: 5,
    filename: 'offer.pdf',
    content_type: 'application/pdf',
    byte_size: 100,
    public_url: '/public/media/token/offer.pdf',
  };
  let http;
  beforeEach(() => {
    route.params.accountId = '1';
    http = {
      get: vi.fn().mockResolvedValue({ data: { items: [item], total: 1 } }),
      delete: vi.fn(),
      post: vi.fn(),
    };
    vi.stubGlobal('axios', http);
  });
  afterEach(() => vi.unstubAllGlobals());

  it('runs a keyboard search once without submitting the surrounding campaign form', async () => {
    const wrapper = mount(MediaLibrary);
    await flushPromises();
    http.get.mockClear();
    const event = new KeyboardEvent('keydown', {
      key: 'Enter',
      bubbles: true,
      cancelable: true,
    });
    wrapper.find('input[type="text"]').element.dispatchEvent(event);
    await flushPromises();
    expect(http.get).toHaveBeenCalledTimes(1);
    expect(event.defaultPrevented).toBe(true);
    wrapper.unmount();
  });

  const button = (wrapper, label) =>
    wrapper
      .findAllComponents(Button)
      .find(b =>
        label === 'DELETE'
          ? b.attributes('title') === 'MEDIA_LIBRARY.DELETE'
          : b.props('label') === `MEDIA_LIBRARY.${label}`
      );

  it('requires confirmation before deleting and permits cancellation', async () => {
    const wrapper = shallowMount(MediaLibrary);
    await flushPromises();
    await button(wrapper, 'DELETE').vm.$emit('click');
    expect(wrapper.text()).toContain('MEDIA_LIBRARY.DELETE_WARNING');
    expect(http.delete).not.toHaveBeenCalled();
    await button(wrapper, 'CANCEL').vm.$emit('click');
    expect(wrapper.text()).not.toContain('MEDIA_LIBRARY.DELETE_WARNING');
    await button(wrapper, 'DELETE').vm.$emit('click');
    await button(wrapper, 'CONFIRM_DELETE').vm.$emit('click');
    await flushPromises();
    expect(http.delete).toHaveBeenCalledWith(
      '/api/v1/accounts/1/media_library_items/5',
      expect.any(Object)
    );
    wrapper.unmount();
  });

  it('shows compatible upload types and emits the chosen file', async () => {
    const wrapper = shallowMount(MediaLibrary, {
      props: { format: 'DOCUMENT', selectable: true },
    });
    await flushPromises();
    expect(wrapper.find('input[type="file"]').attributes('accept')).toBe(
      'application/pdf'
    );
    await button(wrapper, 'SELECT').vm.$emit('click');
    expect(wrapper.emitted('select')).toEqual([[item]]);
    wrapper.unmount();
  });

  it('opens the file chooser from the upload button without submitting a campaign', async () => {
    const wrapper = mount(MediaLibrary);
    await flushPromises();
    const input = wrapper.find('input[type="file"]');
    const click = vi.spyOn(input.element, 'click').mockImplementation(() => {});
    await button(wrapper, 'UPLOAD').trigger('click');
    expect(click).toHaveBeenCalledOnce();
    expect(button(wrapper, 'UPLOAD').attributes('type')).toBe('button');
    expect(http.post).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('only shows pagination when more than one page is available', async () => {
    const wrapper = mount(MediaLibrary);
    await flushPromises();
    expect(button(wrapper, 'NEXT')).toBeUndefined();
    http.get.mockResolvedValue({ data: { items: [item], total: 26 } });
    await button(wrapper, 'SEARCH').vm.$emit('click');
    await flushPromises();
    expect(button(wrapper, 'NEXT').attributes('disabled')).toBeUndefined();
    expect(button(wrapper, 'PREVIOUS').attributes('disabled')).toBeDefined();
    wrapper.unmount();
  });

  it('clears delete confirmation when switching accounts', async () => {
    const wrapper = shallowMount(MediaLibrary);
    await flushPromises();
    await button(wrapper, 'DELETE').vm.$emit('click');
    route.params.accountId = '2';
    await flushPromises();
    expect(wrapper.text()).not.toContain('MEDIA_LIBRARY.DELETE_WARNING');
    expect(http.delete).not.toHaveBeenCalled();
    wrapper.unmount();
  });
});
