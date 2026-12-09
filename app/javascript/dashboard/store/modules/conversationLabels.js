import * as types from '../mutation-types';
import ConversationAPI from '../../api/conversations';

// FORK: queue incremental edits per account/conversation. Only the latest edit
// updates the optimistic state; failures restore the last confirmed labels.
const pendingUpdates = {};

const state = {
  records: {},
  uiFlags: {
    isFetching: false,
    isUpdating: false,
    isError: false,
  },
};

export const getters = {
  getUIFlags($state) {
    return $state.uiFlags;
  },
  getConversationLabels: $state => id => {
    return $state.records[Number(id)] || [];
  },
};

export const actions = {
  get: async ({ commit }, conversationId) => {
    commit(types.default.SET_CONVERSATION_LABELS_UI_FLAG, {
      isFetching: true,
    });
    try {
      const response = await ConversationAPI.getLabels(conversationId);
      commit(types.default.SET_CONVERSATION_LABELS, {
        id: conversationId,
        data: response.data.payload,
      });
      commit(types.default.SET_CONVERSATION_LABELS_UI_FLAG, {
        isFetching: false,
      });
    } catch (error) {
      commit(types.default.SET_CONVERSATION_LABELS_UI_FLAG, {
        isFetching: false,
      });
    }
  },
  update: async ({ commit, state: $state }, { conversationId, labels }) => {
    const accountUrl = ConversationAPI.url;
    const pendingKey = `${accountUrl}/${conversationId}`;
    pendingUpdates[pendingKey] ??= {
      savedLabels: $state.records[Number(conversationId)],
    };
    const pending = pendingUpdates[pendingKey];
    // FORK: capture this edit's intent before the optimistic store update.
    const previousLabels = $state.records[Number(conversationId)] || [];
    const labelChanges = {
      add: labels.filter(label => !previousLabels.includes(label)),
      remove: previousLabels.filter(label => !labels.includes(label)),
    };
    const request = Promise.resolve(pending.request)
      .catch(() => {})
      .then(() => {
        if (ConversationAPI.url !== accountUrl)
          throw new Error('Account changed');
        return ConversationAPI.updateLabels(
          conversationId,
          labels,
          labelChanges
        );
      });
    pending.request = request;

    commit(types.default.SET_CONVERSATION_LABELS, {
      id: conversationId,
      data: labels,
    });
    commit(types.default.SET_CONVERSATION_LABELS_UI_FLAG, {
      isUpdating: true,
    });
    try {
      const response = await request;
      pending.savedLabels = response.data.payload;
      if (ConversationAPI.url !== accountUrl) {
        if (pending.request === request) delete pendingUpdates[pendingKey];
        return;
      }
      if (pending.request !== request) return;
      delete pendingUpdates[pendingKey];
      commit(types.default.SET_CONVERSATION_LABELS, {
        id: conversationId,
        data: response.data.payload,
      });
      commit(types.default.SET_CONVERSATION_LABELS_UI_FLAG, {
        isUpdating: false,
        isError: false,
      });
    } catch (error) {
      if (ConversationAPI.url !== accountUrl) {
        if (pending.request === request) delete pendingUpdates[pendingKey];
        return;
      }
      if (pending.request !== request) throw error;
      delete pendingUpdates[pendingKey];
      commit(types.default.SET_CONVERSATION_LABELS, {
        id: conversationId,
        data: pending.savedLabels,
      });
      commit(types.default.SET_CONVERSATION_LABELS_UI_FLAG, {
        isUpdating: false,
        isError: true,
      });
      // FORK: surface failed edits even when a later edit succeeds.
      throw error;
    }
  },
  setBulkConversationLabels({ commit }, conversations) {
    commit(types.default.SET_BULK_CONVERSATION_LABELS, conversations);
  },
  setConversationLabel({ commit }, { id, data }) {
    commit(types.default.SET_CONVERSATION_LABELS, { id, data });
  },
};

export const mutations = {
  [types.default.SET_CONVERSATION_LABELS_UI_FLAG]($state, data) {
    $state.uiFlags = {
      ...$state.uiFlags,
      ...data,
    };
  },
  [types.default.SET_CONVERSATION_LABELS]: ($state, { id, data }) => {
    $state.records = { ...$state.records, [id]: data };
  },
  [types.default.SET_BULK_CONVERSATION_LABELS]: ($state, conversations) => {
    const updatedRecords = { ...$state.records };
    conversations.forEach(conversation => {
      updatedRecords[conversation.id] = conversation.labels;
    });

    $state.records = updatedRecords;
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
