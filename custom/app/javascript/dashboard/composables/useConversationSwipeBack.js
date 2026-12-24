import { computed } from 'vue';
import { useEventListener, useWindowSize } from '@vueuse/core';
import { useRoute, useRouter } from 'vue-router';
import { useConversationRoutePath } from 'dashboard/composables/useConversationRoutePath';
import wootConstants from 'dashboard/constants/globals';
import { isPwaStandalone } from 'customDashboard/helper/pushHelper';

const MIN_SWIPE = 56;
const SCROLL_THRESHOLD = 12;
const HORIZONTAL_RATIO = 1.5;
const INTERACTIVE =
  'a, button, input, select, textarea, audio, video, pre, table, [contenteditable], [role="button"], [role="slider"]';

export function useMobileConversationLayout() {
  const { width } = useWindowSize();
  return computed(
    () =>
      width.value < wootConstants.SMALL_SCREEN_BREAKPOINT &&
      navigator.maxTouchPoints > 0 &&
      isPwaStandalone()
  );
}

export function useConversationSwipeBack(panel, enabled) {
  const router = useRouter();
  const route = useRoute();
  const { buildConversationListPath } = useConversationRoutePath();
  const target = computed(() => (enabled() ? panel.value : null));
  const passive = { passive: true };
  let start;

  const reset = () => {
    start = null;
  };

  const onStart = event => {
    reset();
    if (
      event.touches.length !== 1 ||
      event.target.closest(INTERACTIVE) ||
      window.getSelection()?.type === 'Range'
    ) {
      return;
    }
    const { clientX, clientY } = event.touches[0];
    start = { x: clientX, y: clientY, path: route.fullPath };
  };

  const onMove = event => {
    if (!start) return;
    if (event.touches.length !== 1) {
      reset();
      return;
    }
    const { clientX, clientY } = event.touches[0];
    const dy = Math.abs(clientY - start.y);
    // Once scrolling starts, a sideways drift must never leave the thread.
    const dx = clientX - start.x;
    if (dy >= SCROLL_THRESHOLD && dy >= Math.abs(dx)) reset();
    // A native horizontal fling can swallow the first tap back on the list.
    if (event.cancelable && dx > HORIZONTAL_RATIO * dy) event.preventDefault();
  };

  const onEnd = event => {
    const origin = start;
    reset();
    if (
      !origin ||
      event.touches.length ||
      origin.path !== route.fullPath ||
      window.getSelection()?.type === 'Range'
    ) {
      return;
    }
    const { clientX, clientY } = event.changedTouches[0];
    const dx = clientX - origin.x;
    const dy = Math.abs(clientY - origin.y);
    if (dx < MIN_SWIPE || dx < HORIZONTAL_RATIO * dy) return;

    // A notification can open a thread without a list in the browser history.
    const list = buildConversationListPath();
    if (router.options.history.state.back === list) router.back();
    else router.replace(list);
  };

  useEventListener(target, 'touchstart', onStart, passive);
  useEventListener(target, 'touchmove', onMove, { passive: false });
  useEventListener(target, 'touchcancel', reset, passive);
  useEventListener(target, 'touchend', onEnd, passive);
}
