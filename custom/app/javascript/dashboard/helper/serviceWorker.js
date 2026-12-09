import { PUSH_OPERATION_TIMEOUT_MS } from './pushSession';

export const waitForActiveWorker = async registrationRequest => {
  const workers = new Set();
  let registration;
  let check;
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(
      () =>
        reject(
          Object.assign(new Error('Service worker activation timed out'), {
            code: 'PUSH_WORKER_TIMEOUT',
          })
        ),
      PUSH_OPERATION_TIMEOUT_MS
    );
  });
  try {
    registration = await Promise.race([registrationRequest, timeout]);
    if (registration.active?.state === 'activated') return registration;

    const activation = new Promise(resolve => {
      check = () => {
        if (registration.active?.state === 'activated') {
          resolve(registration);
          return;
        }
        [registration.installing, registration.waiting, registration.active]
          .filter(Boolean)
          .forEach(worker => {
            if (!workers.has(worker)) {
              workers.add(worker);
              worker.addEventListener('statechange', check);
            }
          });
      };
      registration.addEventListener?.('updatefound', check);
      check();
    });
    return await Promise.race([activation, timeout]);
  } finally {
    clearTimeout(timer);
    if (check) registration.removeEventListener?.('updatefound', check);
    workers.forEach(worker => worker.removeEventListener('statechange', check));
  }
};
