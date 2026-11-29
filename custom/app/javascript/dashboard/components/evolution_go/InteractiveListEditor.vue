<script setup>
import { useI18n } from 'vue-i18n';
import Input from './InteractiveInput.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { newSection, newRow } from './interactiveDraft';

const sections = defineModel({ type: Array, required: true });
const { t } = useI18n();
const label = key => t(`CONVERSATION.EVOLUTION_GO_INTERACTIVE.${key}`);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      v-for="(section, index) in sections"
      :key="index"
      class="flex flex-col gap-3 rounded-lg border border-n-weak p-3"
    >
      <Input
        v-model="section.title"
        :path="`sections.${index}.title`"
        :label="label('SECTION_TITLE')"
        maxlength="24"
      />
      <div
        v-for="(row, rowIndex) in section.rows"
        :key="rowIndex"
        class="flex flex-col gap-2 border-s-2 border-n-weak ps-3"
      >
        <Input
          v-model="row.title"
          :path="`sections.${index}.rows.${rowIndex}.title`"
          :label="label('ROW_TITLE')"
          maxlength="24"
        />
        <Input
          v-model="row.description"
          :path="`sections.${index}.rows.${rowIndex}.description`"
          :label="label('ROW_DESCRIPTION')"
          maxlength="72"
        />
        <Input
          v-model="row.rowId"
          :path="`sections.${index}.rows.${rowIndex}.rowId`"
          :label="label('ROW_ID')"
        />
        <Button
          type="button"
          variant="ghost"
          color="ruby"
          :label="label('REMOVE')"
          @click="section.rows.splice(rowIndex, 1)"
        />
      </div>
      <Button
        type="button"
        variant="faded"
        color="slate"
        :label="label('ADD_ROW')"
        @click="section.rows.push(newRow())"
      />
      <Button
        type="button"
        variant="ghost"
        color="ruby"
        :label="label('REMOVE_SECTION')"
        @click="sections.splice(index, 1)"
      />
    </div>
    <Button
      type="button"
      variant="faded"
      color="slate"
      :label="label('ADD_SECTION')"
      @click="sections.push(newSection())"
    />
  </div>
</template>
