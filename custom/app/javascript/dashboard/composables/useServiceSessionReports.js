import { ref } from 'vue';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import ServiceSessionReportsAPI from 'dashboard/api/serviceSessionReports';

export function useServiceSessionReports(onError) {
  const summary = ref(null);
  const tabData = ref({});
  const { run, abort, isPending: isLoading } = useAbortableRequest();

  const reset = () => {
    abort();
    summary.value = null;
    tabData.value = {};
  };

  const fetchReport = async (tabId, params, force = false) => {
    // Switching to a cached tab must also cancel the previous tab's request.
    abort();
    if (!force && tabId !== 'summary' && tabData.value[tabId]) return;
    if (tabId === 'summary') summary.value = null;
    else delete tabData.value[tabId];

    try {
      const response = await run(async signal => {
        const result = await ServiceSessionReportsAPI[tabId](params, {
          signal,
        });
        // Also protect against transports that complete after cancellation.
        return signal.aborted ? undefined : result;
      });
      if (!response) return;
      if (tabId === 'summary') summary.value = response.data;
      else tabData.value[tabId] = response.data;
    } catch {
      onError();
    }
  };

  return { summary, tabData, isLoading, reset, fetchReport };
}
