const SCANS_KEY = 'derma_scans_v1';
const CHATS_KEY = 'derma_chats_v1';
const MAX_SCANS = 20;
const MAX_MESSAGES = 200;

function read(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    return raw ? JSON.parse(raw) : fallback;
  } catch {
    return fallback;
  }
}

function write(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch {
    // Storage can be full; drop the oldest scan and try again.
    if (key === SCANS_KEY && Array.isArray(value) && value.length > 1) {
      write(key, value.slice(0, value.length - 1));
    }
  }
}

export function loadScans() {
  return read(SCANS_KEY, []);
}

export function saveScan(scan) {
  const scans = [scan, ...loadScans()].slice(0, MAX_SCANS);
  write(SCANS_KEY, scans);
  return scans;
}

export function deleteScan(id) {
  const scans = loadScans().filter((scan) => scan.id !== id);
  write(SCANS_KEY, scans);
  const chats = read(CHATS_KEY, {});
  delete chats[id];
  write(CHATS_KEY, chats);
  return scans;
}

export function clearAll() {
  localStorage.removeItem(SCANS_KEY);
  localStorage.removeItem(CHATS_KEY);
}

export function loadChat(scanId) {
  const chats = read(CHATS_KEY, {});
  return chats[scanId || 'global'] || [];
}

export function saveChat(scanId, messages) {
  const chats = read(CHATS_KEY, {});
  chats[scanId || 'global'] = messages.slice(-MAX_MESSAGES);
  write(CHATS_KEY, chats);
}

export function clearChat(scanId) {
  const chats = read(CHATS_KEY, {});
  delete chats[scanId || 'global'];
  write(CHATS_KEY, chats);
}
