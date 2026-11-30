export const BUTTON_TARGETS = {
  reply: 'id',
  url: 'url',
  call: 'phoneNumber',
  copy: 'copyCode',
};

export const newButton = () => ({ type: 'reply', displayText: '', value: '' });
export const newRow = () => ({ title: '', description: '', rowId: '' });
export const newSection = () => ({ title: '', rows: [newRow()] });
export const newCard = () => ({
  title: '',
  subtitle: '',
  text: '',
  mediaType: 'imageUrl',
  mediaUrl: '',
  footer: '',
  buttons: [],
});
export const newDraft = () => ({
  type: 'buttons',
  content: '',
  title: '',
  footer: '',
  buttonText: '',
  buttons: [newButton()],
  sections: [newSection()],
  cards: [newCard(), newCard()],
  options: ['', ''],
  maxAnswer: 1,
});

const optional = (key, value) => (value.trim() ? { [key]: value.trim() } : {});
const buttonsPayload = buttons =>
  buttons.map(button => ({
    type: button.type,
    displayText: button.displayText.trim(),
    [BUTTON_TARGETS[button.type]]: button.value.trim(),
  }));

export function interactivePayload(draft) {
  const payload = { type: draft.type };
  if (draft.type === 'poll') {
    return {
      ...payload,
      options: draft.options.map(option => option.trim()),
      maxAnswer: Number(draft.maxAnswer),
    };
  }
  if (draft.type === 'carousel') {
    return {
      ...payload,
      ...optional('footer', draft.footer),
      cards: draft.cards.map(card => ({
        header: {
          ...optional('title', card.title),
          ...optional('subtitle', card.subtitle || ''),
          ...optional(card.mediaType, card.mediaUrl),
        },
        body: { text: card.text.trim() },
        ...optional('footer', card.footer),
        ...(card.buttons.length
          ? { buttons: buttonsPayload(card.buttons) }
          : {}),
      })),
    };
  }
  return {
    ...payload,
    ...optional('title', draft.title),
    ...optional(draft.type === 'list' ? 'footerText' : 'footer', draft.footer),
    ...(draft.type === 'buttons'
      ? { buttons: buttonsPayload(draft.buttons) }
      : {
          buttonText: draft.buttonText.trim(),
          sections: draft.sections.map(section => ({
            title: section.title.trim(),
            rows: section.rows.map(row => ({
              title: row.title.trim(),
              rowId: row.rowId.trim(),
              ...optional('description', row.description),
            })),
          })),
        }),
  };
}
