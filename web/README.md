# صندوق الدنيا — Web Preview

This independent browser preview uses the original Egyptian artwork and hls.js (Apache-2.0, included in dist/vendor). IPTVnator is a design/workflow reference, not copied source. No playlists or media are supplied.

```sh
cd web
npm ci --ignore-scripts
npm test
npm run build
npm start
```

Open http://localhost:4173. `dist/` is the static build; the local server binds only loopback by default and applies restrictive security headers. For a future static HTTPS deployment, reproduce these headers from server.mjs. The manifest supports standalone browser presentation when supported; offline playback is not provided.

Supported: HTTPS M3U uploads and URLs, direct HTTPS Xtream Codes catalog and series where provider CORS permits, native HTML video and hls.js adaptive streams, user-selected internet radio and Cairo Quran. Source data and favorites are session-memory only; no passwords, URLs, credentials or habits are persisted/transmitted to a Sandok backend. Catalog calls and streams go directly to the provider. CORS and mixed-content protections are deliberately not bypassed. No server proxy, unsupported HTTP/MKV conversion, multiple source persistence, synchronized Mac data, production hosting or service availability guarantee. Use only authorized sources.

For future deployment, configure authenticated tenant isolation, restricted allowed-provider egress, secure secret storage, rate/connection limits and media relay security before exposing any provider integration server.
