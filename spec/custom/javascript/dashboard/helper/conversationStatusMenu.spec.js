import { conversationStatusMenu } from 'customDashboard/helper/conversationStatusMenu';

describe('conversationStatusMenu', () => {
  const controls = {
    resolve: vi.fn(),
    open: vi.fn(),
    snooze: vi.fn(),
    pending: vi.fn(),
  };
  const items = status => conversationStatusMenu(key => key, status, controls);

  it.each([
    ['open', 'resolve', 'resolve'],
    ['resolved', 'reopen', 'open'],
  ])('uses the existing actions for a %s thread', (status, action, handler) => {
    const menu = items(status);
    expect(menu.map(item => item.action)).toEqual([
      action,
      'snooze',
      'pending',
    ]);
    menu[0].run();
    expect(controls[handler]).toHaveBeenCalledOnce();
    expect(menu[1].run).toBe(controls.snooze);
    expect(menu[2].run).toBe(controls.pending);
  });

  it.each(['snoozed', 'pending'])('only offers open for %s', status => {
    expect(items(status)).toMatchObject([
      { action: 'open', run: controls.open },
    ]);
  });

  it('disables status changes during a pending request', () => {
    const menu = conversationStatusMenu(key => key, 'open', {
      ...controls,
      loading: true,
    });
    expect(menu.every(item => item.disabled)).toBe(true);
  });
});
