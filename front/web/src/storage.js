const SCANS_KEY = 'derma_scans_v1';
const CHATS_KEY = 'derma_chats_v1';
const PROFILE_KEY = 'derma_profile_v1';
const THEME_KEY = 'derma_theme_v1';
const MAX_SCANS = 20;
const MAX_MESSAGES = 200;

export const DEFAULT_PROFILE = {
  skinType: '',
  concerns: [],
  allergies: '',
  useInChat: true,
};

const SKIN_TYPES = ['Oily', 'Dry', 'Combination', 'Sensitive', 'Normal'];
const CONCERNS = [
  'Acne',
  'Dark spots',
  'Dryness',
  'Oiliness',
  'Redness',
  'Sensitivity',
  'Wrinkles',
  'Eczema',
];

export { SKIN_TYPES, CONCERNS };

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

// ---------------------------------------------------------------
// Scans
// ---------------------------------------------------------------
export function loadScans() {
  const scans = read(SCANS_KEY, []);
  return Array.isArray(scans) ? scans : [];
}

export function saveScan(scan) {
  const scans = [scan, ...loadScans()].slice(0, MAX_SCANS);
  write(SCANS_KEY, scans);
  return scans;
}

export function updateScanNotes(id, notes) {
  const scans = loadScans().map((scan) =>
    scan.id === id ? { ...scan, notes: String(notes || '').trim() } : scan,
  );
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

// ---------------------------------------------------------------
// Chat
// ---------------------------------------------------------------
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

// ---------------------------------------------------------------
// Profile
// ---------------------------------------------------------------
export function loadProfile() {
  const profile = read(PROFILE_KEY, DEFAULT_PROFILE);
  if (!profile || typeof profile !== 'object') return { ...DEFAULT_PROFILE };
  return {
    skinType: SKIN_TYPES.includes(profile.skinType) ? profile.skinType : '',
    concerns: Array.isArray(profile.concerns)
      ? profile.concerns.filter((item) => CONCERNS.includes(item))
      : [],
    allergies:
      typeof profile.allergies === 'string' ? profile.allergies : '',
    useInChat: profile.useInChat !== false,
  };
}

export function saveProfile(profile) {
  const clean = {
    skinType: SKIN_TYPES.includes(profile.skinType) ? profile.skinType : '',
    concerns: Array.isArray(profile.concerns)
      ? profile.concerns.filter((item) => CONCERNS.includes(item))
      : [],
    allergies: String(profile.allergies || '').trim(),
    useInChat: profile.useInChat !== false,
  };
  write(PROFILE_KEY, clean);
  return clean;
}

// ---------------------------------------------------------------
// Theme
// ---------------------------------------------------------------
export function loadTheme() {
  try {
    const saved = localStorage.getItem(THEME_KEY);
    if (saved === 'light' || saved === 'dark') return saved;
  } catch {
    // Fall back to the device setting.
  }
  return window.matchMedia?.('(prefers-color-scheme: dark)').matches
    ? 'dark'
    : 'light';
}

export function saveTheme(theme) {
  try {
    localStorage.setItem(THEME_KEY, theme);
  } catch {
    // Theme still applies for this session.
  }
}
