#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
flutter pub get --enforce-lockfile
flutter build apk --release --no-pub --target-platform android-arm64 --split-per-abi --dart-define=APP_ENV=stable "$@"

version=$(sed -nE 's/^version: ([^+]+).*/\1/p' pubspec.yaml)
mkdir -p dist
output="dist/Monex-Flow-v${version}-arm64.apk"
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$output"
sha256sum "$output" > "${output}.sha256"
printf '%s\n' "$output"
