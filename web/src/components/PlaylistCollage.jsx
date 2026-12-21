import React from 'react';
import { Heart, ListMusic } from 'lucide-react';
import ArtImage from './ArtImage';

export default function PlaylistCollage({ tracks = [], isLiked = false, size = 60 }) {
  const uniqueThumbs = [];
  const seen = new Set();
  for (const t of tracks) {
    const src = t?.thumbnail;
    if (src && src !== '/icon.png' && !seen.has(src)) {
      seen.add(src);
      uniqueThumbs.push({ src, fb: t.rawThumbnail });
      if (uniqueThumbs.length === 4) break;
    }
  }

  if (uniqueThumbs.length >= 4) {
    return (
      <div className="pl-collage" style={{ width: size, height: size }}>
        {uniqueThumbs.map((img, i) => (
          <ArtImage key={i} src={img.src} fallback={img.fb} alt="" />
        ))}
      </div>
    );
  }

  if (uniqueThumbs.length >= 1) {
    return (
      <div className="pl-collage single" style={{ width: size, height: size }}>
        <ArtImage src={uniqueThumbs[0].src} fallback={uniqueThumbs[0].fb} alt="" />
      </div>
    );
  }

  return (
    <div className="pl-collage empty" style={{ width: size, height: size }}>
      {isLiked ? <Heart size={24} fill="currentColor" /> : <ListMusic size={24} />}
    </div>
  );
}
