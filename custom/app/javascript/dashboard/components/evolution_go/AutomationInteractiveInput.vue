<script setup>
import { computed, provide, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import InteractiveFields from './InteractiveFields.vue';
import { fieldErrors } from './interactiveValidation';
import { actionDraft, actionParams } from './automationInteractive';

const params = defineModel({ type: [Array, Object], required: true });
const draft = ref(actionDraft(params.value));
const errors = computed(() => fieldErrors(draft.value));
provide('evolutionGoValidation', { errors, submitted: ref(true) });
const { t } = useI18n();
watch(
  draft,
  value => {
    params.value = actionParams(value);
  },
  { deep: true }
);
watch(params, value => {
  if (JSON.stringify(value) !== JSON.stringify(actionParams(draft.value))) {
    draft.value = actionDraft(value);
  }
});
</script>

<template>
  <div class="flex flex-col gap-3">
    <p class="text-sm text-n-slate-11">
      {{ t('AUTOMATION.INTERACTIVE_HELP') }}
    </p>
    <InteractiveFields v-model="draft" />
  </div>
</template>
