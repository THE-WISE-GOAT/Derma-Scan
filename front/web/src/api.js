const rawBase = import.meta.env.VITE_API_BASE || '';
export const API_BASE = rawBase.replace(/\/+$/, '');

const HEALTH_SLOW_MS = 3000;
const REQUEST_TIMEOUT_MS = 90000;
const HEALTH_TIMEOUT_MS = 45000;

let wakingUp = false;
let wakeupListeners = [];

export function isWakingUp() {
  return wakingUp;
}

export function onWakeupChange(listener) {
  wakeupListeners = [...wakeupListeners, listener];
  return () => {
    wakeupListeners = wakeupListeners.filter((item) => item !== listener);
  };
}

function setWakingUp(value) {
  wakingUp = value;
  wakeupListeners.forEach((listener) => listener(value));
}

function buildUrl(path) {
  return `${API_BASE}${path.startsWith('/') ? path : `/${path}`}`;
}

async function request(path, options = {}) {
  const controller = new AbortController();
  const timeoutMs = options.timeoutMs ?? REQUEST_TIMEOUT_MS;
  const timer = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const res = await fetch(buildUrl(path), {
      ...options,
      signal: controller.signal,
    });
    if (!res.ok) {
      let message = `Request failed (${res.status})`;
      try {
        const body = await res.json();
        if (body && body.detail) message = body.detail;
        else if (body && body.message) message = body.message;
      } catch {
        // Keep the default message.
      }
      throw new Error(message);
    }
    return res;
  } catch (error) {
    if (error && error.name === 'AbortError') {
      throw new Error('Server took too long to respond. Please try again.');
    }
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

export async function fetchHealth() {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), HEALTH_TIMEOUT_MS);
  try {
    const res = await fetch(buildUrl('/health'), {
      method: 'GET',
      cache: 'no-store',
      signal: controller.signal,
    });
    if (!res.ok) return { reachable: false };
    const data = await res.json();
    return { reachable: true, ...data };
  } catch {
    return { reachable: false };
  } finally {
    clearTimeout(timer);
  }
}

export async function checkHealth() {
  let slowTimer = null;
  if (!wakingUp) {
    slowTimer = setTimeout(() => setWakingUp(true), HEALTH_SLOW_MS);
  }
  try {
    const health = await fetchHealth();
    if (slowTimer) clearTimeout(slowTimer);
    setWakingUp(false);
    return health.reachable;
  } catch {
    if (slowTimer) clearTimeout(slowTimer);
    return false;
  }
}

async function waitForServer(onStatus) {
  const ok = await checkHealth();
  if (ok) {
    if (onStatus) onStatus('ready');
    return true;
  }
  // One retry after a short pause; give the host time to wake.
  await new Promise((resolve) => setTimeout(resolve, 2000));
  const retryOk = await checkHealth();
  if (retryOk) {
    if (onStatus) onStatus('ready');
    return true;
  }
  if (onStatus) onStatus('slow');
  return false;
}

export async function analyzeImage(file, userQuery, onStatus) {
  if (!file) throw new Error('Please select a photo first.');

  await waitForServer(onStatus);

  const form = new FormData();
  form.append('image', file);
  form.append('user_query', userQuery || 'How can I treat this skin condition?');

  const res = await request('/analyze', {
    method: 'POST',
    body: form,
  });
  return res.json();
}

export async function sendChat(messages) {
  const res = await request('/chat', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ messages }),
  });
  return res.json();
}
