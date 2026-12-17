<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import MediaLibrary from './MediaLibrary.vue';

const props = defineProps({ format: { type: String, required: true } });
const emit = defineEmits(['select']);
const { t } = useI18n();
const open = ref(false);
watch(
  () => props.format,
  () => {
    open.value = false;
  }
);
const select = item => {
  if (item.campaign_format !== props.format) return;
  emit('select', item);
  open.value = false;
};
</script>

<template>
  <div
    v-if="['IMAGE', 'DOCUMENT'].includes(format)"
    class="flex flex-col gap-3"
  >
    <Button
      type="button"
      :label="t(open ? 'MEDIA_LIBRARY.CLOSE' : 'MEDIA_LIBRARY.CHOOSE')"
      @click="open = !open"
    />
    <MediaLibrary v-if="open" :format="format" selectable @select="select" />
  </div>
  <template v-else />
</template>
