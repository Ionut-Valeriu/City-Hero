#!/usr/bin/env bash
# Builds Flutter Web preview bundle and (when Android SDK is installed) Android APK preview.
# Usage:
#   ./scripts/build_previews.sh                       # uses http://localhost:8080 for Web
#   API_BASE_URL=http://192.168.1.10:8080 ./scripts/build_previews.sh apk
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FRONTEND_DIR="$(dirname "$SCRIPT_DIR")"
API_BASE_URL="${API_BASE_URL:-http://localhost:8080}"
TARGET="${1:-all}"

cd "$FRONTEND_DIR"
flutter pub get

if [[ "$TARGET" == "web" || "$TARGET" == "all" ]]; then
  echo ">>> Building Flutter Web bundle (API_BASE_URL=$API_BASE_URL)..."
  flutter build web --release --dart-define="API_BASE_URL=$API_BASE_URL"
  echo ">>> Web output: $FRONTEND_DIR/build/web"
fi

if [[ "$TARGET" == "apk" || "$TARGET" == "all" ]]; then
  if [[ -n "${ANDROID_HOME:-}" || -n "${ANDROID_SDK_ROOT:-}" || -d "$HOME/Android/Sdk" ]]; then
    echo ">>> Building Android APK preview (API_BASE_URL=$API_BASE_URL)..."
    flutter build apk --debug --dart-define="API_BASE_URL=$API_BASE_URL"
    echo ">>> APK output: $FRONTEND_DIR/build/app/outputs/flutter-apk/app-debug.apk"
  else
    echo ">>> Skipping Android APK build: Android SDK not found on this machine."
    echo ">>> To build APK on a machine with Android SDK, run:"
    echo "    flutter build apk --debug --dart-define=API_BASE_URL=http://<LAN_IP>:8080"
  fi
fi
