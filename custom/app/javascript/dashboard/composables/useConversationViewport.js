import { computed, watch } from 'vue';
import {
  useCssVar,
  useElementSize,
  useEventListener,
  useResizeObserver,
} from '@vueuse/core';

// Reserve space for the latest bubble below the floating controls.
const VERTICAL_SHORTCUTS_HEIGHT = 280;
const HORIZONTAL_SHORTCUTS_HEIGHT = 128;
const COMPOSER_CLEARANCE = 24; // Bottom margin plus the resize handle.

export function useMobileTimeline({
  enabled,
  timelineHeight,
  composer,
  containerHeight,
  topBannerHeight,
}) {
  const { height } = useElementSize(() => (enabled() ? composer.value : null));
  const composerOverflows = computed(
    () =>
      enabled() &&
      height.value + topBannerHeight.value + COMPOSER_CLEARANCE >
        containerHeight.value
  );
  const shortcutLayout = computed(() => {
    if (!enabled()) return '';
    if (timelineHeight.value < HORIZONTAL_SHORTCUTS_HEIGHT) {
      return '[&~.conversation-shortcuts]:!hidden';
    }
    if (timelineHeight.value < VERTICAL_SHORTCUTS_HEIGHT) {
      return '[&~.conversation-shortcuts]:!top-16 [&~.conversation-shortcuts]:!flex-row';
    }
    return '';
  });
  return { composerOverflows, shortcutLayout };
}

export function useConversationViewport(conversation, enabled) {
  const viewport = window.visualViewport;
  if (!viewport) return;

  const frame = computed(() =>
    enabled() ? conversation.value?.parentElement : null
  );
  const insets = useCssVar('--conversation-insets', conversation);

  // The keyboard can both shrink and pan the visible area. Measure against
  // the unchanged flex parent so banners and native resizing are counted once.
  const update = () => {
    if (!frame.value || viewport.scale !== 1) {
      insets.value = undefined;
      return;
    }
    const { top, bottom } = frame.value.getBoundingClientRect();
    const start = Math.max(0, viewport.offsetTop - top);
    const end = Math.max(0, bottom - viewport.offsetTop - viewport.height);
    insets.value = start || end ? `${start}px ${end}px` : undefined;
  };

  watch(frame, update, { flush: 'post' });
  useResizeObserver(frame, update);
  useEventListener(
    () => (frame.value ? viewport : null),
    ['resize', 'scroll'],
    update,
    { passive: true }
  );
}
