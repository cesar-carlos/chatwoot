<script setup>
import { computed, ref, toRef, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { useMediaLibrary } from './useMediaLibrary';

const props = defineProps({
  format: { type: String, default: '' },
  selectable: { type: Boolean, default: false },
});
defineEmits(['select']);
const { t } = useI18n();
const route = useRoute();
const accountId = computed(() => route.params.accountId);
const pendingDelete = ref(null);
const { items, total, page, query, loading, saving, notice, upload, remove, copy, search, navigate } =
  useMediaLibrary(accountId, toRef(props, 'format'));
const accept = computed(() => {
  if (props.format === 'IMAGE') return 'image/jpeg,image/png';
  if (props.format === 'DOCUMENT') return 'application/pdf';
  return 'image/jpeg,image/png,image/webp,application/pdf';
});
watch(accountId, () => { pendingDelete.value = null; });
const onUpload = async event => {
  const file = event.target.files[0];
  event.target.value = '';
  await upload(file);
};
const confirmDelete = async item => {
  await remove(item);
  pendingDelete.value = null;
};
</script>

<template>
  <section class="flex flex-col gap-4 w-full text-n-slate-12">
    <h2 class="text-heading-2">{{ t('MEDIA_LIBRARY.TITLE') }}</h2>
    <p class="text-sm text-n-slate-11">{{ t('MEDIA_LIBRARY.DESCRIPTION') }}</p>
    <label class="flex flex-col gap-2 text-sm">
      {{ t('MEDIA_LIBRARY.UPLOAD') }}
      <input type="file" :accept="accept" :disabled="saving" @change="onUpload" />
      <span class="text-n-slate-11">{{ t('MEDIA_LIBRARY.LIMITS') }}</span>
    </label>
    <div class="flex gap-2" @keydown.enter.prevent="search">
      <Input v-model="query" :placeholder="t('MEDIA_LIBRARY.SEARCH')" :maxlength="200" :disabled="saving" />
      <Button type="button" :label="t('MEDIA_LIBRARY.SEARCH')" :disabled="loading || saving" @click="search" />
    </div>
    <p v-if="notice" role="status">{{ t(`MEDIA_LIBRARY.${notice}`) }}</p>
    <p v-if="loading" role="status">{{ t('MEDIA_LIBRARY.LOADING') }}</p>
    <p v-else-if="!items.length">{{ t('MEDIA_LIBRARY.EMPTY') }}</p>
    <ul v-else class="flex flex-col gap-3">
      <li v-for="item in items" :key="item.id" class="border border-n-weak rounded-lg p-3 flex flex-col gap-2">
        <img v-if="item.content_type.startsWith('image/')" :src="item.public_url" :alt="item.filename" loading="lazy" class="w-24 h-24 object-contain" />
        <span class="break-all">{{ item.filename }}</span>
        <span class="text-sm text-n-slate-11">{{ (item.byte_size / 1024).toFixed(1) }} KB</span>
        <div class="flex gap-2 flex-wrap">
          <Button type="button" :label="t('MEDIA_LIBRARY.COPY')" @click="copy(item)" />
          <Button v-if="selectable" type="button" :label="t('MEDIA_LIBRARY.SELECT')" :disabled="saving || loading" @click="$emit('select', item)" />
          <Button type="button" color="slate" :label="t('MEDIA_LIBRARY.DELETE')" :disabled="saving" @click="pendingDelete = item.id" />
        </div>
        <div v-if="pendingDelete === item.id" class="flex flex-col gap-2" role="alert">
          <p>{{ t('MEDIA_LIBRARY.DELETE_WARNING') }}</p>
          <div class="flex gap-2">
            <Button type="button" :label="t('MEDIA_LIBRARY.CONFIRM_DELETE')" :disabled="saving" @click="confirmDelete(item)" />
            <Button type="button" :label="t('MEDIA_LIBRARY.CANCEL')" :disabled="saving" @click="pendingDelete = null" />
          </div>
        </div>
      </li>
    </ul>
    <div class="flex gap-2 items-center">
      <Button type="button" :label="t('MEDIA_LIBRARY.PREVIOUS')" :disabled="page === 1 || loading || saving" @click="navigate(-1)" />
      <span>{{ t('MEDIA_LIBRARY.TOTAL', { total }) }}</span>
      <Button type="button" :label="t('MEDIA_LIBRARY.NEXT')" :disabled="page * 25 >= total || loading || saving" @click="navigate(1)" />
    </div>
  </section>
</template>
