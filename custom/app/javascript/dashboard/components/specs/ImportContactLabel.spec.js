import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ImportContactLabel from '../ImportContactLabel.vue';
import LabelsAPI from 'dashboard/api/labels';

const permissions = ref(['administrator']);
vi.mock('dashboard/api/labels', () => ({
  default: { get: vi.fn(), create: vi.fn() },
}));
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({
    checkPermissions: required =>
      required.some(value => permissions.value.includes(value)),
  }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
const label = { id: 7, title: 'batch', color: '#123456' };
const mountPicker = () =>
  mount(ImportContactLabel, {
    global: { mocks: { $t: key => key }, directives: { 'on-clickaway': {} } },
  });
describe('ImportContactLabel', () => {
  beforeEach(() => {
    permissions.value = ['administrator'];
    LabelsAPI.get.mockResolvedValue({ data: { payload: [label] } });
    LabelsAPI.create.mockResolvedValue({ data: label });
  });
  afterEach(() => vi.clearAllMocks());
  it('selects a catalogue label', async () => {
    const wrapper = mountPicker();
    await flushPromises();
    wrapper
      .findComponent({ name: 'AddLabel' })
      .vm.$emit('updateLabel', { value: 7 });
    expect(wrapper.emitted('update:modelValue')).toEqual([[7]]);
  });
  it('creates immediately and selects the result', async () => {
    const wrapper = mountPicker();
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.NEW')
      .trigger('click');
    await wrapper.find('input').setValue('New');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.CREATE')
      .trigger('click');
    await flushPromises();
    expect(LabelsAPI.create).toHaveBeenCalledWith(
      expect.objectContaining({ title: 'new' })
    );
    expect(wrapper.emitted('update:modelValue')).toEqual([[7]]);
  });
  it('shows loading failures with a retry', async () => {
    LabelsAPI.get.mockRejectedValueOnce(new Error('offline'));
    const wrapper = mountPicker();
    await flushPromises();
    expect(wrapper.find('[role="alert"]').text()).toBe(
      'IMPORT_LABEL.LOAD_ERROR'
    );
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.RETRY')
      .trigger('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
  });
  it('reports creation failure and refreshes the catalogue', async () => {
    LabelsAPI.create.mockRejectedValueOnce(new Error('conflict'));
    const wrapper = mountPicker();
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.NEW')
      .trigger('click');
    await wrapper.find('input').setValue('batch');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.CREATE')
      .trigger('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').text()).toBe(
      'IMPORT_LABEL.CREATE_ERROR'
    );
    expect(LabelsAPI.get).toHaveBeenCalledTimes(2);
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });
  it('never submits a form when opening the label picker', async () => {
    const wrapper = mountPicker();
    await flushPromises();
    expect(
      wrapper
        .findComponent({ name: 'AddLabel' })
        .get('button')
        .attributes('type')
    ).toBe('button');
    const event = new KeyboardEvent('keydown', {
      key: 'Enter',
      bubbles: true,
      cancelable: true,
    });
    wrapper.element.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(true);
  });

  it('blocks a selected label missing from the catalogue and unblocks after clearing', async () => {
    const wrapper = mountPicker();
    await wrapper.setProps({ modelValue: 999 });
    await flushPromises();
    expect(wrapper.emitted('busy').at(-1)).toEqual([true]);
    await wrapper.setProps({ modelValue: null });
    expect(wrapper.emitted('busy').at(-1)).toEqual([false]);
  });

  it('hides creation without catalog management permission', async () => {
    permissions.value = ['agent'];
    const wrapper = mountPicker();
    await flushPromises();
    expect(wrapper.text()).not.toContain('IMPORT_LABEL.NEW');
  });
  it('allows creation with explicit delegated catalog management', async () => {
    permissions.value = ['label_manage', 'custom_role'];
    const wrapper = mountPicker();
    await flushPromises();
    expect(wrapper.text()).toContain('IMPORT_LABEL.NEW');
    await wrapper.setProps({ allowCreate: false });
    expect(wrapper.text()).not.toContain('IMPORT_LABEL.NEW');
  });
});
