import { ref } from 'vue';
import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { useInbox } from 'dashboard/composables/useInbox';
import { useMessageContext } from '../../provider.js';
import Unsupported from '../Unsupported.vue';
import en from 'dashboard/i18n/locale/en/conversation.json';
import ptBR from 'dashboard/i18n/locale/pt_BR/conversation.json';

vi.mock('dashboard/composables/useInbox', () => ({ useInbox: vi.fn() }));
vi.mock('../../provider.js', () => ({ useMessageContext: vi.fn() }));

const render = (provider, unavailableType, locale = 'en') => {
  useMessageContext.mockReturnValue({
    inboxId: ref(1),
    contentAttributes: ref({ unavailableType }),
  });
  useInbox.mockReturnValue({
    isEvolutionGoWhatsAppChannel: ref(provider === 'evolution_go'),
    isAWhatsAppCloudChannel: ref(provider === 'whatsapp_cloud'),
    isAFacebookInbox: ref(false),
    isAnInstagramChannel: ref(false),
    isATiktokChannel: ref(false),
  });
  const i18n = createI18n({ legacy: false, locale, messages: { en, ptBR } });
  return mount(Unsupported, {
    global: {
      plugins: [i18n],
      stubs: { BaseBubble: { template: '<div><slot /></div>' } },
    },
  });
};

describe('unsupported message notices', () => {
  it.each(['en', 'ptBR'])('uses the Evolution Go notice in %s', locale => {
    const wrapper = render('evolution_go', undefined, locale);
    expect(wrapper.text()).toContain('Evolution Go');
    expect(wrapper.text()).not.toContain('Meta');
    expect(wrapper.find('a').exists()).toBe(false);
  });

  it('keeps the Meta documentation for WhatsApp Cloud', () => {
    const wrapper = render('whatsapp_cloud');
    expect(wrapper.text()).toContain('Meta');
    expect(wrapper.get('a').attributes('href')).toContain(
      'developers.facebook'
    );
  });

  it('keeps the specific notice for view-once media', () => {
    const wrapper = render('evolution_go', 'view_once');
    expect(wrapper.text()).toBe(en.CONVERSATION.VIEW_ONCE_MEDIA_UNAVAILABLE);
  });
});
