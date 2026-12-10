import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { withFullI18n } from 'test-i18n';
import API from 'customDashboard/api/contactLabelOperations';
import ContactLabelMaintenance from '../ContactLabelMaintenance.vue';

withFullI18n();
vi.mock('customDashboard/api/contactLabelOperations', () => ({
  default: {
    create: vi.fn(),
    show: vi.fn(),
    list: vi.fn(),
    confirm: vi.fn(),
    resume: vi.fn(),
  },
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref({ id: 3 }),
}));
const ready = {
  id: 1,
  user_id: 3,
  status: 'ready',
  operation: 'replace',
  selection: { mode: 'all' },
  label_snapshot: { source: { title: 'old' }, destination: { title: 'new' } },
  total: 4,
  expected_changes: 3,
  counts: { pending: 4 },
  expires_at: '2099-01-01T00:00:00Z',
};
const picker = {
  name: 'ImportContactLabel',
  props: ['modelValue', 'titleKey'],
  emits: ['update:modelValue', 'busy'],
  template: `<input :data-label="titleKey" :value="modelValue" @input="$emit('update:modelValue', Number($event.target.value))" />`,
};
const dialog = {
  methods: {
    open() {},
    close() {
      this.$emit('close');
    },
  },
  template: '<div><slot /><slot name="footer" /></div>',
};
const button = (wrapper, text) =>
  wrapper.findAll('button').find(item => item.text() === text);
