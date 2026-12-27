import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import path from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);

// Runs Vercel serverless functions (web/api/*.js) locally during `npm run dev`
function localApiPlugin() {
  return {
    name: 'opentune-local-api',
    configureServer(server) {
      server.middlewares.use((req, _res, next) => {
        if (req.url === '/branding' || req.url === '/branding/') req.url = '/branding/index.html';
        else if (req.url === '/branding/privacy' || req.url === '/privacy') req.url = '/branding/privacy.html';
        else if (req.url === '/branding/terms' || req.url === '/terms') req.url = '/branding/terms.html';
        next();
      });
      server.middlewares.use(async (req, res, next) => {
        if (!req.url || !req.url.startsWith('/api/')) return next();
        const urlObj = new URL(req.url, 'http://localhost');
        const fnName = urlObj.pathname.replace(/^\/api\//, '').replace(/[^a-zA-Z0-9_-]/g, '');
        if (!fnName) return next();

        const fnPath = path.resolve(process.cwd(), 'api', `${fnName}.js`);
        try {
          delete require.cache[require.resolve(fnPath)];
          const handler = require(fnPath);

          // Parse query
          const query = Object.fromEntries(urlObj.searchParams.entries());
          // Parse body for POST
          let rawBody = '';
          if (req.method === 'POST' || req.method === 'PUT') {
            rawBody = await new Promise((resolve) => {
              let data = '';
              req.on('data', (chunk) => { data += chunk; });
              req.on('end', () => resolve(data));
            });
          }

          const mockReq = {
            method: req.method,
            headers: req.headers,
            query,
            body: rawBody,
          };

          const mockRes = {
            statusCode: 200,
            setHeader(k, v) { res.setHeader(k, v); },
            status(code) { this.statusCode = code; res.statusCode = code; return this; },
            json(obj) {
              if (!res.getHeader('Content-Type')) res.setHeader('Content-Type', 'application/json');
              res.end(JSON.stringify(obj));
            },
            send(data) { res.end(data); },
            end(txt = '') { res.end(txt); },
          };

          await handler(mockReq, mockRes);
        } catch (err) {
          res.statusCode = 500;
          res.setHeader('Content-Type', 'application/json');
          res.end(JSON.stringify({ ok: false, error: err.message }));
        }
      });
    },
  };
}

export default defineConfig({
  plugins: [react(), localApiPlugin()],
  base: '/',
  server: {
    host: true,
    port: 5173,
  },
  build: {
    outDir: 'dist',
    emptyOutDir: true,
    sourcemap: false,
    rollupOptions: {
      output: {
        manualChunks: {
          'react-vendor': ['react', 'react-dom'],
          'motion-vendor': ['framer-motion'],
          'icons-vendor': ['lucide-react'],
        },
      },
    },
  },
});
