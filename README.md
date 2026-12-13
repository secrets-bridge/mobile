# Secrets Bridge mobile

One job: approve. The app lists the requests waiting on your vote and shows each one's details; you approve or reject behind a fresh second factor (an authenticator code). Someone who can't approve sees a note pointing to the console.

It never handles a secret value: nothing to reveal, copy or send. Asking for access, adding a second factor and all configuration stay in the console.

Sign-in is QR only: in the console, Profile, Security, then Link a phone, and the app scans the code. No email or password on the phone.

Status: early, local only, a prototype of api#353.

## Run it

```bash
flutter pub get
flutter run -d linux                       # quickest loop, a desktop window
flutter run -d <android-device-or-emulator>
```

The app opens on a sign-in screen. Tap Scan QR code and scan the code from the console (Profile, Security, Link a phone); the code carries the control plane's address, so there is nothing to type. Debug builds also accept a plain http address for a local stack, such as `http://127.0.0.1:18081` from the desktop app or `http://10.0.2.2:18081` from the Android emulator.

## Test

```bash
flutter analyze
flutter test test/unit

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
| `lib/core/theme` | The console's colours and type (IBM Plex, lime accent, square corners), light and dark |
| `lib/core/router.dart` | Routes guarded by the auth state: sign-in, the inbox and a request's page |
| `lib/core/widgets` | Shared widgets and the logo |
| `lib/features/auth` | Sign-in: the start screen, the QR scanner and the 4-digit match code |
| `lib/features/approve` | Requests waiting on your vote |
| `lib/features/requests` | A request's page, its history, and approve or reject |
| `lib/features/account` | The account button in the top bar: who you are, sign out |

## Rules

- No secret values on the device, ever. No reveal endpoints.
- The session token lives in the platform keystore (iOS Keychain this-device-only, Android Keystore), never in preferences, logs or crash reports. Android backups and device transfer are off.
- HTTPS only; plain http to localhost in debug builds only.
- Screenshots and the recent-apps preview are blocked on Android.
- No analytics or crash SDKs, and nothing fetched from third parties at runtime: fonts are bundled.
- Keep it focused: one inbox, two-line rows (what, then who and where), one primary action per view, everything else under "More details".
- Follow the console's design rules: rows rather than cards, status as a square glyph plus the exact word, times in UTC on detail.
- Model fields mirror the api's wire format (see `lib/features/requests/models.dart`); optional fields are absent, not null.
