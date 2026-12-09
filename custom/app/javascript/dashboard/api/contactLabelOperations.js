/* global axios */
// Capture the account explicitly; pending requests must never follow navigation.
const base = accountId =>
  `/api/v1/accounts/${accountId}/contact_label_operations`;
export default {
  list: accountId => axios.get(base(accountId)),
  show: (accountId, id) => axios.get(`${base(accountId)}/${id}`),
  create: (accountId, data) => axios.post(base(accountId), data),
  confirm: (accountId, id) => axios.post(`${base(accountId)}/${id}/confirm`),
  resume: (accountId, id) => axios.post(`${base(accountId)}/${id}/resume`),
};
