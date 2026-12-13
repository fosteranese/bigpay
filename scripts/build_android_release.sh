#!/usr/bin/env bash
#
# Hardened Android release build.
#
#   --obfuscate + --split-debug-info  → randomise identifiers; keep the symbol
#                                       map on the host for `flutter symbolize`.
#   --extra-gen-snapshot-options=--strip → remove the DWARF that Flutter keeps
#                                       in libapp.so. Flutter deliberately skips
#                                       stripping on Android ("let AGP handle
#                                       it"), but AGP doesn't touch the prebuilt
#                                       Flutter snapshot, hence the
#                                       "unobfuscated DWARF debugging
#                                       information" warning. Stripping it keeps
#                                       symbols out of the shipped binary while
#                                       stack traces still symbolise from the
#                                       android-debug-info/ files.
#
# Usage: scripts/build_android_release.sh
set -euo pipefail

cd "$(dirname "$0")/.."

flutter build apk \
  --split-per-abi \
  --obfuscate \
  --split-debug-info=android-debug-info \
  --extra-gen-snapshot-options=--strip
