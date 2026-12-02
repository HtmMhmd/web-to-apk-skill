---
name: Web to APK
description: Convert a web app (static site or a Vite/React/Vue/Svelte/Astro/Next/Node.js project) into an installable Android APK with Capacitor. Use when asked to package a website or Node.js/web app as an Android app or APK. Covers project detection, remote Node backends, icons, signing, building and running the app in GitHub Actions (including an Android emulator), which also covers hosts without an Android SDK such as ARM Linux.
---

# Web to APK

Package a web project as an Android app, then build, run and deliver it from CI.

## Two build paths

| Path | Use when |
| --- | --- |
| **CI** (`ci-build.sh`, `ci-run.sh`) | Default. Works everywhere, including ARM Linux / this phone, which has no Android SDK (Google publishes no linux-aarch64 build-tools) and often under 2 GB free RAM. |
| **Local** (`build-local.sh`) | x86_64 Linux/macOS/Windows with Android Studio or `ANDROID_HOME` set, JDK 17+. |

Never claim a Gradle build will run on an ARM host without an SDK; point at CI instead.

## Quick start

```bash
bash scripts/detect.sh <project>                      # what is it?
bash scripts/init-capacitor.sh <project> com.example.app "My App" dist
bash scripts/ci-build.sh <project>                    # APK → /sdcard/Download
bash scripts/ci-run.sh <project> --emulator           # run it → screenshots + APK
```

All scripts support `-h`. `init-capacitor.sh` also takes `--dry-run` and `--no-install`.

## 1. Decide what the app is

`detect.sh` answers the only architectural question: **does the app need its own Node server?**

| Case | Strategy |
| --- | --- |
| Static frontend (Vite/React/Vue/Svelte/Astro/plain HTML) with no server, or a hosted backend | Capacitor bundles the built files; API calls use an absolute URL. |
| Node server does the work (Express/EJS, Fastify, Nest, Next API routes, Nuxt SSR) | The APK cannot run Node. Host the server and either (a) ship a WebView shell via `server.url`, or (b) split UI from API. See `references/node-server.md`. |
| Already a PWA on https | Optional TWA in `references/twa.md`; Capacitor is usually less trouble and needs no Chrome. |

`nodejs-mobile` exists but is unmaintained; do not use it.

## 2. Scaffold Capacitor

```bash
bash scripts/init-capacitor.sh <project> <appId> <appName> [webDir]
```

- `appId`: reverse-DNS, lowercase, ≥2 segments, no Java keywords. Permanent for the installed app.
- `webDir`: `dist`, `build`, `out`, `www`, `public` — whatever the build emits.
- The script installs `@capacitor/core`, `@capacitor/android`, `@capacitor/cli`, writes
  `capacitor.config.json` (`.ts` only if the project already has TypeScript), runs
  `cap add android` and `cap sync`.

Then:

1. Build: `npm run build` (set a relative base — `base: './'` in Vite).
2. Point API calls at an absolute URL injected at build time (`VITE_API_BASE_URL`).
3. `npx cap sync android` after **every** web build.
4. Icons: `npx @capacitor/assets generate --android` with `assets/icon.png` (1024²).
5. Name/version: `android/app/src/main/res/values/strings.xml`,
   `versionCode`/`versionName` in `android/app/build.gradle`.

Details, plugins, permissions and debugging: `references/capacitor.md`.

## 3. Build the APK in CI

```bash
bash scripts/ci-build.sh <project>
```

Needs `gh auth login` and an `origin` remote. It installs `templates/android-build.yml` into
`.github/workflows/`, commits/pushes, triggers the run, waits, downloads `app-debug-apk` and
copies the APK to `/sdcard/Download` (or `--output DIR`), notifying via `omalauncher` when
available. For monorepos set `APP_DIR` in the workflow.

Debug APKs are signed with CI's throwaway key: installable, not publishable. Release signing:
`references/signing-release.md`.

## 4. Run the app in CI

Local browser and emulator runs are often impossible (no Chromium, no KVM, no SDK). CI has both:

