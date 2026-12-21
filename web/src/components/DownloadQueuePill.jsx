import React, { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { CheckCircle2, ChevronDown, ChevronUp, Download, Loader2, X, AlertCircle } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

export default function DownloadQueuePill() {
  const { downloadQueue, clearDownloadQueue, retryFailedDownloads } = usePlayer();
  const [expanded, setExpanded] = useState(false);

  if (!downloadQueue.length) return null;

  const doneCount = downloadQueue.filter((d) => d.status === 'done').length;
  const errCount = downloadQueue.filter((d) => d.status === 'error').length;
  const activeCount = downloadQueue.filter((d) => d.status === 'downloading' || d.status === 'queued').length;
  const totalPct = Math.round(
    downloadQueue.reduce((acc, d) => acc + (d.status === 'done' ? 100 : d.progress || 0), 0) / downloadQueue.length
  );

  return (
    <div className="dl-queue-wrap">
      <AnimatePresence>
        {expanded && (
          <motion.div
            key="dl-drawer"
            className="dl-queue-drawer glass-card"
            initial={{ opacity: 0, y: 12, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 12, scale: 0.96 }}
          >
            <div className="section-head" style={{ marginBottom: 6 }}>
              <strong style={{ fontSize: '0.9rem' }}>
                Downloads ({doneCount}/{downloadQueue.length})
              </strong>
              <div className="btn-row">
                {errCount > 0 && (
                  <button
                    type="button"
                    className="pill-btn compact-pill"
                    onClick={retryFailedDownloads}
                  >
                    Retry ({errCount})
                  </button>
                )}
                <button
                  type="button"
                  className="pill-btn compact-pill"
                  onClick={() => { clearDownloadQueue(); setExpanded(false); }}
                >
                  <X size={13} /> Clear
                </button>
              </div>
            </div>
            <div className="dl-queue-list">
              {downloadQueue.map((item) => (
                <div key={item.id} className="dl-queue-row">
                  <div className="dl-queue-row-top">
                    <span className="dl-queue-title">{item.title}</span>
                    <span className="dl-queue-pct">
                      {item.status === 'done' ? (
                        <CheckCircle2 size={14} style={{ color: '#4ade80' }} />
                      ) : item.status === 'error' ? (
                        <AlertCircle size={14} style={{ color: 'var(--accent)' }} />
                      ) : item.status === 'downloading' ? (
                        `${item.progress || 0}%`
                      ) : (
                        'Queued'
                      )}
                    </span>
                  </div>
                  <div className="dl-progress-track">
                    <div
                      className="dl-progress-fill"
                      style={{
                        width: `${item.status === 'done' ? 100 : item.progress || 0}%`,
                        background: item.status === 'done' ? '#4ade80' : item.status === 'error' ? 'var(--accent)' : undefined,
                      }}
                    />
                  </div>
                </div>
              ))}
            </div>
          </motion.div>
        )}
      </AnimatePresence>

      <button
        type="button"
        className="dl-queue-pill"
        onClick={() => setExpanded((v) => !v)}
      >
        {activeCount > 0 ? <Loader2 size={15} className="spin" /> : <Download size={15} />}
        <span>
          {activeCount > 0
            ? `Downloading ${doneCount + 1}/${downloadQueue.length} • ${totalPct}%`
            : `Downloaded ${doneCount}/${downloadQueue.length}`}
        </span>
        {expanded ? <ChevronDown size={14} /> : <ChevronUp size={14} />}
      </button>
    </div>
  );
}
