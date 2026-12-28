import React from 'react';
import { createRoot } from 'react-dom/client';
import { Analytics } from '@vercel/analytics/react';
import App from './App';
import './index.css';

if (typeof window !== 'undefined' && (window.location.protocol === 'capacitor:' || window.Capacitor?.isNativePlatform?.())) {
  const origFetch = window.fetch.bind(window);
  const API_ORIGIN = 'https://opentunepc-web.vercel.app';
  window.fetch = (input, init) => {
    if (typeof input === 'string' && input.startsWith('/api/')) {
      return origFetch(`${API_ORIGIN}${input}`, init);
    }
    return origFetch(input, init);
  };
}

class ErrorBoundary extends React.Component {
  constructor(props) {
    super(props);
    this.state = { error: null };
  }
  static getDerivedStateFromError(error) {
    return { error };
  }
  render() {
    if (this.state.error) {
      return (
        <div style={{ padding: 24, color: '#fff', background: '#0c0809', minHeight: '100vh', fontFamily: 'sans-serif' }}>
          <h2>OpenTune encountered an error</h2>
          <pre style={{ whiteSpace: 'pre-wrap', color: '#ff8a9b', fontSize: 13 }}>
            {String(this.state.error?.message || this.state.error)}
          </pre>
          <button
            type="button"
            onClick={() => location.reload()}
            style={{ marginTop: 12, padding: '10px 18px', borderRadius: 999, border: 'none', background: '#fa2d48', color: '#fff', fontWeight: 700 }}
          >
            Reload
          </button>
        </div>
      );
    }
    return this.props.children;
  }
}

createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <ErrorBoundary>
      <App />
      <Analytics />
    </ErrorBoundary>
  </React.StrictMode>
);

if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('/sw.js').catch(() => {});
}
