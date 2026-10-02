#!/usr/bin/env bash
# Build an unsigned IPA for Sideloadly (Sideloadly re-signs with your Apple ID).
# Usage: ./scripts/ios/package-unsigned-ipa.sh <app_dir> [output.ipa]
# Example: ./scripts/ios/package-unsigned-ipa.sh lanicenter build/lanicenter-sideload.ipa
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_DIR="${1:?Usage: $0 <lanicenter|lanicenter_supplier|lanicenter_admin> [out.ipa]}"
OUT="${2:-}"

cd "$ROOT/$APP_DIR"

if [[ ! -d ios ]]; then
  echo "No ios/ folder in $APP_DIR" >&2
  exit 1
fi

NAME="$(basename "$APP_DIR")"
OUT="${OUT:-$ROOT/build/${NAME}-sideload.ipa}"
mkdir -p "$(dirname "$OUT")"

flutter pub get
if [[ ! -f .env && -f .env.example ]]; then
  cp .env.example .env
fi
flutter build ios --release --no-codesign

APP_BUNDLE="build/ios/iphoneos/Runner.app"
if [[ ! -d "$APP_BUNDLE" ]]; then
  # Newer Flutter may place the .app under Payload already or under archive path
  APP_BUNDLE="$(find build/ios -name 'Runner.app' -type d | head -1 || true)"
fi
if [[ -z "${APP_BUNDLE}" || ! -d "$APP_BUNDLE" ]]; then
  echo "Runner.app not found after build" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

mkdir -p "$STAGE/Payload"
cp -a "$APP_BUNDLE" "$STAGE/Payload/"
(
  cd "$STAGE"
  zip -qr "$OUT" Payload
)

echo "Unsigned IPA → $OUT"
echo "Install with Sideloadly on Windows (Sideloadly will sign with your Apple ID)."
