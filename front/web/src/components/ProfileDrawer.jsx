import { useEffect, useState } from 'react';
import { CONCERNS, SKIN_TYPES } from '../storage.js';

export default function ProfileDrawer({
  open,
  onClose,
  profile,
  onSave,
  theme,
  onThemeChange,
  health,
  healthLoading,
  onRefreshHealth,
}) {
  const [draft, setDraft] = useState(profile);
  const [saved, setSaved] = useState(false);

  useEffect(() => {
    if (open) {
      setDraft(profile);
      setSaved(false);
    }
  }, [open, profile]);

  useEffect(() => {
    if (!open) return undefined;
    const onKey = (event) => {
      if (event.key === 'Escape') onClose();
    };
    document.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.removeEventListener('keydown', onKey);
      document.body.style.overflow = previous;
    };
  }, [open, onClose]);

  if (!open) return null;

  const reachable = health?.reachable === true;
  const unavailable = health?.reachable === false;
  const hasProfile =
    draft.skinType ||
    draft.concerns.length > 0 ||
    (draft.allergies || '').trim();

  function toggleConcern(concern) {
    setSaved(false);
    setDraft((current) => ({
      ...current,
      concerns: current.concerns.includes(concern)
        ? current.concerns.filter((item) => item !== concern)
        : [...current.concerns, concern],
    }));
  }

  function save() {
    onSave(draft);
    setSaved(true);
  }

  return (
    <div className="drawer-backdrop" onMouseDown={onClose} role="presentation">
      <aside
        className="drawer"
        role="dialog"
        aria-modal="true"
        aria-label="Profile and preferences"
        onMouseDown={(event) => event.stopPropagation()}
      >
        <header className="drawer-head">
          <div>
            <p className="eyebrow">Personalise</p>
            <h2>Profile & preferences</h2>
          </div>
          <button
            type="button"
            className="icon-btn"
            onClick={onClose}
            aria-label="Close profile"
          >
            ✕
          </button>
        </header>

        <div className="drawer-body">
          <section className="drawer-section">
            <h3>Skin profile</h3>
            <p className="muted small">
              Saved only in this browser. It helps the assistant give more
              useful general advice.
            </p>

            <label className="field">
              <span className="field-label">Skin type</span>
              <select
                value={draft.skinType}
                onChange={(event) => {
                  setSaved(false);
                  setDraft({ ...draft, skinType: event.target.value });
                }}
              >
                <option value="">Not set</option>
                {SKIN_TYPES.map((type) => (
                  <option value={type} key={type}>
                    {type}
                  </option>
                ))}
              </select>
            </label>

            <div className="field">
              <span className="field-label">Main concerns</span>
              <div className="chips">
                {CONCERNS.map((concern) => (
                  <button
                    type="button"
                    key={concern}
                    className={`chip-toggle${
                      draft.concerns.includes(concern) ? ' active' : ''
                    }`}
                    onClick={() => toggleConcern(concern)}
                    aria-pressed={draft.concerns.includes(concern)}
                  >
                    {concern}
                  </button>
                ))}
              </div>
            </div>

            <label className="field">
              <span className="field-label">Allergies or sensitivities</span>
              <textarea
                rows={2}
                value={draft.allergies}
                onChange={(event) => {
                  setSaved(false);
                  setDraft({ ...draft, allergies: event.target.value });
                }}
                placeholder="e.g. fragrance, nickel, salicylic acid"
              />
            </label>

            <label className="check">
              <input
                type="checkbox"
                checked={draft.useInChat}
                onChange={(event) => {
                  setSaved(false);
                  setDraft({ ...draft, useInChat: event.target.checked });
                }}
              />
              Use my profile in chat
            </label>

            <div className="row" style={{ marginTop: 14 }}>
              <button type="button" className="btn btn-primary" onClick={save}>
                Save profile
              </button>
              {saved && <span className="saved-note">Saved</span>}
            </div>
            {!hasProfile && (
              <p className="muted small" style={{ marginTop: 10 }}>
                A profile is optional. Scans and chats work without it.
              </p>
            )}
          </section>

          <section className="drawer-section">
            <h3>Appearance</h3>
            <div className="view-toggle" role="group" aria-label="Theme">
              <button
                type="button"
                className={theme === 'light' ? 'active' : ''}
                onClick={() => onThemeChange('light')}
              >
                Light
              </button>
              <button
                type="button"
                className={theme === 'dark' ? 'active' : ''}
                onClick={() => onThemeChange('dark')}
              >
                Dark
              </button>
            </div>
          </section>

          <section className="drawer-section">
            <div className="card-head compact">
              <div>
                <h3>Backend status</h3>
                <p className="muted small">
                  Live check of the /health endpoint.
                </p>
              </div>
              <button
                type="button"
                className="btn btn-secondary btn-sm"
                onClick={onRefreshHealth}
                disabled={healthLoading}
              >
                {healthLoading ? 'Checking...' : 'Refresh'}
              </button>
            </div>

            <div className={`health-card ${reachable ? 'ok' : ''}`}>
              <span className={`status-dot ${reachable ? 'ok' : 'idle'}`} />
              <div>
                <strong>
                  {healthLoading
                    ? 'Checking the server...'
                    : reachable
                      ? `Server ${health.status || 'ok'}`
                      : unavailable
                        ? 'Health status not confirmed'
                        : 'Status not checked'}
                </strong>
                <span className="muted small">
                  {reachable
                    ? 'The API answered the health check.'
                    : unavailable
                      ? 'A health-check timeout does not determine whether scans or chat are available.'
                      : 'Use Refresh to check the health endpoint. Scans and chat work independently.'}
                </span>
              </div>
            </div>

            {reachable && (
              <dl className="health-grid">
                <div>
                  <dt>Detector</dt>
                  <dd>{health.detector ? 'Loaded' : 'Missing'}</dd>
                </div>
                <div>
                  <dt>Severity model</dt>
                  <dd>{health.severity_model ? 'Loaded' : 'Missing'}</dd>
                </div>
                <div>
                  <dt>Knowledge base</dt>
                  <dd>{health.vector_store ? 'Loaded' : 'Missing'}</dd>
                </div>
                <div>
                  <dt>Assistant</dt>
                  <dd>
                    {health.llm_configured ? 'Ready' : 'Not configured'}
                    {health.llm_model ? ` · ${health.llm_model}` : ''}
                  </dd>
                </div>
              </dl>
            )}
          </section>

          <div className="disclaimer">
            DermaScan is a screening aid, not a medical diagnosis. For pain,
            bleeding, fast changes or any concern, see a licensed dermatologist.
          </div>
        </div>

        <footer className="drawer-foot">
          <button type="button" className="btn btn-secondary" onClick={onClose}>
            Close
          </button>
          <button type="button" className="btn btn-primary" onClick={save}>
            Save profile
          </button>
        </footer>
      </aside>
    </div>
  );
}
