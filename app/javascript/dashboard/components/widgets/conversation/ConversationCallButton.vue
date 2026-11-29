<script setup>
import { computed } from 'vue';
import { useStore } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import {
  getVoiceCallProvider,
  VOICE_CALL_PROVIDERS,
} from 'dashboard/helper/inbox';
import {
  VOICE_CALL_DIRECTION,
  VOICE_CALL_OUTBOUND_INIT_STATUS,
} from 'dashboard/components-next/message/constants';
import { useWhatsappCallSession } from 'dashboard/composables/useWhatsappCallSession';
import { getBrowserVoiceSession } from 'customDashboard/lib/voice/voiceSessionRegistry';
import {
  getWavoipDeviceStatus,
  isWavoipDeviceAtChannelCapacity,
} from 'customDashboard/lib/wavoip/wavoipDeviceStatus';
import { useCallsStore } from 'dashboard/stores/calls';
import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { dateFormat } from 'shared/helpers/timeHelper';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { useAlert } from 'dashboard/composables';
import { ExceptionWithMessage } from 'shared/helpers/CustomErrors';
import NextButton from 'dashboard/components-next/button/Button.vue';
import {
  unlockWavoipOutboundRingback,
  stopWavoipOutboundRingback,
} from 'customDashboard/lib/wavoip/wavoipOutboundRingback';

const props = defineProps({
  inbox: {
    type: Object,
    default: () => ({}),
  },
  chat: {
    type: Object,
    default: () => ({}),
  },
});

const { t } = useI18n();
const store = useStore();
const callsStore = useCallsStore();
const whatsappCallSession = useWhatsappCallSession();
const contactsUiFlags = useMapGetter('contacts/getUIFlags');
const { isCloudFeatureEnabled } = useAccount();

const voiceCallProvider = computed(() => getVoiceCallProvider(props.inbox));
const isVoiceCallInbox = computed(
  () =>
    voiceCallProvider.value !== null &&
    isCloudFeatureEnabled(FEATURE_FLAGS.CHANNEL_VOICE)
);
const isAnonymousCaller = computed(() => !!props.chat.anonymous_caller);
const isWhatsappVoiceInbox = computed(
  () => voiceCallProvider.value === VOICE_CALL_PROVIDERS.WHATSAPP
);
const isWavoipVoiceInbox = computed(
  () => voiceCallProvider.value === VOICE_CALL_PROVIDERS.WAVOIP
);

const isWavoipAtCapacity = computed(() => {
  if (!isWavoipVoiceInbox.value || !props.inbox?.id) return false;
  return isWavoipDeviceAtChannelCapacity(props.inbox.id);
});

const isWavoipRestricted = computed(() => {
  if (!isWavoipVoiceInbox.value || !props.inbox?.id) return false;
  return getWavoipDeviceStatus(props.inbox.id).isRestricted.value;
});

const isCallButtonDisabled = computed(() => {
  if (callsStore.hasActiveCall || callsStore.hasIncomingCall) return true;
  if (isWavoipRestricted.value || isWavoipAtCapacity.value) return true;
  if (isWhatsappVoiceInbox.value) {
    return whatsappCallSession.isInitiating.value;
  }
  if (isWavoipVoiceInbox.value) {
    const session = getBrowserVoiceSession(VOICE_CALL_PROVIDERS.WAVOIP);
    return session?.isInitiating?.value;
  }
  return contactsUiFlags.value?.isInitiatingCall || false;
});

const isCallButtonLoading = computed(() => {
  if (isWhatsappVoiceInbox.value) return whatsappCallSession.isInitiating.value;
  if (isWavoipVoiceInbox.value) {
    const session = getBrowserVoiceSession(VOICE_CALL_PROVIDERS.WAVOIP);
    return session?.isInitiating?.value;
  }
  return !!contactsUiFlags.value?.isInitiatingCall;
});

const getContact = useMapGetter('contacts/getContact');

// Saved from the customer's WhatsApp answer; with it, the call connects without a permission request
const callbackPermission = computed(() => {
  const sender = props.chat?.meta?.sender;
  const attributes =
    getContact.value?.(sender?.id)?.additional_attributes ||
    sender?.additional_attributes;
  return attributes?.whatsapp_call_permissions?.[props.inbox?.id];
});

const whatsappCallTooltip = computed(() => {
  const permission = callbackPermission.value;
  if (permission?.permanent) {
    return t('CONVERSATION.HEADER.WHATSAPP_CALL_CAN_CALL_BACK');
  }
  const expiresAt = Date.parse(permission?.expires_at);
  if (expiresAt > Date.now()) {
    return t('CONVERSATION.HEADER.WHATSAPP_CALL_CAN_CALL_BACK_UNTIL', {
      date: dateFormat(expiresAt / 1000, 'd MMM'),
    });
  }
  return t('CONVERSATION.HEADER.WHATSAPP_CALL');
});