```bash
bash scripts/ci-run.sh <project>              # headless Chromium against the real build
bash scripts/ci-run.sh <project> --emulator   # + Android emulator, installs and launches the APK
```

It installs `templates/app-ci.yml`, and downloads the artifacts:

| Artifact | Content |
| --- | --- |
| `web-smoke` | `web.png` screenshot + `web-report.json` (page errors, console errors, visible text) |
| `app-debug-apk` | the installable APK |
| `emulator-screenshot` | `emulator.png` + logcat, only with `--emulator` |

The web job fails on blank pages and uncaught JS errors; console errors are reported but not
fatal. Add app-specific steps (fill a form, click through a flow) in `tests/app-smoke.mjs`:

```js
export default async function (page) {
  await page.fill('#text', 'hello')
  await page.click('#add')
  await page.waitForSelector('.row')
}
```

The emulator job boots API 30 x86_64, installs the debug APK, launches `MainActivity`, checks the
process is alive and screenshots the device. It needs `/dev/kvm`, which GitHub's Ubuntu runners
provide.

## 5. Verify before handing the APK over

- `unzip -l app.apk` shows `assets/public/index.html` and is > 1 MB.
- Manifest says what you expect: `minSdkVersion` (26 = Android 8.0), `targetSdkVersion`,
  `applicationId`, `versionCode`.
- It installs (a signature change or lower `versionCode` gives "App not installed").
- It opens to the app, not a blank screen (blank = wrong `webDir` or missing `cap sync`).
- Data loads over https; cleartext http only with `server.cleartext` for development.
- Back button goes back inside the app, not straight out.

## Pitfalls

- **Blank white screen**: wrong `webDir`, `cap sync` before the build, or absolute asset paths.
- **CORS**: the WebView origin is `https://localhost` (`capacitor://localhost` on iOS). Allow it,
  or use `CapacitorHttp`. Cookies are unreliable; prefer bearer tokens.
- **Cleartext blocked** on Android 9+: use https.
- **Deep links/refresh 404**: hash routing, or make the server return `index.html`.
- **`android-actions/setup-android` fails** with `Failed to find package 'tools'`: that action
  installs a package Google removed. The templates call the runner's own `sdkmanager`.
- **`platforms;android-37` does not exist**: newer APIs ship as `android-37.0`; the template
  accepts either name.
- **A `.ts` Capacitor config needs TypeScript**; otherwise `cap` errors with "Could not find
  installation of TypeScript". The scaffold writes JSON unless TypeScript is present.
- **npm 12 blocks install scripts**: `npx cap doctor`, then
  `npm install-scripts approve <pkg> && npm rebuild`.
- **Emulator job times out, log says "Software CPU emulation (-accel off) is not supported"**:
  the emulator action defaults to `disable-linux-hw-accel: auto` and falls back to software
  emulation, which current emulator builds refuse. Enable `/dev/kvm` with the udev rule (in the
  template) and set `disable-linux-hw-accel: false`.
- **Emulator launches `/.MainActivity`**: the action runs `script:` line by line, so a variable
  set on one line is gone on the next. Export it through `$GITHUB_ENV` (the template reads
  `applicationId` in its own step).
- **Play**: needs a signed AAB, increasing `versionCode`, and a current `targetSdk`; a plain
  website wrapper is rejected for minimum functionality.

## Files

- `scripts/detect.sh` — framework, server dependencies, `webDir`, strategy (`--json` for machines).
- `scripts/init-capacitor.sh` — Capacitor + Android platform, validated `appId`.
- `scripts/build-local.sh` — Gradle build where an SDK exists.
- `scripts/ci-build.sh` — CI build, returns the APK.
- `scripts/ci-run.sh` — CI run: headless browser and optional emulator, returns screenshots.
- `templates/android-build.yml` — APK workflow (Node 24, JDK 21, SDK autodetect).
- `templates/app-ci.yml` — run workflow (Playwright + Android emulator).
- `references/capacitor.md`, `references/node-server.md`, `references/signing-release.md`,
  `references/twa.md`.
- `tests/` — shell test suite (`bash tests/run.sh`), also run by `.github/workflows/test.yml`.
