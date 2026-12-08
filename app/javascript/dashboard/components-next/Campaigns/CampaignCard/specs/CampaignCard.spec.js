import { shallowMount } from '@vue/test-utils';
import { withFullI18n } from 'test-i18n';
import CampaignCard from '../CampaignCard.vue';

vi.mock('shared/composables/useMessageFormatter', () => ({
  useMessageFormatter: () => ({ formatMessage: value => value }),
}));

describe('campaign delivery result', () => {
  withFullI18n();
  it.each([
    [{ failed: 2 }, 'Completed with failures'],
    [{ failed: 1, sent: 1 }, 'Completed with failures'],
    [{ queued: 1 }, 'Completed with pending outcomes'],
    [{ skipped: 1 }, 'Completed with skipped recipients'],
    [{}, 'No sends recorded'],
    [null, 'Completed'],
    [{ delivered: 1 }, 'Completed'],
  ])('renders %j as %s', (deliverySummary, label) => {
    const wrapper = shallowMount(CampaignCard, {
      props: {
        status: 'completed',
        deliverySummary,
        inbox: { channel_type: 'Channel::Whatsapp' },
      },
      global: {
        renderStubDefaultSlot: true,
        directives: { 'dompurify-html': {} },
      },
    });
    expect(wrapper.text()).toContain(label);
  });
});
