import assert from 'node:assert/strict';
import test from 'node:test';
import { loadTheme, saveTheme } from '../src/storage.js';

const values = new Map();

Object.defineProperty(globalThis, 'localStorage', {
  configurable: true,
  value: {
    getItem: (key) => values.get(key) ?? null,
    setItem: (key, value) => values.set(key, String(value)),
    removeItem: (key) => values.delete(key),
  },
});

test('dark teal is the default while saved theme preferences are preserved', () => {
  assert.equal(loadTheme(), 'dark');

  saveTheme('light');
  assert.equal(loadTheme(), 'light');
});
