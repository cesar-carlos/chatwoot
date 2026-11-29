import { fieldErrors } from '../interactiveValidation';
import { describe, expect, it } from 'vitest';
import { interactivePayload, newDraft } from '../interactiveDraft';

describe('Evolution Go interactive drafts', () => {
  it('rejects mixed reply and link buttons before sending', () => {
    const draft = newDraft();
    draft.content = 'Choose';
    draft.buttons = [
      { type: 'reply', displayText: 'Sales', value: 'sales' },
      { type: 'url', displayText: 'Site', value: 'https://example.org' },
    ];
    expect(fieldErrors(draft)['buttons.0.displayText']).toBe('MIXED');
  });

  it('builds native call, copy and URL destinations without leaking editor fields', () => {
    const draft = newDraft();
    draft.buttons = [
      { type: 'call', displayText: 'Call', value: '+5511999999999' },
      { type: 'copy', displayText: 'Copy', value: 'SAVE20' },
      { type: 'url', displayText: 'Site', value: 'https://example.org' },
    ];
    expect(interactivePayload(draft)).toEqual({
      type: 'buttons',
      buttons: [
        { type: 'call', displayText: 'Call', phoneNumber: '+5511999999999' },
        { type: 'copy', displayText: 'Copy', copyCode: 'SAVE20' },
        { type: 'url', displayText: 'Site', url: 'https://example.org' },
      ],
    });
  });

  it('keeps list sections and stable row IDs', () => {
    const draft = newDraft();
    draft.type = 'list';
    draft.content = 'Choose';
    draft.buttonText = 'Open';
    draft.sections = [
      {
        title: 'Support',
        rows: [{ title: 'Sales', rowId: 'sales', description: '' }],
      },
    ];
    expect(fieldErrors(draft)).toEqual({});
    expect(interactivePayload(draft).sections[0].rows[0]).toEqual({
      title: 'Sales',
      rowId: 'sales',
    });
  });

  it('allows cards without media or actions and uses object bodies', () => {
    const draft = newDraft();
    draft.type = 'carousel';
    draft.content = 'Offers';
    draft.cards.forEach(card => {
      card.text = 'An offer';
    });
    expect(fieldErrors(draft)).toEqual({});
    expect(interactivePayload(draft).cards[0]).toEqual({
      header: {},
      body: { text: 'An offer' },
    });
  });

  it('rejects duplicate poll options and fractional answer limits', () => {
    const draft = newDraft();
    draft.type = 'poll';
    draft.content = 'When?';
    draft.options = ['Morning', 'Morning'];
    expect(fieldErrors(draft)['options.1']).toBe('DUPLICATE');
    draft.options = ['Morning', 'Evening'];
    draft.maxAnswer = '1.5';
    expect(fieldErrors(draft).maxAnswer).toBe('POLL_MAX');
    draft.maxAnswer = '2';
    expect(fieldErrors(draft)).toEqual({});
    expect(interactivePayload(draft).maxAnswer).toBe(2);
  });
});
