import { afterEach, describe, expect, it, vi } from 'vitest';
import { requestNotificationPermission } from 'customDashboard/helper/notificationPermission';

describe('dashboard notification permission requests', () => {
  afterEach(() => vi.unstubAllGlobals());

  it.each(['granted', 'denied'])(
    'uses the current %s decision without prompting',
    async permission => {
      const requestPermission = vi.fn();
      vi.stubGlobal('Notification', { permission, requestPermission });
      expect(await requestNotificationPermission()).toBe(permission);
      expect(requestPermission).not.toHaveBeenCalled();
    }
  );

  it('shares one prompt across controls and supports a new click after dismissal', async () => {
    let finish;
    const requestPermission = vi.fn(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    vi.stubGlobal('Notification', { permission: 'default', requestPermission });
    const first = requestNotificationPermission();
    expect(requestPermission).toHaveBeenCalledOnce();
    expect(requestNotificationPermission()).toBe(first);
    finish('default');
    expect(await first).toBe('default');
    const next = requestNotificationPermission();
    expect(requestPermission).toHaveBeenCalledTimes(2);
    finish('granted');
    expect(await next).toBe('granted');
  });
});
