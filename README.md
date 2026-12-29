# Secrets Bridge mobile

Two jobs: ask for access, and approve. The app has two tabs. **Approve** lists the requests waiting on your vote; you approve or reject behind a fresh second factor. **My requests** shows yours and has the form to ask to read a secret. Someone who can't approve sees only My requests.

It never handles a secret value: it doesn't reveal, and it only sends read requests, since an update carries new values. Values, updates and all configuration stay in the console.

Status: early, local only. Sign-in is the api's local login (email and password) for now. Device pairing by QR from the console replaces it once the api supports it.

## Run it

Needs Flutter 3.47.9 (stable), the version CI uses.

```bash
flutter pub get
flutter run -d linux                       # quickest loop, a desktop window
flutter run -d <android-device-or-emulator>
```

On first launch, enter your control plane's address, for example `secrets-bridge.example.com`. Debug builds also accept plain http to a local stack: `http://127.0.0.1:18081` from the desktop app, or `http://10.0.2.2:18081` from the Android emulator.

## Test

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test test/unit
flutter build apk --debug

# CI runs the five commands above on every pull request.

# Against a running local control plane (the dev seed users). These create
# requests of their own and vote on them; never point them at a shared
# environment.
SB_LIVE_API=http://127.0.0.1:18081 SB_LIVE_PASSWORD=<seed password> \
  SB_LIVE_TOTP="<command that prints the approver's TOTP code>" flutter test test/live

# Screens rendered to build/screens/*.png for review (light and dark).
FLUTTER_ROOT=<flutter sdk> SB_SCREENS=1 flutter test test/screens --update-goldens
```

## Layout

| Path | What |
|---|---|
| `lib/core/api` | The api client: session cookie, error mapping (`{error}` and `{error_code, message}`), step-up detection |
| `lib/core/session` | Session store in the platform keystore, the auth state and `/users/me` |
| `lib/core/step_up.dart` | Fresh second factor (TOTP) when the api asks, then the action runs once more |
| `lib/core/theme` | Brand tokens (IBM Plex, ultramarine, square corners), light and dark |
| `lib/core/router.dart` | Routes guarded by the auth state; two tabs |
| `lib/core/justification.dart` | The console's justification checks (length, looks like a value) |
| `lib/features/approve` | Requests waiting on your vote |
| `lib/features/requests` | Your requests, the request form, the request page, voting |
| `lib/features/account` | The account button in the top bar: who you are, sign out |

## Rules

- No secret values on the device, ever. No reveal endpoints.
- The session token lives in the platform keystore (iOS Keychain this-device-only, Android Keystore), never in preferences, logs or crash reports. Android backups and device transfer are off.
- HTTPS only; plain http to localhost in debug builds only.
- Screenshots and the recent-apps preview are blocked on Android.
- No analytics or crash SDKs, and nothing fetched from third parties at runtime: fonts are bundled.
- Keep it focused: two tabs, two-line rows (what, then who and where), one primary action per view, everything else under "More details".
- Follow the console's design rules: rows rather than cards, status as a square glyph plus the exact word, times in UTC on detail.
- Model fields mirror the api's wire format (see `lib/features/requests/models.dart`); optional fields are absent, not null.
