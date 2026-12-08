import { campaignOutcome } from '../campaignOutcome';

describe('campaign delivery outcome', () => {
  it.each([
    ['active', { failed: 2 }, null],
    ['processing', { failed: 2 }, null],
    ['completed', null, null],
    ['completed', { failed: 2 }, 'FAILED'],
    ['completed', { failed: 1, delivered: 1 }, 'FAILED'],
    ['completed', { queued: 1 }, 'PENDING'],
    ['completed', { skipped: 2 }, 'SKIPPED'],
    ['completed', {}, 'EMPTY'],
    ['completed', { sent: 1 }, null],
    ['completed', { read: 1 }, null],
    ['completed', { delivered: 1 }, null],
  ])('%s with %j yields %s', (status, counts, expected) => {
    expect(campaignOutcome(status, counts)).toBe(expected);
  });
});
