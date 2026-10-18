# Secrets Bridge mobile

Approvals on the go. The app shows the requests waiting on your vote, lets you approve or reject them behind a fresh second factor, follows your own requests, and shows agent health with a revoke for an agent that looks wrong.

It never handles a secret value: it doesn't reveal, it doesn't take values for patch or cross-team requests, and the control plane only returns values through reveal. Use the console for those.

Status: early, local only. Sign-in is the api's local login (email and password) for now. Device pairing by QR from the console replaces it once the api supports it.

## Run it

```bash
flutter pub get
flutter run -d linux                       # quickest loop, a desktop window
flutter run -d <android-device-or-emulator>
```

On first launch, enter your control plane's address, for example `secrets-bridge.example.com`. Debug builds also accept plain http to a local stack: `http://127.0.0.1:18081` from the desktop app, or `http://10.0.2.2:18081` from the Android emulator.

## Test

```bash
flutter analyze
flutter test test/unit

# Against a running local control plane (the dev seed users). These create
# two requests of their own and vote on them; never point them at a shared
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
| `lib/core/router.dart` | Routes guarded by the auth state; four tabs |
| `lib/features/inbox` | Requests waiting on your vote |
| `lib/features/requests` | Your requests, the request page, voting |
| `lib/features/agents` | Agent health and revoke |
| `lib/features/settings` | Account, control plane, sign out |

## Rules

- No secret values on the device, ever. No reveal endpoints.
- The session token lives in the platform keystore (iOS Keychain this-device-only, Android Keystore), never in preferences, logs or crash reports. Android backups and device transfer are off.
- HTTPS only; plain http to localhost in debug builds only.
- Screenshots and the recent-apps preview are blocked on Android.
- No analytics or crash SDKs, and nothing fetched from third parties at runtime: fonts are bundled.
- Follow the console's design rules: tables-style rows rather than cards, status as a square glyph plus the exact word, one primary action per view, times in UTC on detail.
- Model fields mirror the api's wire format (see `lib/features/requests/models.dart`); optional fields are absent, not null.
