<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { safeMediaUrl as mediaUrl } from './interactiveValidation';
import BaseBubble from 'next/message/bubbles/Base.vue';
import InteractivePollResults from './InteractivePollResults.vue';
import { useMessageContext } from 'dashboard/components-next/message/provider';

const { content, contentAttributes } = useMessageContext();
const { t } = useI18n();
const data = computed(
  () => contentAttributes.value?.evolution_go_interactive || {}
);
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
const buttonText = button =>
  `${button.displayText} — ${button.url || button.phoneNumber || button.copyCode || button.id || ''}`;
</script>

<template>
  <BaseBubble>
    <div class="flex min-w-0 flex-col gap-2">
      <span class="text-xs text-n-slate-11">{{
        label(`TYPES.${data.type}`)
      }}</span>
      <h4 v-if="data.title" class="text-sm font-medium">{{ data.title }}</h4>
      <p class="whitespace-pre-wrap break-words text-sm">{{ content }}</p>
      <ul v-if="data.buttons" class="flex flex-col gap-1">
        <li
          v-for="(button, index) in data.buttons"
          :key="index"
          class="rounded border border-n-weak p-2 text-sm break-words"
        >
          {{ buttonText(button) }}
        </li>
      </ul>
      <div
        v-for="(section, index) in data.sections"
        :key="index"
        class="flex flex-col gap-1"
      >
        <h5 class="text-sm font-medium">{{ section.title }}</h5>
        <div
          v-for="row in section.rows"
          :key="row.rowId"
          class="rounded border border-n-weak p-2 text-sm"
        >
          <p>{{ row.title }}</p>
          <p v-if="row.description" class="text-n-slate-11">
            {{ row.description }}
          </p>
        </div>
      </div>
      <div v-if="data.cards" class="flex max-w-full gap-3 overflow-x-auto pb-2">
        <article
          v-for="(card, index) in data.cards"
          :key="index"
          class="flex w-56 shrink-0 flex-col gap-2 rounded-lg border border-n-weak p-3"
        >
          <h5 v-if="card.header?.title" class="text-sm font-medium">
            {{ card.header.title }}
          </h5>
          <img
            v-if="mediaUrl(card.header?.imageUrl)"
            :src="mediaUrl(card.header.imageUrl)"
            alt=""
            loading="lazy"
            referrerpolicy="no-referrer"
            class="max-h-40 w-full rounded object-cover"
          />
          <video
            v-else-if="mediaUrl(card.header?.videoUrl)"
            :src="mediaUrl(card.header.videoUrl)"
            controls
            preload="metadata"
            class="max-h-40 w-full rounded"
          />
          <p v-if="card.header?.subtitle" class="text-xs text-n-slate-11">
            {{ card.header.subtitle }}
          </p>
          <p class="text-sm whitespace-pre-wrap break-words">
            {{ card.body.text }}
          </p>
          <ul class="flex flex-col gap-1">
            <li
              v-for="(button, buttonIndex) in card.buttons"
              :key="buttonIndex"
              class="text-sm break-words"
            >
              {{ buttonText(button) }}
            </li>
          </ul>
          <p v-if="card.footer" class="text-xs text-n-slate-11">
            {{ card.footer }}
          </p>
        </article>
      </div>
      <ul v-if="data.options" class="flex flex-col gap-1">
        <li
          v-for="option in data.options"
          :key="option"
          class="rounded border border-n-weak p-2 text-sm"
        >
          {{ option }}
        </li>
      </ul>
      <p v-if="data.type === 'poll'" class="text-xs text-n-slate-11">
        {{ label('POLL_PREVIEW') }}
      </p>
      <InteractivePollResults v-if="data.type === 'poll'" />
      <p v-if="data.footer || data.footerText" class="text-xs text-n-slate-11">
        {{ data.footer || data.footerText }}
      </p>
    </div>
  </BaseBubble>
</template>
