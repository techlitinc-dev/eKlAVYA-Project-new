import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { fileURLToPath } from 'node:url';

export default defineConfig({
  plugins: [react(), tailwindcss()],
  resolve: {
    alias: {
      // Node's SSR resolution of react-router-dom v7 picks the CJS build whose
      // getter-based exports defeat cjs-module-lexer ("Named export not found"
      // in the component test suite). Pin the ESM build; the browser bundler
      // resolves the same file via the package's import condition anyway.
      'react-router-dom': fileURLToPath(
        new URL('./node_modules/react-router-dom/dist/index.mjs', import.meta.url)
      ),
    },
  },
  server: {
    port: 3000,
    host: '0.0.0.0',
    proxy: {
      '/api': {
        target: 'http://localhost:8000',
        changeOrigin: true,
      },
      '/health': {
        target: 'http://localhost:8000',
        changeOrigin: true,
      },
    },
  },
  // The node --test suite runs components through vite's SSR runner, which
  // otherwise resolves react-router-dom v7 to its CJS build and loses named
  // exports (useSearchParams etc.). The resolve.alias above pins the ESM build.
});
