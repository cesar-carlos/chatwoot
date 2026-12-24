import wootConstants from 'dashboard/constants/globals';

export function conversationStatusMenu(t, status, controls) {
  const { OPEN, RESOLVED, PENDING, SNOOZED } = wootConstants.STATUS_TYPE;
  const item = (action, icon, key, run) => ({
    action,
    value: action,
    icon,
    label: t(`CONVERSATION.${key}`),
    disabled: controls.loading,
    run,
  });

  if (status === PENDING || status === SNOOZED) {
    return [
      item('open', 'i-lucide-inbox', 'HEADER.OPEN_ACTION', controls.open),
    ];
  }
  if (status !== OPEN && status !== RESOLVED) return [];

  return [
    status === OPEN
      ? item(
          'resolve',
          'i-lucide-check-check',
          'HEADER.RESOLVE_ACTION',
          controls.resolve
        )
      : item(
          'reopen',
          'i-lucide-rotate-ccw',
          'HEADER.REOPEN_ACTION',
          controls.open
        ),
    item(
      'snooze',
      'i-lucide-alarm-clock-minus',
      'RESOLVE_DROPDOWN.SNOOZE_UNTIL',
      controls.snooze
    ),
    item(
      'pending',
      'i-lucide-circle-dot-dashed',
      'RESOLVE_DROPDOWN.MARK_PENDING',
      controls.pending
    ),
  ];
}
