import Papa from 'papaparse';

const SEPARATORS = [',', ';', '\t', '|'];
export function data7Header(value) {
  const header = String(value).trim();
  return header === 'Email' ? 'EMail' : header;
}

export function csvDelimiter(content, data7 = false) {
  const known = data7
    ? ['NomeCliente', 'Celular', 'Pais', 'EMail']
    : ['name', 'email', 'identifier', 'phone_number'];
  const candidates = SEPARATORS.map(separator => {
    const { data, errors } = Papa.parse(content, {
      delimiter: separator,
      preview: 1,
      skipEmptyLines: true,
    });
    const headers = (data[0] || []).map(value =>
      data7 ? data7Header(value) : value
    );
    const score = errors.length
      ? 0
      : known.filter(value => headers.includes(value)).length;
    return { separator, headers, score };
  });
  const score = Math.max(...candidates.map(candidate => candidate.score));
  if (!score) return ',';
  const best = candidates.filter(candidate => candidate.score === score);
  if (
    new Set(best.map(candidate => JSON.stringify(candidate.headers))).size > 1
  ) {
    throw new Error('Ambiguous CSV separator');
  }
  return best[0].separator;
}
