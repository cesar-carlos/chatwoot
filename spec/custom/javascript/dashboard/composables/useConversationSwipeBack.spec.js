import { mount } from '@vue/test-utils';
import { nextTick, ref } from 'vue';
import {
  useConversationSwipeBack,
  useMobileConversationLayout,
} from 'customDashboard/composables/useConversationSwipeBack';

const { route, router, standalone } = vi.hoisted(() => ({
  route: {
    name: 'conversation_through_inbox',
    params: { accountId: '2', inbox_id: '7' },
  },
  router: {
    back: vi.fn(),
    replace: vi.fn(),
    options: { history: { state: {} } },
  },
  standalone: vi.fn(),
}));
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => router,
}));
vi.mock('customDashboard/helper/pushHelper', () => ({
  isPwaStandalone: standalone,
}));

const list = '/app/accounts/2/inbox/7';
const start = { clientX: 38, clientY: 210 };
const right = { clientX: 120, clientY: 220 };
let wrapper;
const mountThread = async () => {
  wrapper = mount({
    setup() {
      const panel = ref(null);
      const mobile = useMobileConversationLayout();
      useConversationSwipeBack(panel, () => mobile.value);
      return { panel };
    },
    template:
      '<div ref="panel"><span>Message</span><input type="range" /></div>',
  });
  await nextTick();
};

const touch = (type, points, selector = 'span') =>
  wrapper
    .get(selector)
    .trigger(type, { touches: points, changedTouches: points });
const finish = (point = right) =>
  wrapper
    .get('span')
    .trigger('touchend', { touches: [], changedTouches: [point] });

describe('mobile conversation back gesture', () => {
  beforeEach(() => {
    route.fullPath = list + '/conversations/42';
    router.options.history.state.back = list;
    standalone.mockReturnValue(true);
    vi.stubGlobal('innerWidth', 390);
    vi.stubGlobal('navigator', { maxTouchPoints: 1 });
  });

  afterEach(() => {
    wrapper.unmount();
    vi.unstubAllGlobals();
  });

  it('uses the final finger position for a quick swipe and goes back once', async () => {
    await mountThread();
    await touch('touchstart', [start]);
    await finish();
    await finish();
    expect(router.back).toHaveBeenCalledTimes(1);
    expect(router.replace).not.toHaveBeenCalled();
  });

  it('returns a deep link to its own inbox instead of another account', async () => {
    router.options.history.state.back = '/app/accounts/1/dashboard';
    await mountThread();
    await touch('touchstart', [start]);
    await finish();
    expect(router.replace).toHaveBeenCalledWith(list);
    expect(router.back).not.toHaveBeenCalled();
  });

  it.each([
    ['short', 70, 210],
    ['left', 0, 210],
    ['diagonal', 145, 300],
    ['vertical', 40, 40],
  ])('ignores a %s movement', async (_, clientX, clientY) => {
    await mountThread();
    await touch('touchstart', [start]);
    await finish({ clientX, clientY });
    expect(router.back).not.toHaveBeenCalled();
  });

  it('ignores scrolling, multi-touch, cancellation and interactive controls', async () => {
    await mountThread();
    await touch('touchstart', [start]);
    await touch('touchmove', [{ clientX: 40, clientY: 160 }]);
    await finish();
    await touch('touchstart', [start]);
    await touch('touchstart', [start, right]);
    await finish();
    await touch('touchstart', [start]);
    await touch('touchcancel', []);
    await finish();
    await touch('touchstart', [start], 'input');
    await finish();
    expect(router.back).not.toHaveBeenCalled();
  });

  it('only prevents native panning for a rightward gesture', async () => {
    await mountThread();
    const move = point => {
      const event = new Event('touchmove', { bubbles: true, cancelable: true });
      Object.assign(event, { touches: [point] });
      wrapper.get('span').element.dispatchEvent(event);
      return event.defaultPrevented;
    };
    await touch('touchstart', [start]);
    expect(move({ clientX: 38, clientY: 100 })).toBe(false);
    await touch('touchstart', [start]);
    expect(move(right)).toBe(true);
  });

  it.each([
    [390, false, 1],
    [768, true, 1],
    [390, true, 0],
  ])(
    'leaves regular navigation alone at width %i, standalone %s, touch points %i',
    async (width, installed, maxTouchPoints) => {
      vi.stubGlobal('innerWidth', width);
      vi.stubGlobal('navigator', { maxTouchPoints });
      standalone.mockReturnValue(installed);
      await mountThread();
      await touch('touchstart', [start]);
      await finish();
      expect(router.back).not.toHaveBeenCalled();
    }
  );
});
