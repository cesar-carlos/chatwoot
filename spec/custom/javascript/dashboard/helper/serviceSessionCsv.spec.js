import { escapeServiceSessionCsvValue } from 'customDashboard/helpers/serviceSessionCsv';

describe('service session CSV export', () => {
  it.each(['=1+1', '+123', '-1+1', '@SUM(A1)', '  =1+1', '\tformula'])(
    'neutralizes spreadsheet formulas: %s',
    value => expect(escapeServiceSessionCsvValue(value)).toBe(`'${value}`)
  );
  it('quotes separators, quotes and carriage returns', () => {
    expect(escapeServiceSessionCsvValue('Name, "Agent"')).toBe(
      '"Name, ""Agent"""'
    );
    expect(escapeServiceSessionCsvValue('one\rtwo')).toBe('"one\rtwo"');
  });
  it('preserves ordinary names, counts and empty values', () => {
    expect(escapeServiceSessionCsvValue('João')).toBe('João');
    expect(escapeServiceSessionCsvValue(5)).toBe('5');
    expect(escapeServiceSessionCsvValue(null)).toBe('');
  });
});
