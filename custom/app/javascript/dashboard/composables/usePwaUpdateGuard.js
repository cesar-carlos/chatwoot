import { inject, onMounted, onUnmounted } from 'vue';

export const PWA_UPDATES = Symbol('pwaUpdates');

export function usePwaUpdateGuard(isBusy) {
  const updates = inject(PWA_UPDATES, null);
  if (!updates) return;

  onMounted(() => updates.guards.add(isBusy));
  onUnmounted(() => updates.guards.delete(isBusy));
}
