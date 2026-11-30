export const safeMediaUrl = value => {
  try {
    const url = new URL(value);
    return ['http:', 'https:'].includes(url.protocol) &&
      !url.username &&
      !url.password
      ? url.href
      : '';
  } catch {
    return '';
  }
};

export function fieldErrors(draft) {
  const errors = {};
  const text = (path, value, limit, required = true) => {
    if (required && !value?.trim()) errors[path] = 'REQUIRED';
    else if (limit && [...(value || '').trim()].length > limit)
      errors[path] = 'TOO_LONG';
  };
  const unique = (items, pathFor) => {
    const seen = new Map();
    items.forEach((value, i) => {
      if (seen.has(value.trim())) {
        errors[pathFor(i)] = 'DUPLICATE';
        errors[pathFor(seen.get(value.trim()))] = 'DUPLICATE';
      }
      seen.set(value.trim(), i);
    });
  };
  const buttons = (items, prefix) => {
    const replies = items.filter(button => button.type === 'reply');
    items.forEach((button, i) => {
      const path = `${prefix}.${i}`;
      text(`${path}.displayText`, button.displayText, 20);
      text(`${path}.value`, button.value);
      if (
        button.value.trim() &&
        button.type === 'url' &&
        !safeMediaUrl(button.value.trim())
      )
        errors[`${path}.value`] = 'URL';
      if (
        button.value.trim() &&
        button.type === 'call' &&
        !/^\+?[1-9]\d{6,14}$/.test(button.value.trim())
      )
        errors[`${path}.value`] = 'PHONE';
      if (replies.length && replies.length !== items.length)
        errors[`${path}.displayText`] = 'MIXED';
      else if (replies.length > 3)
        errors[`${path}.displayText`] = 'REPLY_LIMIT';
    });
    if (replies.length === items.length)
      unique(
        items.map(item => item.value),
        i => `${prefix}.${i}.value`
      );
  };
  text('content', draft.content);
  if (draft.type !== 'poll') text('footer', draft.footer, 60, false);
  if (['buttons', 'list'].includes(draft.type))
    text('title', draft.title, 60, false);
  if (draft.type === 'buttons') {
    if (!draft.buttons.length) errors.content = 'REQUIRED';
    buttons(draft.buttons, 'buttons');
  }
  if (draft.type === 'carousel') {
    if (!draft.cards.length) errors.content = 'REQUIRED';
    draft.cards.forEach((card, i) => {
      const path = `cards.${i}`;
      text(`${path}.text`, card.text);
      text(`${path}.title`, card.title, 60, false);
      text(`${path}.footer`, card.footer, 60, false);
      if (card.mediaUrl.trim() && !safeMediaUrl(card.mediaUrl.trim()))
        errors[`${path}.mediaUrl`] = 'URL';
      buttons(card.buttons, `${path}.buttons`);
    });
  }
  if (draft.type === 'list') {
    text('buttonText', draft.buttonText, 20);
    if (!draft.sections.length) errors.buttonText = 'REQUIRED';
    const rows = [];
    draft.sections.forEach((section, i) => {
      text(`sections.${i}.title`, section.title, 24);
      if (!section.rows.length) errors[`sections.${i}.title`] = 'REQUIRED';
      section.rows.forEach((row, j) => {
        const path = `sections.${i}.rows.${j}`;
        text(`${path}.title`, row.title, 24);
        text(`${path}.description`, row.description, 72, false);
        text(`${path}.rowId`, row.rowId);
        rows.push({ path: `${path}.rowId`, value: row.rowId });
      });
    });
    unique(
      rows.map(row => row.value),
      i => rows[i].path
    );
  }
  if (draft.type === 'poll') {
    draft.options.forEach((option, i) => text(`options.${i}`, option));
    unique(draft.options, i => `options.${i}`);
    if (draft.options.length < 2) errors.content = 'POLL_OPTIONS';
    const maximum = Number(draft.maxAnswer);
    if (
      !Number.isInteger(maximum) ||
      maximum < 1 ||
      maximum > draft.options.length
    )
      errors.maxAnswer = 'POLL_MAX';
  }
  return errors;
}
