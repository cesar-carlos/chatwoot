import DataImportsAPI from '../dataImports';

describe('data import multipart labels', () => {
  it('serializes all label IDs independently and preserves the file', async () => {
    global.axios = { post: vi.fn().mockResolvedValue({ data: { id: 1 } }) };
    const file = new File(['name\nExample'], 'contacts.csv');
    await DataImportsAPI.createFile({
      name: 'Batch',
      file,
      contact_label_ids: [7, 8],
    });
    const form = global.axios.post.mock.calls[0][1];
    expect(form.getAll('contact_label_ids[]')).toEqual(['7', '8']);
    expect(form.get('import_file')).toBe(file);
    expect(form.has('contact_label_id')).toBe(false);
  });
});
