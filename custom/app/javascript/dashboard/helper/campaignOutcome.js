// Lifecycle completion does not imply successful delivery.
export const campaignOutcome = (status, counts) => {
  if (status !== 'completed' || !counts) return null;
  if (Number(counts.failed) > 0) return 'FAILED';
  if (Number(counts.queued) > 0) return 'PENDING';
  if (Number(counts.skipped) > 0) return 'SKIPPED';
  const sent = ['sent', 'delivered', 'read'].some(
    key => Number(counts[key]) > 0
  );
  return sent ? null : 'EMPTY';
};
