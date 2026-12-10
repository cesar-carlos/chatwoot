import { computed, ref, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import LabelsAPI from 'dashboard/api/labels';
import { getRandomColor } from 'dashboard/helper/labelColor';

export function useImportLabel(model, emit, multiple) {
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
  const selectedIds = computed(() =>
    multiple.value ? (model.value ?? []) : [model.value].filter(Boolean)
  );
  const selected = computed(() =>
    labels.value.filter(label => selectedIds.value.includes(label.id))
  );
  const unavailable = computed(() =>
    selectedIds.value.some(id => !labels.value.some(label => label.id === id))
  );
  const select = id => {
    emit(
      'update:modelValue',
      multiple.value ? [...new Set([...selectedIds.value, id])] : id
    );
  };
  const menuItems = computed(() =>
    labels.value.map(label => ({
      label: label.title,
      value: label.id,
      action: 'select',
      thumbnail: { name: label.title, color: label.color },
      isSelected: selectedIds.value.includes(label.id),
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
    } catch {
      if (version === generation) error.value = t('IMPORT_LABEL.LOAD_ERROR');
    } finally {
      if (version === generation) busy.value = false;
    }
  };

  const create = async title => {
    if (busy.value || !title.trim()) return false;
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
      if (version !== generation) return false;
      labels.value = [
        ...labels.value.filter(label => label.id !== data.id),
        data,
      ];
      select(data.id);
      return true;
    } catch (failure) {
      if (version !== generation) return false;
      await load();
      if (!active) return false;
      error.value =
        failure?.response?.data?.message || t('IMPORT_LABEL.CREATE_ERROR');
    } finally {
      if (version === generation) busy.value = false;
    }
    return false;
  };
  return {
    selected,
    selectedIds,
    unavailable,
    select,
    menuItems,
    busy,
    error,
    load,
    create,
  };
}
