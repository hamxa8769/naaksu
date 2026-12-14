# Naaksu app

Flutter client for Naaksu. See the [main README](../README.md) for an overview.

## Run

```sh
flutter pub get
flutter run -d chrome --dart-define SERVER=http://127.0.0.1:8080
```

## Code map

| Path | Contents |
|---|---|
| `lib/data/` | Local database (Drift), API client, Signal protocol (`e2e.dart`), encrypted media, sync engine |
| `lib/calls/` | WebRTC call manager |
| `lib/agent/` | AI agent: tool definitions, smart (online) and private (on-device) modes |
| `lib/screens/` | UI: onboarding, chats, groups, status, calls, agent, settings |
| `lib/widgets/` | Shared widgets: avatars, voice note player, encrypted images |
| `test/` | Unit tests and a multi-user integration test against a real server |

## Tests

```sh
flutter analyze
flutter test
```

`test/integration_test.dart` signs up three users against a running dev server and is skipped when none is reachable:

```sh
cd ../server && go run . -addr 127.0.0.1:18080 -db t.db -blobs t-blobs -dev=true
cd ../app && flutter test test/integration_test.dart --dart-define=SERVER=http://127.0.0.1:18080
```

## Icons and splash

Generated from `assets/` with `flutter_launcher_icons` and `flutter_native_splash` (see `pubspec.yaml`).
