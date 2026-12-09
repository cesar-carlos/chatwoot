import { ref, effectScope, nextTick } from 'vue';
import { flushPromises } from '@vue/test-utils';
import { useContactLabelEditor } from '../useContactLabelEditor';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';

vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

describe('contact label editor', () => {
  let scope;
  let dispatch;
  const contactId = ref(1);
  const setup = () => scope.run(() => useContactLabelEditor(contactId));
  beforeEach(() => {
    scope = effectScope();
    contactId.value = 1;
    dispatch = vi.fn().mockResolvedValue(undefined);
    useStore.mockReturnValue({ dispatch });
  });
  afterEach(() => scope.stop());

  it('loads the prop ID and shows failed loading with retry', async () => {
    dispatch.mockRejectedValueOnce(new Error('offline'));
    const editor = setup();
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('contactLabels/get', 1);
    expect(useAlert).toHaveBeenCalledWith('LABEL_EDIT.LOAD_ERROR');
    expect(editor.loadFailed.value).toBe(true);
    await editor.change('vip', false);
    expect(dispatch).toHaveBeenCalledTimes(1);
    await editor.load();
    expect(editor.loadFailed.value).toBe(false);
  });

  it('sends only the intended change and reports save failures', async () => {
    const editor = setup();
    await flushPromises();
    dispatch.mockRejectedValueOnce(new Error('offline'));
    await editor.change('vip', false);
    expect(dispatch).toHaveBeenLastCalledWith('contactLabels/update', {
      contactId: 1,
      labelChanges: { add: ['vip'], remove: [] },
    });
    expect(useAlert).toHaveBeenCalledWith('LABEL_EDIT.SAVE_ERROR');
    expect(editor.busy.value).toBe(false);
  });

  it('blocks repeated clicks until the first edit finishes', async () => {
    const editor = setup();
    await flushPromises();
    let finish;
    dispatch.mockReturnValueOnce(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    const update = editor.change('vip', true);
    await editor.change('other', false);
    expect(dispatch).toHaveBeenCalledTimes(2);
    finish();
    await update;
    expect(editor.busy.value).toBe(false);
  });

  it('ignores a previous contact failure after switching contacts', async () => {
    let fail;
    dispatch.mockReturnValueOnce(
      new Promise((_, reject) => {
        fail = reject;
      })
    );
    const editor = setup();
    contactId.value = 2;
    await nextTick();
    await flushPromises();
    fail(new Error('offline'));
    await flushPromises();
    expect(editor.loadFailed.value).toBe(false);
    expect(useAlert).not.toHaveBeenCalled();
  });
});
