<script setup>
import { computed, provide, ref } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from './InteractiveInput.vue';
import { fieldErrors } from './interactiveValidation';
import { useInteractiveDraft } from './useInteractiveDraft';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import InteractiveButtonsEditor from './InteractiveButtonsEditor.vue';
import InteractiveListEditor from './InteractiveListEditor.vue';
import InteractiveCarouselEditor from './InteractiveCarouselEditor.vue';
import { interactivePayload } from './interactiveDraft';

const props = defineProps({
  conversationId: { type: Number, required: true },
  inbox: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
  replyTo: { type: Number, default: null },
});
const emit = defineEmits(['sent']);
const store = useStore();
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
const dialog = ref(null);
const accountId = store.getters?.getCurrentAccountId;
const userId = store.getters?.getCurrentUser?.id;
const { draft, clear } = useInteractiveDraft(
  `evolution-go-draft:${accountId}:${userId}:${props.inbox.id}:${props.conversationId}`,
  () => useAlert(label('ERRORS.STORAGE'))
);
const submitted = ref(false);
const errors = computed(() => fieldErrors(draft.value));
provide('evolutionGoValidation', { errors, submitted });
const uploading = ref(false);
const sending = ref(false);
const error = ref('');
const available = computed(
  () =>
    props.inbox.channel_type === 'Channel::Whatsapp' &&
    props.inbox.provider === 'evolution_go' &&
    !props.disabled
);

async function send() {
  if (!available.value || sending.value || uploading.value) return;
  submitted.value = true;
  error.value = Object.keys(errors.value).length ? label('ERRORS.FIELDS') : '';
  if (error.value) return;
  sending.value = true;
  try {
    await store.dispatch('createPendingMessageAndSend', {
      conversationId: props.conversationId,
      message: draft.value.content.trim(),
      private: false,
      contentAttributes: {
        evolution_go_interactive: interactivePayload(draft.value),
        ...(props.replyTo ? { in_reply_to: props.replyTo } : {}),
      },
    });
    dialog.value?.close();
    clear();
    submitted.value = false;
    emit('sent');
    emitter.emit(BUS_EVENTS.SCROLL_TO_MESSAGE);
  } catch (failure) {
    error.value = label(
      failure.response?.status === 422 ? 'ERRORS.FIELDS' : 'ERRORS.SEND'
    );
    useAlert(error.value);
  } finally {
    sending.value = false;
  }
}
</script>

<template>
  <div v-if="available" class="px-3 pb-2">
    <Button
      type="button"
      icon="i-ph-list-bullets"
      variant="ghost"
      color="slate"
      size="sm"
      :label="label('OPEN')"
      @click="dialog.open()"
    />
    <Dialog
      ref="dialog"
      type="edit"
      width="2xl"
      overflow-y-auto
      :title="label('OPEN')"
      :description="label('COMPATIBILITY')"
      :confirm-button-label="label('SEND')"
      :is-loading="sending"
      :disable-confirm-button="sending || disabled || uploading"
      @confirm="send"
    >
      <fieldset :disabled="sending || uploading" class="flex flex-col gap-4">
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
          @uploading="uploading = $event"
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
        <Button
          type="button"
          variant="ghost"
          color="slate"
          :label="label('CLEAR_DRAFT')"
          @click="
            clear();
            submitted = false;
            error = '';
          "
        />
        <p v-if="error" role="alert" class="text-sm text-n-ruby-11">
          {{ error }}
        </p>
      </fieldset>
    </Dialog>
  </div>
</template>
