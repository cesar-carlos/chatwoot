import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';

export function useContactLabelEditor(contactId) {
  const store = useStore();
  const { t } = useI18n();
  const busy = ref(false);
  const loadFailed = ref(false);
  let generation = 0;

  const load = async () => {
    generation += 1;
    const current = generation;
    busy.value = true;
    loadFailed.value = false;
    try {
      if (contactId.value)
        await store.dispatch('contactLabels/get', contactId.value);
    } catch {
      if (current !== generation) return;
      loadFailed.value = true;
      useAlert(t('LABEL_EDIT.LOAD_ERROR'));
    } finally {
      if (current === generation) busy.value = false;
    }
  };

  const change = async (title, remove) => {
    if (busy.value || loadFailed.value || !contactId.value) return;
    const current = generation;
    busy.value = true;
    try {
      await store.dispatch('contactLabels/update', {
        contactId: contactId.value,
        labelChanges: {
          add: remove ? [] : [title],
          remove: remove ? [title] : [],
        },
      });
    } catch {
      if (current === generation) useAlert(t('LABEL_EDIT.SAVE_ERROR'));
    } finally {
      if (current === generation) busy.value = false;
    }
  };

  watch(contactId, load, { immediate: true });
  return { busy, loadFailed, load, change };
}
