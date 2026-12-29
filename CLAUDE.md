# CLAUDE.md: secrets-bridge/mobile

Instructions for Claude Code and contributors working in this repo. For the whole platform, see https://secrets-bridge.io.

## What this repo is

The Secrets Bridge phone app: Flutter, for Android and iOS. It has two tabs: **Approve** (the approver inbox, request details, approve or reject behind a fresh second factor) and **My requests** (the person's own requests, and a form to ask to read a secret). It talks only to the control plane API (`/api/v1`).

## Layout

| Path | Purpose |
|---|---|
| `lib/core/api` | `ApiClient` and API error mapping |
| `lib/core/session` | sign-in state, the signed-in user, and the secure session store |
| `lib/core/theme` | Switchboard colour tokens (`tokens.dart`) and the Material theme built from them |
| `lib/core/widgets`, `lib/core/router.dart` | shared widgets and routes |
| `lib/features/*` | one folder per screen or flow |
| `test/unit` | unit tests, run in CI |
| `test/screens` | renders screens to `build/screens/*.png` for review when `SB_SCREENS=1`; no golden comparison |
| `test/live` | tests against a running api; never in CI |

## Build and test

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test   # page width 120, set in analysis_options.yaml
flutter analyze
flutter test test/unit
flutter build apk --debug
```

CI runs the same steps on every pull request. Keep the Flutter version in `.github/workflows/ci.yml` and the README in step.

## Rules for this repo

- **No secret values on the phone.** The app never shows, stores or copies a secret value. There is no reveal, and it sends read requests only, never updates, since an update carries new values.
- **The session is a secret.** Keep it only in the platform secure store (`session_store.dart`), never in shared preferences, files or logs, and delete it on sign-out and on a `401`. No password is ever stored.
- **Never log** tokens, cookies, request bodies, TOTP codes or passwords, including in tests and debug output.
- **The API is the authority.** Approve and reject go through the api's step-up and RBAC. Hiding a button is for the person's sake, not a security check.
- **Colours come from `SbColors`.** Lime (`accent`) is a fill only; thin uses take `accentInk`. Don't add a raw `Color(...)` in a screen.
- **Phone sign-in is being designed** (pairing, device key, signed requests). Changes to sign-in, the session or the device key follow that design and need the owner's review.

## Contributing

Feature branch off `main`, conventional commits, small PRs, CI green, then open a PR for maintainer review. Never push to `main`. Features that need a new endpoint land in `api` first.

This repo is public. Keep hostnames, account IDs, real secret paths and company names out of code, fixtures, screenshots, commits, PRs and issues.
