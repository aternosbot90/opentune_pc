import React from 'react';
import { usePlayer } from '../context/PlayerContext';

export default function StatsView() {
  const { playCount, recent, liked, playlists } = usePlayer();
  const counts = {};
  recent.forEach((t) => {
    const a = (t.artist || '').split(',')[0].trim();
    if (a) counts[a] = (counts[a] || 0) + 1;
  });
  const top = Object.entries(counts).sort((a, b) => b[1] - a[1]).slice(0, 8);

  return (
    <div className="view-stack">
      <div className="section-head"><h2>Listening Stats</h2></div>
      <div className="stats-grid">
        <div className="glass-card stat-card"><strong>{playCount || recent.length}</strong><span className="muted small">Plays</span></div>
        <div className="glass-card stat-card"><strong>{liked.length}</strong><span className="muted small">Liked</span></div>
        <div className="glass-card stat-card"><strong>{playlists.length}</strong><span className="muted small">Playlists</span></div>
      </div>
      <div className="section-head"><h3>Top Artists</h3></div>
      <div className="playlist-list">
        {top.length > 0 ? top.map(([name, c]) => (
          <div key={name} className="track-row">
            <div className="track-info">
              <div className="track-title">{name}</div>
              <div className="track-sub">{c} play{c === 1 ? '' : 's'}</div>
            </div>
          </div>
        )) : <div className="muted small">Listen to more songs to see your top artists.</div>}
      </div>
    </div>
  );
}
