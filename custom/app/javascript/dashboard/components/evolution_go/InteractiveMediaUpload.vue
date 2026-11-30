<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { uploadInteractiveMedia } from './interactiveApi';
import { safeMediaUrl } from './interactiveValidation';

const props = defineProps({
  accountId: { type: Number, required: true },
  conversationId: { type: Number, required: true },
  mediaType: { type: String, required: true },
});
const emit = defineEmits(['uploading']);
const url = defineModel({ type: String, required: true });
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
const busy = ref(false);
const error = ref('');
const preview = computed(() => safeMediaUrl(url.value));
const image = computed(() => props.mediaType === 'imageUrl');

async function upload(event) {
  const file = event.target.files?.[0];
  if (!file || busy.value) return;
  error.value = '';
  const types = image.value ? ['image/jpeg', 'image/png'] : ['video/mp4'];
  if (
    !types.includes(file.type) ||
    !file.size ||
    file.size > (image.value ? 5 : 16) * 1024 * 1024
  ) {
    error.value = label('ERRORS.MEDIA');
    event.target.value = '';
    return;
  }
  busy.value = true;
  emit('uploading', true);
  try {
    const { data } = await uploadInteractiveMedia(
      props.accountId,
      props.conversationId,
      file
    );
    url.value = data.url;
  } catch {
    error.value = label('ERRORS.UPLOAD');
  } finally {
    busy.value = false;
    emit('uploading', false);
    event.target.value = '';
  }
}
</script>

<template>
  <div class="flex flex-col gap-2">
    <label class="text-sm text-n-slate-12">
      {{ label('UPLOAD') }}
      <input
        type="file"
        :accept="image ? 'image/jpeg,image/png' : 'video/mp4'"
        :disabled="busy"
        class="block w-full text-sm"
        @change="upload"
      />
    </label>
    <p class="text-xs text-n-slate-11">{{ label('MEDIA_HELP') }}</p>
    <p v-if="busy" role="status" class="text-sm">{{ label('UPLOADING') }}</p>
    <p v-if="error" role="alert" class="text-sm text-n-ruby-11">{{ error }}</p>
    <img
      v-if="preview && image"
      :src="preview"
      :alt="label('PREVIEW')"
      referrerpolicy="no-referrer"
      class="max-h-48 rounded object-contain"
      @error="error = label('ERRORS.PREVIEW')"
    />
    <video
      v-else-if="preview"
      :src="preview"
      controls
      preload="metadata"
      class="max-h-48 rounded"
      @error="error = label('ERRORS.PREVIEW')"
    />
  </div>
</template>
