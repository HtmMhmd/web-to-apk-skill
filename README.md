# Web to APK — an OpenCode skill

Turn a web project into an Android APK, and build/run it in GitHub Actions.

Built for the common awkward case: a machine that can run Node but has no Android SDK (ARM
Linux, Chromebook, a phone running a Linux userland). The heavy work — Gradle, the emulator,
a headless browser — happens in CI; your machine only scaffolds, pushes and downloads.

```
detect ──▶ init-capacitor ──▶ ci-build ──▶ APK in /sdcard/Download
                          └──▶ ci-run   ──▶ screenshots + APK (web and/or emulator)
```

## Install

As an OpenCode skill (global):

```bash
git clone https://github.com/HtmMhmd/web-to-apk-skill ~/.config/opencode/skills/web-to-apk
```

Or point OpenCode at the checkout in `opencode.json`:

```jsonc
{ "$schema": "https://opencode.ai/config.json", "skills": ["~/src/web-to-apk-skill"] }
```

## Use

```bash
bash scripts/detect.sh ~/src/myapp                 # framework, webDir, strategy
bash scripts/init-capacitor.sh ~/src/myapp com.example.myapp "My App" dist
bash scripts/ci-build.sh ~/src/myapp               # build the APK in Actions, download it
bash scripts/ci-run.sh ~/src/myapp --emulator      # run it in Actions, download screenshots
```

Requirements: Node 20+ (24 for Capacitor 9), `git`, and for the CI scripts a GitHub remote plus
`gh auth login`. No Android SDK, JDK or emulator is needed locally.

## Scripts

| Script | What it does | Flags |
| --- | --- | --- |
| `detect.sh` | Reads `package.json`, reports framework, server deps, build command, `webDir`, strategy | `--json` |
| `init-capacitor.sh` | Installs Capacitor, validates `appId`, writes config, adds + syncs `android/` | `--dry-run`, `--no-install` |
| `build-local.sh` | Gradle build on a machine that has an SDK | `--debug`, `--release`, `--bundle` |
| `ci-build.sh` | Pushes, triggers the APK workflow, waits, downloads the APK | `--workflow`, `--artifact`, `--output`, `--update-workflow`, `--no-wait` |
| `ci-run.sh` | Runs the app in CI (headless browser, optional emulator), downloads screenshots | `--emulator`, `--output`, `--no-wait` |

Every script takes `-h`.

## What the CI workflows do

`templates/android-build.yml` — Node 24, JDK 21, the runner's own Android SDK platform, Gradle
`assembleDebug`, uploads `app-debug-apk`.

`templates/app-ci.yml` — three jobs:

1. **apk** — same as above.
2. **web** — serves the real build, drives it in headless Chromium, fails on a blank page or an
   uncaught JS error, uploads `web.png` and `web-report.json`.
3. **emulator** — on request, boots API 30 x86_64, installs the APK, launches `MainActivity`,
   verifies the process, uploads `emulator.png` and logcat.

App-specific smoke steps go in `templates/app-smoke.example.mjs`; copy it to `tests/app-smoke.mjs`
in your app repo (`export default async (page) => …`) and the workflow picks it up.

## Tests

```bash
bash tests/run.sh
```

Plain bash, no dependencies. Covers:

- `detect.sh` against seven project shapes (Vite, Next, Express, static, Electron, monorepo…)
- `init-capacitor.sh` validation, config generation, idempotency, dry-run, package managers
- `ci-build.sh` / `ci-run.sh` against a fake `gh`, a real local git remote, success and failure
- workflow YAML structure, and `node --check` on the embedded smoke runner
- skill integrity: frontmatter, referenced files, `--help` on every script

`shellcheck` and Python YAML checks run when those tools are installed; otherwise they skip.
CI runs all of it on every push (`.github/workflows/test.yml`).

## Limits worth stating up front

- An APK cannot run Node.js. Server-rendered apps need a hosted backend; see
  `references/node-server.md`.
- Debug APKs are not publishable; release signing is in `references/signing-release.md`.
- ARM Linux has no official Android SDK, so local Gradle builds are not possible there.
- The emulator job needs `/dev/kvm`; GitHub's Ubuntu runners have it, most laptops do too, phones
  do not.

## License

MIT
