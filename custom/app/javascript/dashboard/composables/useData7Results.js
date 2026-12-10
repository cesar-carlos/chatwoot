import { ref, watch, onBeforeUnmount, onActivated, onDeactivated } from 'vue';
import API from '../api/data7Results';

export function useData7Results(importId, revision) {
  const result = ref('all');
  const page = ref(1);
  const rows = ref([]);
  const total = ref(0);
  const loading = ref(false);
  const downloading = ref(false);
  const error = ref(false);
  let controller;
  let requestVersion = 0;
  let active = true;

  const load = async () => {
    if (!active) return;
    controller?.abort();
    controller = new AbortController();
    requestVersion += 1;
    const version = requestVersion;
    loading.value = true;
    error.value = false;
    try {
      const response = await API.list(
        importId.value,
        { page: page.value, result: result.value },
        controller.signal
      );
      if (version !== requestVersion) return;
      rows.value = response.data.rows;
      total.value = response.data.total;
    } catch {
      if (version !== requestVersion) return;
      rows.value = [];
      total.value = 0;
      error.value = true;
    } finally {
      if (version === requestVersion) loading.value = false;
    }
  };
  const download = async () => {
    downloading.value = true;
    const requestedId = importId.value;
    try {
      const { data } = await API.download(requestedId, result.value);
      const url = URL.createObjectURL(data);
      const link = document.createElement('a');
      link.href = url;
      link.download = `data7-${requestedId}-results.csv`;
      link.click();
      URL.revokeObjectURL(url);
    } finally {
      downloading.value = false;
    }
  };
  watch([importId, result], () => {
    page.value = 1;
    rows.value = [];
  });
  watch([importId, result, page, revision], load, { immediate: true });
  const stop = () => {
    active = false;
    requestVersion += 1;
    controller?.abort();
    loading.value = false;
  };
  onDeactivated(stop);
  onBeforeUnmount(stop);
  onActivated(() => {
    if (active) return;
    active = true;
    load();
  });
  return {
    result,
    page,
    rows,
    total,
    loading,
    downloading,
    error,
    load,
    download,
  };
}
