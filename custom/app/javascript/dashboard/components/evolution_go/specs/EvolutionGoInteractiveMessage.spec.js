import { ref } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { describe, expect, it, vi } from 'vitest';
import EvolutionGoInteractiveMessage from '../EvolutionGoInteractiveMessage.vue';

const context = vi.hoisted(() => ({}));
vi.mock('dashboard/components-next/message/provider', () => ({
  useMessageContext: () => context,
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const mountMessage = data => {
  context.content = ref('Choose an option');
  context.contentAttributes = ref({ evolution_go_interactive: data });
  return shallowMount(EvolutionGoInteractiveMessage, {
    global: { stubs: { BaseBubble: { template: '<div><slot /></div>' } } },
  });
};

describe('Evolution Go interactive message', () => {
  it('renders carousel media and action details', () => {
    const wrapper = mountMessage({
      type: 'carousel',
      cards: [
        {
          header: {
            imageUrl: 'https://example.com/photo.jpg',
            title: 'Product',
          },
          body: { text: 'Details' },
          buttons: [{ type: 'copy', displayText: 'Copy', copyCode: 'PROMO' }],
        },
      ],
    });
    expect(wrapper.get('img').attributes('src')).toBe(
      'https://example.com/photo.jpg'
    );
    expect(wrapper.text()).toContain('Copy — PROMO');
    expect(wrapper.text()).toContain('Details');
  });

  // eslint-disable-next-line no-script-url -- Regression fixture: unsafe media must never be rendered.
  it.each(['javascript:alert(1)', 'https://user:password@example.com/image'])(
    'does not embed unsafe media URL %s',
    imageUrl => {
      const wrapper = mountMessage({
        type: 'carousel',
        cards: [{ header: { imageUrl }, body: { text: 'Details' } }],
      });
      expect(wrapper.find('img').exists()).toBe(false);
    }
  );

  it('shows poll choices without implying live vote totals', () => {
    const wrapper = mountMessage({
      type: 'poll',
      options: ['Morning', 'Evening'],
    });
    expect(wrapper.findAll('li').map(option => option.text())).toEqual([
      'Morning',
      'Evening',
    ]);
    expect(wrapper.text()).toContain(
      'CONVERSATION.EVOLUTION_GO_INTERACTIVE.POLL_PREVIEW'
    );
  });
});
