<p align="center">
  <img src="app/assets/logo.svg" width="96" alt="Naaksu logo">
</p>

<h1 align="center">Naaksu</h1>

<p align="center">
  A private, end-to-end encrypted messenger with a built-in AI assistant.<br>
  Flutter app · Go server · Signal protocol · works offline
</p>

---

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-welcome.jpg" width="200" alt="Welcome screen"><br><sub>Welcome</sub></td>
    <td align="center"><img src="docs/screenshots/03-chats.jpg" width="200" alt="Chat list"><br><sub>Chats</sub></td>
    <td align="center"><img src="docs/screenshots/04-chat.jpg" width="200" alt="One-to-one chat with a reaction and read receipts"><br><sub>Chat: receipts and reactions</sub></td>
    <td align="center"><img src="docs/screenshots/05-group.jpg" width="200" alt="Group chat"><br><sub>Encrypted group</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/06-updates.jpg" width="200" alt="Status updates list"><br><sub>Status updates</sub></td>
    <td align="center"><img src="docs/screenshots/07-status.jpg" width="200" alt="Viewing a text status"><br><sub>Viewing a status</sub></td>
    <td align="center"><img src="docs/screenshots/08-encryption.jpg" width="200" alt="Safety number screen"><br><sub>Safety number</sub></td>
    <td align="center"><img src="docs/screenshots/02-profile.jpg" width="200" alt="Profile setup"><br><sub>Profile setup</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/09-agent.jpg" width="200" alt="AI agent"><br><sub>AI agent</sub></td>
    <td align="center"><img src="docs/screenshots/10-agent-approval.jpg" width="200" alt="Agent asks for approval before sending"><br><sub>Agent asks before acting</sub></td>
    <td align="center"><img src="docs/screenshots/11-settings.jpg" width="200" alt="Settings"><br><sub>Settings</sub></td>
    <td align="center"><img src="docs/screenshots/12-dark.jpg" width="200" alt="Dark theme"><br><sub>Dark theme</sub></td>
  </tr>
</table>

<sub>Demo data with made-up users, captured from the web build.</sub>

## Features

- **End-to-end encryption.** One-to-one chats, groups, voice notes, photos, status updates, reactions and call set-up use the Signal protocol (X3DH + Double Ratchet). The server only relays ciphertext.
- **Sign-up like WhatsApp.** Phone number or email, a 6-digit code, then a profile with photo, name and about line.
- **Offline first.** Messages are stored on the device, queued while offline and delivered when the connection comes back, with sent, delivered and read ticks.
- **Groups.** Group messages are fanned out as pairwise encrypted copies, so the server never learns that a group exists. Per-member delivery and read info.
- **Voice notes and photos.** Each file is encrypted on the phone with its own AES-256-GCM key; storage only ever sees random bytes.
- **Calls.** One-to-one voice and video calls over WebRTC, with end-to-end encrypted signalling and a call log.
- **Status.** Text or photo updates that disappear after 24 hours.
- **Replies, reactions, delete for everyone, safety numbers.**
- **AI agent with voice.** Ask by typing or speaking ("Ali ko message bhejo ke main late hoon"). It can read chats, search, send messages, start calls, create groups and post status, and asks for approval before every action.
  - *Private mode:* runs fully on the device, offline, using a command parser for Roman Urdu and English.
  - *Smart mode (opt-in):* uses an online model (Google Gemini or Anthropic Claude) through the server. The user is told which AI is used before turning it on.
- **Encrypted backup.** Chats, groups and contacts, encrypted on the phone with a password the server never sees; restored when signing in on a new phone.
- **Block, report and delete account** from inside the app.
- **Roman Urdu and English.** Chosen on the first screen or in Settings, and switched on the spot.
- **Push notifications** that only say a message arrived, never what it says.
- **Ringing with the app closed** (Android): full screen on a locked phone. Google only learns that there is a call; the phone asks the Naaksu server who it is.
- **Light and dark themes.**

## Architecture

```
┌──────────────────────────┐        HTTPS + WebSocket         ┌──────────────────────────┐
│  Flutter app             │  ─────────────────────────────▶  │  Go server               │
│  • Signal sessions/keys  │   ciphertext, public keys,       │  • sign-in (OTP)         │
│  • local DB (Drift)      │   encrypted file blobs           │  • public key directory  │
│  • agent tool loop       │                                  │  • offline message queue │
│  • WebRTC calls          │  ◀───── peer-to-peer media ────▶ │  • blob storage          │
└──────────────────────────┘        (WebRTC, DTLS-SRTP)       │  • AI proxy, rate limits │
                                                              └────────────┬─────────────┘
                                                                           │
                                                      SQLite (dev)  or  Supabase Postgres + Storage
```

