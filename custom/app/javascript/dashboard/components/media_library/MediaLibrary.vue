<script setup>
import { computed, ref, toRef, watch } from 'vue';
import { useRoute } from 'vue-router';
import { formatBytes } from 'shared/helpers/FileHelper';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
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
const fileInput = ref(null);
const {
  items,
  total,
  page,
  query,
  loading,
  saving,
  notice,
  upload,
  remove,
  copy,
  search,
  navigate,
} = useMediaLibrary(accountId, toRef(props, 'format'));
const accept = computed(() => {
  if (props.format === 'IMAGE') return 'image/jpeg,image/png';
  if (props.format === 'DOCUMENT') return 'application/pdf';
  return 'image/jpeg,image/png,image/webp,application/pdf';
});
watch(accountId, () => {
  pendingDelete.value = null;
});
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
  <section class="flex flex-col gap-6 w-full min-w-0 text-n-slate-12">
    <header class="flex flex-wrap items-start justify-between gap-4">
      <div class="flex-1 min-w-0">
        <h2 class="text-heading-2 mb-2">{{ t('MEDIA_LIBRARY.TITLE') }}</h2>
        <p class="text-sm text-n-slate-11 max-w-2xl mb-0">
          {{ t('MEDIA_LIBRARY.DESCRIPTION') }}
        </p>
      </div>
      <Button
        type="button"
        icon="i-lucide-upload"
        :label="t('MEDIA_LIBRARY.UPLOAD')"
        :is-loading="saving"
        :disabled="saving"
        @click="fileInput.click()"
      />
      <input
        ref="fileInput"
        class="hidden"
        type="file"
        :aria-label="t('MEDIA_LIBRARY.UPLOAD')"
        :accept="accept"
        :disabled="saving"
        @change="onUpload"
      />
    </header>
    <p class="text-xs text-n-slate-11 mb-0">{{ t('MEDIA_LIBRARY.LIMITS') }}</p>
    <div class="flex flex-wrap items-center justify-between gap-3">
      <div
        class="flex items-center gap-2 min-w-0 w-full sm:w-auto"
        @keydown.enter.prevent="search"
      >
        <Input
          v-model="query"
          class="flex-1 min-w-0"
          :placeholder="t('MEDIA_LIBRARY.SEARCH')"
          :aria-label="t('MEDIA_LIBRARY.SEARCH')"
          :maxlength="200"
          :disabled="saving"
        />
        <Button
          type="button"
          icon="i-lucide-search"
          color="slate"
          variant="outline"
          :label="t('MEDIA_LIBRARY.SEARCH')"
          :disabled="loading || saving"
          @click="search"
        />
      </div>
      <span v-if="!loading" class="text-sm text-n-slate-11">{{
        t('MEDIA_LIBRARY.TOTAL', { total })
      }}</span>
    </div>
    <p
      v-if="notice"
      role="status"
      class="text-sm rounded-lg bg-n-alpha-2 px-4 py-3 mb-0"
    >
      {{ t(`MEDIA_LIBRARY.${notice}`) }}
    </p>
    <div
      v-if="loading"
      role="status"
      class="flex items-center justify-center gap-3 py-16 text-sm text-n-slate-11"
    >
      <Spinner />
      {{ t('MEDIA_LIBRARY.LOADING') }}
    </div>
    <div
      v-else-if="!items.length && notice !== 'LOAD_ERROR'"
      class="flex flex-col items-center gap-3 rounded-xl border border-dashed border-n-weak px-6 py-16 text-center"
    >
      <Icon icon="i-lucide-images" class="size-10 text-n-slate-10" />
      <p class="text-sm text-n-slate-11 mb-0">{{ t('MEDIA_LIBRARY.EMPTY') }}</p>
    </div>
    <ul
      v-else-if="items.length"
      class="grid grid-cols-[repeat(auto-fill,minmax(min(100%,15rem),1fr))] gap-4 list-none m-0 p-0"
    >
      <li
        v-for="item in items"
        :key="item.id"
        class="min-w-0 overflow-hidden border border-n-weak rounded-xl bg-n-solid-2 flex flex-col"
      >
        <div
          class="h-40 flex items-center justify-center bg-n-alpha-1 border-b border-n-weak p-4"
        >
          <img
            v-if="item.content_type.startsWith('image/')"
            :src="item.public_url"
            :alt="item.filename"
            loading="lazy"
            class="w-full h-full object-contain"
          />
          <Icon
            v-else
            icon="i-lucide-file-text"
            class="size-12 text-n-slate-10"
          />
        </div>
        <div class="flex flex-col gap-3 p-4 flex-1 min-w-0">
          <div class="min-w-0">
            <p class="text-sm font-medium truncate mb-1" :title="item.filename">
              {{ item.filename }}
            </p>
            <p class="text-xs text-n-slate-11 mb-0">
              {{ formatBytes(item.byte_size) }}
            </p>
          </div>
          <div class="flex gap-2 items-center justify-between mt-auto">
            <Button
              type="button"
              size="sm"
              color="slate"
              variant="ghost"
              icon="i-lucide-link"
              :label="t('MEDIA_LIBRARY.COPY')"
              @click="copy(item)"
            />
            <Button
              type="button"
              size="sm"
              color="ruby"
              variant="ghost"
              icon="i-lucide-trash-2"
              :aria-label="
                t('MEDIA_LIBRARY.DELETE_NAMED', { name: item.filename })
              "
              :title="t('MEDIA_LIBRARY.DELETE')"
              :disabled="saving"
              @click="pendingDelete = item.id"
            />
          </div>
          <Button
            v-if="selectable"
            type="button"
            size="sm"
            icon="i-lucide-check"
            :label="t('MEDIA_LIBRARY.SELECT')"
            :disabled="saving || loading"
            @click="$emit('select', item)"
          />
          <div
            v-if="pendingDelete === item.id"
            class="flex flex-col gap-3 border-t border-n-weak pt-3 text-sm"
            role="alert"
          >
            <p class="mb-0">{{ t('MEDIA_LIBRARY.DELETE_WARNING') }}</p>
            <div class="flex flex-col gap-2">
              <Button
                type="button"
                size="sm"
                color="ruby"
                :label="t('MEDIA_LIBRARY.CONFIRM_DELETE')"
                :title="t('MEDIA_LIBRARY.CONFIRM_DELETE')"
                :disabled="saving"
                @click="confirmDelete(item)"
              />
              <Button
                type="button"
                size="sm"
                color="slate"
                variant="ghost"
                :label="t('MEDIA_LIBRARY.CANCEL')"
                :disabled="saving"
                @click="pendingDelete = null"
              />
            </div>
          </div>
        </div>
      </li>
    </ul>
    <div
      v-if="total > 25 || page > 1"
      class="flex gap-2 justify-end items-center border-t border-n-weak pt-4"
    >
      <Button
        type="button"
        size="sm"
        color="slate"
        variant="outline"
        :label="t('MEDIA_LIBRARY.PREVIOUS')"
        :disabled="page === 1 || loading || saving"
        @click="navigate(-1)"
      />
      <Button
        type="button"
        size="sm"
        color="slate"
        variant="outline"
        :label="t('MEDIA_LIBRARY.NEXT')"
        :disabled="page * 25 >= total || loading || saving"
        @click="navigate(1)"
      />
    </div>
  </section>
</template>
