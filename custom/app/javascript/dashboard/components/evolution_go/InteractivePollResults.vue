<script setup>
import { ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import { useMessageContext } from 'dashboard/components-next/message/provider';
import { getPollResults } from './interactiveApi';

const { id, conversationId, sourceId, contentAttributes } = useMessageContext();
const store = useStore();
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
const busy = ref(false);
const error = ref('');
const results = ref(null);
const acceptResults = snapshot => {
  if (!snapshot?.available) {
    if (!results.value?.available) results.value = snapshot;
    return;
  }
  if (
    results.value?.available &&
    (snapshot.revision || 0) < (results.value.revision || 0)
  )
    return;
  results.value = snapshot;
  error.value = '';
};
watch(() => contentAttributes.value?.evolution_go_poll_results, acceptResults, {
  immediate: true,
});
async function refresh() {
  if (busy.value || !sourceId.value) return;
  busy.value = true;
  error.value = '';
  try {
    const { data } = await getPollResults(
      store.getters.getCurrentAccountId,
      conversationId.value,
      id.value
    );
    acceptResults(data);
  } catch {
    error.value = label('ERRORS.RESULTS');
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <div class="flex flex-col gap-2">
    <Button
      v-if="sourceId"
      :label="label('REFRESH_RESULTS')"
      size="sm"
      variant="ghost"
      :disabled="busy"
      :is-loading="busy"
      @click="refresh"
    />
    <p v-if="error" role="alert" class="text-xs text-n-ruby-11">{{ error }}</p>
    <template v-if="results?.available">
      <p class="text-xs">
        {{ label('TOTAL_VOTERS') }}: {{ results.total_votes }}
      </p>
      <p v-for="option in results.options" :key="option.name" class="text-sm">
        {{ option.name }}: {{ option.count }}
      </p>
      <p class="text-xs text-n-slate-11">{{ label('RESULTS_SNAPSHOT') }}</p>
    </template>
    <p v-else-if="results" class="text-xs text-n-slate-11">
      {{ label('NO_RESULTS') }}
    </p>
  </div>
</template>
