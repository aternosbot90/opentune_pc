import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { viteSingleFile } from 'vite-plugin-singlefile';
import fs from 'node:fs';
import path from 'node:path';

const miniModelJson = fs.readFileSync(
  path.resolve(process.cwd(), 'public/models/opentune-mini-v2.json'),
  'utf8'
);
const iconBase64 = fs
  .readFileSync(path.resolve(process.cwd(), 'public/icon.png'))
  .toString('base64');
const iconDataUrl = `data:image/png;base64,${iconBase64}`;

function inlineAssetsHtmlPlugin() {
  return {
    name: 'opentune-inline-assets-html',
    transformIndexHtml(html) {
      return html
        .replace(/href="\/icon\.png"/g, `href="${iconDataUrl}"`)
        .replace(/<link rel="manifest" href="\/manifest\.json" \/>\s*/g, '');
    },
  };
}

export default defineConfig({
  plugins: [react(), viteSingleFile(), inlineAssetsHtmlPlugin()],
  publicDir: false,
  define: {
    'window.__OPENTUNE_SINGLEFILE__': 'true',
    'window.__OPENTUNE_MINI_MODEL__': miniModelJson,
    'window.__OPENTUNE_ICON_DATA_URL__': JSON.stringify(iconDataUrl),
  },
  base: './',
  build: {
    outDir: 'dist-singlefile',
    emptyOutDir: true,
    assetsInlineLimit: 100000000,
    chunkSizeWarningLimit: 100000,
    cssCodeSplit: false,
  },
});
