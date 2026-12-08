import { shallowMount } from '@vue/test-utils';
import MediaLibraryPicker from '../MediaLibraryPicker.vue';
import MediaLibrary from '../MediaLibrary.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TemplateFields from 'dashboard/components-next/Campaigns/WhatsAppCampaign/TemplateFields.vue';
import {
  getTemplateKey,
  buildTemplateParameters,
} from 'dashboard/helper/templateHelper';

describe('campaign media selection', () => {
  it('opens the matching library, selects compatible media and closes it', async () => {
    const wrapper = shallowMount(MediaLibraryPicker, {
      props: { format: 'IMAGE' },
    });
    await wrapper.findComponent(Button).vm.$emit('click');
    expect(wrapper.findComponent(MediaLibrary).props('format')).toBe('IMAGE');
    wrapper
      .findComponent(MediaLibrary)
      .vm.$emit('select', { campaign_format: 'DOCUMENT' });
    expect(wrapper.emitted('select')).toBeUndefined();
    const item = { campaign_format: 'IMAGE', public_url: '/image.png' };
    await wrapper.findComponent(MediaLibrary).vm.$emit('select', item);
    expect(wrapper.emitted('select')).toEqual([[item]]);
    expect(wrapper.findComponent(MediaLibrary).exists()).toBe(false);
  });

  it('does not offer incompatible formats and resets on format changes', async () => {
    const wrapper = shallowMount(MediaLibraryPicker, {
      props: { format: 'IMAGE' },
    });
    await wrapper.findComponent(Button).vm.$emit('click');
    await wrapper.setProps({ format: 'VIDEO' });
    expect(wrapper.findComponent(MediaLibrary).exists()).toBe(false);
    expect(wrapper.findComponent(Button).exists()).toBe(false);
  });

  it('writes PDF URLs and names into the existing campaign template contract', async () => {
    const template = {
      name: 'offer',
      language: 'en',
      components: [{ type: 'HEADER', format: 'DOCUMENT' }],
    };
    const params = buildTemplateParameters(template);
    const wrapper = shallowMount(TemplateFields, {
      props: {
        templates: [template],
        templateId: getTemplateKey(template),
        processedParams: params,
      },
    });
    await wrapper.findComponent(MediaLibraryPicker).vm.$emit('select', {
      public_url: 'https://example.test/offer.pdf',
      filename: 'offer.pdf',
    });
    expect(params.header).toEqual({
      media_url: 'https://example.test/offer.pdf',
      media_name: 'offer.pdf',
      media_type: 'document',
    });
  });
});
