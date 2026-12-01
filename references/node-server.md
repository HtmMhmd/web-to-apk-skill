# When the app is a Node.js server

An APK cannot run Node.js. Android runs Java/Kotlin (or Dart/JS in other frameworks); there is no
supported way to embed a Node runtime in a modern app. Node's mobile port (`nodejs-mobile`) is
unmaintained and cannot be published to Play reliably.

So a "Node.js web app" has to be split. Pick one of these.

## A. Static UI + hosted API (best)

Keep the server where it already runs (VPS, Fly, Render, Railway, your own machine) and ship
the UI as a static build.

1. Build the frontend to static files (`vite build`, `next export`, …).
2. Replace relative API calls with an absolute base URL injected at build time.
3. Allow the WebView origin on the server.

```js
// client
const API = import.meta.env.VITE_API_BASE_URL
await fetch(`${API}/api/items`, { headers: { Authorization: `Bearer ${token}` } })
```

```js
// express
app.use(cors({ origin: ['https://localhost', 'capacitor://localhost', 'http://localhost:5173'] }))
```

```js
// fastify
await app.register(import('@fastify/cors'), { origin: ['https://localhost', 'capacitor://localhost'] })
```

This gives an offline-capable shell, fast startup, and no CORS surprises if you configure the
origin list once.

## B. WebView shell pointed at the hosted site

Smallest change: the APK is a window onto the deployed site.

```json
{ "appId": "com.example.app", "appName": "Example", "webDir": "www",
  "server": { "url": "https://app.example.com" } }
```

Use it when the app is inherently online, server-rendered, or you want instant updates without
store releases. Trade-offs: needs network at launch (cache a fallback page), no App Store-style
offline behaviour, and Play requires the shell to add value beyond a browser (it will reject a
plain website wrapper). `webDir` still needs a directory; an empty one with a loading page works.

## C. Static export of an SSR framework

Next, Nuxt, SvelteKit and Astro can all pre-render to static files:

| Framework | Command | `webDir` |
| --- | --- | --- |
| Next | `output: 'export'` + `next build` | `out` |
| Nuxt | `nuxt generate` | `.output/public` |
| SvelteKit | `adapter-static` | `build` |
| Astro | `output: 'static'` | `dist` |

Server-only features (API routes, server actions, cookies at render time) are lost; move them to
the API.

## Auth, cookies, WebSockets

- Bearer tokens in a header work everywhere. Cookies need `SameSite=None; Secure` and https.
- `localStorage` in the WebView is per-app and persists across restarts, but is wiped when the
  user clears app data.
- WebSockets work in the WebView; the origin header is still `https://localhost`.
- OAuth redirects: register a custom scheme (`com.example.app://callback`) and handle it with
  `@capacitor/app` `appUrlOpen`.

## Offline

- Static assets are inside the APK, so they always load.
- Cache API responses in IndexedDB (or use a small service worker for the web build).
- Queue writes and flush them when the network returns; a plain `fetch` fails silently offline
  unless handled.
