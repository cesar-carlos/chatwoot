<script setup>
import { computed, inject, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';

const props = defineProps({ path: { type: String, required: true } });
defineOptions({ inheritAttrs: false });
const validation = inject('evolutionGoValidation');
const touched = ref(false);
const { t } = useI18n();
const error = computed(
  () =>
    (touched.value || validation.submitted.value) &&
    validation.errors.value[props.path]
);
</script>

<template>
  <Input
    v-bind="$attrs"
    :message="
      error ? t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.ERRORS.${error}`) : ''
    "
    :message-type="error ? 'error' : 'info'"
    @blur="touched = true"
  />
</template>
