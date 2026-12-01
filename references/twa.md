# Trusted Web Activity (TWA)

A TWA shows your hosted PWA full-screen in Chrome, with no browser UI. It is lighter than
Capacitor but stricter and depends on Chrome being installed.

## When it fits

Use a TWA when all of these are true:

- The app is already a PWA served over **https** with a web app manifest and a service worker.
- It works fine online; you don't need bundled assets.
- You want a tiny APK and updates without store releases.
- You accept a Chrome dependency (the app renders with the user's Chrome, not a bundled WebView).

Otherwise Capacitor is more predictable (bundled assets, no Chrome requirement, plugin access).

## Build with Bubblewrap

```bash
npm install -g @bubblewrap/cli
bubblewrap init --manifest https://app.example.com/manifest.webmanifest
bubblewrap build
```

Bubblewrap needs a **JDK and the Android SDK**, which is the same constraint as any Android
build: run it in CI (Ubuntu x86_64) if your machine is ARM. See `android-build.yml` for the SDK
installation steps.

Outputs: `app-release-signed.apk` and `app-release-bundle.aab`.

## Digital Asset Links (required)

Without this, the app opens with a browser address bar instead of full-screen. Serve
`https://app.example.com/.well-known/assetlinks.json`:

```json
[{
  "relation": ["delegate_permission/common.handle_all_urls"],
  "target": {
    "namespace": "android_app",
    "package_name": "com.example.app",
    "sha256_cert_fingerprints": ["AA:BB:..."]
  }
}]
```

The fingerprint is your **app signing** certificate (Play App Signing → the SHA-256 under
"App signing key certificate", not the upload key). Verify it with:

```bash
bubblewrap fingerprint info
```

## Play submission

A TWA is a thin wrapper; Play requires it to offer more than a browser shortcut. Add offline
handling, push notifications, or native integrations, otherwise expect the "minimum
functionality" rejection.

## PWABuilder

<https://www.pwabuilder.com> generates a TWA package in the browser without a local SDK: paste
the URL, download the Android package. Convenient for a quick APK, but the result must still be
signed and the asset links configured as above.
