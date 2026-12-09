import axios from 'axios';
import ConversationAPI from 'dashboard/api/conversations';
import { flushPromises } from '@vue/test-utils';
import { actions, mutations } from 'dashboard/store/modules/conversationLabels';

vi.mock('axios');
global.axios = axios;

describe('incremental conversation labels', () => {
  let state;
  let commit;
  beforeEach(() => {
    state = { records: { 1: ['original'] }, uiFlags: {} };
    commit = (type, value) => mutations[type](state, value);
  });

  it('queues two intents without replacing a remote addition', async () => {
    let finish;
    axios.post.mockReturnValueOnce(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    axios.post.mockResolvedValueOnce({
      data: { payload: ['original', 'remote', 'first', 'second'] },
    });
    const first = actions.update(
      { state, commit },
      { conversationId: 1, labels: ['original', 'first'] }
    );
    const second = actions.update(
      { state, commit },
      { conversationId: 1, labels: ['original', 'first', 'second'] }
    );
    await flushPromises();
    expect(axios.post).toHaveBeenCalledTimes(1);
    expect(axios.post.mock.calls[0][1]).toEqual({
      label_changes: { add: ['first'], remove: [] },
    });
    finish({ data: { payload: ['original', 'remote', 'first'] } });
    await Promise.all([first, second]);
    expect(axios.post.mock.calls[1][1]).toEqual({
      label_changes: { add: ['second'], remove: [] },
    });
    expect(state.records[1]).toEqual(['original', 'remote', 'first', 'second']);
  });

  it('reports an earlier failed edit without silently replaying it', async () => {
    const error = new Error('offline');
    axios.post.mockRejectedValueOnce(error);
    axios.post.mockResolvedValueOnce({
      data: { payload: ['original', 'second'] },
    });
    const first = actions.update(
      { state, commit },
      { conversationId: 1, labels: ['original', 'first'] }
    );
    const rejected = expect(first).rejects.toThrow('offline');
    const second = actions.update(
      { state, commit },
      { conversationId: 1, labels: ['original', 'first', 'second'] }
    );
    await Promise.all([rejected, second]);
    expect(axios.post.mock.calls[1][1]).toEqual({
      label_changes: { add: ['second'], remove: [] },
    });
    expect(state.records[1]).toEqual(['original', 'second']);
  });
  it('does not send a queued edit to a different account', async () => {
    let url = '/api/v1/accounts/1/conversations';
    const getter = vi
      .spyOn(ConversationAPI, 'url', 'get')
      .mockImplementation(() => url);
    let finish;
    axios.post.mockReturnValueOnce(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    const first = actions.update(
      { state, commit },
      { conversationId: 1, labels: ['original', 'first'] }
    );
    const second = actions.update(
      { state, commit },
      { conversationId: 1, labels: ['original', 'first', 'second'] }
    );
    await flushPromises();
    url = '/api/v1/accounts/2/conversations';
    state.records[1] = ['other-account'];
    finish({ data: { payload: ['original', 'first'] } });
    await Promise.all([first, second]);
    expect(axios.post).toHaveBeenCalledTimes(1);
    expect(state.records[1]).toEqual(['other-account']);
    getter.mockRestore();
  });
});
