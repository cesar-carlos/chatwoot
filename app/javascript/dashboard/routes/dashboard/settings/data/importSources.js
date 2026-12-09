export const IMPORT_SOURCES = [
  // FORK: Data7 shares the CSV transport.
  { value: 'data7', label: 'Data7', iconClass: 'i-lucide-file-spreadsheet' },
  {
    value: 'csv',
    label: 'CSV',
    iconClass: 'i-lucide-file-text',
  },
  {
    value: 'intercom',
    label: 'Intercom',
    icon: '/dashboard/images/integrations/intercom.png',
  },
  {
    value: 'freshdesk',
    label: 'Freshdesk',
    iconClass: 'i-lucide-life-buoy',
    requiresDomain: true,
  },
];

export const importSourceConfigFor = provider =>
  IMPORT_SOURCES.find(source => source.value === provider);

const DEFAULT_IMPORT_SOURCE = {
  value: 'file',
  label: 'File import',
  iconClass: 'i-lucide-file-text',
};

export const importSourceFor = dataImport =>
  importSourceConfigFor(
    dataImport?.file_format === 'data7' ? 'data7' : dataImport?.source_provider
  ) || DEFAULT_IMPORT_SOURCE;
