import { useState } from 'react';
import {
  dateKey,
  formatDate,
  formatTime,
  monthLabel,
  prettyLabel,
  relativeDay,
  tierLabel,
  WEEKDAYS,
} from '../format.js';
import { Modal, SeverityBar, Vitals } from './Ui.jsx';

function emptyMessage(query, tier, uncertainOnly, selectedDate) {
  if (query || tier || uncertainOnly || selectedDate) {
    return 'No scans match these filters.';
  }
  return 'Scan your skin to start your history and trend.';
}

function Calendar({ month, onMonthChange, scansByDay, selectedDate, onSelect }) {
  const year = month.getFullYear();
  const monthIndex = month.getMonth();
  const firstWeekday = (new Date(year, monthIndex, 1).getDay() + 6) % 7;
  const daysInMonth = new Date(year, monthIndex + 1, 0).getDate();
  const totalCells = Math.ceil((firstWeekday + daysInMonth) / 7) * 7;
  const todayKey = dateKey(new Date());

  return (
    <div className="calendar">
      <div className="calendar-head">
        <h3>{monthLabel(month)}</h3>
        <div className="row">
          <button
            type="button"
            className="icon-btn"
            aria-label="Previous month"
            onClick={() => onMonthChange(new Date(year, monthIndex - 1, 1))}
          >
            ‹
          </button>
          <button
            type="button"
            className="icon-btn"
            aria-label="Next month"
            onClick={() => onMonthChange(new Date(year, monthIndex + 1, 1))}
          >
            ›
          </button>
        </div>
      </div>
      <div className="calendar-grid">
        {WEEKDAYS.map((day) => (
          <span className="weekday" key={day}>
            {day}
          </span>
        ))}
        {Array.from({ length: totalCells }).map((_, index) => {
          const dayNumber = index - firstWeekday + 1;
          if (dayNumber < 1 || dayNumber > daysInMonth) {
            return <span className="cal-empty" key={`empty-${index}`} />;
          }
          const key = `${year}-${String(monthIndex + 1).padStart(2, '0')}-${String(
            dayNumber,
          ).padStart(2, '0')}`;
          const hasScans = Boolean(scansByDay[key]);
          const isSelected = selectedDate === key;
          const isToday = todayKey === key;

          return (
            <button
              type="button"
              key={key}
              className={`cal-day${isSelected ? ' selected' : ''}${
                isToday ? ' today' : ''
              }${hasScans ? ' has-scans' : ''}`}
              onClick={() => onSelect(isSelected ? '' : key)}
              aria-label={`${formatDate(key)}${
                hasScans ? `, ${scansByDay[key]} scans` : ''
              }`}
            >
              <span>{dayNumber}</span>
              {hasScans && <span className="cal-dot" />}
            </button>
          );
        })}
      </div>
      <div className="calendar-legend muted small">
        <span className="legend-dot" /> Day with a saved scan
      </div>
    </div>
  );
}

