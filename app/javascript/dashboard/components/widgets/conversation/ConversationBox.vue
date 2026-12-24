<script>
import { mapGetters } from 'vuex';
import ConversationHeader from './ConversationHeader.vue';
import DashboardAppFrame from '../DashboardApp/Frame.vue';
import EmptyState from './EmptyState/EmptyState.vue';
import MessagesView from './MessagesView.vue';
import WavoipConversationDeviceBanner from 'customDashboard/components/wavoip/WavoipConversationDeviceBanner.vue';
// FORK: limit swipe navigation to the installed mobile dashboard.
import { useMobileConversationLayout } from 'customDashboard/composables/useConversationSwipeBack';
// FORK: fit the conversation to the visible area above the mobile keyboard.
import { useTemplateRef } from 'vue';
import { useConversationViewport } from 'customDashboard/composables/useConversationViewport';

export default {
  components: {
    ConversationHeader,
    DashboardAppFrame,
    EmptyState,
    MessagesView,
    WavoipConversationDeviceBanner,
  },
  props: {
    inboxId: {
      type: [Number, String],
      default: '',
      required: false,
    },
    isInboxView: {
      type: Boolean,
      default: false,
    },
    isContactPanelOpen: {
      type: Boolean,
      default: true,
    },
    isOnExpandedLayout: {
      type: Boolean,
      default: true,
    },
  },
  // FORK: share one mobile layout decision across the header and thread.
  setup(props) {
    const mobileLayout = useMobileConversationLayout();
    const conversationRoot = useTemplateRef('conversationRoot');
    useConversationViewport(
      conversationRoot,
      () => mobileLayout.value && props.isOnExpandedLayout && !props.isInboxView
    );
    return { mobileLayout, conversationRoot };
  },
  data() {
    return { activeIndex: 0 };
  },
  computed: {
    // FORK: embedded app tabs and the inbox view keep their own navigation.
    swipeBackEnabled() {
      return (
        this.mobileLayout &&
        this.isOnExpandedLayout &&
        !this.isInboxView &&
        !this.activeIndex
      );
    },
    ...mapGetters({
      currentChat: 'getSelectedChat',
      dashboardApps: 'dashboardApps/getRecords',
    }),
    dashboardAppTabs() {
      return [
        {
          key: 'messages',
          index: 0,
          name: this.$t('CONVERSATION.DASHBOARD_APP_TAB_MESSAGES'),
        },
        ...this.dashboardApps.map((dashboardApp, index) => ({
          key: `dashboard-${dashboardApp.id}`,
          index: index + 1,
          name: dashboardApp.title,
        })),
      ];
    },
    showContactPanel() {
      return this.isContactPanelOpen && this.currentChat.id;
    },
  },
  watch: {
    'currentChat.inbox_id': {
      immediate: true,
      handler() {
        if (this.currentChat.inbox_id && this.currentChat.id) {
          this.$store.dispatch('inboxAssignableAgents/fetch', {
            inboxIds: [this.currentChat.inbox_id],
            includeAIAssignees: true,
          });
        }
      },
    },
    'currentChat.id'() {
      this.fetchLabels();
      this.activeIndex = 0;
    },
  },
  mounted() {
    this.fetchLabels();
    this.$store.dispatch('dashboardApps/get');
  },
  methods: {
    fetchLabels() {
      if (!this.currentChat.id) {
        return;
      }
      this.$store.dispatch('conversationLabels/get', this.currentChat.id);
    },
    onDashboardAppTabChange(index) {
      this.activeIndex = index;
    },
  },
};
</script>

<template>
  <!-- FORK: scope visual viewport adjustments to this conversation. -->
  <div
    ref="conversationRoot"
    class="conversation-details-wrap flex flex-col min-w-0 w-full bg-n-surface-1 relative"
    :class="{
      '[margin-block:var(--conversation-insets)]': mobileLayout,
      'border-l rtl:border-l-0 rtl:border-r border-n-weak': !isOnExpandedLayout,
    }"
  >
    <!-- FORK: keep the back control accessible when swipe is enabled. -->
    <ConversationHeader
      v-if="currentChat.id"
      :chat="currentChat"
      :swipe-back-enabled="swipeBackEnabled"
      :show-back-button="isOnExpandedLayout && !isInboxView"
      :class="{
        'border-b border-b-n-weak !pt-2': !dashboardApps.length,
      }"
    />
    <WavoipConversationDeviceBanner
      v-if="currentChat.id"
      :inbox-id="currentChat.inbox_id"
    />
    <woot-tabs
      v-if="dashboardApps.length && currentChat.id"
      :index="activeIndex"
      class="h-10"
      @change="onDashboardAppTabChange"
    >
      <woot-tabs-item
        v-for="tab in dashboardAppTabs"
        :key="tab.key"
        :index="tab.index"
        :name="tab.name"
        :show-badge="false"
        is-compact
      />
    </woot-tabs>
    <div v-show="!activeIndex" class="flex h-full min-h-0 m-0">
      <!-- FORK: only the message timeline handles the swipe. -->
      <MessagesView
        v-if="currentChat.id"
        :swipe-back-enabled="swipeBackEnabled"
        :inbox-id="inboxId"
        :is-inbox-view="isInboxView"
      />
      <EmptyState
        v-if="!currentChat.id && !isInboxView"
        :is-on-expanded-layout="isOnExpandedLayout"
      />
      <slot />
    </div>
    <DashboardAppFrame
      v-for="(dashboardApp, index) in dashboardApps"
      v-show="activeIndex - 1 === index"
      :key="currentChat.id + '-' + dashboardApp.id"
      :is-visible="activeIndex - 1 === index"
      :config="dashboardApps[index].content"
      :position="index"
      :current-chat="currentChat"
    />
  </div>
</template>
