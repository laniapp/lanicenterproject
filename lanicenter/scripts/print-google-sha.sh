#!/usr/bin/env bash
# Print SHA-1 / SHA-256 for Google Sign-In (Firebase / Cloud Console).
set -euo pipefail
JBR="${JAVA_HOME:+$JAVA_HOME/bin/keytool}"
if [[ -z "${JBR:-}" || ! -x "$JBR" ]]; then
  JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"
fi
if [[ ! -x "$JBR" ]]; then
  echo "keytool not found (install Android Studio JBR or set JAVA_HOME)" >&2
  exit 1
fi

echo "=== debug keystore ==="
"$JBR" -list -v -keystore "$HOME/.android/debug.keystore" \
  -alias androiddebugkey -storepass android -keypass android 2>/dev/null \
  | rg -i "SHA1:|SHA256:" || true

if [[ -f android/key.properties ]]; then
  echo "=== release (key.properties) ==="
  # shellcheck disable=SC1091
  set -a; source <(sed 's/^/export /' android/key.properties); set +a
  "$JBR" -list -v -keystore "$storeFile" -alias "$keyAlias" \
    -storepass "$storePassword" -keypass "$keyPassword" 2>/dev/null \
    | rg -i "SHA1:|SHA256:" || true
fi

echo
echo "Add BOTH SHA-1 values to Firebase → Project settings → Your apps → Android"
echo "com.lanicenter.app → Add fingerprint, then download a fresh google-services.json."
