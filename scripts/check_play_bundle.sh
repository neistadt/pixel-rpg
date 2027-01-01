#!/usr/bin/env bash
# Fails if the bundle for Google Play could install apps or update itself, which Play forbids (issue #1).
# Usage: scripts/check_play_bundle.sh build/faethorne.aab
set -euo pipefail
bundle="$1"
[ -s "$bundle" ] || { echo "No bundle at $bundle" >&2; exit 1; }
manifest="$(mktemp)"
trap 'rm -f "$manifest"' EXIT
# A protobuf file, with its texts as they are.
unzip -p "$bundle" base/manifest/AndroidManifest.xml > "$manifest"
grep -aq "com.indigosquall.faethorne" "$manifest" || { echo "Not the package name for Google Play" >&2; exit 1; }
for forbidden in com.indigosquall.faethorne.test REQUEST_INSTALL_PACKAGES InstallResultReceiver; do
  if grep -aq "$forbidden" "$manifest"; then echo "$forbidden is in the bundle for Google Play" >&2; exit 1; fi
done
echo "The bundle can go to Google Play."
