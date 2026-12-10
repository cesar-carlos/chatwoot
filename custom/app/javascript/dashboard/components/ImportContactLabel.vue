<script setup>
import { computed, ref, toRef, watch, onMounted } from 'vue';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useImportLabel } from 'customDashboard/composables/useImportLabel';
import AddLabel from 'dashboard/components-next/label/AddLabel.vue';
import Label from 'dashboard/components-next/label/Label.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  modelValue: { type: [Number, Array], default: null },
  multiple: { type: Boolean, default: false },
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
const createDialog = ref(null);
const {
  selected,
  selectedIds,
  unavailable,
  select,
  menuItems,
  busy,
  error,
  load,
  create,
} = useImportLabel(toRef(props, 'modelValue'), emit, toRef(props, 'multiple'));
const remove = id =>
  emit(
    'update:modelValue',
    props.multiple ? selectedIds.value.filter(value => value !== id) : null
  );
const openCreate = () => {
  title.value = '';
  createDialog.value.open();
};
const createLabel = async () => {
  if (!canCreate.value) return;
  if (await create(title.value)) createDialog.value?.close();
};
watch(
  [busy, unavailable],
  () => emit('busy', busy.value || unavailable.value),
  { immediate: true }
);
const preventSearchSubmit = event => {
  if (event.target.matches('input[type="search"]')) event.preventDefault();
};
onMounted(load);
</script>

<template>
  <div class="flex min-w-0 flex-col gap-2" @keydown.enter="preventSearchSubmit">
    <span class="text-heading-3 text-n-slate-12">{{ $t(titleKey) }}</span>
    <p v-if="helpKey" class="text-body-main text-n-slate-11">
      {{ $t(helpKey) }}
    </p>
    <div
      v-if="selected.length"
      class="flex min-w-0 flex-wrap items-center gap-2"
      :inert="busy ? '' : undefined"
    >
      <Label
        v-for="label in selected"
        :key="label.id"
        :label="label"
        compact
        class="max-w-full [&>span]:truncate"
      >
        <template #action>
          <Button
            type="button"
            size="xs"
            variant="ghost"
            color="slate"
            icon="i-lucide-x"
            :aria-label="$t('IMPORT_LABEL.REMOVE', { name: label.title })"
            @click="remove(label.id)"
          />
        </template>
      </Label>
    </div>
    <div
      class="flex flex-wrap items-center gap-2"
      :inert="busy ? '' : undefined"
    >
      <AddLabel
        :label-menu-items="menuItems"
        close-on-select
        @update-label="select($event.value)"
      />
      <Button
        v-if="canCreate"
        type="button"
        size="sm"
        variant="ghost"
        :label="$t('IMPORT_LABEL.NEW')"
        @click="openCreate"
      />
      <Button
        v-if="selectedIds.length"
        type="button"
        size="sm"
        variant="ghost"
        color="slate"
        :label="$t('IMPORT_LABEL.CLEAR')"
        @click="emit('update:modelValue', multiple ? [] : null)"
      />
    </div>
    <p v-if="error || unavailable" role="alert" class="text-n-ruby-9">
      {{ error || $t('IMPORT_LABEL.UNAVAILABLE') }}
    </p>
    <Button
      v-if="error"
      type="button"
      size="sm"
      :disabled="busy"
      :label="$t('IMPORT_LABEL.RETRY')"
      @click="load"
    />
    <Dialog
      v-if="canCreate"
      ref="createDialog"
      :title="$t('IMPORT_LABEL.NEW')"
      :confirm-button-label="$t('IMPORT_LABEL.CREATE')"
      :disable-confirm-button="busy || !title.trim() || !canCreate"
      :disable-close="busy"
      :is-loading="busy"
      overflow-y-auto
      @confirm="createLabel"
    >
      <div
        class="flex min-w-0 flex-col gap-3 py-1 pe-3"
        @keydown.enter.stop.prevent="createLabel"
      >
        <Input
          v-model="title"
          :disabled="busy || !canCreate"
          :label="$t('IMPORT_LABEL.NAME')"
        />
        <p class="text-body-main text-n-slate-11">
          {{ $t('IMPORT_LABEL.PERSISTENCE') }}
        </p>
        <p v-if="error" role="alert" class="text-n-ruby-9">{{ error }}</p>
      </div>
    </Dialog>
  </div>
</template>
