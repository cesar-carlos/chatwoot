<script setup>
import { computed, ref, toRef } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
// FORK: incremental updates and visible request failures.
import { useContactLabelEditor } from 'customDashboard/composables/useContactLabelEditor';

import LabelItem from 'dashboard/components-next/label/LabelItem.vue';
import AddLabel from 'dashboard/components-next/label/AddLabel.vue';

const props = defineProps({
  contactId: {
    type: [String, Number],
    default: null,
  },
});

const { busy, loadFailed, load, change } = useContactLabelEditor(
  toRef(props, 'contactId')
);

// Store the currently hovered label's ID
// Using JS state management instead of CSS :hover / group hover
// This will solve the flickering issue when hovering over the last label item
const hoveredLabel = ref(null);

const allLabels = useMapGetter('labels/getLabels');
const contactLabels = useMapGetter('contactLabels/getContactLabels');

const savedLabels = computed(() => {
  const availableContactLabels = contactLabels.value(props.contactId);
  return allLabels.value.filter(({ title }) =>
    availableContactLabels.includes(title)
  );
});

const labelMenuItems = computed(() => {
  return allLabels.value
    ?.map(label => ({
      label: label.title,
      value: label.id,
      thumbnail: { name: label.title, color: label.color },
      isSelected: savedLabels.value.some(
        savedLabel => savedLabel.id === label.id
      ),
      action: 'contactLabel',
    }))
    .toSorted((a, b) => Number(a.isSelected) - Number(b.isSelected));
});

const handleLabelAction = ({ value }) => {
  const label = allLabels.value.find(item => item.id === value);
  if (label)
    change(
      label.title,
      savedLabels.value.some(item => item.id === value)
    );
};

const handleRemoveLabel = label => change(label.title, true);

const handleMouseLeave = () => {
  // Reset hover state when mouse leaves the container
  // This ensures all labels return to their default state
  hoveredLabel.value = null;
};

const handleLabelHover = labelId => {
  // Added this to prevent flickering on when showing remove button on hover
  // If the label item is at end of the line, it will show the remove button
  // when hovering over the last label item
  hoveredLabel.value = labelId;
};
</script>

<template>
  <div>
    <button
      v-if="loadFailed"
      type="button"
      class="text-n-blue-text"
      @click="load"
    >
      {{ $t('LABEL_EDIT.RETRY') }}
    </button>
    <div
      :inert="busy || loadFailed"
      :aria-busy="busy"
      class="flex flex-wrap items-center gap-2"
      @mouseleave="handleMouseLeave"
    >
      <LabelItem
        v-for="label in savedLabels"
        :key="label.id"
        :label="label"
        :is-hovered="hoveredLabel === label.id"
        @remove="handleRemoveLabel"
        @hover="handleLabelHover(label.id)"
      />
      <AddLabel
        :label-menu-items="labelMenuItems"
        @update-label="handleLabelAction"
      />
    </div>
  </div>
</template>
