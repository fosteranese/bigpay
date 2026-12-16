#!/usr/bin/env bash
#
# Hardened Android release build.
#
#   scripts/build_android_release.sh [apk|appbundle]
#
#   apk       (default) per-ABI APKs, for sideloading / QA.
#   appbundle Play Store AAB. AAB already carries every ABI and Play splits
#             per device, so `--split-per-abi` is NOT passed (it's APK-only).
#
# Both add:
#   --obfuscate + --split-debug-info  → randomise identifiers; keep the symbol
#                                       map on the host for `flutter symbolize`.
#   --extra-gen-snapshot-options=--strip → remove the DWARF Flutter leaves in
#                                       libapp.so. Flutter deliberately skips
#                                       stripping on Android ("let AGP handle
#                                       it"), but AGP doesn't touch the prebuilt
#                                       Flutter snapshot, hence the
#                                       "unobfuscated DWARF" warning.
#
# Note: a Play release uses the upload key from android/key.properties
# (ignored by git; falls back to debug signing when absent, which Play
# rejects). See android/app/build.gradle.kts.
set -euo pipefail

cd "$(dirname "$0")/.."

target="${1:-apk}"

common=(
  --obfuscate
  --split-debug-info=android-debug-info
  --extra-gen-snapshot-options=--strip
)

case "$target" in
  apk)
    flutter build apk --split-per-abi "${common[@]}"
    echo "→ build/app/outputs/flutter-apk/app-*-release.apk"
    ;;
  appbundle | aab)
    flutter build appbundle "${common[@]}"
    echo "→ build/app/outputs/bundle/release/app-release.aab"
    ;;
  *)
    echo "usage: $0 [apk|appbundle]" >&2
    exit 1
    ;;
esac
