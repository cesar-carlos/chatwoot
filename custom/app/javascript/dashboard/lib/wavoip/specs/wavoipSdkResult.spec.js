import { describe, expect, it, vi } from 'vitest';
import {
  formatWavoipPeerRejectError,
  formatWavoipStartCallError,
  unwrapWavoipSdkResult,
} from '../wavoipSdkResult';

describe('wavoipSdkResult', () => {
  it('unwraps { call, err } shape', () => {
    const call = { id: 'c1', end: vi.fn() };
    expect(unwrapWavoipSdkResult({ call, err: null })).toEqual({
      call,
      err: null,
    });
  });

  it('unwraps legacy direct call object', () => {
    const call = { id: 'c2', mute: vi.fn() };
    expect(unwrapWavoipSdkResult(call)).toEqual({ call, err: null });
  });

  it('unwraps pairingCode result shape', () => {
    expect(
      unwrapWavoipSdkResult(
        { pairingCode: '1234-5678', err: null },
        'pairingCode'
      )
    ).toEqual({
      pairingCode: '1234-5678',
      err: null,
    });
  });

  it('formats device-specific startCall errors', () => {
    const t = vi.fn((key, params) => `${key}:${params?.detail || ''}`);
    const message = formatWavoipStartCallError(
      { devices: [{ token: 'tok', reason: 'offline' }] },
      t
    );
    expect(message).toContain('offline');
    expect(t).toHaveBeenCalledWith(
      'CONVERSATION.WAVOIP_CALL.START_CALL_DEVICE_FAILED',
      { detail: 'offline' }
    );
  });

  it('maps SIMULTANEOUS_LIMIT to friendly CHANNELS_FULL copy', () => {
    const t = vi.fn(key => key);
    expect(
      formatWavoipStartCallError(
        { devices: [{ token: 'tok', reason: 'SIMULTANEOUS_LIMIT' }] },
        t
      )
    ).toBe('CONVERSATION.WAVOIP_CALL.CHANNELS_FULL');
    expect(t).toHaveBeenCalledWith('CONVERSATION.WAVOIP_CALL.CHANNELS_FULL');
  });

  it('maps Meta permission denial in peerReject to OUTBOUND_PERMISSION_DENIED', () => {
    const t = vi.fn(key => key);
    expect(
      formatWavoipPeerRejectError('Error 138006 permission denied', t)
    ).toBe('CONVERSATION.WAVOIP_CALL.OUTBOUND_PERMISSION_DENIED');
  });

  it('maps generic peerReject to PEER_REJECTED', () => {
    const t = vi.fn(key => key);
    expect(formatWavoipPeerRejectError({ message: 'busy' }, t)).toBe(
      'CONVERSATION.WAVOIP_CALL.PEER_REJECTED'
    );
  });
  it('never displays a device token when the reason is absent', () => {
    const t = vi.fn(key => key);
    expect(
      formatWavoipStartCallError({ devices: [{ token: 'secret-token' }] }, t)
    ).toBe('CONVERSATION.WAVOIP_CALL.DEVICE_NOT_READY');
    expect(JSON.stringify(t.mock.calls)).not.toContain('secret-token');
  });

  it.each(['NOT_PRIMARY_CALL_APP', 'INTEGRATION_FORBIDDEN'])(
    'translates the SDK 2.8 rejection %s',
    code => {
      expect(formatWavoipPeerRejectError(code, key => key)).toBe(
        `CONVERSATION.WAVOIP_CALL.${code}`
      );
    }
  );
});
