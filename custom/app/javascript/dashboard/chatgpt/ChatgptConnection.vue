<script setup>
import { ref, watch, computed, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store';
import NextButton from 'dashboard/components-next/button/Button.vue';
import { connectionApi } from './connection';

const { t } = useI18n();
const { accountId, route } = useAccount();
const currentUser = useMapGetter('getCurrentUser');
const admin = computed(() =>
  currentUser.value?.accounts?.some(
    a => Number(a.id) === accountId.value && a.role === 'administrator'
  )
);
const state = ref(null);
const models = ref([]);
const provider = ref('api');
const model = ref('');
const allowApiDependencies = ref(false);
const includeAttachments = ref(false);
const pilot = ref([]);
const members = ref([]);
const busy = ref(false);
const error = ref('');
let authorizationFailed = route?.query?.chatgpt_connection === 'failed';
let generation = 0;

async function load() {
  generation += 1;
  const version = generation;
  state.value = null;
  models.value = [];
  pilot.value = [];
  members.value = [];
  error.value = authorizationFailed ? t('CHATGPT_CONNECTION.ERROR') : '';
  if (!accountId.value) return;
  const api = connectionApi(accountId.value);
  try {
    const { data } = await api.status();
    if (version !== generation) return;
    state.value = data;
    provider.value = data.provider;
    model.value = data.model || '';
    allowApiDependencies.value =
      data.preferences?.allow_api_dependencies === true;
    includeAttachments.value = data.preferences?.include_attachments === true;
    if (!data.enabled) return;
    if (admin.value) {
      const result = await api.pilot();
      if (version !== generation) return;
      pilot.value = result.data.user_ids;
      members.value = result.data.members || [];
    }
    if (data.connected && data.ready && data.allowed) {
      const result = await api.models();
      if (version !== generation) return;
      models.value = result.data.models;
    }
  } catch {
    if (version === generation) error.value = t('CHATGPT_CONNECTION.ERROR');
  }
}

async function act(action) {
  authorizationFailed = false;
  busy.value = true;
  error.value = '';
  const id = accountId.value;
  const version = generation;
  const api = connectionApi(id);
  try {
    if (action === 'connect') {
      const { data } = await api.connect();
      const target = new URL(data.url);
      if (
        target.origin !== 'https://auth.openai.com' ||
        target.pathname !== '/api/accounts/authorize'
      )
        throw new Error();
      if (version === generation) window.location.assign(target.href);
      return;
    }
    if (action === 'save')
      await api.save({
        provider: provider.value,
        model: model.value,
        preferences: {
          allow_api_dependencies: allowApiDependencies.value,
          include_attachments: includeAttachments.value,
        },
      });
    if (action === 'pilot') {
      await api.savePilot(pilot.value);
    }
    let revoked = true;
    if (action === 'disconnect')
      revoked = (await api.disconnect()).data.revoked;
    if (version !== generation) return;
    await load();
    if (id !== accountId.value) return;
    if (!revoked) error.value = t('CHATGPT_CONNECTION.REVOKE_WARNING');
  } catch {
    if (version === generation) error.value = t('CHATGPT_CONNECTION.ERROR');
  } finally {
    busy.value = false;
  }
}

watch(accountId, load, { immediate: true });
onBeforeUnmount(() => {
  generation += 1;
});
</script>

<template>
  <div>
    <p v-if="error && !state" role="alert">{{ error }}</p>
    <section
      v-if="state?.enabled"
      class="flex flex-col gap-4 border-t border-n-weak py-6"
    >
      <h3 class="text-lg font-medium">{{ t('CHATGPT_CONNECTION.TITLE') }}</h3>
      <p class="text-sm text-n-slate-11">
        {{ t('CHATGPT_CONNECTION.DESCRIPTION') }}
      </p>
      <p v-if="!state.ready">{{ t('CHATGPT_CONNECTION.PENDING') }}</p>
      <p v-else-if="!state.allowed">{{ t('CHATGPT_CONNECTION.EXCLUDED') }}</p>
      <p v-if="error" role="alert">{{ error }}</p>
      <template v-if="state.connected || state.provider === 'chatgpt'">
        <p>{{ state.subject }}</p>
        <label>
          {{ t('CHATGPT_CONNECTION.PROVIDER') }}
          <select v-model="provider" :disabled="busy">
            <option value="api">{{ t('CHATGPT_CONNECTION.API') }}</option>
            <option value="chatgpt" :disabled="!state.ready || !state.allowed">
              {{ t('CHATGPT_CONNECTION.CHATGPT') }}
            </option>
          </select>
        </label>
        <label v-if="provider === 'chatgpt'">
          {{ t('CHATGPT_CONNECTION.MODEL') }}
          <select v-model="model" :disabled="busy">
            <option v-for="item in models" :key="item.slug" :value="item.slug">
              {{ item.display_name }}
            </option>
          </select>
        </label>
        <label>
          <input
            v-model="allowApiDependencies"
            type="checkbox"
            :disabled="busy"
          />
          {{ t('CHATGPT_CONNECTION.API_DEPENDENCIES') }}
        </label>
        <label>
          <input
            v-model="includeAttachments"
            type="checkbox"
            :disabled="busy"
          />
          {{ t('CHATGPT_CONNECTION.ATTACHMENTS') }}
        </label>
        <NextButton
          :label="t('CHATGPT_CONNECTION.SAVE')"
          :disabled="busy"
          @click="act('save')"
        />
        <NextButton
          :label="t('CHATGPT_CONNECTION.DISCONNECT')"
          :disabled="busy"
          @click="act('disconnect')"
        />
      </template>
      <NextButton
        v-if="state.ready && state.allowed"
        :label="t('CHATGPT_CONNECTION.CONNECT')"
        :disabled="busy"
        @click="act('connect')"
      />
      <template v-if="admin">
        <label>
          <span>{{ t('CHATGPT_CONNECTION.PILOT') }}</span>
          <select v-model="pilot" multiple :disabled="busy">
            <option
              v-for="member in members"
              :key="member.id"
              :value="member.id"
            >
              {{ member.name }}
            </option>
          </select>
        </label>
        <p class="text-sm">{{ t('CHATGPT_CONNECTION.PILOT_HELP') }}</p>
        <NextButton
          :label="t('CHATGPT_CONNECTION.SAVE_PILOT')"
          :disabled="busy"
          @click="act('pilot')"
        />
      </template>
    </section>
  </div>
</template>
