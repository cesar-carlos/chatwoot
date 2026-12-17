import { shallowMount, flushPromises } from '@vue/test-utils';
import { reactive } from 'vue';
import Reports from 'dashboard/routes/dashboard/settings/reports/ServiceSessionReportsIndex.vue';
import API from 'dashboard/api/serviceSessionReports';
import { downloadCsvFile } from 'dashboard/helper/downloadHelper';
import Button from 'dashboard/components-next/button/Button.vue';

const route = reactive({ query: {}, params: { accountId: '1' } });
vi.mock(
  'dashboard/routes/dashboard/settings/reports/components/ReportHeader.vue',
  () => ({
    default: { name: 'ReportHeader', template: '<header><slot /></header>' },
  })
);
vi.mock(
  'dashboard/routes/dashboard/settings/reports/components/ReportFilters.vue',
  () => ({
    default: {
      name: 'ReportFilters',
      emits: ['filterChange'],
      template: '<div />',
    },
  })
);
vi.mock(
  'dashboard/routes/dashboard/settings/reports/components/ServiceSessionEntityFilter.vue',
  () => ({
    default: {
      name: 'ServiceSessionEntityFilter',
      emits: ['filterChange'],
      template: '<div />',
    },
  })
);
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ replace: vi.fn() }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/serviceSessionReports', () => ({
  default: {
    summary: vi.fn(),
    byAgent: vi.fn(),
    open: vi.fn(),
    closed: vi.fn(),
  },
}));
vi.mock('dashboard/helper/downloadHelper', () => ({
  downloadCsvFile: vi.fn(),
  generateFileName: () => 'report.csv',
}));

describe('service session report screen', () => {
  let wrapper;
  beforeEach(() => {
    route.params.accountId = '1';
    API.summary.mockResolvedValue({
      data: {
        open_sessions_count: 9,
        total_sessions: 1,
        closed_sessions_count: 1,
      },
    });
    API.byAgent.mockResolvedValue({
      data: [
        { id: 0, name: null, open_sessions_count: 0, closed_sessions_count: 1 },
      ],
    });
    wrapper = shallowMount(Reports, {
      global: {
        stubs: { ReportHeader: { template: '<header><slot /></header>' } },
      },
    });
  });
  afterEach(() => wrapper.unmount());

  it('loads summary when report filters change and keeps the completed total separate', async () => {
    wrapper
      .findComponent({ name: 'ReportFilters' })
      .vm.$emit('filterChange', { from: 1, to: 2, businessHours: true });
    await flushPromises();
    expect(API.summary).toHaveBeenCalledWith(
      expect.objectContaining({ since: 1, until: 2, businessHours: true }),
      expect.objectContaining({ signal: expect.any(AbortSignal) })
    );
    const total = wrapper
      .findAll('p')
      .find(
        item => item.text() === 'SERVICE_SESSION_REPORTS.METRICS.TOTAL_SESSIONS'
      );
    expect(total.element.parentElement.textContent).toContain('1');
    expect(total.element.parentElement.textContent).not.toContain('10');
  });

  it('shows and exports unassigned agents without labeling them as unassigned teams', async () => {
    const button = wrapper
      .findAll('button')
      .find(item => item.text() === 'SERVICE_SESSION_REPORTS.TABS.BY_AGENT');
    await button.trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain(
      'SERVICE_SESSION_REPORTS.COMMON.UNASSIGNED_AGENT'
    );
    expect(wrapper.text()).not.toContain(
      'SERVICE_SESSION_REPORTS.COMMON.UNASSIGNED_TEAM'
    );
    wrapper.findComponent(Button).vm.$emit('click');
    expect(downloadCsvFile).toHaveBeenCalledWith(
      'report.csv',
      expect.stringContaining('UNASSIGNED_AGENT')
    );
  });

  it('links a closed session to the conversation', async () => {
    API.closed.mockResolvedValue({
      data: {
        sessions: [
          {
            id: 9,
            display_id: 42,
            contact: { id: 1, name: 'Ada' },
            assignee: { id: 2, name: 'Agent' },
            inbox: { id: 3, name: 'WhatsApp' },
            session_duration: 60,
            resolved_at: 1,
          },
        ],
        page: 1,
        per_page: 25,
        total_count: 1,
      },
    });
    await wrapper
      .findAll('button')
      .find(item => item.text() === 'SERVICE_SESSION_REPORTS.TABS.CLOSED')
      .trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('#42');
  });

  it('reloads and clears cached data when the account changes', async () => {
    await wrapper
      .findAll('button')
      .find(item => item.text() === 'SERVICE_SESSION_REPORTS.TABS.BY_AGENT')
      .trigger('click');
    await flushPromises();
    API.byAgent.mockResolvedValueOnce({ data: [] });
    route.params.accountId = '2';
    await flushPromises();
    expect(API.byAgent).toHaveBeenCalledTimes(2);
    expect(wrapper.text()).not.toContain(
      'SERVICE_SESSION_REPORTS.COMMON.UNASSIGNED_AGENT'
    );
  });
});
