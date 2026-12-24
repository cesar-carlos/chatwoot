import { formatStripeAmount } from '../stripeHelper';
// FORK: assert exact values and precision across runner locales.
import { expectedCurrency } from './fixtures/stripeAmounts';

describe('formatStripeAmount', () => {
  it('preserves fractional minor units for subscription prices', () => {
    expect(formatStripeAmount('0.05', 'USD', { preservePrecision: true })).toBe(
      expectedCurrency(0.0005, 'USD', 4)
    );
    expect(
      formatStripeAmount('0.000000000001', 'USD', { preservePrecision: true })
    ).toBe(expectedCurrency(0.00000000000001, 'USD', 14));
  });

  it('keeps standard invoice precision and trims insignificant price zeros', () => {
    const expected = expectedCurrency(10, 'USD', 2);
    expect(formatStripeAmount(1000, 'USD')).toBe(expected);
    expect(
      formatStripeAmount('1000.00', 'USD', { preservePrecision: true })
    ).toBe(expected);
  });

  it('uses two-decimal API units for UGX', () => {
    expect(formatStripeAmount(5000, 'UGX')).toBe(
      expectedCurrency(50, 'UGX', 2)
    );
  });
});