What the server can see: who is registered, public keys, who sends to whom and when, who calls whom and when, file sizes, and public profile photos.
What it cannot see: message text, voice notes, photos, group names or members, status content, call content.

## Try it on one Windows PC

```powershell
.\local-server.bat           # this computer and phones on the same WiFi
.\local-server.bat -OnlyPC   # this computer only
```

Then long-press the logo on the app's first screen and enter the address it prints: `localhost` on the computer, the number on a phone. The first run asks whether the WiFi is yours and to open the firewall for it. Sign-in codes appear in the app itself. Data stays in `local-data/`; it never touches a production database. Do not expose it to the internet.

## Repository layout

| Path | What it is |
|---|---|
| [`app/`](app) | Flutter client (Android, iOS, Web, Windows) |
| [`server/`](server) | Go server: auth, key directory, relay, blobs, AI proxy |
| [`supabase/migrations/`](supabase/migrations) | Production Postgres schema for Supabase |
| [`server/DEPLOY.md`](server/DEPLOY.md) | Production deployment guide |

## Getting started

### Requirements

- [Go](https://go.dev/dl/) 1.26 or newer
- [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer (stable)

### 1. Run the server (development)

```sh
cd server
go run . -addr 127.0.0.1:8080 -dev=true
```

With no configuration it uses a local SQLite file and a `blobs/` folder. `-dev=true` returns sign-in codes in the API response instead of sending SMS or email. **Never use dev mode in production.**

Optional, for the AI agent's Smart mode:

```sh
export GEMINI_API_KEY=...      # or ANTHROPIC_API_KEY=... for Claude
```

### 2. Run the app

```sh
cd app
flutter pub get
flutter run -d chrome --dart-define SERVER=http://127.0.0.1:8080
```

Other targets: `-d windows`, `-d android`, `-d ios` (iOS builds need macOS and Xcode).

Several test users in one browser: add `?profile=alice`, `?profile=bob` etc. to the web URL.

## Configuration

### Server flags

| Flag | Default | Purpose |
|---|---|---|
| `-addr` | `:8080` | Listen address |
| `-dev` | `true` | Return OTP codes in responses (development only) |
| `-db` | `chat.db` | SQLite file when `DATABASE_URL` is not set |
| `-blobs` | `blobs` | Attachment folder when Supabase Storage is not set |
| `-bucket` | `naaksu-blobs` | Private Supabase Storage bucket |
| `-agent` | `true` | Enable the AI agent proxy |
| `-agent-provider` | `auto` | `auto`, `gemini` or `claude` |
| `-gemini-model` | `gemini-3.5-flash-lite` | Gemini model (falls back to others when busy) |
| `-admin-email` | | Where abuse reports are mailed |
| `-smtp-host`, `-smtp-port`, `-smtp-user`, `-smtp-from` | | Email delivery for sign-in codes |

### Server environment (secrets)

| Variable | Purpose |
|---|---|
| `DATABASE_URL` | Postgres / Supabase connection string |
| `SUPABASE_URL`, `SUPABASE_SERVICE_KEY` | Attachments in Supabase Storage |
| `GEMINI_API_KEY` / `ANTHROPIC_API_KEY` | Smart mode AI provider |
| `SMTP_PASS` | SMTP password |
| `FCM_CREDENTIALS_FILE` | Firebase service account, for push notifications |
| `REVIEW_LOGIN` | `email:code` fixed-code account for store reviewers |

### App build defines

| Define | Purpose |
|---|---|
| `SERVER` | Server base URL, e.g. `https://api.example.com` |
| `TURN_URL`, `TURN_USER`, `TURN_PASS` | TURN relay for calls on restrictive networks |

## Testing

```sh
# server
cd server && go test ./...

# server against Postgres (throwaway database with the migration applied)
TEST_DATABASE_URL=postgres://... go test ./...

# app (the integration test runs when a server is reachable at SERVER)
cd app && flutter analyze && flutter test
```

## Deployment

See [`server/DEPLOY.md`](server/DEPLOY.md): Supabase project, schema, private storage bucket, secrets, and HTTPS with Caddy.

Store release (Google Play and App Store): [`docs/STORE_RELEASE.md`](docs/STORE_RELEASE.md).

## Known limitations

- One phone per account: signing in on another logs the first one out.
- Trust on first use for identity keys; users can compare safety numbers.
- The on-device database is not encrypted at rest.
- One-to-one calls only; no group calls yet.
- On iPhone a closed app shows a notification for a call instead of ringing; that needs Apple's PushKit and a paid developer account to build.
- Real-time connections live in one server process; run a single instance.
- Phone sign-in needs an SMS provider, which is not connected yet; without one the app offers email only.
- The encryption code has not had an independent security audit.
