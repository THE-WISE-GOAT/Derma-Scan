import { useCallback, useEffect, useRef, useState } from 'react';
import ReactMarkdown from 'react-markdown';
import {
  analyzeImage,
  fetchHealth,
  sendChat,
} from './api.js';
import {
  clearAll,
  clearChat,
  deleteScan,
  loadChat,
  loadProfile,
  loadScans,
  loadTheme,
  saveChat,
  saveProfile,
  saveScan,
  saveTheme,
  updateScanNotes,
} from './storage.js';
import { formatDate, prettyLabel, relativeDay, tierLabel } from './format.js';
import { Pipeline } from './components/Ui.jsx';
import ScanResult from './components/ScanResult.jsx';
import HistoryView from './components/HistoryView.jsx';
import ProfileDrawer from './components/ProfileDrawer.jsx';

const DEFAULT_DISCLAIMER =
  'This is an automated screening tool, not a medical diagnosis. ' +
  'Results can be wrong. Always consult a licensed dermatologist for ' +
  'medical advice, diagnosis or treatment.';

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
    notes: '',
    annotatedImage:
      result.annotated_image_base64 || result.annotated_image || null,
    annotatedMime: result.annotated_image_mime || 'image/webp',
  };
}

function buildSystemPrompt(scan, profile) {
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
    lines.push("Context from the user's latest scan on this device:");
    lines.push(`Scan date: ${formatDate(scan.createdAt)}`);
    lines.push(`Detected conditions: ${scan.conditions.join(', ') || 'none'}`);
    lines.push(
      `Severity: ${Number(scan.severity || 0).toFixed(1)}/100 (${tierLabel(
        scan.tier,
      )})`,
    );
    lines.push(`Result uncertain: ${scan.isUncertain ? 'yes' : 'no'}`);
    if (Array.isArray(scan.detections) && scan.detections.length > 0) {
      lines.push(
        `Confidence: ${scan.detections
          .map(
            (d) =>
              `${prettyLabel(d.label)} ${Math.round((d.confidence || 0) * 100)}%`,
          )
          .join(', ')}`,
      );
    }
    if (scan.recommendations?.summary) {
      lines.push(`Advice given: ${scan.recommendations.summary}`);
    }
    lines.push(
      'The scan is an automated estimate, not a diagnosis. Refer to it only as context.',
    );
  }

  if (profile?.useInChat) {
    const details = [];
    if (profile.skinType) details.push(`Skin type: ${profile.skinType}`);
    if (profile.concerns?.length) {
      details.push(`Main concerns: ${profile.concerns.join(', ')}`);
    }
    if (profile.allergies?.trim()) {
      details.push(`Allergies or sensitivities: ${profile.allergies.trim()}`);
    }
    if (details.length > 0) {
      lines.push('');
      lines.push('The user shared this skin profile:');
      lines.push(...details);
      lines.push(
        'Use it for general advice only. Never diagnose or prescribe medicine.',
      );
    }
  }

  return lines.join(' ');
}

function ProfileSnapshot({ profile, onOpen }) {
  const hasProfile =
    profile.skinType || profile.concerns.length > 0 || profile.allergies;
  return (
    <article className="card aside-card">
      <div className="card-head compact">
        <h3>Skin profile</h3>
        <button type="button" className="btn btn-ghost btn-sm" onClick={onOpen}>
          {hasProfile ? 'Edit' : 'Add'}
        </button>
      </div>
      {hasProfile ? (
        <div className="profile-summary">
          {profile.skinType && (
            <span className="chip">{profile.skinType} skin</span>
          )}
          {profile.concerns.map((concern) => (
            <span className="chip soft" key={concern}>
              {concern}
            </span>
          ))}
          {profile.allergies && (
            <p className="muted small">Sensitivity: {profile.allergies}</p>
          )}
          <p className="muted small">
            {profile.useInChat
              ? 'Shared with the assistant for general advice.'
              : 'Not shared with the assistant.'}
          </p>
        </div>
      ) : (
        <p className="muted small">
          Add your skin type and concerns to get more useful advice.
        </p>
      )}
    </article>
  );
}