const setup = async (props = {}) => {
  const wrapper = mount(ContactLabelMaintenance, {
    props: {
      accountId: 2,
      selectedIds: [11, 12],
      context: { mode: 'search', q: 'Ana' },
      ...props,
    },
    global: { stubs: { Dialog: dialog, ImportContactLabel: picker } },
  });
  await flushPromises();
  return wrapper;
};
describe('contact label maintenance dialog', () => {
  beforeEach(() => {
    API.list.mockResolvedValue({ data: [] });
    API.create.mockResolvedValue({ data: ready });
  });
  afterEach(() => vi.clearAllMocks());

  it('defaults to selected contacts and requires review before confirmation', async () => {
    const wrapper = await setup();
    await wrapper
      .get('[data-label="LABEL_MAINTENANCE.DESTINATION"]')
      .setValue('7');
    await button(wrapper, 'Review contacts').trigger('click');
    await flushPromises();
    expect(API.create).toHaveBeenCalledWith(2, {
      operation: 'add',
      destination_label_id: 7,
      selection: { mode: 'selected', ids: [11, 12] },
    });
    expect(API.confirm).not.toHaveBeenCalled();
    expect(wrapper.text()).toContain('4 contacts reviewed');
    API.confirm.mockResolvedValue({
      data: {
        ...ready,
        status: 'completed',
        counts: { changed: 3, unchanged: 1 },
      },
    });
    await button(wrapper, 'Confirm changes').trigger('click');
    await flushPromises();
    expect(wrapper.emitted('finished')).toHaveLength(1);
    expect(wrapper.text()).toContain('Changed: 3');
    wrapper.unmount();
  });

  it('passes the complete current search instead of visible IDs', async () => {
    const wrapper = await setup({ selectedIds: [] });
    await wrapper
      .get('[data-label="LABEL_MAINTENANCE.DESTINATION"]')
      .setValue('7');
    await button(wrapper, 'Review contacts').trigger('click');
    await flushPromises();
    expect(API.create.mock.calls[0][1].selection).toEqual({
      mode: 'search',
      q: 'Ana',
    });
    wrapper.unmount();
  });

  it('requires a distinct source and destination for replacement', async () => {
    const wrapper = await setup();
    await button(wrapper, 'Replace label').trigger('click');
    await wrapper.get('[data-label="LABEL_MAINTENANCE.SOURCE"]').setValue('7');
    await wrapper
      .get('[data-label="LABEL_MAINTENANCE.DESTINATION"]')
      .setValue('7');
    expect(
      button(wrapper, 'Review contacts').attributes('disabled')
    ).toBeDefined();
    await wrapper
      .get('[data-label="LABEL_MAINTENANCE.DESTINATION"]')
      .setValue('8');
    await button(wrapper, 'Review contacts').trigger('click');
    await flushPromises();
    expect(API.create.mock.calls[0][1]).toMatchObject({
      operation: 'replace',
      source_label_id: 7,
      destination_label_id: 8,
    });
    wrapper.unmount();
  });

  it('closes without executing an operation', async () => {
    const wrapper = await setup();
    await button(wrapper, 'Close').trigger('click');
    expect(wrapper.emitted('close')).toHaveLength(1);
    expect(API.create).not.toHaveBeenCalled();
    expect(API.confirm).not.toHaveBeenCalled();
    wrapper.unmount();
  });
  it('discards a pending review when the selected contacts change', async () => {
    let resolve;
    API.create.mockReturnValueOnce(
      new Promise(done => {
        resolve = done;
      })
    );
    const wrapper = await setup();
    await wrapper
      .get('[data-label="LABEL_MAINTENANCE.DESTINATION"]')
      .setValue('7');
    await button(wrapper, 'Review contacts').trigger('click');
    await wrapper.setProps({ selectedIds: [13] });
    resolve({ data: ready });
    await flushPromises();
    expect(button(wrapper, 'Confirm changes')).toBeUndefined();
    expect(button(wrapper, 'Review contacts')).toBeDefined();
    await button(wrapper, 'Review contacts').trigger('click');
    expect(API.create.mock.calls[1][1].selection.ids).toEqual([13]);
    wrapper.unmount();
  });
  it('locks label editing while preparing and restores it after failure', async () => {
    let reject;
    API.create.mockReturnValueOnce(
      new Promise((_done, fail) => {
        reject = fail;
      })
    );
    const wrapper = await setup();
    await wrapper
      .get('[data-label="LABEL_MAINTENANCE.DESTINATION"]')
      .setValue('7');
    await button(wrapper, 'Review contacts').trigger('click');
    const labels = wrapper.get('[aria-busy]');
    expect(labels.attributes('inert')).toBeDefined();
    reject(new Error('offline'));
    await flushPromises();
    expect(labels.attributes('inert')).toBeUndefined();
    expect(wrapper.get('[role="alert"]').exists()).toBe(true);
    wrapper.unmount();
  });

  it('distinguishes empty history from pending or failed requests', async () => {
    let reject;
    API.list.mockReturnValueOnce(
      new Promise((_done, fail) => {
        reject = fail;
      })
    );
    const wrapper = await setup();
    expect(wrapper.text()).not.toContain('No recent label operations.');
    expect(button(wrapper, 'Refresh').attributes('disabled')).toBeDefined();
    reject(new Error('offline'));
    await flushPromises();
    expect(wrapper.text()).not.toContain('No recent label operations.');
    await button(wrapper, 'Refresh').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('No recent label operations.');
    wrapper.unmount();
  });

  it('does not offer confirmation for an expired review or another requester', async () => {
    API.show.mockResolvedValueOnce({
      data: { ...ready, expires_at: '2000-01-01T00:00:00Z' },
    });
    API.list.mockResolvedValueOnce({ data: [ready] });
    const wrapper = await setup();
    await wrapper
      .findAll('button')
      .find(item => item.text().includes(' · '))
      .trigger('click');
    await flushPromises();
    expect(
      button(wrapper, 'Confirm changes').attributes('disabled')
    ).toBeDefined();
    API.show.mockResolvedValueOnce({ data: { ...ready, user_id: 42 } });
    await button(wrapper, 'Refresh').trigger('click');
    await flushPromises();
    expect(button(wrapper, 'Confirm changes')).toBeUndefined();
    expect(API.confirm).not.toHaveBeenCalled();
    wrapper.unmount();
  });
});
