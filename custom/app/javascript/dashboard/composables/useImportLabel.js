import { computed, ref, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import LabelsAPI from 'dashboard/api/labels';
import { getRandomColor } from 'dashboard/helper/labelColor';

export function useImportLabel(model, emit) {
  const { t } = useI18n();
  const labels = ref([]);
  const busy = ref(false);
  const error = ref('');
  let generation = 0;
  let active = true;
  onBeforeUnmount(() => {
    active = false;
    generation += 1;
  });
  const selected = computed(() =>
    labels.value.find(label => label.id === model.value)
  );
  const menuItems = computed(() =>
    labels.value.map(label => ({
      label: label.title,
      value: label.id,
      action: 'select',
      thumbnail: { name: label.title, color: label.color },
      isSelected: label.id === model.value,
    }))
  );

  const load = async () => {
    generation += 1;
    const version = generation;
    busy.value = true;
    error.value = '';
    try {
      const response = await LabelsAPI.get(true);
      if (version !== generation) return;
      labels.value = response.data.payload;
      if (
        model.value &&
        !labels.value.some(label => label.id === model.value)
      ) {
        error.value = t('IMPORT_LABEL.UNAVAILABLE');
      }
    } catch {
      if (version === generation) error.value = t('IMPORT_LABEL.LOAD_ERROR');
    } finally {
      if (version === generation) busy.value = false;
    }
  };

  const create = async title => {
    if (busy.value || !title.trim()) return;
    generation += 1;
    const version = generation;
    busy.value = true;
    error.value = '';
    try {
      const { data } = await LabelsAPI.create({
        title: title.trim().toLowerCase(),
        color: getRandomColor(),
        show_on_sidebar: false,
      });
      if (version !== generation) return;
      labels.value = [
        ...labels.value.filter(label => label.id !== data.id),
        data,
      ];
      emit('update:modelValue', data.id);
    } catch (failure) {
      if (version !== generation) return;
      await load();
      if (!active) return;
      error.value =
        failure?.response?.data?.message || t('IMPORT_LABEL.CREATE_ERROR');
    } finally {
      if (version === generation) busy.value = false;
    }
  };
  return { selected, menuItems, busy, error, load, create };
}
