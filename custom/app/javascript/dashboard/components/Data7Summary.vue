<script setup>
import { computed } from 'vue';
const props = defineProps({ dataImport: { type: Object, required: true } });
const counters = computed(() => ({
  'DATA7.GROUPS': props.dataImport.stats?.data7?.groups || 0,
  'DATA7.DUPLICATES': props.dataImport.stats?.contacts?.skipped || 0,
  'DATA7.UNPROCESSED': props.dataImport.stats?.data7_unprocessed || 0,
  'DATA7.UNCHANGED': props.dataImport.stats?.contacts?.unchanged || 0,
  ...Object.fromEntries(
    Object.entries(props.dataImport.stats?.data7?.warnings || {}).map(
      ([reason, count]) => [`DATA7.WARNINGS.${reason}`, count]
    )
  ),
}));
</script>

<template>
  <dl class="flex flex-wrap gap-4 rounded-xl border border-n-weak p-4">
    <div v-for="(count, label) in counters" :key="label">
      <dt class="text-label-small text-n-slate-11">{{ $t(label) }}</dt>
      <dd class="text-heading-3 text-n-slate-12">{{ count }}</dd>
    </div>
  </dl>
</template>
