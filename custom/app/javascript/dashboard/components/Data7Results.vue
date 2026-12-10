<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Banner from 'dashboard/components-next/banner/Banner.vue';
import { useData7Results } from '../composables/useData7Results';

const props = defineProps({ dataImport: { type: Object, required: true } });
const { t } = useI18n();
const id = computed(() => props.dataImport.id);
const revision = computed(() => JSON.stringify(props.dataImport.stats));
const {
  result,
  page,
  rows,
  total,
  loading,
  downloading,
  error,
  load,
  download,
} = useData7Results(id, revision);
const filters = [
  'all',
  'imported',
  'failed',
  'skipped',
  'pending',
  'warnings',
  'unprocessed',
];
const downloadReport = async () => {
  try {
    await download();
  } catch {
    useAlert(t('DATA_EXPORTS.DOWNLOAD_ERROR'));
  }
};
</script>

<template>
  <section
    class="flex min-w-0 flex-col gap-4 rounded-xl border border-n-weak p-4"
  >
    <h2 class="text-heading-3 text-n-slate-12">
      {{ t('DATA7.RESULTS.TITLE') }}
    </h2>
    <p class="text-body-main text-n-slate-11">{{ t('DATA7.RESULTS.HELP') }}</p>
    <div class="flex flex-wrap items-center gap-3">
      <label class="flex items-center gap-2 text-n-slate-12">
        {{ t('DATA7.RESULTS.FILTER') }}
        <select
          v-model="result"
          class="rounded-lg border border-n-weak bg-n-solid-2 p-2"
        >
          <option v-for="filter in filters" :key="filter" :value="filter">
            {{ t(`DATA7.RESULTS.STATUS.${filter}`) }}
          </option>
        </select>
      </label>
      <Button
        slate
        outline
        :label="t('DATA7.RESULTS.REFRESH')"
        :disabled="loading"
        @click="load"
      />
      <Button
        slate
        outline
        icon="i-lucide-download"
        :label="t('DATA7.RESULTS.DOWNLOAD')"
        :disabled="downloading"
        @click="downloadReport"
      />
    </div>
    <Banner v-if="error" color="amber">{{ t('DATA7.RESULTS.ERROR') }}</Banner>
    <p v-if="loading" role="status">{{ t('DATA7.RESULTS.LOADING') }}</p>
    <div v-else-if="rows.length" class="overflow-x-auto">
      <table class="w-full text-start text-body-main">
        <thead>
          <tr>
            <th
              v-for="column in ['LINE', 'CONTACT', 'RESULT', 'REASON']"
              :key="column"
              class="p-2 text-start"
            >
              {{ t(`DATA7.RESULTS.${column}`) }}
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="row in rows"
            :key="row.row_number"
            class="border-t border-n-weak"
          >
            <td class="p-2 align-top">
              {{ row.line_start || row.row_number }}
              <span v-if="row.line_end && row.line_end !== row.line_start">
                {{ `–${row.line_end}` }}
              </span>
            </td>
            <td class="max-w-64 break-words p-2 align-top">
              <div>{{ row.name }}</div>
              <div class="text-n-slate-11">{{ row.phone }}</div>
            </td>
            <td class="p-2 align-top">
              {{ t(`DATA7.RESULTS.STATUS.${row.outcome || row.status}`) }}
              <p v-if="row.duplicate_of">
                {{ t('DATA7.RESULTS.GROUP', { row: row.duplicate_of }) }}
              </p>
            </td>
            <td class="max-w-96 break-words p-2 align-top">
              <p>{{ row.error }}</p>
              <p v-for="warning in row.warnings" :key="warning">
                {{ t(`DATA7.WARNINGS.${warning}`) }}
              </p>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p v-else-if="!error">{{ t('DATA7.RESULTS.EMPTY') }}</p>
    <div class="flex flex-wrap items-center justify-between gap-3">
      <Button
        slate
        outline
        :label="t('DATA7.RESULTS.PREVIOUS')"
        :disabled="loading || page <= 1"
        @click="page -= 1"
      />
      <span>{{ t('DATA7.RESULTS.PAGE', { page, total }) }}</span>
      <Button
        slate
        outline
        :label="t('DATA7.RESULTS.NEXT')"
        :disabled="loading || page * 50 >= total"
        @click="page += 1"
      />
    </div>
  </section>
</template>
