/* global axios */
import { effectScope, ref, nextTick } from 'vue';
import { flushPromises } from '@vue/test-utils';
import { useMediaLibrary } from '../useMediaLibrary';
import { copyTextToClipboard } from 'shared/helpers/clipboard';

vi.mock('shared/helpers/clipboard', () => ({ copyTextToClipboard: vi.fn() }));

describe('media library requests', () => {
  let scope;
  let api;
  let account;
  let format;
  beforeEach(() => {
    vi.stubGlobal('axios', {
      get: vi.fn().mockResolvedValue({ data: { items: [], total: 0 } }),
      post: vi.fn(),
      delete: vi.fn(),
    });
    account = ref('1');
    format = ref('IMAGE');
    scope = effectScope();
    api = scope.run(() => useMediaLibrary(account, format));
  });
  afterEach(() => {
    scope.stop();
    vi.unstubAllGlobals();
  });

  it('uses the current account, filter, search and pagination', async () => {
    await flushPromises();
    expect(axios.get).toHaveBeenCalledWith(
      '/api/v1/accounts/1/media_library_items',
      expect.objectContaining({
        params: { page: 1, query: '', format_filter: 'IMAGE' },
      })
    );
    api.query.value = 'offer';
    await api.search();
    await api.navigate(1);
    expect(axios.get.mock.lastCall[1].params).toEqual({
      page: 2,
      query: 'offer',
      format_filter: 'IMAGE',
    });
  });

  it('ignores stale results and clears visible files when switching accounts', async () => {
    await flushPromises();
    let resolve;
    axios.get.mockImplementationOnce(
      () =>
        new Promise(done => {
          resolve = done;
        })
    );
    const old = api.load();
    const signal = axios.get.mock.lastCall[1].signal;
    account.value = '2';
    await nextTick();
    expect(signal.aborted).toBe(true);
    resolve({ data: { items: [{ id: 'private-to-old-account' }], total: 1 } });
    await old;
    await flushPromises();
    expect(api.items.value).toEqual([]);
    expect(axios.get.mock.lastCall[0]).toContain('/accounts/2/');
  });

  it('uploads multipart files and reloads the first page', async () => {
    await flushPromises();
    const file = new File(['content'], 'offer.pdf', {
      type: 'application/pdf',
    });
    await api.upload(file);
    expect(axios.post.mock.lastCall[1].get('file')).toBe(file);
    expect(axios.post.mock.lastCall[1].get('format_filter')).toBe('IMAGE');
    expect(api.page.value).toBe(1);
    expect(api.saving.value).toBe(false);
  });

  it('clears the search after upload so the new file is visible', async () => {
    await flushPromises();
    api.query.value = 'old-file';
    await api.upload(new File(['content'], 'new-file.pdf'));
    expect(axios.get.mock.lastCall[1].params.query).toBe('');
  });

  it('does not show stale totals after a failed list request', async () => {
    await flushPromises();
    axios.get.mockResolvedValueOnce({ data: { items: [], total: 51 } });
    await api.load();
    axios.get.mockRejectedValueOnce(new Error('offline'));
    await api.search();
    expect(api.total.value).toBe(0);
  });

  it('shows errors on failed upload and supports retry', async () => {
    await flushPromises();
    axios.post.mockRejectedValueOnce(new Error('422'));
    await api.upload(new File(['invalid'], 'bad.svg'));
    expect(api.notice.value).toBe('SAVE_ERROR');
    expect(api.saving.value).toBe(false);
    await api.upload(new File(['pdf'], 'good.pdf'));
    expect(api.notice.value).toBe('');
  });

  it('removes files only through the account scoped endpoint', async () => {
    await flushPromises();
    await api.remove({ id: 23 });
    expect(axios.delete).toHaveBeenCalledWith(
      '/api/v1/accounts/1/media_library_items/23',
      expect.objectContaining({ signal: expect.any(AbortSignal) })
    );
  });

  it('copies the public URL and reports clipboard errors', async () => {
    await flushPromises();
    await api.copy({
      public_url: 'https://example.test/public/media/token/file.pdf',
    });
    expect(copyTextToClipboard).toHaveBeenCalledWith(
      'https://example.test/public/media/token/file.pdf'
    );
    expect(api.notice.value).toBe('COPIED');
    copyTextToClipboard.mockRejectedValueOnce(new Error('denied'));
    await api.copy({ public_url: 'url' });
    expect(api.notice.value).toBe('COPY_ERROR');
  });

  it('reports list failures and cancels pending reads on disposal', async () => {
    await flushPromises();
    axios.get.mockRejectedValueOnce(new Error('offline'));
    await api.load();
    expect(api.notice.value).toBe('LOAD_ERROR');
    const signal = axios.get.mock.lastCall[1].signal;
    scope.stop();
    expect(signal.aborted).toBe(true);
  });
});
