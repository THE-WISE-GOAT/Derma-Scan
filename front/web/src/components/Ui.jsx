import { useEffect } from 'react';
import { tierLabel } from '../format.js';

export const ANALYZE_STEPS = [
  'Uploading image',
  'Running skin detection',
  'Scoring severity',
  'Generating care plan',
];

export function Vitals({ score, tier }) {
  const value = Math.max(0, Math.min(100, Number(score) || 0));
  return (
    <div className={`vitals tier-${tier || 'low'}`}>
      <div className="gauge" style={{ '--score': value }}>
        <span>{Math.round(value)}</span>
      </div>
      <div className="vitals-copy">
        <span className="severity-tag">{tierLabel(tier)} severity</span>
        <p className="muted small">out of 100</p>
      </div>
    </div>
  );
}

export function SeverityBar({ score, tier, labels = false }) {
  const value = Math.max(0, Math.min(100, Number(score) || 0));
  return (
    <div className={`severity-bar-wrap tier-${tier || 'low'}`}>
      <div
        className="severity-bar"
        role="progressbar"
        aria-valuenow={Math.round(value)}
        aria-valuemin={0}
        aria-valuemax={100}
        aria-label="Severity score"
      >
        <span style={{ width: `${value}%` }} />
      </div>
      {labels && (
        <div className="severity-scale muted">
          <span>Low</span>
          <span>Moderate</span>
          <span>High</span>
        </div>
      )}
    </div>
  );
}

export function Pipeline({ progress, waking }) {
  const step = progress?.step ?? 0;
  const pct = progress?.pct ?? 0;

  return (
    <section className="pipeline" aria-live="polite">
      <div className="pipeline-head">
        <strong>
          {waking
            ? 'Waking the backend'
            : ANALYZE_STEPS[Math.min(step, ANALYZE_STEPS.length - 1)]}
        </strong>
        <span className="muted small">{Math.round(pct)}%</span>
      </div>
      <div className="pipeline-track">
        <span style={{ width: `${pct}%` }} />
      </div>
      <ol className="steps">
        {ANALYZE_STEPS.map((label, index) => (
          <li
            key={label}
            className={
              index < step ? 'done' : index === step ? 'active' : 'pending'
            }
          >
            <span className="step-dot">{index < step ? '✓' : index + 1}</span>
            <span>{label}</span>
          </li>
        ))}
      </ol>
      {waking && (
        <p className="muted small pipeline-note">
          Free hosting sleeps when idle. The first request can take about 45
          seconds. Keep this page open.
        </p>
      )}
      {!waking && step >= 2 && (
        <p className="muted small pipeline-note">
          The model is reading the photo and writing your care plan.
        </p>
      )}
    </section>
  );
}

export function Modal({ title, subtitle, onClose, children, footer, wide }) {
  useEffect(() => {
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
  }, [onClose]);

  return (
    <div className="modal-backdrop" onMouseDown={onClose} role="presentation">
      <div
        className={`modal${wide ? ' modal-wide' : ''}`}
        role="dialog"
        aria-modal="true"
        aria-label={title}
        onMouseDown={(event) => event.stopPropagation()}
      >
        <header className="modal-head">
          <div>
            <h2>{title}</h2>
            {subtitle && <p className="muted small">{subtitle}</p>}
          </div>
          <button
            type="button"
            className="icon-btn"
            onClick={onClose}
            aria-label="Close"
          >
            ✕
          </button>
        </header>
        <div className="modal-body">{children}</div>
        {footer && <footer className="modal-foot">{footer}</footer>}
      </div>
    </div>
  );
}
