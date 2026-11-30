import { ref, watch } from 'vue';
import { newDraft } from './interactiveDraft';

export function useInteractiveDraft(key, onError) {
  const draft = ref(newDraft());
  try {
    const saved = JSON.parse(localStorage.getItem(key));
    if (saved?.version === 1) draft.value = { ...newDraft(), ...saved.draft };
  } catch {
    onError();
  }
  watch(
    draft,
    value => {
      try {
        localStorage.setItem(key, JSON.stringify({ version: 1, draft: value }));
      } catch {
        onError();
      }
    },
    { deep: true, flush: 'sync' }
  );
  const clear = () => {
    draft.value = newDraft();
    try {
      localStorage.removeItem(key);
    } catch {
      onError();
    }
  };
  return { draft, clear };
}
