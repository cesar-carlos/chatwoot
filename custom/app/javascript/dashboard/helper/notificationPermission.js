let pendingRequest;

export const requestNotificationPermission = () => {
  if (typeof Notification === 'undefined')
    return Promise.resolve('unsupported');
  if (Notification.permission !== 'default')
    return Promise.resolve(Notification.permission);
  if (!pendingRequest) {
    // Start inside the click, and share the prompt with other dashboard controls.
    pendingRequest = Notification.requestPermission().finally(() => {
      pendingRequest = null;
    });
  }
  return pendingRequest;
};
