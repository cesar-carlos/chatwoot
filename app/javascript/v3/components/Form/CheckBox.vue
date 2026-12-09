<script setup>
const props = defineProps({
  isChecked: {
    type: Boolean,
    default: false,
  },
  value: {
    type: String,
    default: null,
  },
});

const emit = defineEmits(['update']);

// FORK: the parent may decline a change (for example, after a permission prompt).
const requestChange = event => {
  const requested = event.target.checked;
  event.target.checked = props.isChecked;
  emit('update', props.value, requested);
};
</script>

<template>
  <input
    :id="value"
    :checked="isChecked"
    type="checkbox"
    :value="value"
    class="flex-shrink-0 mt-0.5 border-n-strong border bg-n-slate-2 checked:border-none checked:bg-n-brand shadow-sm appearance-none rounded-[4px] w-4 h-4 focus:ring-1 after:content-[''] after:text-white checked:after:content-['✓'] after:flex after:items-center after:justify-center after:text-center after:text-xs after:font-bold after:relative"
    @change="requestChange"
  />
</template>
