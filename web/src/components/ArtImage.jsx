import React, { useEffect, useState } from 'react';

export default function ArtImage({ src, fallback, alt = '', className = '', loading = 'lazy' }) {
  const [imgSrc, setImgSrc] = useState(src || '/icon.png');
  const [triedFb, setTriedFb] = useState(false);

  useEffect(() => {
    setImgSrc(src || '/icon.png');
    setTriedFb(false);
  }, [src]);

  return (
    <img
      src={imgSrc}
      alt={alt}
      className={className}
      loading={loading}
      onError={() => {
        if (!triedFb && fallback && fallback !== imgSrc) {
          setTriedFb(true);
          setImgSrc(fallback);
        } else if (imgSrc !== '/icon.png') {
          setImgSrc('/icon.png');
        }
      }}
    />
  );
}
