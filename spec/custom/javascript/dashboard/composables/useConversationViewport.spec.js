import { mount } from '@vue/test-utils';
import { nextTick, ref } from 'vue';
import {
  useConversationViewport,
  useMobileTimeline,
} from 'customDashboard/composables/useConversationViewport';

describe('mobile conversation viewport', () => {
  let wrapper;
  let viewport;
  let enabled;
  let bounds;

  const render = async () => {
    wrapper = mount({
      setup() {
        const root = ref(null);
        useConversationViewport(root, () => enabled.value);
        return { root };
      },
      template: '<section><div ref="root" /></section>',
    });
    vi.spyOn(wrapper.element, 'getBoundingClientRect').mockImplementation(
      () => bounds
    );
    await nextTick();
  };

  const insets = () =>
    wrapper.get('div').element.style.getPropertyValue('--conversation-insets');

  beforeEach(() => {
    bounds = { top: 0, bottom: 800 };
    enabled = ref(true);
    viewport = Object.assign(new EventTarget(), {
      height: 480,
      offsetTop: 0,
      scale: 1,
    });
    vi.stubGlobal('visualViewport', viewport);
  });

  afterEach(() => {
    wrapper.unmount();
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('handles an already open keyboard, native pan and closing without blur', async () => {
    bounds.top = 24;
    await render();
    expect(insets()).toBe('0px 320px');
    viewport.offsetTop = 120;
    viewport.dispatchEvent(new Event('scroll'));
    await nextTick();
    expect(insets()).toBe('96px 200px');
    viewport.offsetTop = 0;
    viewport.height = 800;
    viewport.dispatchEvent(new Event('resize'));
    await nextTick();
    expect(insets()).toBe('');
  });

  it('does not reserve space twice when the browser resizes the layout', async () => {
    bounds.bottom = viewport.height;
    await render();
    expect(insets()).toBe('');
  });

  it('leaves zoom and desktop alone and resumes when mobile returns', async () => {
    viewport.scale = 2;
    await render();
    expect(insets()).toBe('');
    viewport.scale = 1;
    viewport.dispatchEvent(new Event('resize'));
    await nextTick();
    expect(insets()).toBe('0px 320px');
    enabled.value = false;
    await nextTick();
    viewport.height = 520;
    viewport.dispatchEvent(new Event('resize'));
    await nextTick();
    expect(insets()).toBe('');
    enabled.value = true;
    await nextTick();
    expect(insets()).toBe('0px 280px');
  });

  it('keeps the native layout without a visual viewport', async () => {
    vi.stubGlobal('visualViewport', undefined);
    await render();
    expect(insets()).toBe('');
  });

  it('fits shortcuts and extra channel tools only in the mobile layout', async () => {
    const timelineHeight = ref(360);
    const containerHeight = ref(600);
    wrapper = mount({
      setup() {
        const composer = ref(null);
        const layout = useMobileTimeline({
          enabled: () => enabled.value,
          timelineHeight,
          composer,
          containerHeight,
          topBannerHeight: ref(40),
        });
        return { composer, ...layout };
      },
      template: '<div ref="composer" />',
    });
    await nextTick();
    expect(wrapper.vm.shortcutLayout).toBe('');
    expect(wrapper.vm.composerOverflows).toBe(false);
    timelineHeight.value = 180;
    expect(wrapper.vm.shortcutLayout).toContain('flex-row');
    timelineHeight.value = 60;
    containerHeight.value = 60;
    expect(wrapper.vm.shortcutLayout).toContain('hidden');
    expect(wrapper.vm.composerOverflows).toBe(true);
    enabled.value = false;
    expect(wrapper.vm.shortcutLayout).toBe('');
    expect(wrapper.vm.composerOverflows).toBe(false);
  });
});
