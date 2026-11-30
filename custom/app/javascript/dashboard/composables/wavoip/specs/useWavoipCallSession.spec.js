import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createPinia, setActivePinia } from 'pinia';
import { useCallsStore } from 'dashboard/stores/calls';
import { useWavoipCallSession } from '../useWavoipCallSession';
import {
  clearRingingOutgoingCall,
  setRingingOutgoingCall,
} from '../useWavoipActiveCall';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('customDashboard/composables/wavoip/useWavoipConnection', () => ({
  useWavoipConnection: () => ({}),
}));
vi.mock('customDashboard/composables/wavoip/useWavoipOutboundCall', () => ({
  useWavoipOutboundCall: () => ({}),
}));

describe('useWavoipCallSession cancellation', () => {
  beforeEach(() => {
    setActivePinia(createPinia());
    clearRingingOutgoingCall();
  });

  it.each(['ACK_TIMEOUT', 'IS_NOT_OFFER'])(
    'retains the call card for %s',
    async err => {
      const store = useCallsStore();
      store.addCall({ callSid: 'ring', provider: 'wavoip', inboxId: 7 });
      setRingingOutgoingCall(
        { cancel: vi.fn().mockResolvedValue({ err }) },
        { providerCallId: 'ring', inboxId: 7 }
      );
      const session = useWavoipCallSession();
      expect(await session.endActiveCall('ring')).toBe(false);
      expect(store.calls.some(call => call.callSid === 'ring')).toBe(true);
    }
  );
});
