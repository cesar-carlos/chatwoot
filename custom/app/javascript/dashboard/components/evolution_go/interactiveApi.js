/* global axios */
const base = (accountId, conversationId) =>
  `/api/v1/accounts/${accountId}/conversations/${conversationId}`;

export function uploadInteractiveMedia(accountId, conversationId, file) {
  const form = new FormData();
  form.append('file', file);
  return axios.post(
    `${base(accountId, conversationId)}/evolution_go_media`,
    form
  );
}

export function getPollResults(accountId, conversationId, messageId) {
  return axios.get(
    `${base(accountId, conversationId)}/evolution_go_polls/${messageId}`
  );
}
