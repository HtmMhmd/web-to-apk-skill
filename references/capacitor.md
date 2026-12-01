# Capacitor notes

Capacitor copies your built web files into a native shell and serves them from
`https://localhost` in a WebView. Everything below applies to any project using it.

## Config

`capacitor.config.json` (or `.ts` if the project has TypeScript):

```json
{
  "appId": "com.example.app",
  "appName": "My App",
  "webDir": "dist",
  "server": { "androidScheme": "https" },
  "android": { "allowMixedContent": false }
}
```

| Field | Meaning |
| --- | --- |
| `appId` | Permanent reverse-DNS identity. Changing it makes a different app. |
| `appName` | Display name written into Android resources. |
| `webDir` | Build output copied into the APK. Must exist when `cap sync` runs. |
| `server.url` | Load the app from a remote URL instead of bundled files (WebView shell). |
| `server.cleartext` | Allow plain http to `server.url`. Development only. |
| `server.androidScheme` | Origin scheme for bundled files; `https` (default) or `http`. |

`npx cap sync android` = copy `webDir` + update native dependencies. Run it after every web
build. `npx cap copy android` copies assets only; `npx cap update android` updates plugins only.

## Origins, CORS and cookies

| Platform | WebView origin |
| --- | --- |
| Android | `https://localhost` |
| iOS | `capacitor://localhost` |
| Browser | `http://localhost:5173` (dev) |

The server must allow those origins. Cookies with `SameSite=Strict` or `Secure` on plain http
are dropped; prefer bearer tokens in `Authorization`.

`@capacitor/core` exposes `CapacitorHttp`, which performs requests natively and bypasses CORS
(no Origin header). Use it only when the API cannot allow the origin:

```ts
import { CapacitorHttp } from '@capacitor/core'
const res = await CapacitorHttp.get({ url: 'https://api.example.com/items' })
```

## Routing

Bundled files are served by a local server that resolves existing files, so deep links only work
if the file exists. Use hash history (`createHashRouter`, `createWebHashHistory`) or treat the
app as a single page. `file://` is not used and should not be reintroduced.

## Plugins worth knowing

| Package | Use |
| --- | --- |
| `@capacitor/app` | Back button, app state, deep links |
| `@capacitor/status-bar` | Status bar color and overlay |
| `@capacitor/preferences` | Small key/value storage (native) |
| `@capacitor/filesystem` | Read/write files outside the WebView sandbox |
| `@capacitor/share` | Android share sheet |
| `@capacitor/camera` | Camera and photo picker |
| `@capacitor/haptics` | Vibration feedback |
| `@capacitor/push-notifications` | Requires Firebase configuration |
| `@capacitor-community/sqlite` | Real native SQLite instead of WASM |

After installing a plugin: `npx cap sync android`. Plugins also work on the web with fallbacks,
which makes browser testing possible.

## Icons and splash screens

```bash
npx @capacitor/assets generate --android \
  --iconBackgroundColor '#0f1115' --splashBackgroundColor '#0f1115'
```

Source files live in `assets/` (or `resources/`): easy mode needs `icon.png` (1024×1024) and
optionally `icon-dark.png`; full control uses `icon-only.png`, `icon-foreground.png`,
`icon-background.png`, `splash.png` (2732×2732). The tool writes every density into
`android/app/src/main/res/`; commit those files.

## Permissions

Add to `android/app/src/main/AndroidManifest.xml`, request at runtime via the plugin:

```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
```

Android 13+ needs runtime notification permission; Android 8.0 (API 26) is Capacitor's minimum.

## Versioning

`android/app/build.gradle`: `versionCode` (integer, must increase for every store upload) and
`versionName` (shown to users). `applicationId` is the installed identity.

## Debugging

- Chrome on a desktop: `chrome://inspect` with the device connected over adb.
- Logs: `adb logcat -s Capacitor:V CapacitorConsole:V chromium:*`.
- Inside the app: `console.log` appears in logcat when the WebView is debuggable (debug builds).
- A blank screen is nearly always a wrong `webDir`, a missing `cap sync`, or absolute asset
  paths (`base: '/'`) — check `adb logcat` for 404s.

## APK vs AAB

| Format | Use |
| --- | --- |
| `.apk` | Sideloading, testing, internal distribution |
| `.aab` | Google Play upload (Play generates per-device APKs) |

`assembleDebug`, `assembleRelease`, `bundleRelease` are the Gradle tasks.
