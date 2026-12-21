import React from 'react';
import { usePlayer } from '../context/PlayerContext';
import ArtImage from '../components/ArtImage';

export default function HistoryView() {
  const { recent, playTrack, clearHistory } = usePlayer();

  return (
    <div className="view-stack">
      <div className="section-head">
        <h2>History</h2>
        <button type="button" className="pill-btn" onClick={clearHistory}>Clear</button>
      </div>
      <div className="track-list">
        {recent.length > 0 ? recent.map((t, i) => (
          <div key={`${t.id}-${i}`} className="track-row" onClick={() => playTrack(t, recent, i)}>
            <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
            <div className="track-info">
              <div className="track-title">{t.title}</div>
              <div className="track-sub">{t.artist || ''}</div>
            </div>
            <button type="button" className="primary-btn compact">Play</button>
          </div>
        )) : <div className="muted small">No listening history yet.</div>}
      </div>
    </div>
  );
}
