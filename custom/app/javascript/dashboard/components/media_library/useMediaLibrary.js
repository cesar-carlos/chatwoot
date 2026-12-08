/* global axios */
import { ref, watch, onScopeDispose } from 'vue';
import { copyTextToClipboard } from 'shared/helpers/clipboard';

export function useMediaLibrary(accountId, format) {
  const items = ref([]);
  const total = ref(0);
  const page = ref(1);
  const query = ref('');
  const loading = ref(false);
  const saving = ref(false);
  const notice = ref('');
  let controller;
  let mutationController;

  const endpoint = () =>
    `/api/v1/accounts/${accountId.value}/media_library_items`;
  const load = async () => {
    controller?.abort();
    const request = new AbortController();
    controller = request;
    loading.value = true;
    notice.value = '';
    items.value = [];
    total.value = 0;
    try {
      const { data } = await axios.get(endpoint(), {
        signal: request.signal,
        params: {
          page: page.value,
          query: query.value,
          format_filter: format.value || undefined,
        },
      });
      if (request.signal.aborted) return;
      items.value = data.items;
      total.value = data.total;
    } catch (error) {
      if (!request.signal.aborted) notice.value = 'LOAD_ERROR';
    } finally {
      if (!request.signal.aborted) loading.value = false;
    }
  };

  const mutate = async (action, clearSearch = false) => {
    if (saving.value) return;
    saving.value = true;
    const request = new AbortController();
    mutationController = request;
    notice.value = '';
    try {
      await action(request.signal);
      if (request.signal.aborted) return;
      page.value = 1;
      if (clearSearch) query.value = '';
      await load();
    } catch (error) {
      if (!request.signal.aborted) notice.value = 'SAVE_ERROR';
    } finally {
      if (!request.signal.aborted) saving.value = false;
    }
  };
  const upload = file => {
    if (!file) return Promise.resolve();
    const data = new FormData();
    data.append('file', file);
    if (format.value) data.append('format_filter', format.value);
    return mutate(signal => axios.post(endpoint(), data, { signal }), true);
  };
  const remove = item =>
    mutate(signal => axios.delete(`${endpoint()}/${item.id}`, { signal }));
  const copy = async item => {
    try {
      await copyTextToClipboard(item.public_url);
      notice.value = 'COPIED';
    } catch {
      notice.value = 'COPY_ERROR';
    }
  };
  const search = () => {
    page.value = 1;
    return load();
  };
  const navigate = delta => {
    page.value += delta;
    return load();
  };
  watch(
    [accountId, format],
    () => {
      mutationController?.abort();
      saving.value = false;
      page.value = 1;
      query.value = '';
      total.value = 0;
      load();
    },
    { immediate: true }
  );
  onScopeDispose(() => {
    controller?.abort();
    mutationController?.abort();
  });
  return {
    items,
    total,
    page,
    query,
    loading,
    saving,
    notice,
    load,
    upload,
    remove,
    copy,
    search,
    navigate,
  };
}
