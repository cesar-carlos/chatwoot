<script setup>
import { computed, ref } from 'vue';
import { useRoute } from 'vue-router';
import { useStore } from 'vuex';
import { useElementSize } from '@vueuse/core';
import BackButton from '../BackButton.vue';
import InboxName from '../InboxName.vue';
import UnverifiedVisitorBadge from 'dashboard/components-next/Conversation/UnverifiedVisitorBadge.vue';
import MoreActions from './MoreActions.vue';
import Avatar from 'next/avatar/Avatar.vue';
import SLACardLabel from './components/SLACardLabel.vue';
import ConversationCallButton from './ConversationCallButton.vue';
import wootConstants from 'dashboard/constants/globals';
import { conversationListPageURL } from 'dashboard/helper/URLHelper';
import { snoozedReopenTime } from 'dashboard/helper/snoozeHelpers';
import { useInbox } from 'dashboard/composables/useInbox';
import { useSessionVerification } from 'dashboard/composables/useSessionVerification';
import { useI18n } from 'vue-i18n';
// FORK: conversation id (#N) removed from header — already in the URL

const props = defineProps({
  chat: {
    type: Object,
    default: () => ({}),
  },
  showBackButton: {
    type: Boolean,
    default: false,
  },
  // FORK: reclaim header space on touch devices with swipe navigation.
  swipeBackEnabled: Boolean,
});

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const conversationHeader = ref(null);
const { width } = useElementSize(conversationHeader);
const { isAnEmailChannel } = useInbox();

const currentChat = computed(() => store.getters.getSelectedChat);
const accountId = computed(() => store.getters.getCurrentAccountId);

const backButtonUrl = computed(() => {
  const {
    params: { inbox_id: inboxId, label, teamId, id: customViewId },
    name,
  } = route;

  const conversationTypeMap = {
    conversation_through_mentions: 'mention',
    conversation_through_participating: 'participating',
    conversation_through_unattended: 'unattended',
  };
  return conversationListPageURL({
    accountId: accountId.value,
    inboxId,
    label,
    teamId,
    conversationType: conversationTypeMap[name],
    customViewId,
  });
});

const { isUnverifiedSession } = useSessionVerification(() => props.chat);

const mailSubject = computed(() => {
  if (!isAnEmailChannel.value) return '';
  return props.chat.additional_attributes?.mail_subject;
});

const currentContact = computed(() =>
  store.getters['contacts/getContact'](props.chat.meta.sender.id)
);

const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

const snoozedDisplayText = computed(() => {
  const { snoozed_until: snoozedUntil } = currentChat.value;
  if (snoozedUntil) {
    return `${t('CONVERSATION.HEADER.SNOOZED_UNTIL')} ${snoozedReopenTime(snoozedUntil)}`;
  }
  return t('CONVERSATION.HEADER.SNOOZED_UNTIL_NEXT_REPLY');
});

const inbox = computed(() => {
  const { inbox_id: inboxId } = props.chat;
  return store.getters['inboxes/getInbox'](inboxId);
});

const hasMultipleInboxes = computed(
  () => store.getters['inboxes/getInboxes'].length > 1
);

const hasSlaPolicyId = computed(
  () => props.chat?.applied_sla?.id && !currentContact.value?.blocked
);
</script>

<template>
  <!-- FORK: reserve one row for the contact and actions in the mobile PWA. -->
  <div
    ref="conversationHeader"
    class="flex items-center justify-between w-full min-w-0 px-3 pt-3 pb-2"
    :class="
      swipeBackEnabled
        ? 'flex-none gap-2'
        : 'flex-col gap-3 flex-1 xl:flex-row h-24 xl:h-12'
    "
  >
    <div
      class="flex items-center justify-start max-w-full min-w-0"
      :class="swipeBackEnabled ? 'flex-1' : 'w-full xl:w-auto xl:flex-1'"
    >
      <!-- FORK: preserve keyboard and screen reader navigation. -->
      <BackButton
        v-if="showBackButton"
        :back-url="backButtonUrl"
        :class="swipeBackEnabled ? 'sr-only focus:not-sr-only' : 'me-2'"
      />
      <Avatar
        :name="currentContact.name ?? ''"
        :src="currentContact.thumbnail"
        :size="32"
        :status="currentContact.availability_status"
        hide-offline-status
      />
      <div class="flex flex-col items-start min-w-0 ms-2 overflow-hidden">
        <div class="flex flex-row items-center max-w-full gap-1 p-0 m-0">
          <span
            class="text-sm font-medium truncate leading-tight text-n-slate-12"
          >
            {{ currentContact.name }}
          </span>
          <UnverifiedVisitorBadge v-if="isUnverifiedSession" />
        </div>

        <div
          class="flex items-center max-w-full gap-1 overflow-hidden text-xs conversation--header--actions text-n-slate-11 text-ellipsis whitespace-nowrap"
        >
          <!-- FORK: hide #conversationId (redundant with browser URL) -->
          <InboxName v-if="hasMultipleInboxes" :inbox="inbox" class="!mx-0" />
          <span v-if="mailSubject && hasMultipleInboxes">•</span>
          <span
            v-if="mailSubject"
            v-tooltip="mailSubject"
            class="flex-1 min-w-16 truncate text-label-small text-n-slate-11"
          >
            {{ mailSubject }}
          </span>
          <span v-if="isSnoozed && (hasMultipleInboxes || mailSubject)">•</span>
          <span
            v-if="isSnoozed"
            class="min-w-0 truncate font-medium text-n-amber-10 shrink-0"
          >
            {{ snoozedDisplayText }}
          </span>
        </div>
      </div>
    </div>
    <!-- FORK: move status actions into the mobile overflow menu. -->
    <div
      class="flex flex-row items-center justify-start xl:justify-end flex-shrink-0 gap-2 header-actions-wrap"
      :class="{ 'w-full xl:w-auto': !swipeBackEnabled }"
    >
      <SLACardLabel
        v-if="hasSlaPolicyId"
        :chat="chat"
        show-extended-info
        :parent-width="width"
        class="hidden md:flex"
      />
      <ConversationCallButton :inbox="inbox" :chat="currentChat" />
      <MoreActions
        :conversation-id="currentChat.id"
        :compact="swipeBackEnabled"
      />
    </div>
  </div>
</template>