function App() {
  const [tab, setTab] = useState('scan');
  const [theme, setTheme] = useState(loadTheme);
  const [profile, setProfile] = useState(loadProfile);
  const [drawerOpen, setDrawerOpen] = useState(false);

  const [imageFile, setImageFile] = useState(null);
  const [imageUrl, setImageUrl] = useState(null);
  const [loading, setLoading] = useState(false);
  const [progress, setProgress] = useState(null);
  const [slowRequest, setSlowRequest] = useState(false);
  const [error, setError] = useState(null);
  const [result, setResult] = useState(null);
  const [showAnnotated, setShowAnnotated] = useState(true);
  const [cameraOpen, setCameraOpen] = useState(false);
  const [facingMode, setFacingMode] = useState('environment');
  const [cameraCount, setCameraCount] = useState(1);
  const [cameraBusy, setCameraBusy] = useState(false);
  const [dragActive, setDragActive] = useState(false);

  const [history, setHistory] = useState([]);
  const [activeScan, setActiveScan] = useState(null);

  const [chatMessages, setChatMessages] = useState([]);
  const [chatInput, setChatInput] = useState('');
  const [chatSending, setChatSending] = useState(false);
  const [chatError, setChatError] = useState(null);

  const [health, setHealth] = useState({ reachable: null });
  const [healthLoading, setHealthLoading] = useState(false);

  const videoRef = useRef(null);
  const streamRef = useRef(null);
  const fileInputRef = useRef(null);
  const progressTimers = useRef([]);

  useEffect(() => {
    document.documentElement.dataset.theme = theme;
    saveTheme(theme);
  }, [theme]);

  useEffect(() => {
    setHistory(loadScans());
  }, []);

  const refreshHealth = useCallback(async () => {
    setHealthLoading(true);
    try {
      setHealth(await fetchHealth());
    } finally {
      setHealthLoading(false);
    }
  }, []);

  useEffect(() => {
    return () => {
      if (imageUrl) URL.revokeObjectURL(imageUrl);
    };
  }, [imageUrl]);

  useEffect(() => {
    return () => {
      progressTimers.current.forEach((timer) => clearTimeout(timer));
    };
  }, []);

  useEffect(() => {
    if (!cameraOpen) return undefined;
    let cancelled = false;
    let localStream = null;
    (async () => {
      setCameraBusy(true);
      try {
        let stream;
        try {
          stream = await navigator.mediaDevices.getUserMedia({
            video: { facingMode: { ideal: facingMode } },
            audio: false,
          });
        } catch (err) {
          // Some devices have one camera, or ignore facingMode.
          if (
            err?.name === 'OverconstrainedError' ||
            err?.name === 'NotFoundError'
          ) {
            stream = await navigator.mediaDevices.getUserMedia({
              video: true,
              audio: false,
            });
          } else {
            throw err;
          }
        }
        localStream = stream;
        if (cancelled) {
          stream.getTracks().forEach((track) => track.stop());
          return;
        }
        streamRef.current = stream;
        if (videoRef.current) videoRef.current.srcObject = stream;
        try {
          const devices = await navigator.mediaDevices.enumerateDevices();
          const cams = devices.filter((item) => item.kind === 'videoinput');
          if (!cancelled && cams.length > 0) setCameraCount(cams.length);
        } catch {
          // Counting cameras is optional. Keep the stream.
        }
      } catch {
        if (cancelled) return;
        setError(
          'Could not open the camera. Allow camera access in your browser and try again.',
        );
        setCameraOpen(false);
      } finally {
        if (!cancelled) setCameraBusy(false);
      }
    })();
    return () => {
      cancelled = true;
      if (localStream) {
        localStream.getTracks().forEach((track) => track.stop());
      }
      if (streamRef.current === localStream) streamRef.current = null;
      if (videoRef.current) videoRef.current.srcObject = null;
    };
  }, [cameraOpen, facingMode]);

  function flipCamera() {
    setFacingMode((current) =>
      current === 'environment' ? 'user' : 'environment',
    );
  }

  useEffect(() => {
    if (tab !== 'chat') return;
    setChatMessages(loadChat(activeScan?.id));
    setChatError(null);
  }, [tab, activeScan?.id]);

  function clearProgressTimers() {
    progressTimers.current.forEach((timer) => clearTimeout(timer));
    progressTimers.current = [];
  }

  function startProgress() {
    clearProgressTimers();
    setProgress({ step: 0, pct: 8 });
    [
      [900, 1, 30],
      [2600, 2, 58],
      [5200, 3, 82],
    ].forEach(([delay, step, pct]) => {
      progressTimers.current.push(
        setTimeout(() => setProgress({ step, pct }), delay),
      );
    });
  }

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
    handleFile(event.dataTransfer?.files?.[0]);
  }

  function capturePhoto() {
    const video = videoRef.current;
    if (!video) return;
    const canvas = document.createElement('canvas');
    canvas.width = video.videoWidth || 640;
    canvas.height = video.videoHeight || 480;
    const context = canvas.getContext('2d');
    if (!context) return;
    context.drawImage(video, 0, 0, canvas.width, canvas.height);
    canvas.toBlob(
      (blob) => {
        if (!blob) return;
        handleFile(new File([blob], 'webcam.jpg', { type: 'image/jpeg' }));
        setCameraOpen(false);
      },
      'image/jpeg',
      0.9,
    );
  }

  async function runAnalysis() {
    if (!imageFile || loading) return;
    setLoading(true);
    setError(null);
    setResult(null);
    startProgress();

    const slowTimer = setTimeout(() => setSlowRequest(true), 4000);
    try {
      const data = await analyzeImage(
        imageFile,
        'How can I treat this skin condition?',
      );
      setProgress({ step: 3, pct: 100 });
      const scan = toScanRecord(data);
      setHistory(saveScan(scan));
      setResult(scan);
      setActiveScan(scan);
      setShowAnnotated(true);
      setTab('scan');
    } catch (err) {
      setError(err.message || 'Something went wrong. Please try again.');
    } finally {
      clearTimeout(slowTimer);
      clearProgressTimers();
      setSlowRequest(false);
      setLoading(false);
      setTimeout(() => setProgress(null), 500);
    }
  }

  function resetScan() {
    setImageFile(null);
    if (imageUrl) URL.revokeObjectURL(imageUrl);
    setImageUrl(null);
    setResult(null);
    setError(null);
    setProgress(null);
  }

  function openChat(scan) {
    setActiveScan(scan);
    setChatError(null);
    setChatMessages(loadChat(scan?.id));
    setTab('chat');
  }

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
        { role: 'system', content: buildSystemPrompt(activeScan, profile) },
        ...next.map((message) => ({
          role: message.role,
          content: message.content,
        })),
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
    if (activeScan?.id === id) {
      setActiveScan(null);
      setChatMessages([]);
    }
    setHistory(deleteScan(id));
  }

  function handleClearAll() {
    clearAll();
    setHistory([]);
    setActiveScan(null);
    setChatMessages([]);
  }

  function handleUpdateNotes(id, notes) {
    setHistory(updateScanNotes(id, notes));
  }

  function handleSaveProfile(next) {
    setProfile(saveProfile(next));
  }

  const suggestions =
    activeScan?.conditions?.length > 0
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

  const profileActive =
    profile.useInChat &&
    (profile.skinType || profile.concerns.length > 0 || profile.allergies);
  const showWaking = slowRequest;
  const healthLabel =
    health.reachable === true
      ? 'API online'
      : 'API status';

  return (
    <div className="app">
      <header className="topbar">
        <div className="container topbar-inner">
          <button
            type="button"
            className="brand"
            onClick={() => setTab('scan')}
            aria-label="DermaScan home"
          >
            <span className="brand-mark">D</span>
            <span className="brand-text">
              <span className="brand-name">DermaScan AI</span>
              <small>Skin screening aid</small>
            </span>
          </button>

          <nav className="nav" aria-label="Main">
            <button
              type="button"
              className={tab === 'scan' ? 'active' : ''}
              onClick={() => setTab('scan')}
            >
              Scan
            </button>
            <button
              type="button"
              className={tab === 'chat' ? 'active' : ''}
              onClick={() => setTab('chat')}
            >
              Chat
            </button>
            <button
              type="button"
              className={tab === 'history' ? 'active' : ''}
              onClick={() => setTab('history')}
            >
              History
            </button>
          </nav>

          <div className="topbar-actions">
            <button
              type="button"
              className="health-pill"
              onClick={() => setDrawerOpen(true)}
              title="Backend status"
            >
              <span
                className={`status-dot ${health.reachable === true ? 'ok' : 'idle'}`}
              />
              <span className="health-label">{healthLabel}</span>
            </button>
            <button
              type="button"
              className="icon-btn"
              onClick={() => setTheme(theme === 'dark' ? 'light' : 'dark')}
              aria-label={`Switch to ${theme === 'dark' ? 'light' : 'dark'} mode`}
              title={`Switch to ${theme === 'dark' ? 'light' : 'dark'} mode`}
            >
              {theme === 'dark' ? '☀' : '☾'}
            </button>
            <button
              type="button"
              className="profile-btn"
              onClick={() => setDrawerOpen(true)}
              aria-label="Open profile and preferences"
            >
              <span className="avatar">P</span>
              <span className="profile-btn-label">Profile</span>
            </button>
          </div>
        </div>
      </header>

      <main className="content">
        <div className="container">
          {showWaking && (
            <div className="notice notice-warn waking-banner" role="status">
              <span className="pulse-dot" />
              <div>
                <strong>Analysis is taking longer than usual.</strong>
                The server may be starting up. Your scan request is still in
                progress.
              </div>
            </div>
          )}

          {tab === 'scan' && (
            <div className="scan-layout">
              <div className="scan-main">
                {!result ? (
                  <section className="card scan-card">
                    <p className="eyebrow">AI skin screening</p>
                    <h1>Check your skin</h1>
                    <p className="muted intro">
                      Take a clear photo of the area that worries you. You get a
                      severity score and simple skin care steps.
                    </p>

                    <div
                      className={`dropzone${dragActive ? ' active' : ''}${
                        loading ? ' busy' : ''
                      }${imageUrl ? ' has-image' : ''}`}
                      onDragOver={(event) => {
                        event.preventDefault();
                        setDragActive(true);
                      }}
                      onDragLeave={() => setDragActive(false)}
                      onDrop={onDrop}
                    >
                      {imageUrl ? (
                        <div className="selected-photo">
                          <img src={imageUrl} alt="Selected skin photo preview" />
                        </div>
                      ) : (
                        <>
                          <div className="dropzone-icon" aria-hidden="true">
                            <svg
                              viewBox="0 0 24 24"
                              fill="none"
                              stroke="currentColor"
                              strokeWidth="1.8"
                              strokeLinecap="round"
                              strokeLinejoin="round"
                            >
                              <path d="M12 16V4" />
                              <path d="m7 9 5-5 5 5" />
                              <path d="M20 16.5v2A1.5 1.5 0 0 1 18.5 20h-13A1.5 1.5 0 0 1 4 18.5v-2" />
                            </svg>
                          </div>
                          <strong>Tap to upload or take a photo</strong>
                          <p className="muted small">
                            Or drop a photo here on desktop. JPG or PNG, up to
                            10 MB.
                          </p>
                        </>
                      )}
                    </div>
                    <input
                      ref={fileInputRef}
                      type="file"
                      accept="image/*"
                      className="visually-hidden"
                      onChange={(event) => {
                        handleFile(event.target.files?.[0]);
                        event.target.value = '';
                      }}
                    />

                    <div className="scan-actions">
                      {imageFile ? (
                        <>
                          <button
                            type="button"
                            className="btn btn-primary scan-primary"
                            onClick={runAnalysis}
                            disabled={loading}
                          >
                            {loading ? 'Analyzing...' : 'Analyze Photo'}
                          </button>
                          <button
                            type="button"
                            className="btn btn-secondary"
                            onClick={resetScan}
                            disabled={loading}
                          >
                            Remove / retake
                          </button>
                        </>
                      ) : (
                        <>
                          <button
                            type="button"
                            className="btn btn-primary scan-primary"
                            onClick={() => fileInputRef.current?.click()}
                            disabled={loading}
                          >
                            Take or Choose Photo
                          </button>
                          <button
                            type="button"
                            className="btn btn-ghost camera-trigger"
                            onClick={() => setCameraOpen((value) => !value)}
                            disabled={loading}
                          >
                            {cameraOpen ? 'Close camera' : 'Use camera instead'}
                          </button>
                        </>
                      )}
                    </div>

                    {cameraOpen && (
                      <div className="camera-box">
                        <video
                          ref={videoRef}
                          className={facingMode === 'user' ? 'mirrored' : ''}
                          autoPlay
                          playsInline
                          muted
                        />
                        <p className="camera-hint muted small">
                          {cameraBusy
                            ? 'Starting camera...'
                            : facingMode === 'user'
                              ? 'Front camera (selfie)'
                              : 'Back camera'}
                        </p>
                        <div className="row" style={{ marginTop: 10 }}>
                          <button
                            type="button"
                            className="btn btn-primary"
                            onClick={capturePhoto}
                            disabled={cameraBusy}
                          >
                            Capture
                          </button>
                          <button
                            type="button"
                            className="btn btn-secondary"
                            onClick={flipCamera}
                            disabled={cameraBusy || cameraCount < 2}
                            title={
                              cameraCount < 2
                                ? 'This device has one camera'
                                : 'Switch between front and back camera'
                            }
                          >
                            Flip camera
                          </button>
                          <button
                            type="button"
                            className="btn btn-ghost"
                            onClick={() => setCameraOpen(false)}
                          >
                            Cancel
                          </button>
                        </div>
                        {cameraCount < 2 && (
                          <p className="camera-hint muted small">
                            This device has one camera, so it cannot switch.
                          </p>
                        )}
                      </div>
                    )}

                    {loading && (
                      <Pipeline
                        progress={progress}
                        waking={showWaking}
                      />
                    )}

                    {error && (
                      <div className="notice notice-danger" role="alert">
                        <div>
                          <strong>Could not analyze</strong>
                          {error}
                        </div>
                      </div>
                    )}

                    <p className="privacy-note muted small">
                      Your photo is sent to the API only for this analysis.
                      Scan history stays in this browser.
                    </p>
                  </section>
                ) : (
                  <ScanResult
                    scan={result}
                    imageUrl={imageUrl}
                    showAnnotated={showAnnotated}
                    onToggleAnnotated={setShowAnnotated}
                    onNewScan={resetScan}
                    onDiscuss={() => openChat(result)}
                  />
                )}
              </div>

              <aside className="scan-aside">
                <ProfileSnapshot
                  profile={profile}
                  onOpen={() => setDrawerOpen(true)}
                />
                <article className="card aside-card">
                  <h3 className="tips-heading">
                    <svg
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="1.8"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      aria-hidden="true"
                    >
                      <path d="M9 18h6" />
                      <path d="M10 22h4" />
                      <path d="M8.2 14.5A7 7 0 1 1 15.8 14.5c-.9.7-1.3 1.5-1.5 2.5h-4.6c-.2-1-.6-1.8-1.5-2.5Z" />
                    </svg>
                    Photo tips
                  </h3>
                  <ul className="tip-list">
                    <li>
                      <svg
                        viewBox="0 0 20 20"
                        fill="none"
                        stroke="currentColor"
                        strokeWidth="2"
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        aria-hidden="true"
                      >
                        <path d="m4 10 4 4 8-8" />
                      </svg>
                      <span>Good lighting: face a window or use soft light.</span>
                    </li>
                    <li>
                      <svg
                        viewBox="0 0 20 20"
                        fill="none"
                        stroke="currentColor"
                        strokeWidth="2"
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        aria-hidden="true"
                      >
                        <path d="m4 10 4 4 8-8" />
                      </svg>
                      <span>Close-up: fill the frame with the skin area.</span>
                    </li>
                    <li>
                      <svg
                        viewBox="0 0 20 20"
                        fill="none"
                        stroke="currentColor"
                        strokeWidth="2"
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        aria-hidden="true"
                      >
                        <path d="m4 10 4 4 8-8" />
                      </svg>
                      <span>No filters, makeup or heavy shadows.</span>
                    </li>
                  </ul>
                </article>
                <article className="card aside-card">
                  <h3>How it works</h3>
                  <p className="muted small">
                    A photo model marks visible skin conditions. A second model
                    estimates severity. A language model writes the advice. All
                    results are estimates.
                  </p>
                  <div className="disclaimer" style={{ marginTop: 12 }}>
                    DermaScan is a screening aid, not a medical diagnosis.
                  </div>
                </article>
              </aside>
            </div>
          )}

          {tab === 'chat' && (
            <section className="card chat-card">
              <div className="card-head">
                <div>
                  <p className="eyebrow">Skin assistant</p>
                  <h1>Ask about your skin</h1>
                  {activeScan && (
                    <p className="muted small">
                      About your scan from {relativeDay(activeScan.createdAt)}{' '}
                      · {activeScan.conditions.join(', ') || 'no issues'}
                    </p>
                  )}
                </div>
                <div className="row">
                  {profileActive && (
                    <button
                      type="button"
                      className="chip filter-chip"
                      onClick={() => setDrawerOpen(true)}
                      title="Edit profile context"
                    >
                      Profile context on
                    </button>
                  )}
                  {activeScan && (
                    <button
                      type="button"
                      className="btn btn-ghost"
                      onClick={() => setActiveScan(null)}
                    >
                      New chat
                    </button>
                  )}
                  <button
                    type="button"
                    className="btn btn-ghost"
                    onClick={clearCurrentChat}
                  >
                    Clear
                  </button>
                </div>
              </div>

              {activeScan && (
                <div className="linked-scan">
                  Linked to scan:{' '}
                  {activeScan.conditions.join(', ') || 'no issues'} · severity{' '}
                  {Math.round(activeScan.severity)}/100 (
                  {tierLabel(activeScan.tier)})
                </div>
              )}

              <div className="chat-shell">
                <div className="messages">
                  {chatMessages.length === 0 && !chatSending && (
                    <div className="empty">
                      <div className="empty-icon">💬</div>
                      <h3>Ask about your skin</h3>
                      <p>
                        I can explain your scan result and give general skin care
                        advice. I cannot diagnose or prescribe medicine.
                      </p>
                    </div>
                  )}
                  {chatMessages.map((message, index) => (
                    <div
                      key={index}
                      className={`bubble ${
                        message.role === 'user' ? 'user' : 'assistant'
                      }`}
                    >
                      {message.role === 'assistant' ? (
                        <ReactMarkdown>{message.content}</ReactMarkdown>
                      ) : (
                        message.content
                      )}
                    </div>
                  ))}
                  {chatSending && (
                    <div className="bubble assistant">
                      <span className="typing">Assistant is typing</span>
                    </div>
                  )}
                </div>

                {chatError && (
                  <div className="notice notice-danger">
                    <div>
                      <strong>Could not answer</strong>
                      {chatError}
                      <div style={{ marginTop: 6 }}>
                        <button
                          type="button"
                          className="btn btn-ghost"
                          onClick={retryChat}
                        >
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
                        type="button"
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
                    onChange={(event) => setChatInput(event.target.value)}
                    onKeyDown={(event) => {
                      if (event.key === 'Enter' && !event.shiftKey) {
                        event.preventDefault();
                        sendChatMessage();
                      }
                    }}
                    placeholder="Ask about your skin..."
                    aria-label="Chat message"
                    disabled={chatSending}
                  />
                  <button
                    type="button"
                    className="btn btn-primary"
                    onClick={() => sendChatMessage()}
                    disabled={chatSending || !chatInput.trim()}
                  >
                    Send
                  </button>
                </div>
              </div>
            </section>
          )}

          {tab === 'history' && (
            <HistoryView
              history={history}
              onOpenChat={openChat}
              onDeleteScan={removeScan}
              onClearAll={handleClearAll}
              onUpdateNotes={handleUpdateNotes}
              onStartScan={() => setTab('scan')}
            />
          )}
        </div>
      </main>

      <footer className="site-footer">
        <div className="container footer-inner">
          <p>
            DermaScan is a screening aid, not a medical diagnosis. Always consult
            a licensed dermatologist.
          </p>
          <a
            className="app-download-link"
            href="https://github.com/THE-WISE-GOAT/Derma-Scan/releases/latest/download/DermaScan.AI.apk"
            target="_blank"
            rel="noopener noreferrer"
          >
            <svg
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.8"
              strokeLinecap="round"
              strokeLinejoin="round"
              aria-hidden="true"
            >
              <path d="M12 3v12" />
              <path d="m7 10 5 5 5-5" />
              <path d="M5 20h14" />
            </svg>
            <span>Get the Android App (GitHub)</span>
          </a>
        </div>
      </footer>

      <ProfileDrawer
        open={drawerOpen}
        onClose={() => setDrawerOpen(false)}
        profile={profile}
        onSave={handleSaveProfile}
        theme={theme}
        onThemeChange={setTheme}
        health={health}
        healthLoading={healthLoading}
        onRefreshHealth={refreshHealth}
      />
    </div>
  );
}

export default App;
