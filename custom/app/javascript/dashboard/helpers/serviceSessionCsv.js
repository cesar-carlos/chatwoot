export const escapeServiceSessionCsvValue = value => {
  const rawValue = value == null ? '' : String(value);
  const stringValue = /^\s*[=+@-]|^[\t\r]/.test(rawValue)
    ? `'${rawValue}`
    : rawValue;
  if (/[",\r\n]/.test(stringValue)) {
    return `"${stringValue.replace(/"/g, '""')}"`;
  }
  return stringValue;
};
