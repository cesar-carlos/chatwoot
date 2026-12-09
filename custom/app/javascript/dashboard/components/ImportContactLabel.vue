<script setup>
import { computed, ref, toRef, watch, onMounted } from 'vue';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useImportLabel } from 'customDashboard/composables/useImportLabel';
import AddLabel from 'dashboard/components-next/label/AddLabel.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  modelValue: { type: Number, default: null },
  titleKey: { type: String, default: 'IMPORT_LABEL.TITLE' },
  helpKey: { type: String, default: 'IMPORT_LABEL.HELP' },
  allowCreate: { type: Boolean, default: true },
});
const emit = defineEmits(['update:modelValue', 'busy']);
const { checkPermissions } = usePolicy();
const canCreate = computed(
  () => props.allowCreate && checkPermissions(['administrator', 'label_manage'])
);
const title = ref('');
const creating = ref(false);
const { selected, menuItems, busy, error, load, create } = useImportLabel(
  toRef(props, 'modelValue'),
  emit
);
watch(
  [busy, selected, () => props.modelValue],
  () =>
    emit('busy', busy.value || Boolean(props.modelValue && !selected.value)),
  { immediate: true }
);
onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-2" @keydown.enter.prevent>
    <span class="text-heading-3 text-n-slate-12">{{ $t(titleKey) }}</span>
    <p v-if="helpKey" class="text-body-main text-n-slate-11">
      {{ $t(helpKey) }}
    </p>
    <div class="flex flex-wrap items-center gap-2" :inert="busy">
      <span v-if="selected" class="text-n-slate-12">{{ selected.title }}</span>
      <Button
        v-if="modelValue"
        type="button"
        size="sm"
        variant="ghost"
        :label="$t('IMPORT_LABEL.CLEAR')"
        @click="emit('update:modelValue', null)"
      />
      <AddLabel
        :label-menu-items="menuItems"
        @update-label="emit('update:modelValue', $event.value)"
      />
      <Button
        v-if="canCreate"
        type="button"
        size="sm"
        variant="ghost"
        :label="$t('IMPORT_LABEL.NEW')"
        @click="creating = !creating"
      />
    </div>
    <p v-if="error" role="alert" class="text-n-ruby-9">{{ error }}</p>
    <Button
      v-if="error"
      type="button"
      size="sm"
      :disabled="busy"
      :label="$t('IMPORT_LABEL.RETRY')"
      @click="load"
    />
    <div v-if="creating && canCreate" class="flex flex-col gap-2">
      <Input
        v-model="title"
        :disabled="busy"
        :label="$t('IMPORT_LABEL.NAME')"
        @enter="create(title)"
      />
      <p class="text-body-main text-n-slate-11">
        {{ $t('IMPORT_LABEL.PERSISTENCE') }}
      </p>
      <Button
        type="button"
        :disabled="busy || !title.trim()"
        :label="$t('IMPORT_LABEL.CREATE')"
        @click="create(title)"
      />
    </div>
  </div>
</template>
