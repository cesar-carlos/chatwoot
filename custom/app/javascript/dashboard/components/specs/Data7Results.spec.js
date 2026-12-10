import { mount, flushPromises } from '@vue/test-utils';
import { KeepAlive, defineComponent, h, ref } from 'vue';
import Data7Results from '../Data7Results.vue';
import API from '../../api/data7Results';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('../../api/data7Results', () => ({
  default: { list: vi.fn(), download: vi.fn() },
}));

const button = {
  props: ['label', 'disabled'],
  template: '<button :disabled="disabled">{{ label }}</button>',
};
const mountReport = () =>
  mount(Data7Results, {
    props: { dataImport: { id: 1, stats: {} } },
    global: {
      stubs: { Button: button, Banner: { template: '<div><slot /></div>' } },
    },
  });
const row = {
  row_number: 1,
  line_start: 2,
  line_end: 4,
  name: 'Safe contact',
  status: 'failed',
  warnings: ['email_discarded'],
  error: 'Invalid phone',
};

beforeEach(() => {
  vi.clearAllMocks();
  API.list.mockResolvedValue({ data: { rows: [row], total: 51 } });
});

describe('Data7 results', () => {
  it('shows reasons and source ranges, paginates and resets page when filtering', async () => {
    const wrapper = mountReport();
    await flushPromises();
    expect(wrapper.text()).toContain('–4');
    expect(wrapper.text()).toContain('Invalid phone');
    expect(wrapper.text()).toContain('DATA7.WARNINGS.email_discarded');
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'DATA7.RESULTS.NEXT')
      .trigger('click');
    await flushPromises();
    expect(API.list).toHaveBeenLastCalledWith(
      1,
      { page: 2, result: 'all' },
      expect.any(AbortSignal)
    );
    await wrapper.find('select').setValue('failed');
    await flushPromises();
    expect(API.list).toHaveBeenLastCalledWith(
      1,
      { page: 1, result: 'failed' },
      expect.any(AbortSignal)
    );
    wrapper.unmount();
  });

  it('shows failures and ignores responses from an obsolete request', async () => {
    let resolveFirst;
    API.list.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveFirst = resolve;
        })
    );
    const wrapper = mountReport();
    API.list.mockRejectedValueOnce(new Error('offline'));
    await wrapper.find('select').setValue('failed');
    await flushPromises();
    expect(wrapper.text()).toContain('DATA7.RESULTS.ERROR');
    resolveFirst({ data: { rows: [row], total: 51 } });
    await flushPromises();
    expect(wrapper.text()).not.toContain('Safe contact');
    wrapper.unmount();
  });

  it('downloads the selected report and aborts pending requests on unmount', async () => {
    API.download.mockResolvedValue({ data: new Blob(['report']) });
    URL.createObjectURL = vi.fn();
    URL.revokeObjectURL = vi.fn();
    const create = vi
      .spyOn(URL, 'createObjectURL')
      .mockReturnValue('blob:test');
    const revoke = vi
      .spyOn(URL, 'revokeObjectURL')
      .mockImplementation(() => {});
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(() => {});
    const wrapper = mountReport();
    await flushPromises();
    await wrapper.find('select').setValue('warnings');
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'DATA7.RESULTS.DOWNLOAD')
      .trigger('click');
    await flushPromises();
    expect(API.download).toHaveBeenCalledWith(1, 'warnings');
    expect(revoke).toHaveBeenCalledWith('blob:test');
    const signal = API.list.mock.calls.at(-1)[2];
    wrapper.unmount();
    expect(signal.aborted).toBe(true);
    create.mockRestore();
    revoke.mockRestore();
    click.mockRestore();
  });

  it('cancels requests while the kept-alive page is hidden and reloads on return', async () => {
    const Host = defineComponent({
      setup: () => ({ visible: ref(true) }),
      render() {
        return h(KeepAlive, null, {
          default: () =>
            this.visible
              ? h(Data7Results, { dataImport: { id: 1, stats: {} } })
              : null,
        });
      },
    });
    const wrapper = mount(Host, {
      global: { stubs: { Button: button, Banner: true } },
    });
    await flushPromises();
    const signal = API.list.mock.calls.at(-1)[2];
    const requests = API.list.mock.calls.length;
    wrapper.vm.visible = false;
    await flushPromises();
    expect(signal.aborted).toBe(true);
    wrapper.vm.visible = true;
    await flushPromises();
    expect(API.list).toHaveBeenCalledTimes(requests + 1);
    wrapper.unmount();
  });
});
