import { describe, expect, it } from 'vitest';
import { newDraft, interactivePayload } from '../interactiveDraft';
import { fieldErrors, safeMediaUrl } from '../interactiveValidation';

describe('interactive field validation', () => {
  it('identifies invalid destinations and repeated reply IDs by field', () => {
    const draft = newDraft();
    draft.content = 'Choose';
    draft.buttons = [
      { type: 'url', displayText: 'Open', value: 'ftp://example.org' },
      { type: 'call', displayText: 'Call', value: '123' },
    ];
    expect(fieldErrors(draft)).toMatchObject({
      'buttons.0.value': 'URL',
      'buttons.1.value': 'PHONE',
    });
    draft.buttons = [1, 2].map(() => ({
      type: 'reply',
      displayText: 'Pick',
      value: 'same',
    }));
    expect(fieldErrors(draft)['buttons.1.value']).toBe('DUPLICATE');
  });

  it('rejects duplicate list IDs across sections and overlong descriptions', () => {
    const draft = newDraft();
    draft.type = 'list';
    draft.sections = [1, 2].map(() => ({
      title: 'Section',
      rows: [{ title: 'Row', rowId: 'same', description: 'x'.repeat(73) }],
    }));
    expect(fieldErrors(draft)['sections.1.rows.0.rowId']).toBe('DUPLICATE');
    expect(fieldErrors(draft)['sections.0.rows.0.description']).toBe(
      'TOO_LONG'
    );
  });

  it('includes card subtitles and rejects credential-bearing media', () => {
    const draft = newDraft();
    draft.type = 'carousel';
    draft.cards[0].subtitle = 'Details';
    draft.cards[0].mediaUrl = 'https://user:secret@example.org/image.png';
    expect(interactivePayload(draft).cards[0].header.subtitle).toBe('Details');
    expect(fieldErrors(draft)['cards.0.mediaUrl']).toBe('URL');
    expect(safeMediaUrl(draft.cards[0].mediaUrl)).toBe('');
  });

  it('marks duplicate poll choices after trimming', () => {
    const draft = newDraft();
    draft.type = 'poll';
    draft.options = ['Morning', ' Morning '];
    expect(fieldErrors(draft)['options.1']).toBe('DUPLICATE');
  });
});
