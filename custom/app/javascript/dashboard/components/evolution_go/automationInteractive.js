import {
  newDraft,
  newCard,
  BUTTON_TARGETS,
  interactivePayload,
} from './interactiveDraft';
import { fieldErrors } from './interactiveValidation';

export const INTERACTIVE_ACTION = 'send_evolution_go_interactive';

const draftButtons = buttons =>
  (buttons || []).map(button => ({
    type: button.type,
    displayText: button.displayText,
    value: button[BUTTON_TARGETS[button.type]] || '',
  }));

export function actionDraft(params) {
  const value = Array.isArray(params) ? params[0] : params;
  const data = value?.interactive;
  const draft = newDraft();
  if (!data) return draft;
  return {
    ...draft,
    type: data.type,
    content: value.content,
    title: data.title || '',
    footer: data.footer || data.footerText || '',
    buttonText: data.buttonText || '',
    buttons: draftButtons(data.buttons),
    sections:
      data.sections?.map(section => ({
        ...section,
        rows: section.rows.map(row => ({ description: '', ...row })),
      })) || draft.sections,
    cards:
      data.cards?.map(card => ({
        ...newCard(),
        title: card.header?.title || '',
        subtitle: card.header?.subtitle || '',
        text: card.body.text,
        footer: card.footer || '',
        mediaType: card.header?.videoUrl ? 'videoUrl' : 'imageUrl',
        mediaUrl: card.header?.videoUrl || card.header?.imageUrl || '',
        buttons: draftButtons(card.buttons),
      })) || draft.cards,
    options: data.options ? [...data.options] : draft.options,
    maxAnswer: data.maxAnswer ?? 1,
  };
}

export const actionParams = draft => [
  {
    content: draft.content.trim(),
    interactive: interactivePayload(draft),
  },
];

export function validInteractiveAction(params) {
  try {
    const draft = actionDraft(params);
    return (
      ['buttons', 'list', 'carousel', 'poll'].includes(draft.type) &&
      Object.keys(fieldErrors(draft)).length === 0
    );
  } catch {
    return false;
  }
}
