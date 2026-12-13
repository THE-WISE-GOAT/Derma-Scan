import { prettyLabel, tierLabel } from '../format.js';
import { SeverityBar, Vitals } from './Ui.jsx';

const DEFAULT_DISCLAIMER =
  'This is an automated screening tool, not a medical diagnosis. ' +
  'Results can be wrong. Always consult a licensed dermatologist for ' +
  'medical advice, diagnosis or treatment.';

export default function ScanResult({
  scan,
  imageUrl,
  showAnnotated,
  onToggleAnnotated,
  onNewScan,
  onDiscuss,
}) {
  const conditions = Array.isArray(scan.conditions) ? scan.conditions : [];
  const detections = Array.isArray(scan.detections) ? scan.detections : [];
  const recommendations = scan.recommendations || {};
  const hasAnnotated = Boolean(scan.annotatedImage);

  return (
    <section className="result">
      <div className="card-head">
        <div>
          <p className="eyebrow">Screening result</p>
          <h2>Your result</h2>
        </div>
        <button type="button" className="btn btn-ghost" onClick={onNewScan}>
          New scan
        </button>
      </div>

      <article className="card photo-card">
        <div className="card-head compact">
          <strong>Photo</strong>
          {(imageUrl || hasAnnotated) && (
            <div className="toggle" role="group" aria-label="Photo view">
              <button
                type="button"
                className={showAnnotated && hasAnnotated ? 'active' : ''}
                onClick={() => onToggleAnnotated(true)}
                disabled={!hasAnnotated}
              >
                AI view
              </button>
              <button
                type="button"
                className={!showAnnotated || !hasAnnotated ? 'active' : ''}
                onClick={() => onToggleAnnotated(false)}
                disabled={!imageUrl}
              >
                Original
              </button>
            </div>
          )}
        </div>
        <div className="preview">
          {showAnnotated && hasAnnotated ? (
            <img
              src={`data:${scan.annotatedMime || 'image/webp'};base64,${
                scan.annotatedImage
              }`}
              alt="Skin photo with marked areas"
            />
          ) : imageUrl ? (
            <img src={imageUrl} alt="Original skin photo" />
          ) : hasAnnotated ? (
            <img
              src={`data:${scan.annotatedMime || 'image/webp'};base64,${
                scan.annotatedImage
              }`}
              alt="Skin photo with marked areas"
            />
          ) : (
            <div className="empty">
              <div className="empty-icon">🖼️</div>
              <p>Image not available</p>
            </div>
          )}
        </div>
      </article>

      <article className="card">
        <Vitals score={scan.severity} tier={scan.tier} />
        <div className="result-condition">
          {prettyLabel(conditions.join(', ')) || 'No visible issues'}
        </div>
        {scan.isUncertain && <span className="chip warn">Low confidence</span>}
        <div style={{ marginTop: 14 }}>
          <SeverityBar
            score={scan.severity}
            tier={scan.tier}
            labels
          />
        </div>
      </article>

      {detections.length > 0 && (
        <article className="card">
          <h3>Detected conditions</h3>
          <div className="badges">
            {detections.map((detection, index) => (
              <span
                className="chip"
                key={`${detection.label}-${index}`}
              >
                {prettyLabel(detection.label)}
                <span className="pct">
                  {Math.round((detection.confidence || 0) * 100)}%
                </span>
              </span>
            ))}
          </div>
        </article>
      )}

      {scan.isUncertain && (
        <div className="notice notice-warn">
          <div>
            <strong>Low confidence result</strong>
            The model is not sure about this photo. Use bright, even light and a
            close-up of the skin. A dermatologist can give a reliable answer.
          </div>
        </div>
      )}

      {recommendations.summary && (
        <article className="card">
          <h3>What this means</h3>
          <p className="card-text">{recommendations.summary}</p>
        </article>
      )}

      {Array.isArray(recommendations.routine) &&
        recommendations.routine.length > 0 && (
          <article className="card">
            <h3>Daily routine</h3>
            <div style={{ marginTop: 8 }}>
              {recommendations.routine.map((step, index) => (
                <div className="routine-step" key={index}>
                  <div className="step-num">{index + 1}</div>
                  <div>{step}</div>
                </div>
              ))}
            </div>
          </article>
        )}

      {Array.isArray(recommendations.ingredients) &&
        recommendations.ingredients.length > 0 && (
          <article className="card">
            <h3>Ingredients to look for</h3>
            <div className="badges">
              {recommendations.ingredients.map((item, index) => (
                <span className="ingredient" key={index}>
                  {item}
                </span>
              ))}
            </div>
          </article>
        )}

      {recommendations.see_dermatologist && (
        <div className="derma-card">
          <strong>When to see a dermatologist</strong>
          {recommendations.see_dermatologist}
        </div>
      )}

      <div className="result-actions">
        <button type="button" className="btn btn-primary" onClick={onDiscuss}>
          Discuss in Chat
        </button>
        <span className={`severity-tag tier-${scan.tier || 'low'}`}>
          {tierLabel(scan.tier)} severity
        </span>
      </div>

      <div className="disclaimer">{scan.disclaimer || DEFAULT_DISCLAIMER}</div>
    </section>
  );
}
