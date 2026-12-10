<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';

import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

const props = defineProps({
  // FORK: Import selectors close after each choice without changing other consumers.
  closeOnSelect: { type: Boolean, default: false },
  labelMenuItems: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['updateLabel']);

const { t } = useI18n();

const showDropdown = ref(false);
const trigger = ref(null);
// FORK: Closing the picker also prevents clicks reaching the file input below it.
const selectLabel = item => {
  emit('updateLabel', item);
  if (props.closeOnSelect) {
    showDropdown.value = false;
    trigger.value?.focus();
  }
};
// FORK: Escape belongs to the parent dialog when the picker is already closed.
const closeOnEscape = event => {
  if (!showDropdown.value) return;
  event.preventDefault();
  event.stopPropagation();
  showDropdown.value = false;
  trigger.value?.focus();
};
</script>

<template>
  <div class="relative" @keydown.esc="closeOnEscape">
    <!-- FORK: Opening the picker must never submit an enclosing form. -->
    <button
      ref="trigger"
      type="button"
      class="flex items-center gap-1 px-2 py-1 rounded-md outline-dashed h-6 outline-1 outline-n-slate-6 hover:bg-n-alpha-2"
      :class="{ 'bg-n-alpha-2': showDropdown }"
      :aria-expanded="showDropdown"
      aria-haspopup="menu"
      @click="showDropdown = !showDropdown"
    >
      <span class="i-lucide-plus" />
      <span class="text-sm text-n-slate-11">
        {{ t('LABEL.TAG_BUTTON') }}
      </span>
    </button>
    <DropdownMenu
      v-if="showDropdown"
      v-on-clickaway="() => (showDropdown = false)"
      :menu-items="labelMenuItems"
      show-search
      class="z-[100] w-48 mt-2 ltr:left-0 rtl:right-0 top-full max-h-52"
      @action="selectLabel"
    >
      <template #thumbnail="{ item }">
        <div
          class="rounded-sm size-2"
          :style="{ backgroundColor: item.thumbnail.color }"
        />
      </template>
    </DropdownMenu>
  </div>
</template>