export default function HistoryView({
  history,
  onOpenChat,
  onDeleteScan,
  onClearAll,
  onUpdateNotes,
  onStartScan,
}) {
  const [view, setView] = useState('list');
  const [month, setMonth] = useState(
    new Date(new Date().getFullYear(), new Date().getMonth(), 1),
  );
  const [selectedDate, setSelectedDate] = useState('');
  const [query, setQuery] = useState('');
  const [tier, setTier] = useState('');
  const [uncertainOnly, setUncertainOnly] = useState(false);
  const [detail, setDetail] = useState(null);
  const [notes, setNotes] = useState('');
  const [noteSaved, setNoteSaved] = useState(false);
  const [confirm, setConfirm] = useState(null);

  const scansByDay = {};
  history.forEach((scan) => {
    const key = dateKey(scan.createdAt);
    scansByDay[key] = (scansByDay[key] || 0) + 1;
  });

  const filtered = history.filter((scan) => {
    if (tier && scan.tier !== tier) return false;
    if (uncertainOnly && !scan.isUncertain) return false;
    if (selectedDate && dateKey(scan.createdAt) !== selectedDate) return false;
    if (query.trim()) {
      const haystack = [
        ...(scan.conditions || []),
        scan.notes || '',
        scan.recommendations?.summary || '',
      ]
        .join(' ')
        .toLowerCase();
      if (!haystack.includes(query.trim().toLowerCase())) return false;
    }
    return true;
  });

  const total = history.length;
  const average =
    total === 0
      ? 0
      : history.reduce((sum, scan) => sum + (scan.severity || 0), 0) / total;
  const delta =
    history.length > 1
      ? (history[0].severity || 0) - (history[1].severity || 0)
      : null;
  const recent = history.slice(0, 7).reverse();

  function openDetail(scan) {
    setDetail(scan);
    setNotes(scan.notes || '');
    setNoteSaved(false);
  }

  function saveNotes() {
    if (!detail) return;
    onUpdateNotes(detail.id, notes);
    setDetail({ ...detail, notes: notes.trim() });
    setNoteSaved(true);
  }

  function askDelete(scan) {
    setConfirm({
      title: 'Delete this scan?',
      message:
        'This removes the scan and its chat from this browser. This cannot be undone.',
      label: 'Delete scan',
      action: () => {
        onDeleteScan(scan.id);
        if (detail?.id === scan.id) setDetail(null);
      },
    });
  }

  function askClearAll() {
    setConfirm({
      title: 'Clear all local history?',
      message:
        'Every scan and chat in this browser will be removed. Your profile and theme stay.',
      label: 'Clear all',
      action: () => {
        onClearAll();
        setDetail(null);
        setSelectedDate('');
      },
    });
  }

  return (
    <section>
      <div className="card-head page-head">
        <div>
          <p className="eyebrow">Your progress</p>
          <h1>History & calendar</h1>
          <p className="muted">
            Every scan is saved in this browser. Use the trend, calendar and
            notes to follow your skin.
          </p>
        </div>
        <div className="row">
          <div className="view-toggle" role="group" aria-label="History view">
            <button
              type="button"
              className={view === 'list' ? 'active' : ''}
              onClick={() => setView('list')}
            >
              List
            </button>
            <button
              type="button"
              className={view === 'calendar' ? 'active' : ''}
              onClick={() => setView('calendar')}
            >
              Calendar
            </button>
          </div>
          <button
            type="button"
            className="btn btn-ghost danger-text"
            onClick={askClearAll}
            disabled={total === 0}
          >
            Clear all
          </button>
        </div>
      </div>

      <div className="card trend-card">
        <div className="card-head compact">
          <div>
            <h2>Severity trend</h2>
            <p className="muted small">
              {total === 0
                ? 'Your trend appears after your first scan.'
                : delta === null
                  ? 'Add one more scan to see the change.'
                  : delta > 0
                    ? `Up ${Math.abs(Math.round(delta))} points since the last scan.`
                    : delta < 0
                      ? `Down ${Math.abs(Math.round(delta))} points since the last scan.`
                      : 'No change since the last scan.'}
            </p>
          </div>
          <div className="trend-score">
            <strong>{total === 0 ? '--' : Math.round(average)}</strong>
            <span className="muted small">/ 100 average</span>
          </div>
        </div>

        <div className="stats-row">
          <div className="stat">
            <span className="value">{total}</span>
            <span className="label">Scans</span>
          </div>
          <div className="stat">
            <span className="value">
              {history.filter((scan) => scan.isUncertain).length}
            </span>
            <span className="label">Low confidence</span>
          </div>
          <div className="stat">
            <span className="value">
              {history[0] ? Math.round(history[0].severity || 0) : '--'}
            </span>
            <span className="label">Latest score</span>
          </div>
        </div>

        {recent.length > 0 && (
          <div className="trend-bars" aria-hidden="true">
            {recent.map((scan) => (
              <div
                key={scan.id}
                className={`trend-bar tier-${scan.tier || 'low'}`}
                style={{
                  height: `${8 + (Math.max(0, Math.min(100, scan.severity)) / 100) * 48}px`,
                }}
                title={`${Math.round(scan.severity)}/100`}
              />
            ))}
          </div>
        )}

        <div style={{ marginTop: 14 }}>
          <SeverityBar
            score={total === 0 ? 0 : average}
            tier={average < 30 ? 'low' : average < 60 ? 'moderate' : 'high'}
            labels
          />
        </div>
      </div>

      <div className="history-toolbar card">
        <input
          type="search"
          className="search-input"
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          placeholder="Search conditions, notes or advice"
          aria-label="Search scans"
        />
        <select
          className="select"
          value={tier}
          onChange={(event) => setTier(event.target.value)}
          aria-label="Filter by severity"
        >
          <option value="">All severity</option>
          <option value="low">Low</option>
          <option value="moderate">Moderate</option>
          <option value="high">High</option>
        </select>
        <label className="check">
          <input
            type="checkbox"
            checked={uncertainOnly}
            onChange={(event) => setUncertainOnly(event.target.checked)}
          />
          Low confidence only
        </label>
        {selectedDate && (
          <button
            type="button"
            className="chip filter-chip"
            onClick={() => setSelectedDate('')}
          >
            {formatDate(selectedDate)} ✕
          </button>
        )}
      </div>

      {view === 'calendar' && (
        <div className={`calendar-layout${selectedDate ? '' : ' single'}`}>
          <div className="card">
            <Calendar
              month={month}
              onMonthChange={setMonth}
              scansByDay={scansByDay}
              selectedDate={selectedDate}
              onSelect={setSelectedDate}
            />
          </div>
          {selectedDate && (
            <div className="card day-panel">
              <h3>{formatDate(selectedDate)}</h3>
              <p className="muted small">
                {scansByDay[selectedDate] || 0} scan
                {scansByDay[selectedDate] === 1 ? '' : 's'} on this day
              </p>
              <div className="history-list">
                {filtered.map((scan) => (
                  <button
                    type="button"
                    className="day-scan"
                    key={scan.id}
                    onClick={() => openDetail(scan)}
                  >
                    <span className={`score-pill tier-${scan.tier || 'low'}`}>
                      {Math.round(scan.severity || 0)}
                    </span>
                    <span>
                      <strong>
                        {prettyLabel(scan.conditions?.join(', ')) ||
                          'No visible issues'}
                      </strong>
                      <span className="muted small">
                        {formatTime(scan.createdAt)} · {tierLabel(scan.tier)}{' '}
                        severity
                      </span>
                    </span>
                  </button>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {view === 'list' && (
        <div className="history-list" style={{ marginTop: 16 }}>
          {filtered.length === 0 && (
            <div className="card empty">
              <div className="empty-icon">🗂️</div>
              <h3>No scans yet</h3>
              <p>{emptyMessage(query, tier, uncertainOnly, selectedDate)}</p>
              {total === 0 && (
                <button
                  type="button"
                  className="btn btn-primary"
                  onClick={onStartScan}
                >
                  Start a scan
                </button>
              )}
            </div>
          )}

          {filtered.map((scan) => (
            <div className="history-item" key={scan.id}>
              <div
                className="history-open"
                role="button"
                tabIndex={0}
                onClick={() => openDetail(scan)}
                onKeyDown={(event) => {
                  if (event.key === 'Enter' || event.key === ' ') {
                    event.preventDefault();
                    openDetail(scan);
                  }
                }}
              >
                <span className={`score-pill tier-${scan.tier || 'low'}`}>
                  {Math.round(scan.severity || 0)}
                </span>
                <span className="history-copy">
                  <strong>
                    {prettyLabel(scan.conditions?.join(', ')) ||
                      'No visible issues'}
                  </strong>
                  <span className="muted small">
                    {relativeDay(scan.createdAt)} · {tierLabel(scan.tier)}{' '}
                    severity
                    {scan.isUncertain ? ' · low confidence' : ''}
                  </span>
                  <SeverityBar score={scan.severity} tier={scan.tier} />
                  {scan.notes && (
                    <span className="notes-preview">Note: {scan.notes}</span>
                  )}
                </span>
              </div>
              <div className="history-actions">
                <button
                  type="button"
                  className="icon-btn"
                  aria-label="Discuss this scan"
                  title="Discuss this scan"
                  onClick={() => onOpenChat(scan)}
                >
                  💬
                </button>
                <button
                  type="button"
                  className="icon-btn danger-text"
                  aria-label="Delete scan"
                  title="Delete scan"
                  onClick={() => askDelete(scan)}
                >
                  🗑
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {detail && (
        <Modal
          title={prettyLabel(detail.conditions?.join(', ')) || 'Scan details'}
          subtitle={`${formatDate(detail.createdAt)} at ${formatTime(
            detail.createdAt,
          )}`}
          onClose={() => setDetail(null)}
          wide
          footer={
            <>
              <button
                type="button"
                className="btn btn-ghost danger-text"
                onClick={() => askDelete(detail)}
              >
                Delete scan
              </button>
              <button
                type="button"
                className="btn btn-primary"
                onClick={() => {
                  const scan = detail;
                  setDetail(null);
                  onOpenChat(scan);
                }}
              >
                Discuss in Chat
              </button>
            </>
          }
        >
          {detail.annotatedImage && (
            <div className="preview">
              <img
                src={`data:${detail.annotatedMime || 'image/webp'};base64,${
                  detail.annotatedImage
                }`}
                alt="Annotated skin photo"
              />
            </div>
          )}
          <div className={`detail-vitals tier-${detail.tier || 'low'}`}>
            <Vitals score={detail.severity} tier={detail.tier} />
            <SeverityBar score={detail.severity} tier={detail.tier} labels />
          </div>
          {Array.isArray(detail.detections) && detail.detections.length > 0 && (
            <div className="badges">
              {detail.detections.map((detection, index) => (
                <span className="chip" key={`${detection.label}-${index}`}>
                  {prettyLabel(detection.label)}
                  <span className="pct">
                    {Math.round((detection.confidence || 0) * 100)}%
                  </span>
                </span>
              ))}
            </div>
          )}
          {detail.recommendations?.summary && (
            <p className="card-text">{detail.recommendations.summary}</p>
          )}
          {Array.isArray(detail.recommendations?.routine) &&
            detail.recommendations.routine.length > 0 && (
              <div className="note-block">
                <h3>Routine</h3>
                <ul>
                  {detail.recommendations.routine.map((step, index) => (
                    <li key={index}>{step}</li>
                  ))}
                </ul>
              </div>
            )}
          <label className="field">
            <span className="field-label">Personal notes</span>
            <textarea
              rows={3}
              value={notes}
              onChange={(event) => {
                setNotes(event.target.value);
                setNoteSaved(false);
              }}
              placeholder="Products used, itching, changes you notice..."
            />
          </label>
          <div className="row">
            <button
              type="button"
              className="btn btn-secondary btn-sm"
              onClick={saveNotes}
            >
              Save note
            </button>
            {noteSaved && <span className="saved-note">Note saved</span>}
          </div>
        </Modal>
      )}

      {confirm && (
        <Modal
          title={confirm.title}
          subtitle="This action affects local data only."
          onClose={() => setConfirm(null)}
          footer={
            <>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => setConfirm(null)}
              >
                Cancel
              </button>
              <button
                type="button"
                className="btn btn-danger"
                onClick={() => {
                  confirm.action();
                  setConfirm(null);
                }}
              >
                {confirm.label}
              </button>
            </>
          }
        >
          <p>{confirm.message}</p>
        </Modal>
      )}
    </section>
  );
}
