#!/usr/bin/env bash
# Rings a phone whose app is closed. Needs a running Android emulator with a
# "google_apis" image (adb root), Go and Flutter. Used by CI.
#   build:  tool/closed_app_call_test.sh build
#   test:   tool/closed_app_call_test.sh
set -euo pipefail
cd "$(dirname "$0")/.."
APK=build/app/outputs/flutter-apk/app-release.apk
GS=android/app/google-services.json

if [ "${1:-}" = build ]; then
  if [ ! -f "$GS" ]; then
    # Made-up Firebase project: enough to start Firebase, not to receive pushes.
    cat > "$GS" <<JSON
{"project_info":{"project_number":"123456789012","project_id":"naaksu-ci","storage_bucket":"naaksu-ci.appspot.com"},
"client":[{"client_info":{"mobilesdk_app_id":"1:123456789012:android:0123456789abcdef","android_client_info":{"package_name":"com.naaksu.naaksu"}},
"oauth_client":[],"api_key":[{"current_key":"AIza$(printf '0%.0s' {1..35})"}],"services":{}}],"configuration_version":"1"}
JSON
    trap 'rm -f "$GS"' EXIT
  fi
  flutter build apk --release --target-platform android-x64 -t tool/closed_app_main.dart --android-project-arg sideload=true --android-project-arg aiVoiceEverywhere=true --dart-define SERVER=http://10.0.2.2:18080
  exit
fi

TMP=$(mktemp -d)
(cd ../server && go build -o "$TMP/server" .)
"$TMP/server" -addr 127.0.0.1:18080 -db "$TMP/t.db" -blobs "$TMP/blobs" -agent=false > "$TMP/server.log" 2>&1 &
SERVER=$!
finish() {
  code=$?
  mkdir -p build/call-shots
  kill $LOG 2>/dev/null || true
  cp "$TMP/server.log" build/call-shots/ || true
  kill $SERVER
  exit $code
}
trap finish EXIT
LOG=
adb root && adb wait-for-device
adb logcat -c
# Written as it happens: if the emulator dies, this says what came before.
mkdir -p build/call-shots
adb logcat > build/call-shots/logcat.txt &
LOG=$!
# A slow emulator's own "isn't responding" dialogs would cover the screen.
adb shell settings put global hide_error_dialogs 1
adb install -g "$APK"
adb shell am start -n com.naaksu.naaksu/.MainActivity
# The AI magic voice must load and run in the real release build.
for _ in $(seq 60); do grep -q "AI voice:" build/call-shots/logcat.txt && break; sleep 1; done
grep "AI voice: a 39 ms block takes" build/call-shots/logcat.txt
flutter test tool/closed_app_call_test.dart --dart-define SERVER=http://127.0.0.1:18080
