<script setup>
import { computed, provide, ref } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { fieldErrors } from './interactiveValidation';
import { useInteractiveDraft } from './useInteractiveDraft';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import InteractiveFields from './InteractiveFields.vue';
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
        <InteractiveFields
          v-model="draft"
          :account-id="accountId"
          :conversation-id="conversationId"
          @uploading="uploading = $event"
        />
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
  <template v-else />
</template>
