import React, { useEffect, useState } from 'react';

function extractYtId(url) {
  const m = String(url || '').match(/i\.ytimg\.com\/vi(?:_webp)?\/([a-zA-Z0-9_-]{11})\//);
  return m ? m[1] : '';
}

export default function ArtImage({ src, fallback, alt = '', className = '', style, loading = 'lazy' }) {
  const [imgSrc, setImgSrc] = useState(src || '/icon.png');
  const [step, setStep] = useState(0);

  useEffect(() => {
    setImgSrc(src || '/icon.png');
    setStep(0);
  }, [src]);

  const advanceFallback = () => {
    const vid = extractYtId(imgSrc) || extractYtId(src) || extractYtId(fallback);
    if (step === 0 && fallback && fallback !== imgSrc) {
      setStep(1);
      setImgSrc(fallback);
    } else if (step < 2 && vid) {
      setStep(2);
      setImgSrc(`https://i.ytimg.com/vi/${vid}/hqdefault.jpg`);
    } else if (step < 3 && vid) {
      setStep(3);
      setImgSrc(`https://i.ytimg.com/vi/${vid}/mqdefault.jpg`);
    } else if (imgSrc !== '/icon.png') {
      setStep(4);
      setImgSrc('/icon.png');
    }
  };

  return (
    <img
      src={imgSrc}
      alt={alt}
      className={className}
      style={style}
      loading={loading}
      referrerPolicy="no-referrer"
      onLoad={(e) => {
        const img = e.currentTarget;
        if ((img.naturalWidth === 120 && img.naturalHeight === 90) || img.naturalWidth === 0) {
          advanceFallback();
        }
      }}
      onError={advanceFallback}
    />
  );
}
