/* global axios */
export const connectionApi = accountId => {
  const url = `/api/v1/accounts/${accountId}/chatgpt_connection`;
  return {
    status: () => axios.get(url),
    connect: () => axios.post(url),
    models: () => axios.get(`${url}/models`),
    save: data => axios.patch(url, data),
    disconnect: () => axios.delete(url),
    pilot: () => axios.get(`${url}/pilot`),
    savePilot: userIds => axios.put(`${url}/pilot`, { user_ids: userIds }),
  };
};
