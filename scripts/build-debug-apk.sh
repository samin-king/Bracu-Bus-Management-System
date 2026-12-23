#!/usr/bin/env bash
set -euo pipefail
project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"
local_tools="$project_root/.local/android-build"
flutter_bin="${FLUTTER_SDK:+$FLUTTER_SDK/bin/flutter}"
if [[ -z "$flutter_bin" ]]; then
  if [[ -x "$local_tools/flutter/bin/flutter" ]]; then flutter_bin="$local_tools/flutter/bin/flutter"; else flutter_bin="$(command -v flutter || true)"; fi
fi
if [[ -z "$flutter_bin" || ! -x "$flutter_bin" ]]; then echo 'Install Flutter or set FLUTTER_SDK to the SDK directory.' >&2; exit 1; fi
if [[ -z "${ANDROID_HOME:-}" && -d "$local_tools/android-sdk" ]]; then export ANDROID_HOME="$local_tools/android-sdk"; fi
if [[ -z "${ANDROID_HOME:-}" && -n "${ANDROID_SDK_ROOT:-}" ]]; then export ANDROID_HOME="$ANDROID_SDK_ROOT"; fi
if [[ -z "${ANDROID_HOME:-}" ]]; then echo 'Install Android SDK and set ANDROID_HOME.' >&2; exit 1; fi
if [[ -z "${JAVA_HOME:-}" ]]; then
  for candidate in "$local_tools"/java/*/Contents/Home; do
    if [[ -x "$candidate/bin/java" ]]; then export JAVA_HOME="$candidate"; break; fi
  done
fi
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$local_tools/gradle-cache}"
export PUB_CACHE="${PUB_CACHE:-$local_tools/pub-cache}"
export FLUTTER_SUPPRESS_ANALYTICS=true
export CI=true
server_url="${1:-}"
frontend_origin="${2:-$server_url}"
cd "$project_root/flutter_student"
"$flutter_bin" --no-version-check pub get
"$flutter_bin" --no-version-check analyze
"$flutter_bin" --no-version-check test
cd "$project_root/flutter_app"
"$flutter_bin" --no-version-check pub get
"$flutter_bin" --no-version-check analyze
"$flutter_bin" --no-version-check test
"$flutter_bin" --no-version-check build apk --debug --target-platform android-arm64 \
  "--dart-define=SERVER_URL=$server_url" "--dart-define=FRONTEND_ORIGIN=$frontend_origin"
mkdir -p "$project_root/.local/artifacts"
cp build/app/outputs/flutter-apk/app-debug.apk "$project_root/.local/artifacts/bracu-transport-debug.apk"
echo "Debug APK: $project_root/.local/artifacts/bracu-transport-debug.apk"
