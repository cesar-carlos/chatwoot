import { computed, ref, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import API from 'customDashboard/api/contactLabelOperations';

const ACTIVE = ['preparing', 'queued', 'processing'];
const POLL_INTERVAL = 2000;

export function useContactLabelMaintenance(accountId, onFinished) {
  const { t } = useI18n();
  const operation = ref(null);
  const history = ref([]);
  const historyLoading = ref(false);
  const busy = ref(false);
  const requestError = ref('');
  const historyError = ref('');
  const error = computed(() => requestError.value || historyError.value);
  let historyRequest = 0;
  let generation = 0;
  let timer;
  let active = true;
  let finishedId;

  const invalidate = () => {
    generation += 1;
    clearTimeout(timer);
    operation.value = null;
    busy.value = false;
    requestError.value = '';
  };
  const accept = data => {
    operation.value = data;
    if (
      ['completed', 'completed_with_errors', 'failed'].includes(data.status) &&
      finishedId !== data.id
    ) {
      finishedId = data.id;
      onFinished();
    }
  };
  const request = async callback => {
    if (busy.value) return;
    const version = generation;
    busy.value = true;
    requestError.value = '';
    try {
      const { data } = await callback();
      if (active && version === generation) accept(data);
    } catch {
      if (active && version === generation)
        requestError.value = t('LABEL_MAINTENANCE.REQUEST_ERROR');
    } finally {
      if (active && version === generation) {
        busy.value = false;
        clearTimeout(timer);
        if (!requestError.value && ACTIVE.includes(operation.value?.status)) {
          timer = setTimeout(
            () => request(() => API.show(accountId, operation.value.id)),
            POLL_INTERVAL
          );
        }
      }
    }
  };
  function refresh() {
    return (
      operation.value && request(() => API.show(accountId, operation.value.id))
    );
  }
  const select = id => {
    invalidate();
    return request(() => API.show(accountId, id));
  };
  const prepare = payload => request(() => API.create(accountId, payload));
  const confirm = () =>
    request(() => API.confirm(accountId, operation.value.id));
  const resume = () => request(() => API.resume(accountId, operation.value.id));
  const loadHistory = async () => {
    historyLoading.value = true;
    historyRequest += 1;
    const requestId = historyRequest;
    historyError.value = '';
    const isCurrent = () => active && requestId === historyRequest;
    try {
      const { data } = await API.list(accountId);
      if (isCurrent()) history.value = data;
    } catch {
      if (isCurrent())
        historyError.value = t('LABEL_MAINTENANCE.REQUEST_ERROR');
    } finally {
      if (isCurrent()) historyLoading.value = false;
    }
  };
  onBeforeUnmount(() => {
    active = false;
    invalidate();
  });
  return {
    operation,
    history,
    historyLoading,
    busy,
    error,
    invalidate,
    prepare,
    confirm,
    resume,
    refresh,
    select,
    loadHistory,
  };
}
