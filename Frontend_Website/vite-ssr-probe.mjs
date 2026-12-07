import { createServer } from 'vite';
const server = await createServer({ server: { middlewareMode: true }, appType: 'custom', logLevel: 'silent' });
try {
  const mod = await server.ssrLoadModule('react-router-dom');
  console.log('loaded OK, useSearchParams =', typeof mod.useSearchParams);
} catch (e) {
  console.log('FAILED:', e.message.split('\n')[0]);
}
await server.close();
