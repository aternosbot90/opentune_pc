import React from 'react';

export default function AiBotIcon({ size = 18, className = '' }) {
  return (
    <svg
      className={`ai-bot-svg ${className}`}
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <g className="bot-body">
        <line x1="12" y1="2.5" x2="12" y2="5.5" />
        <circle cx="12" cy="2" r="1" fill="currentColor" stroke="none" />
        <rect x="5.5" y="5.5" width="13" height="9" rx="3.5" fill="currentColor" fillOpacity="0.16" />
        <circle cx="9.5" cy="10" r="1.15" fill="currentColor" stroke="none" />
        <circle cx="14.5" cy="10" r="1.15" fill="currentColor" stroke="none" />
        <path d="M9.5 12.6c.8.6 4.2.6 5 0" />
        <rect x="7.5" y="15.5" width="9" height="5.5" rx="2.2" fill="currentColor" fillOpacity="0.16" />
        <path d="M7.5 17.2l-2.8-1.5" />
        <g className="bot-arm-wave">
          <path d="M16.5 17l3.2-2.6" />
          <circle cx="20.2" cy="14" r="1" fill="currentColor" stroke="none" />
        </g>
      </g>
    </svg>
  );
}
