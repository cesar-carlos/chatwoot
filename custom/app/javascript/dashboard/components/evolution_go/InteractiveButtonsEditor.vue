<script setup>
import { useI18n } from 'vue-i18n';
import Input from './InteractiveInput.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { BUTTON_TARGETS, newButton } from './interactiveDraft';

defineProps({ path: { type: String, default: 'buttons' } });
const buttons = defineModel({ type: Array, required: true });
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      v-for="(button, index) in buttons"
      :key="index"
      class="flex flex-col gap-2 rounded-lg border border-n-weak p-3"
    >
      <label class="text-sm text-n-slate-12">
        {{ label('BUTTON_TYPE') }}
        <select v-model="button.type" class="w-full">
          <option
            v-for="type in Object.keys(BUTTON_TARGETS)"
            :key="type"
            :value="type"
          >
            {{ label(`BUTTON_TYPES.${type}`) }}
          </option>
        </select>
      </label>
      <Input
        v-model="button.displayText"
        :path="`${path}.${index}.displayText`"
        :label="label('BUTTON_LABEL')"
        maxlength="20"
      />
      <Input
        v-model="button.value"
        :path="`${path}.${index}.value`"
        :label="label(`TARGETS.${button.type}`)"
      />
      <Button
        type="button"
        variant="ghost"
        color="ruby"
        :label="label('REMOVE')"
        @click="buttons.splice(index, 1)"
      />
    </div>
    <Button
      type="button"
      variant="faded"
      color="slate"
      :label="label('ADD_BUTTON')"
      @click="buttons.push(newButton())"
    />
    <p class="text-xs text-n-slate-11">{{ label('BUTTON_RULES') }}</p>
  </div>
</template>
