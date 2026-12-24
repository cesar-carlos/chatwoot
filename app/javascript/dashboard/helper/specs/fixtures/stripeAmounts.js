// FORK: localize expected major units without using Stripe's conversion logic.
export const expectedCurrency = (amount, currency, digits) =>
  amount.toLocaleString(undefined, {
    style: 'currency',
    currency,
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  });
