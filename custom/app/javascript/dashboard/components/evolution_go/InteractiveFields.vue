<script setup>
import { useI18n } from 'vue-i18n';
import Input from './InteractiveInput.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import InteractiveButtonsEditor from './InteractiveButtonsEditor.vue';
import InteractiveListEditor from './InteractiveListEditor.vue';
import InteractiveCarouselEditor from './InteractiveCarouselEditor.vue';

defineProps({
  accountId: { type: Number, default: null },
  conversationId: { type: Number, default: null },
});
const emit = defineEmits(['uploading']);
const draft = defineModel({ type: Object, required: true });
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
</script>

<template>
  <div class="flex flex-col gap-4">
    <label class="text-sm text-n-slate-12">
      {{ label('TYPE') }}
      <select v-model="draft.type" class="w-full">
        <option
          v-for="type in ['buttons', 'list', 'carousel', 'poll']"
          :key="type"
          :value="type"
        >
          {{ label(`TYPES.${type}`) }}
        </option>
      </select>
    </label>
    <Input
      v-model="draft.content"
      path="content"
      :label="label(draft.type === 'poll' ? 'QUESTION' : 'BODY')"
    />
    <Input
      v-if="['buttons', 'list'].includes(draft.type)"
      v-model="draft.title"
      path="title"
      :label="label('TITLE')"
      maxlength="60"
    />
    <Input
      v-if="draft.type !== 'poll'"
      v-model="draft.footer"
      path="footer"
      :label="label('FOOTER')"
      maxlength="60"
    />
    <InteractiveButtonsEditor
      v-if="draft.type === 'buttons'"
      v-model="draft.buttons"
    />
    <template v-else-if="draft.type === 'list'">
      <Input
        v-model="draft.buttonText"
        path="buttonText"
        :label="label('LIST_BUTTON')"
        maxlength="20"
      />
      <InteractiveListEditor v-model="draft.sections" />
    </template>
    <InteractiveCarouselEditor
      v-else-if="draft.type === 'carousel'"
      v-model="draft.cards"
      :account-id="accountId"
      :conversation-id="conversationId"
      @uploading="emit('uploading', $event)"
    />
    <template v-else>
      <div
        v-for="(_, index) in draft.options"
        :key="index"
        class="flex items-end gap-2"
      >
        <Input
          v-model="draft.options[index]"
          :path="`options.${index}`"
          :label="label('OPTION')"
          class="flex-1"
        />
        <Button
          type="button"
          variant="ghost"
          color="ruby"
          :label="label('REMOVE')"
          @click="draft.options.splice(index, 1)"
        />
      </div>
      <Button
        type="button"
        variant="faded"
        color="slate"
        :label="label('ADD_OPTION')"
        @click="draft.options.push('')"
      />
      <Input
        v-model="draft.maxAnswer"
        path="maxAnswer"
        type="number"
        min="1"
        :max="String(draft.options.length)"
        :label="label('MAX_ANSWERS')"
      />
    </template>
  </div>
</template>
