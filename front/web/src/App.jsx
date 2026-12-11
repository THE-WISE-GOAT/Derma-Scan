import React, { useEffect, useRef, useState } from 'react';
import ReactMarkdown from 'react-markdown';
import { analyzeImage, sendChat, checkHealth, onWakeupChange } from './api.js';
import {
  loadScans,
  saveScan,
  deleteScan,
  clearAll,
  loadChat,
  saveChat,
  clearChat,
} from './storage.js';

const DEFAULT_DISCLAIMER =
  'This is an automated screening tool, not a medical diagnosis. ' +
  'Results can be wrong. Always consult a licensed dermatologist for ' +
  'medical advice, diagnosis or treatment.';

const MONTHS = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

function formatDate(value) {
  const date = new Date(value);
  return `${MONTHS[date.getMonth()]} ${date.getDate()}, ${date.getFullYear()}`;
}

function formatTime(value) {
  const date = new Date(value);
  return `${String(date.getHours()).padStart(2, '0')}:${String(
    date.getMinutes(),
  ).padStart(2, '0')}`;
}

function relativeDay(value) {
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const day = new Date(
    new Date(value).getFullYear(),
    new Date(value).getMonth(),
    new Date(value).getDate(),
  );
  const diff = Math.round((today - day) / 86400000);
  if (diff === 0) return 'Today';
  if (diff === 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return `${diff} days ago`;
  return formatDate(value);
}

function prettyLabel(label) {
  return String(label || '')
    .replace(/[_-]/g, ' ')
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

function tierColor(tier) {
  switch (tier) {
    case 'high':
      return '#dc2626';
    case 'moderate':
      return '#d97706';
    default:
      return '#0f766e';
  }
}

function tierLabel(tier) {
  switch (tier) {
    case 'high':
      return 'High';
    case 'moderate':
      return 'Moderate';
    default:
      return 'Low';
  }
}

function toScanRecord(result) {
  return {
    id: `scan_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
    createdAt: new Date().toISOString(),
    severity: Number(result.severity_score || 0),
    tier: result.severity_tier || 'low',
    isUncertain: Boolean(result.is_uncertain),
    conditions: Array.isArray(result.detected_conditions)
      ? result.detected_conditions
      : [],
    detections: Array.isArray(result.detections) ? result.detections : [],
    recommendations: result.recommendations || {},
    disclaimer: result.disclaimer || DEFAULT_DISCLAIMER,
    annotatedImage: result.annotated_image_base64 || result.annotated_image || null,
    annotatedMime: result.annotated_image_mime || 'image/webp',
  };
}

function buildSystemPrompt(scan) {
  const lines = [
    'You are a careful skin care and dermatology assistant inside the DermaScan app.',
    'Answer only questions about skin, acne, pigmentation, rashes, scars, sun',
    'protection and skin care routines. If the question is outside this topic,',
    'politely say you can only help with skin. Use short, clear sentences and',
    'simple words. You may use short markdown lists. Do not give a medical',
    'diagnosis and do not prescribe medicine. Tell the user to see a dermatologist',
    'when the problem is serious or does not improve.',
  ];
  if (scan) {
    lines.push('');
    lines.push('Context from the user\'s latest scan on this device:');
    lines.push(`Scan date: ${formatDate(scan.createdAt)}`);
    lines.push(`Detected conditions: ${scan.conditions.join(', ') || 'none'}`);
    lines.push(
      `Severity: ${scan.severity.toFixed(1)}/100 (${tierLabel(scan.tier)})`,
    );
    lines.push(`Result uncertain: ${scan.isUncertain ? 'yes' : 'no'}`);
    if (Array.isArray(scan.detections) && scan.detections.length > 0) {
      lines.push(
        `Confidence: ${scan.detections
          .map((d) => `${prettyLabel(d.label)} ${Math.round((d.confidence || 0) * 100)}%`)
          .join(', ')}`,
      );
    }
    const rec = scan.recommendations || {};
    if (rec.summary) lines.push(`Advice given: ${rec.summary}`);
    lines.push(
      'The scan is an automated estimate, not a diagnosis. Refer to it only as context.',
    );
  }
  return lines.join(' ');
}

function Gauge({ score, tier }) {
  const color = tierColor(tier);
  const value = Math.max(0, Math.min(100, score || 0));
  return (
    <div className="gauge">
      <div
        className="gauge-ring"
        style={{
          '--score': value,
          '--gauge-color': color,
        }}
      >
        <span>{Math.round(value)}</span>
      </div>
      <div>
        <div
          style={{
            display: 'inline-block',
            padding: '4px 10px',
            borderRadius: 999,
            background: `${color}1a`,
            color,
            fontWeight: 700,
            fontSize: '0.85rem',
          }}
        >
          {tierLabel(tier)} severity
        </div>
        <p className="muted" style={{ margin: '8px 0 0', fontSize: '0.85rem' }}>
          out of 100
        </p>
      </div>
    </div>
  );
}

function App() {
  const [tab, setTab] = useState('scan');
  const [imageFile, setImageFile] = useState(null);
  const [imageUrl, setImageUrl] = useState(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(null);
  const [result, setResult] = useState(null);
  const [showAnnotated, setShowAnnotated] = useState(true);
  const [cameraOpen, setCameraOpen] = useState(false);
  const [dragActive, setDragActive] = useState(false);
  const [history, setHistory] = useState([]);
  const [activeScan, setActiveScan] = useState(null);
  const [chatMessages, setChatMessages] = useState([]);
  const [chatInput, setChatInput] = useState('');
  const [chatSending, setChatSending] = useState(false);
  const [chatError, setChatError] = useState(null);
  const [healthOk, setHealthOk] = useState(null);
  const [wakingUp, setWakingUp] = useState(false);
  const [serverStatus, setServerStatus] = useState(null);

  const videoRef = useRef(null);
  const streamRef = useRef(null);
  const fileInputRef = useRef(null);

  useEffect(() => {
    setHistory(loadScans());
    checkHealth().then(setHealthOk);
    const unsubscribe = onWakeupChange(setWakingUp);
    return unsubscribe;
  }, []);

  useEffect(() => {
    return () => {
      if (imageUrl) URL.revokeObjectURL(imageUrl);
    };
  }, [imageUrl]);

  useEffect(() => {
    if (!cameraOpen) return;
    let cancelled = false;
    (async () => {
      try {
        const stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode: 'environment' },
          audio: false,
        });
        if (cancelled) {
          stream.getTracks().forEach((t) => t.stop());
          return;
        }
        streamRef.current = stream;
        if (videoRef.current) videoRef.current.srcObject = stream;
      } catch (err) {
        setError(
          'Could not open the camera. Allow camera access in your browser and try again.',
        );
        setCameraOpen(false);
      }
    })();
    return () => {
      cancelled = true;
      if (streamRef.current) {
        streamRef.current.getTracks().forEach((t) => t.stop());
        streamRef.current = null;
      }
    };
  }, [cameraOpen]);

  function handleFile(file) {
    if (!file) return;
    if (!file.type.startsWith('image/')) {
      setError('Please choose an image file (JPG or PNG).');
      return;
    }
    if (file.size > 10 * 1024 * 1024) {
      setError('This photo is too large. Choose a smaller file.');
      return;
    }
    setError(null);
    setResult(null);
    if (imageUrl) URL.revokeObjectURL(imageUrl);
    setImageFile(file);
    setImageUrl(URL.createObjectURL(file));
  }

  function onDrop(event) {
    event.preventDefault();
    setDragActive(false);
    const file = event.dataTransfer?.files?.[0];
    handleFile(file);
  }

  function capturePhoto() {
    const video = videoRef.current;
    if (!video) return;
    const canvas = document.createElement('canvas');
    canvas.width = video.videoWidth || 640;
    canvas.height = video.videoHeight || 480;
    const ctx = canvas.getContext('2d');
    ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
    canvas.toBlob((blob) => {
      if (!blob) return;
      const file = new File([blob], 'webcam.jpg', { type: 'image/jpeg' });
      handleFile(file);
      setCameraOpen(false);
    }, 'image/jpeg', 0.9);
  }

  async function runAnalysis() {
    if (!imageFile || loading) return;
    setLoading(true);
    setError(null);
    setResult(null);
    setServerStatus('waking');
    try {
      const data = await analyzeImage(
        imageFile,
        'How can I treat this skin condition?',
        (status) => setServerStatus(status),
      );
      const scan = toScanRecord(data);
      const nextHistory = saveScan(scan);
      setHistory(nextHistory);
      setResult(scan);
      setActiveScan(scan);
      setTab('scan');
    } catch (err) {
      setError(err.message || 'Something went wrong. Please try again.');
    } finally {
      setLoading(false);
      setServerStatus(null);
    }
  }

  function resetScan() {
    setImageFile(null);
    if (imageUrl) URL.revokeObjectURL(imageUrl);
    setImageUrl(null);
    setResult(null);
    setError(null);
  }

  function askFollowUp(scan) {
    setActiveScan(scan);
    const messages = loadChat(scan.id);
    setChatMessages(messages);
    setChatError(null);
    setTab('chat');
  }

  function openHistoryScan(scan) {
    setActiveScan(scan);
    const messages = loadChat(scan.id);
    setChatMessages(messages);
    setChatError(null);
    setTab('chat');
  }

  useEffect(() => {
    if (tab !== 'chat') return;
    const messages = loadChat(activeScan?.id);
    setChatMessages(messages);
    setChatError(null);
  }, [tab, activeScan?.id]);

  async function sendChatMessage(preset) {
    if (chatSending) return;
    const text = (preset ?? chatInput).trim();
    if (!text) return;

    setChatInput('');
    setChatError(null);
    const userMessage = {
      role: 'user',
      content: text,
      createdAt: new Date().toISOString(),
    };
    const next = [...chatMessages, userMessage];
    setChatMessages(next);
    saveChat(activeScan?.id, next);

    setChatSending(true);
    try {
      const payload = [
        { role: 'system', content: buildSystemPrompt(activeScan) },
        ...next.map((m) => ({ role: m.role, content: m.content })),
      ];
      const data = await sendChat(payload);
      const reply = data.reply || data.message || 'No reply.';
      const assistantMessage = {
        role: 'assistant',
        content: reply,
        createdAt: new Date().toISOString(),
      };
      const updated = [...next, assistantMessage];
      setChatMessages(updated);
      saveChat(activeScan?.id, updated);
    } catch (err) {
      setChatError(err.message || 'The assistant could not answer. Try again.');
    } finally {
      setChatSending(false);
    }
  }

  function retryChat() {
    const last = chatMessages[chatMessages.length - 1];
    if (last && last.role === 'user') {
      sendChatMessage(last.content);
    }
  }

  function clearCurrentChat() {
    clearChat(activeScan?.id);
    setChatMessages([]);
    setChatError(null);
  }

  function removeScan(id) {
    if (!window.confirm('Delete this scan from this browser?')) return;
    if (activeScan?.id === id) setActiveScan(null);
    setHistory(deleteScan(id));
    if (activeScan?.id === id) setChatMessages([]);
  }

  const suggestions =
    activeScan && Array.isArray(activeScan.conditions) && activeScan.conditions.length > 0
      ? [
          `How can I treat ${prettyLabel(activeScan.conditions[0])}?`,
          `What makes ${prettyLabel(activeScan.conditions[0])} worse?`,
          'Which products should I avoid?',
          'When should I see a dermatologist?',
        ]
      : [
          'How do I build a simple skin care routine?',
          'How can I reduce acne breakouts?',
          'Which sunscreen suits oily skin?',
          'How do I fade dark spots?',
        ];

  return (
    <div className="app">
      <header className="topbar">
        <div className="container topbar-inner">
          <div className="brand">
            <div className="brand-mark">D</div>
            <span>DermaScan AI</span>
          </div>
          <nav className="nav">
            <button
              className={tab === 'scan' ? 'active' : ''}
              onClick={() => setTab('scan')}
            >
              Scan
            </button>
            <button
              className={tab === 'chat' ? 'active' : ''}
              onClick={() => setTab('chat')}
            >
              Chat
            </button>
            <button
              className={tab === 'history' ? 'active' : ''}
              onClick={() => setTab('history')}
            >
              History
            </button>
          </nav>
        </div>
      </header>

      <main className="content">
        <div className="container">
          {(wakingUp || serverStatus === 'waking') && (
            <div className="notice" style={{ marginBottom: 16 }}>
              <div>
                <strong>Waking up server...</strong>
                The backend is starting. This can take up to a minute.
              </div>
            </div>
          )}
          {healthOk === false && !wakingUp && serverStatus !== 'waking' && (
            <div className="notice" style={{ marginBottom: 16 }}>
              <div>
                <strong>Server not reachable</strong>
                The backend is not responding. Check the API URL or your
                connection before scanning.
              </div>
            </div>
          )}

          {tab === 'scan' && (
            <div className="grid grid-2">
              <div className="stack">
                <div className="card">
                  <h2>Check your skin</h2>
                  <p className="muted" style={{ marginTop: 6 }}>
                    Take a clear photo of the area that worries you. You get a
                    severity score and simple skin care steps.
                  </p>

                  {!result && (
                    <>
                      <div
                        className={`dropzone ${dragActive ? 'active' : ''}`}
                        style={{ marginTop: 16 }}
                        onDragOver={(e) => {
                          e.preventDefault();
                          setDragActive(true);
                        }}
                        onDragLeave={() => setDragActive(false)}
                        onDrop={onDrop}
                        onClick={() => fileInputRef.current?.click()}
                      >
                        {imageUrl ? (
                          <img src={imageUrl} alt="Selected skin photo" />
                        ) : (
                          <>
                            <div style={{ fontSize: '2rem', marginBottom: 8 }}>
                              📷
                            </div>
                            <strong>Drop a photo here</strong>
                            <p className="muted" style={{ margin: '6px 0 0' }}>
                              or click to choose from your device
                            </p>
                          </>
                        )}
                      </div>
                      <input
                        ref={fileInputRef}
                        type="file"
                        accept="image/*"
                        style={{ display: 'none' }}
                        onChange={(e) => handleFile(e.target.files?.[0])}
                      />

                      <div className="row" style={{ marginTop: 14 }}>
                        <button
                          className="btn btn-secondary"
                          onClick={() => fileInputRef.current?.click()}
                          disabled={loading}
                        >
                          Gallery
                        </button>
                        <button
                          className="btn btn-secondary"
                          onClick={() => setCameraOpen((v) => !v)}
                          disabled={loading}
                        >
                          {cameraOpen ? 'Close camera' : 'Use webcam'}
                        </button>
                        <button
                          className="btn btn-primary"
                          onClick={runAnalysis}
                          disabled={!imageFile || loading}
                        >
                          {loading ? 'Analyzing...' : imageFile ? 'Analyze photo' : 'Add a photo'}
                        </button>
                      </div>

                      {cameraOpen && (
                        <div className="card" style={{ marginTop: 14 }}>
                          <video
                            ref={videoRef}
                            autoPlay
                            playsInline
                            style={{ width: '100%', borderRadius: 12 }}
                          />
                          <div className="row" style={{ marginTop: 10 }}>
                            <button className="btn btn-primary" onClick={capturePhoto}>
                              Capture
                            </button>
                            <button
                              className="btn btn-secondary"
                              onClick={() => setCameraOpen(false)}
                            >
                              Cancel
                            </button>
                          </div>
                        </div>
                      )}

                      {loading && (
                        <div className="row" style={{ marginTop: 12 }}>
                          <div
                            style={{
                              width: 16,
                              height: 16,
                              border: '2px solid #cbd5e1',
                              borderTopColor: 'var(--teal)',
                              borderRadius: '50%',
                              animation: 'spin 0.8s linear infinite',
                            }}
                          />
                          <span className="muted" style={{ fontSize: '0.9rem' }}>
                            {serverStatus === 'waking' || wakingUp
                              ? 'Waking up server... The first scan can take up to a minute.'
                              : 'Analyzing your photo. This can take up to 30 seconds.'}
                          </span>
                        </div>
                      )}

                      {error && (
                        <div className="notice" style={{ marginTop: 14 }}>
                          <div>
                            <strong>Could not analyze</strong>
                            {error}
                          </div>
                        </div>
                      )}
                    </>
                  )}

                  {result && (
                    <>
                      <div className="row" style={{ justifyContent: 'space-between' }}>
                        <h2>Your result</h2>
                        <button className="btn btn-ghost" onClick={resetScan}>
                          New scan
                        </button>
                      </div>

                      <div className="card" style={{ marginTop: 12 }}>
                        <div className="row" style={{ justifyContent: 'space-between' }}>
                          <strong>Photo</strong>
                          {(imageUrl || result.annotatedImage) && (
                            <div className="toggle">
                              <button
                                className={showAnnotated ? 'active' : ''}
                                onClick={() => setShowAnnotated(true)}
                              >
                                AI view
                              </button>
                              <button
                                className={!showAnnotated ? 'active' : ''}
                                onClick={() => setShowAnnotated(false)}
                              >
                                Original
                              </button>
                            </div>
                          )}
                        </div>
                        <div className="preview" style={{ marginTop: 10 }}>
                          {showAnnotated && result.annotatedImage ? (
                            <img
                              src={`data:${result.annotatedMime};base64,${result.annotatedImage}`}
                              alt="Annotated skin photo"
                            />
                          ) : imageUrl ? (
                            <img src={imageUrl} alt="Original skin photo" />
                          ) : (
                            <div className="empty">
                              <div className="icon">🖼️</div>
                              <div>Image not available</div>
                            </div>
                          )}
                        </div>
                      </div>

                      <div className="card" style={{ marginTop: 12 }}>
                        <div className="gauge">
                          <Gauge score={result.severity} tier={result.tier} />
                          <div>
                            <div style={{ fontWeight: 700, marginBottom: 4 }}>
                              {prettyLabel(result.conditions.join(', ')) || 'No visible issues'}
                            </div>
                            {result.isUncertain && (
                              <span className="chip warn">Low confidence</span>
                            )}
                          </div>
                        </div>
                        <div
                          style={{
                            height: 8,
                            borderRadius: 999,
                            background: 'rgba(203,213,225,0.4)',
                            marginTop: 14,
                            overflow: 'hidden',
                          }}
                        >
                          <div
                            style={{
                              width: `${Math.max(0, Math.min(100, result.severity))}%`,
                              height: '100%',
                              background: tierColor(result.tier),
                            }}
                          />
                        </div>
                      </div>

                      {Array.isArray(result.detections) && result.detections.length > 0 && (
                        <div className="card" style={{ marginTop: 12 }}>
                          <h3>Detected conditions</h3>
                          <div className="row" style={{ marginTop: 10 }}>
                            {result.detections.map((d, i) => (
                              <span className="chip" key={i}>
                                {prettyLabel(d.label)}
                                <span className="pct">
                                  {Math.round((d.confidence || 0) * 100)}%
                                </span>
                              </span>
                            ))}
                          </div>
                        </div>
                      )}

                      {result.isUncertain && (
                        <div className="notice" style={{ marginTop: 12 }}>
                          <div>
                            <strong>Low confidence result</strong>
                            The model is not sure about this photo. Use bright,
                            even light and a close-up of the skin. A
                            dermatologist can give a reliable answer.
                          </div>
                        </div>
                      )}

                      {result.recommendations?.summary && (
                        <div className="card" style={{ marginTop: 12 }}>
                          <h3>What this means</h3>
                          <p style={{ marginTop: 8 }}>{result.recommendations.summary}</p>
                        </div>
                      )}

                      {Array.isArray(result.recommendations?.routine) &&
                        result.recommendations.routine.length > 0 && (
                          <div className="card" style={{ marginTop: 12 }}>
                            <h3>Daily routine</h3>
                            <div style={{ marginTop: 8 }}>
                              {result.recommendations.routine.map((step, i) => (
                                <div className="routine-step" key={i}>
                                  <div className="step-num">{i + 1}</div>
                                  <div>{step}</div>
                                </div>
                              ))}
                            </div>
                          </div>
                        )}

                      {Array.isArray(result.recommendations?.ingredients) &&
                        result.recommendations.ingredients.length > 0 && (
                          <div className="card" style={{ marginTop: 12 }}>
                            <h3>Ingredients to look for</h3>
                            <div className="row" style={{ marginTop: 10 }}>
                              {result.recommendations.ingredients.map((item, i) => (
                                <span className="ingredient" key={i}>
                                  {item}
                                </span>
                              ))}
                            </div>
                          </div>
                        )}

                      {result.recommendations?.see_dermatologist && (
                        <div className="derma-card" style={{ marginTop: 12 }}>
                          <strong>When to see a dermatologist</strong>
                          {result.recommendations.see_dermatologist}
                        </div>
                      )}

                      <div style={{ marginTop: 14 }}>
                        <button
                          className="btn btn-primary"
                          onClick={() => askFollowUp(result)}
                        >
                          Ask AI follow-up about this scan
                        </button>
                      </div>

                      <div className="disclaimer" style={{ marginTop: 14 }}>
                        {result.disclaimer || DEFAULT_DISCLAIMER}
                      </div>
                    </>
                  )}

                  {!result && (
                    <div className="card" style={{ marginTop: 16 }}>
                      <h3>Photo tips</h3>
                      <ul style={{ margin: '8px 0 0', paddingLeft: 20 }}>
                        <li>Good lighting: face a window or use soft light.</li>
                        <li>Close-up: fill the frame with the skin area.</li>
                        <li>No filters, makeup or heavy shadows.</li>
                      </ul>
                    </div>
                  )}
                </div>

                <div className="card">
                  <h3>How it works</h3>
                  <p className="muted" style={{ marginTop: 6, fontSize: '0.9rem' }}>
                    A photo model marks visible skin conditions. A second model
                    estimates severity. A language model writes the advice. All
                    results are estimates.
                  </p>
                  <div className="disclaimer" style={{ marginTop: 12 }}>
                    DermaScan is a screening aid, not a medical diagnosis. Always
                    consult a licensed dermatologist for medical advice.
                  </div>
                </div>
              </div>
            </div>
          )}

          {tab === 'chat' && (
            <div className="card">
              <div className="row" style={{ justifyContent: 'space-between' }}>
                <div>
                  <h2>Skin assistant</h2>
                  {activeScan && (
                    <p className="muted" style={{ margin: '4px 0 0', fontSize: '0.85rem' }}>
                      About your scan from {relativeDay(activeScan.createdAt)} -{' '}
                      {activeScan.conditions.join(', ') || 'no issues'}
                    </p>
                  )}
                </div>
                <div className="row">
                  {activeScan && (
                    <button className="btn btn-ghost" onClick={() => setActiveScan(null)}>
                      New chat
                    </button>
                  )}
                  <button className="btn btn-ghost" onClick={clearCurrentChat}>
                    Clear
                  </button>
                </div>
              </div>

              {activeScan && (
                <div
                  style={{
                    marginTop: 10,
                    padding: '10px 12px',
                    borderRadius: 12,
                    background: 'rgba(15,118,110,0.07)',
                    border: '1px solid rgba(15,118,110,0.2)',
                    fontSize: '0.85rem',
                  }}
                >
                  Linked to scan: {activeScan.conditions.join(', ') || 'no issues'} -
                  severity {Math.round(activeScan.severity)}/100 (
                  {tierLabel(activeScan.tier)})
                </div>
              )}

              <div className="chat-shell" style={{ marginTop: 12 }}>
                <div className="messages">
                  {chatMessages.length === 0 && !chatSending && (
                    <div className="empty">
                      <div className="icon">💬</div>
                      <div>Ask about your skin</div>
                      <p style={{ fontSize: '0.85rem', marginTop: 4 }}>
                        I can explain your scan result and give general skin care
                        advice. I cannot diagnose or prescribe medicine.
                      </p>
                    </div>
                  )}
                  {chatMessages.map((message, index) => (
                    <div
                      key={index}
                      className={`bubble ${message.role === 'user' ? 'user' : 'assistant'}`}
                    >
                      {message.role === 'assistant' ? (
                        <ReactMarkdown>{message.content}</ReactMarkdown>
                      ) : (
                        message.content
                      )}
                    </div>
                  ))}
                  {chatSending && (
                    <div className="bubble assistant">Thinking...</div>
                  )}
                </div>

                {chatError && (
                  <div className="notice" style={{ marginBottom: 8 }}>
                    <div>
                      <strong>Could not answer</strong>
                      {chatError}
                      <div style={{ marginTop: 6 }}>
                        <button className="btn btn-ghost" onClick={retryChat}>
                          Retry
                        </button>
                      </div>
                    </div>
                  </div>
                )}

                {chatMessages.length === 0 && (
                  <div className="suggestions">
                    {suggestions.map((text) => (
                      <button
                        key={text}
                        className="suggestion"
                        onClick={() => sendChatMessage(text)}
                      >
                        {text}
                      </button>
                    ))}
                  </div>
                )}

                <div className="chat-input">
                  <textarea
                    value={chatInput}
                    onChange={(e) => setChatInput(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter' && !e.shiftKey) {
                        e.preventDefault();
                        sendChatMessage();
                      }
                    }}
                    placeholder="Ask about your skin..."
                    disabled={chatSending}
                  />
                  <button
                    className="btn btn-primary"
                    onClick={() => sendChatMessage()}
                    disabled={chatSending || !chatInput.trim()}
                  >
                    Send
                  </button>
                </div>
              </div>
            </div>
          )}

          {tab === 'history' && (
            <div className="card">
              <div className="row" style={{ justifyContent: 'space-between' }}>
                <h2>History</h2>
                <button
                  className="btn btn-ghost"
                  onClick={() => {
                    if (window.confirm('Delete all local data?')) {
                      clearAll();
                      setHistory([]);
                      setActiveScan(null);
                      setChatMessages([]);
                    }
                  }}
                >
                  Clear all
                </button>
              </div>
              <p className="muted" style={{ marginTop: 6, fontSize: '0.9rem' }}>
                Every scan is saved in this browser. Use the trend to see if your
                skin is improving.
              </p>

              {history.length > 0 && (
                <>
                  <div className="row" style={{ marginTop: 14 }}>
                    <div className="stat">
                      <span className="value">{history.length}</span>
                      <span className="label">Scans</span>
                    </div>
                    <div className="stat">
                      <span className="value">
                        {Math.round(
                          history.reduce((a, b) => a + (b.severity || 0), 0) /
                            history.length,
                        )}
                      </span>
                      <span className="label">Average severity</span>
                    </div>
                    <div className="stat">
                      <span className="value">
                        {history.filter((s) => s.isUncertain).length}
                      </span>
                      <span className="label">Low confidence</span>
                    </div>
                  </div>

                  <div className="trend-bars" style={{ marginTop: 14 }}>
                    {history
                      .slice(0, 7)
                      .reverse()
                      .map((scan) => (
                        <div
                          key={scan.id}
                          className="trend-bar"
                          style={{
                            height: `${8 + (Math.max(0, Math.min(100, scan.severity)) / 100) * 48}px`,
                            background: tierColor(scan.tier),
                          }}
                          title={`${Math.round(scan.severity)}/100`}
                        />
                      ))}
                  </div>
                </>
              )}

              <div className="history-list" style={{ marginTop: 16 }}>
                {history.length === 0 && (
                  <div className="empty">
                    <div className="icon">🗂️</div>
                    <div>No scans yet</div>
                    <p style={{ fontSize: '0.85rem', marginTop: 4 }}>
                      Scan your skin to start your history and trend.
                    </p>
                    <button
                      className="btn btn-primary"
                      style={{ marginTop: 12 }}
                      onClick={() => setTab('scan')}
                    >
                      Start a scan
                    </button>
                  </div>
                )}

                {history.map((scan) => (
                  <div
                    key={scan.id}
                    className="history-item"
                    onClick={() => openHistoryScan(scan)}
                  >
                    <div
                      className="score-pill"
                      style={{
                        background: `${tierColor(scan.tier)}1f`,
                        color: tierColor(scan.tier),
                      }}
                    >
                      {Math.round(scan.severity)}
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 600 }}>
                        {prettyLabel(scan.conditions.join(', ')) || 'No visible issues'}
                      </div>
                      <div className="muted" style={{ fontSize: '0.8rem' }}>
                        {relativeDay(scan.createdAt)} - {tierLabel(scan.tier)} severity
                        {scan.isUncertain ? ' - low confidence' : ''}
                      </div>
                    </div>
                    <button
                      className="btn btn-ghost"
                      onClick={(e) => {
                        e.stopPropagation();
                        removeScan(scan.id);
                      }}
                      aria-label="Delete scan"
                    >
                      🗑
                    </button>
                    <span style={{ color: 'var(--muted)' }}>›</span>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      </main>

      <footer>
        <div className="container">
          DermaScan is a screening aid, not a medical diagnosis. Always consult a
          licensed dermatologist.
        </div>
      </footer>

      <style>{`@keyframes spin { to { transform: rotate(360deg); } }`}</style>
    </div>
  );
}

export default App;