const callButtonTooltip = computed(() => {
  if (isWavoipVoiceInbox.value) {
    if (isWavoipRestricted.value) {
      return t('INBOX_MGMT.WAVOIP_CALL.DEVICE_STATUS.RESTRICTED');
    }
    if (isWavoipAtCapacity.value) {
      return t('CONVERSATION.WAVOIP_CALL.CHANNELS_FULL');
    }
    if (callsStore.hasActiveCall || callsStore.hasIncomingCall) {
      return t('CONVERSATION.VOICE_WIDGET.CALL_IN_PROGRESS');
    }
    return t('CONVERSATION.HEADER.VOICE_CALL');
  }
  if (isWhatsappVoiceInbox.value) return whatsappCallTooltip.value;
  return t('CONVERSATION.HEADER.VOICE_CALL');
});

const startWhatsappCall = async () => {
  if (whatsappCallSession.isInitiating.value) return;
  try {
    const response = await whatsappCallSession.initiateOutboundCall({
      conversationId: props.chat.id,
    });

    // Composable returns LOCKED when init is already in flight or a call is
    // active; soft no-op so a parallel click doesn't trigger a banner.
    if (response?.status === VOICE_CALL_OUTBOUND_INIT_STATUS.LOCKED) return;
    // Permission template path returns no call id — show banner, no widget yet.
    if (!response?.id) {
      const status = response?.status;
      const messageKey =
        status === VOICE_CALL_OUTBOUND_INIT_STATUS.PERMISSION_PENDING
          ? 'CONVERSATION.HEADER.WHATSAPP_CALL_PERMISSION_PENDING'
          : 'CONVERSATION.HEADER.WHATSAPP_CALL_PERMISSION_REQUESTED';
      useAlert(t(messageKey));
      return;
    }

    // Stay non-active until Meta delivers the connect webhook (sdp_answer);
    // flipping to active here would start the duration timer before pickup.
    callsStore.addCall({
      callSid: response.call_id,
      callId: response.id,
      conversationId: props.chat.id,
      inboxId: props.inbox?.id,
      callDirection: VOICE_CALL_DIRECTION.OUTBOUND,
      provider: VOICE_CALL_PROVIDERS.WHATSAPP,
    });
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        error?.message ||
        t('CONVERSATION.HEADER.WHATSAPP_CALL_FAILED')
    );
  }
};

const startTwilioCall = async () => {
  if (contactsUiFlags.value?.isInitiatingCall) return;
  try {
    const response = await store.dispatch('contacts/initiateCall', {
      contactId: props.chat?.meta?.sender?.id,
      inboxId: props.inbox?.id,
      conversationId: props.chat.id,
    });

    callsStore.addCall({
      callSid: response?.call_sid,
      conversationId: response?.conversation_id ?? props.chat.id,
      inboxId: props.inbox?.id,
      callDirection: VOICE_CALL_DIRECTION.OUTBOUND,
      provider: VOICE_CALL_PROVIDERS.TWILIO,
    });
  } catch (error) {
    useAlert(
      error instanceof ExceptionWithMessage
        ? error.data
        : t('CONVERSATION.HEADER.VOICE_CALL_FAILED')
    );
  }
};

const startWavoipCall = async () => {
  const session = getBrowserVoiceSession(VOICE_CALL_PROVIDERS.WAVOIP);
  if (!session || session.isInitiating?.value) return;

  if (isWavoipAtCapacity.value) {
    useAlert(t('CONVERSATION.WAVOIP_CALL.CHANNELS_FULL'));
    return;
  }

  const toPhone = props.chat?.meta?.sender?.phone_number;
  if (!toPhone) {
    useAlert(t('CONVERSATION.HEADER.VOICE_CALL_FAILED'));
    return;
  }

  // FORK: unlock audio on click (muted); audible ringback starts after
  // addCall when the call widget appears — warm-up await would otherwise
  // leave autoplay blocked.
  unlockWavoipOutboundRingback();

  try {
    await session.connectForInbox?.(props.inbox?.id);
    const response = await session.initiateOutboundCall(props.chat.id, {
      inboxId: props.inbox?.id,
      toPhone,
    });
    if (response?.status === 'locked' || !response?.call_id) {
      stopWavoipOutboundRingback();
      if (!response?.call_id && response?.status !== 'locked') {
        useAlert(t('CONVERSATION.HEADER.VOICE_CALL_FAILED'));
      }
    }
  } catch (error) {
    stopWavoipOutboundRingback();
    useAlert(error?.message || t('CONVERSATION.HEADER.VOICE_CALL_FAILED'));
  }
};

const startCall = () => {
  if (isWhatsappVoiceInbox.value) return startWhatsappCall();
  if (isWavoipVoiceInbox.value) return startWavoipCall();
  return startTwilioCall();
};
</script>

<template>
  <NextButton
    v-if="isVoiceCallInbox && !isAnonymousCaller"
    v-tooltip.bottom="callButtonTooltip"
    sm
    ghost
    slate
    icon="i-lucide-phone"
    :is-loading="isCallButtonLoading"
    :disabled="isCallButtonDisabled"
    @click="startCall"
  />
  <template v-else />
</template>
