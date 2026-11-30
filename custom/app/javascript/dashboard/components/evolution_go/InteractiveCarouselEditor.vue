<script setup>
import { useI18n } from 'vue-i18n';
import Input from './InteractiveInput.vue';
import InteractiveMediaUpload from './InteractiveMediaUpload.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import InteractiveButtonsEditor from './InteractiveButtonsEditor.vue';
import { newCard } from './interactiveDraft';

defineProps({
  accountId: { type: Number, default: null },
  conversationId: { type: Number, default: null },
});
const emit = defineEmits(['uploading']);
const cards = defineModel({ type: Array, required: true });
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      v-for="(card, index) in cards"
      :key="index"
      class="flex flex-col gap-3 rounded-lg border border-n-weak p-3"
    >
      <h4 class="text-sm font-medium">{{ label('CARD') }} {{ index + 1 }}</h4>
      <Input
        v-model="card.title"
        :path="`cards.${index}.title`"
        :label="label('TITLE')"
        maxlength="60"
      />
      <Input
        v-model="card.subtitle"
        :path="`cards.${index}.subtitle`"
        :label="label('SUBTITLE')"
      />
      <Input
        v-model="card.text"
        :path="`cards.${index}.text`"
        :label="label('BODY')"
      />
      <label class="text-sm text-n-slate-12">
        {{ label('MEDIA_TYPE') }}
        <select
          v-model="card.mediaType"
          class="w-full"
          @change="card.mediaUrl = ''"
        >
          <option value="imageUrl">{{ label('IMAGE') }}</option>
          <option value="videoUrl">{{ label('VIDEO') }}</option>
        </select>
      </label>
      <Input
        v-model="card.mediaUrl"
        :path="`cards.${index}.mediaUrl`"
        :label="label('MEDIA_URL')"
      />
      <Input
        v-model="card.footer"
        :path="`cards.${index}.footer`"
        :label="label('FOOTER')"
        maxlength="60"
      />
      <InteractiveMediaUpload
        v-if="conversationId && accountId"
        :key="card.mediaType"
        v-model="card.mediaUrl"
        :media-type="card.mediaType"
        :account-id="accountId"
        :conversation-id="conversationId"
        @uploading="emit('uploading', $event)"
      />
      <InteractiveButtonsEditor
        v-model="card.buttons"
        :path="`cards.${index}.buttons`"
      />
      <Button
        type="button"
        variant="ghost"
        color="ruby"
        :label="label('REMOVE_CARD')"
        @click="cards.splice(index, 1)"
      />
    </div>
    <Button
      type="button"
      variant="faded"
      color="slate"
      :label="label('ADD_CARD')"
      @click="cards.push(newCard())"
    />
  </div>
</template>
