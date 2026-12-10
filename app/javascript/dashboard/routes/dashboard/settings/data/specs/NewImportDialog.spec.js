vi.mock('customDashboard/components/ImportContactLabel.vue', () => ({
  default: { name: 'ImportContactLabel', template: '<div />' },
}));
import { flushPromises, mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { OnClickOutside } from '@vueuse/components';
import DataImportsAPI from 'dashboard/api/dataImports';
import NewImportDialog from '../NewImportDialog.vue';

vi.mock('dashboard/api/dataImports', () => ({
  default: {
    validateSource: vi.fn(),
    create: vi.fn(),
    createFile: vi.fn(),
  },
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

const DialogStub = {
  name: 'Dialog',
  props: {
    disableConfirmButton: { type: Boolean, default: false },
  },
  emits: ['close', 'confirm'],
  methods: {
    open() {},
    close() {},
  },
  template: `
    <section>
      <slot />
      <button
        data-test="confirm"
        :disabled="disableConfirmButton"
        @click="$emit('confirm')"
      />
    </section>
  `,
};

const mountDialog = (props = {}) =>
  mount(NewImportDialog, {
    props: { show: true, integrationEnabled: true, ...props },
    global: {
      stubs: {
        Dialog: DialogStub,
        Checkbox: true,
        ImportContactLabel: true,
      },
      mocks: {
        $t: key => key,
      },
    },
  });

describe('NewImportDialog', () => {
  beforeEach(() => {
    DataImportsAPI.validateSource.mockResolvedValue({
      data: { valid: true, totals: {} },
    });
    DataImportsAPI.create.mockResolvedValue({ data: { id: 42 } });
  });

  afterEach(() => {
    vi.clearAllMocks();
  });

  it('uploads Data7 using the CSV transport and selected label', async () => {
    const wrapper = mountDialog({
      initialSource: 'data7',
      integrationEnabled: false,
    });
    wrapper
      .findComponent({ name: 'ImportContactLabel' })
      .vm.$emit('update:modelValue', [7, 8]);
    const input = wrapper.get('input[type="file"]');
    Object.defineProperty(input.element, 'files', {
      value: [
        new File(
          ['NomeCliente;Celular;Pais;EMail\nExample;66998765432;BR;'],
          'data7.csv'
        ),
      ],
    });
    await input.trigger('change');
    await wrapper.get('[data-test="confirm"]').trigger('click');
    await flushPromises();
    expect(DataImportsAPI.createFile).toHaveBeenCalledWith(
      expect.objectContaining({
        source_provider: 'csv',
        file_format: 'data7',
        contact_label_ids: [7, 8],
        import_types: ['contacts'],
      }),
      expect.any(Function)
    );
    expect(DataImportsAPI.validateSource).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('includes the selected label in the submitted import', async () => {
    const wrapper = mountDialog({ initialSource: 'csv' });
    wrapper
      .findComponent({ name: 'ImportContactLabel' })
      .vm.$emit('update:modelValue', [7, 8]);
    const input = wrapper.get('input[type="file"]');
    Object.defineProperty(input.element, 'files', {
      value: [new File(['name\nJane'], 'contacts.csv')],
    });
    await input.trigger('change');
    DataImportsAPI.createFile.mockResolvedValue({ data: { id: 44 } });
    await wrapper.get('[data-test="confirm"]').trigger('click');
    await flushPromises();
    expect(DataImportsAPI.createFile).toHaveBeenCalledWith(
      expect.objectContaining({ contact_label_ids: [7, 8] }),
      expect.any(Function)
    );
  });

  it('validates and creates a Freshdesk import with its domain', async () => {
    const wrapper = mountDialog();
    await wrapper.find('input[value="freshdesk"]').setValue();
    await nextTick();

    const domainInput = wrapper.find(
      'input[placeholder="DATA_IMPORTS.DRAWER.FRESHDESK_DOMAIN_PLACEHOLDER"]'
    );
    const apiKeyInput = wrapper.find(
      'input[placeholder="DATA_IMPORTS.DRAWER.FRESHDESK_API_KEY_PLACEHOLDER"]'
    );
    await domainInput.setValue('acme.freshdesk.com');
    await apiKeyInput.setValue(' freshdesk-api-key ');
    await apiKeyInput.trigger('blur');
    await flushPromises();

    expect(DataImportsAPI.validateSource).toHaveBeenCalledWith({
      source_provider: 'freshdesk',
      domain: 'acme.freshdesk.com',
      access_token: 'freshdesk-api-key',
      import_types: ['contacts', 'conversations'],
    });

    await wrapper.find('[data-test="confirm"]').trigger('click');
    await flushPromises();

    expect(DataImportsAPI.create).toHaveBeenCalledWith({
      source_provider: 'freshdesk',
      domain: 'acme.freshdesk.com',
      access_token: 'freshdesk-api-key',
      import_types: ['contacts', 'conversations'],
      name: 'DATA_IMPORTS.DEFAULT_IMPORT_NAMES.FRESHDESK',
    });
    expect(wrapper.emitted('created')).toEqual([[42]]);
  });

  it('revalidates credentials after changing the selected label', async () => {
    const wrapper = mountDialog({ initialSource: 'intercom' });
    const input = wrapper.get('input[type="password"]');
    await input.setValue('fake-token');
    await input.trigger('blur');
    await flushPromises();
    DataImportsAPI.validateSource.mockClear();
    wrapper
      .findComponent({ name: 'ImportContactLabel' })
      .vm.$emit('update:modelValue', [7, 8]);
    await flushPromises();
    expect(DataImportsAPI.validateSource).toHaveBeenCalledWith(
      expect.objectContaining({ contact_label_ids: [7, 8] })
    );
  });

  it('uploads only contacts with file progress and no integration credentials', async () => {
    DataImportsAPI.createFile.mockResolvedValue({ data: { id: 43 } });
    const wrapper = mountDialog();
    await wrapper.find('input[value="csv"]').setValue();
    const file = new File(
      ['name,email\nJane,jane@example.com'],
      'contacts.csv',
      { type: 'text/csv' }
    );
    const input = wrapper.find('input[type="file"]');
    Object.defineProperty(input.element, 'files', { value: [file] });
    await input.trigger('change');
    await wrapper.find('[data-test="confirm"]').trigger('click');
    await flushPromises();
    expect(DataImportsAPI.createFile).toHaveBeenCalledWith(
      expect.objectContaining({ file, import_types: ['contacts'] }),
      expect.any(Function)
    );
    expect(DataImportsAPI.validateSource).not.toHaveBeenCalled();
    expect(wrapper.find('input[type="password"]').exists()).toBe(false);
    expect(wrapper.emitted('created')).toEqual([[43]]);
  });

  it('hides integration providers when only contacts are permitted', () => {
    const wrapper = mountDialog({ integrationEnabled: false });
    expect(
      wrapper.findAll('input[type="radio"]').map(option => option.element.value)
    ).toEqual(['data7', 'csv']);
  });
});

describe('import submission dismissal', () => {
  let wrapper;

  const dismiss = async method => {
    if (method === 'Cancel') {
      await wrapper
        .findAll('button')
        .find(button => button.text() === 'DATA_IMPORTS.DRAWER.CANCEL')
        .trigger('click');
    } else if (method === 'Escape') {
      const event = new Event('cancel', { cancelable: true });
      wrapper.get('dialog').element.dispatchEvent(event);
      expect(event.defaultPrevented).toBe(true);
    } else {
      wrapper.findComponent(OnClickOutside).vm.$emit('trigger');
    }
    await nextTick();
  };

  beforeEach(async () => {
    wrapper = mount(NewImportDialog, {
      attachTo: document.body,
      props: { show: false, initialSource: 'csv' },
      global: {
        stubs: {
          TeleportWithDirection: { template: '<div><slot /></div>' },
          CsvPreview: true,
          ImportContactLabel: true,
        },
        mocks: { $t: key => key },
      },
    });
    const dialog = wrapper.get('dialog').element;
    dialog.showModal = () => dialog.setAttribute('open', '');
    dialog.close = () => dialog.removeAttribute('open');
    await wrapper.setProps({ show: true });

    const file = new File(
      ['name,email\nJane,jane@example.com'],
      'contacts.csv'
    );
    const input = wrapper.get('input[type="file"]');
    Object.defineProperty(input.element, 'files', { value: [file] });
    await input.trigger('change');
  });

  afterEach(() => {
    wrapper.unmount();
  });

  it.each(['Cancel', 'Escape', 'backdrop'])(
    'blocks %s during upload and allows it again after failure',
    async method => {
      let rejectUpload;
      DataImportsAPI.createFile.mockReturnValue(
        new Promise((resolve, reject) => {
          rejectUpload = reject;
        })
      );
      await wrapper.get('form').trigger('submit');
      await dismiss(method);

      expect(wrapper.get('dialog').attributes('open')).toBeDefined();
      expect(wrapper.emitted('close')).toBeUndefined();
      expect(DataImportsAPI.createFile).toHaveBeenCalledTimes(1);

      rejectUpload(new Error('Upload failed'));
      await flushPromises();
      await dismiss(method);
      expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
      expect(wrapper.emitted('close')).toHaveLength(1);
    }
  );

  it('allows the parent to close the dialog after successful creation', async () => {
    DataImportsAPI.createFile.mockResolvedValue({ data: { id: 43 } });
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(wrapper.emitted('created')).toEqual([[43]]);
    await wrapper.setProps({ show: false });
    expect(wrapper.get('dialog').attributes('open')).toBeUndefined();
  });
});
