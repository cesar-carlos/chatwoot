import { afterEach, describe, expect, it, vi } from 'vitest';
import { loadWavoipSdk } from '../wavoipSdkPort';

describe('published Wavoip SDK contract', () => {
  afterEach(() => vi.unstubAllGlobals());
  it('loads the installed SDK and exposes the integration entry points without connecting', async () => {
    class BrowserURL extends URL {
      static createObjectURL() {
        return 'blob:mock-worklet';
      }
    }
    vi.stubGlobal('URL', BrowserURL);
    const Wavoip = await loadWavoipSdk();
    [
      'startCall',
      'getDevices',
      'removeDevices',
      'getMultimediaDevices',
      'on',
    ].forEach(method => {
      expect(Wavoip.prototype[method]).toBeTypeOf('function');
    });
    expect(await loadWavoipSdk()).toBe(Wavoip);
  });
});
