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
const wrappers = [];
const mountPicker = (props = {}) => {
  const wrapper = mount(ImportContactLabel, {
    props,
    attachTo: document.body,
    global: {
      mocks: { $t: key => key },
      directives: { 'on-clickaway': {} },
      stubs: { TeleportWithDirection: { template: '<div><slot /></div>' } },
    },
  });
  wrappers.push(wrapper);
  return wrapper;
};
describe('ImportContactLabel', () => {
  beforeEach(() => {
    HTMLDialogElement.prototype.showModal = function open() {
      this.setAttribute('open', '');
    };
    HTMLDialogElement.prototype.close = function close() {
      this.removeAttribute('open');
    };
    permissions.value = ['administrator'];
    LabelsAPI.get.mockResolvedValue({ data: { payload: [label] } });
    LabelsAPI.create.mockResolvedValue({ data: label });
  });
  afterEach(() => {
    wrappers.splice(0).forEach(wrapper => wrapper.unmount());
    vi.clearAllMocks();
  });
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
    await wrapper.get('dialog form').trigger('submit');
    await flushPromises();
    expect(LabelsAPI.create).toHaveBeenCalledWith(
      expect.objectContaining({ title: 'new' })
    );
    expect(wrapper.emitted('update:modelValue')).toEqual([[7]]);
  });
  it('keeps multiple selections, closes after selection and removes one at a time', async () => {
    const second = { id: 8, title: 'second', color: '#123456' };
    LabelsAPI.get.mockResolvedValue({ data: { payload: [label, second] } });
    const wrapper = mountPicker({ multiple: true, modelValue: [7] });
    await flushPromises();
    const picker = wrapper.findComponent({ name: 'AddLabel' });
    await picker.get('button').trigger('click');
    expect(picker.get('button').attributes('aria-expanded')).toBe('true');
    picker
      .findComponent({ name: 'DropdownMenu' })
      .vm.$emit('action', { value: 8 });
    await flushPromises();
    expect(wrapper.emitted('update:modelValue').at(-1)).toEqual([[7, 8]]);
    expect(picker.get('button').attributes('aria-expanded')).toBe('false');
    await wrapper.setProps({ modelValue: [7, 8] });
    const badges = wrapper.findAllComponents({ name: 'Label' });
    expect(badges).toHaveLength(2);
    await badges[0].get('button').trigger('click');
    expect(wrapper.emitted('update:modelValue').at(-1)).toEqual([[8]]);
  });
  it('adds a newly created label without losing the existing selection', async () => {
    LabelsAPI.create.mockResolvedValue({ data: { id: 8, title: 'new' } });
    const wrapper = mountPicker({ multiple: true, modelValue: [7] });
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.NEW')
      .trigger('click');
    expect(wrapper.get('dialog').attributes('open')).toBeDefined();
    await wrapper.get('dialog input').setValue('new');
    await wrapper.get('dialog form').trigger('submit');
    await flushPromises();
    expect(wrapper.emitted('update:modelValue').at(-1)).toEqual([[7, 8]]);
    expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
  });
  it('cancels creation without clearing the selection or creating a label', async () => {
    const wrapper = mountPicker({ multiple: true, modelValue: [7] });
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'IMPORT_LABEL.NEW')
      .trigger('click');
    await wrapper.get('dialog input').setValue('draft');
    wrapper
      .get('dialog')
      .element.dispatchEvent(new Event('cancel', { cancelable: true }));
    await flushPromises();
    expect(LabelsAPI.create).not.toHaveBeenCalled();
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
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
    await wrapper.get('dialog form').trigger('submit');
    await flushPromises();
    expect(wrapper.get('dialog [role="alert"]').text()).toBe(
      'IMPORT_LABEL.CREATE_ERROR'
    );
    expect(wrapper.get('dialog').attributes('open')).toBeDefined();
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
    const picker = wrapper.findComponent({ name: 'AddLabel' });
    await picker.get('button').trigger('click');
    picker.get('input[type="search"]').element.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(true);
  });

  it('supports an empty multiple selection without an explicit model', async () => {
    const wrapper = mountPicker({ multiple: true });
    await flushPromises();
    wrapper
      .findComponent({ name: 'AddLabel' })
      .vm.$emit('updateLabel', { value: 7 });
    expect(wrapper.emitted('update:modelValue')).toEqual([[[7]]]);
  });

  it('preserves native Enter activation on label action buttons', async () => {
    const wrapper = mountPicker();
    await flushPromises();
    const button = wrapper
      .findAll('button')
      .find(item => item.text() === 'IMPORT_LABEL.NEW');
    const event = new KeyboardEvent('keydown', {
      key: 'Enter',
      bubbles: true,
      cancelable: true,
    });
    button.element.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(false);
  });

  it('consumes Escape only for an open menu and returns focus to its trigger', async () => {
    const wrapper = mountPicker();
    await flushPromises();
    const picker = wrapper.findComponent({ name: 'AddLabel' });
    await picker.get('button').trigger('click');
    const openEvent = new KeyboardEvent('keydown', {
      key: 'Escape',
      bubbles: true,
      cancelable: true,
    });
    picker.get('input[type="search"]').element.dispatchEvent(openEvent);
    await flushPromises();
    expect(openEvent.defaultPrevented).toBe(true);
    expect(picker.get('button').attributes('aria-expanded')).toBe('false');
    expect(document.activeElement).toBe(picker.get('button').element);
    const closedEvent = new KeyboardEvent('keydown', {
      key: 'Escape',
      bubbles: true,
      cancelable: true,
    });
    picker.get('button').element.dispatchEvent(closedEvent);
    expect(closedEvent.defaultPrevented).toBe(false);
  });

  it('blocks a selected label missing from the catalogue and unblocks after clearing', async () => {
    const wrapper = mountPicker();
    await wrapper.setProps({ modelValue: 999 });
    await flushPromises();
    expect(wrapper.emitted('busy').at(-1)).toEqual([true]);
    await wrapper.setProps({ modelValue: null });
    expect(wrapper.emitted('busy').at(-1)).toEqual([false]);
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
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
