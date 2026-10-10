#!/usr/bin/env bash
# Build polished amd64 .deb installers for Lani Center desktop apps.
# Usage: ./packaging/linux/build-deb.sh [buyer|supplier|admin|pos|all]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APPS_JSON="$ROOT/packaging/apps.json"
APP_FILTER="${1:-all}"
OUT_ROOT="${PACKAGING_OUT:-$ROOT/packaging/out/linux}"
mkdir -p "$OUT_ROOT"

need() { command -v "$1" >/dev/null 2>&1 || { echo "Missing: $1" >&2; exit 1; }; }
need dpkg-deb
need fakeroot
need python3
need unzip
need gzip

read_app() {
  python3 - "$APPS_JSON" "$1" "$2" <<'PY'
import json,sys
apps=json.load(open(sys.argv[1]))
print(apps[sys.argv[2]][sys.argv[3]])
PY
}

app_version() {
  python3 - "$ROOT/$1/pubspec.yaml" <<'PY'
import re,sys
text=open(sys.argv[1]).read()
m=re.search(r'^version:\s*([^\s+]+)', text, re.M)
print(m.group(1) if m else '0.0.0')
PY
}

write_icons() {
  python3 - "$1" "$2" "$3" <<'PY'
from PIL import Image
import os, sys
src, dest_share, name = sys.argv[1:4]
im = Image.open(src).convert('RGBA')
for size in (16, 32, 48, 64, 128, 256, 512):
    d = os.path.join(dest_share, 'icons', 'hicolor', f'{size}x{size}', 'apps')
    os.makedirs(d, exist_ok=True)
    im.resize((size, size), Image.Resampling.LANCZOS).save(os.path.join(d, f'{name}.png'))
PY
}

# Prints: BUNDLE_PATH\nCLEANUP_DIR_OR_EMPTY
resolve_bundle() {
  local flutter_dir="$1" zip_rel="$2" zip_dir_name="$3" binary="$4"
  local bundle="$ROOT/$flutter_dir/build/linux/x64/release/bundle"
  if [[ -x "$bundle/$binary" ]]; then
    printf '%s\n' "$bundle" ""
    return 0
  fi
  local zip="$ROOT/$zip_rel"
  if [[ ! -f "$zip" ]]; then
    echo "No release bundle for $flutter_dir and missing zip: $zip" >&2
    return 1
  fi
  local tmp
  tmp="$(mktemp -d)"
  unzip -q "$zip" -d "$tmp"
  if [[ -x "$tmp/$zip_dir_name/$binary" ]]; then
    printf '%s\n' "$tmp/$zip_dir_name" "$tmp"
    return 0
  fi
  if [[ -x "$tmp/$binary" ]]; then
    printf '%s\n' "$tmp" "$tmp"
    return 0
  fi
  local found
  found="$(find "$tmp" -maxdepth 3 -type f -name "$binary" -executable | head -1 || true)"
  if [[ -n "$found" ]]; then
    printf '%s\n' "$(dirname "$found")" "$tmp"
    return 0
  fi
  echo "Could not find $binary inside $zip" >&2
  rm -rf "$tmp"
  return 1
}

build_one() {
  local id="$1"
  local package display description binary flutter_dir zip_dir zip_rel publish_dir out_deb categories icon_src
  package="$(read_app "$id" package)"
  display="$(read_app "$id" displayName)"
  description="$(read_app "$id" description)"
  binary="$(read_app "$id" binary)"
  flutter_dir="$(read_app "$id" flutterDir)"
  zip_dir="$(read_app "$id" zipDirName)"
  zip_rel="$(read_app "$id" linuxZipRel)"
  publish_dir="$(read_app "$id" publishDir)"
  out_deb="$(read_app "$id" outDeb)"
  categories="$(read_app "$id" categories)"
  icon_src="$(read_app "$id" iconSrc)"
  local version
  version="$(app_version "$flutter_dir")"

  echo "==> Building $display ($package) $version"

  local bundle cleanup
  {
    read -r bundle
    read -r cleanup
  } < <(resolve_bundle "$flutter_dir" "$zip_rel" "$zip_dir" "$binary")

  local stage work
  stage="$(mktemp -d)"
  work="$stage/DEBIAN"
  mkdir -p "$work" \
    "$stage/opt/lanicenter/$package" \
    "$stage/usr/bin" \
    "$stage/usr/share/applications" \
    "$stage/usr/share/doc/$package"

  cp -a "$bundle"/. "$stage/opt/lanicenter/$package/"
  chmod 755 "$stage/opt/lanicenter/$package/$binary"
  find "$stage/opt/lanicenter/$package/lib" -type f -name '*.so' -exec chmod 755 {} + 2>/dev/null || true

  ln -sfn "/opt/lanicenter/$package/$binary" "$stage/usr/bin/$package"

  write_icons "$ROOT/$icon_src" "$stage/usr/share" "$package"

  cat >"$stage/usr/share/applications/$package.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=$display
Comment=$description
Exec=$package %u
Icon=$package
Terminal=false
Categories=$categories
StartupWMClass=$binary
X-GNOME-UsesNotifications=true
EOF

  cat >"$stage/usr/share/doc/$package/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: $display
Source: https://lanicenter.com

Files: *
Copyright: Lani Center
License: Proprietary
 All rights reserved.
EOF

  cat >"$stage/usr/share/doc/$package/changelog.Debian" <<EOF
$package ($version) stable; urgency=medium

  * Desktop release packaged as .deb installer.

 -- Lani Center <support@lanicenter.com>  $(date -Ru)
EOF
  gzip -9nf "$stage/usr/share/doc/$package/changelog.Debian"

  local size_kb
  size_kb="$(du -sk "$stage/opt" "$stage/usr" | awk '{s+=$1} END{print s}')"

  cat >"$work/control" <<EOF
Package: $package
Version: $version
Section: net
Priority: optional
Architecture: amd64
Installed-Size: $size_kb
Depends: libgtk-3-0 | libgtk-3-0t64, libglib2.0-0 | libglib2.0-0t64, libsecret-1-0, libblkid1, zlib1g
Maintainer: Lani Center <support@lanicenter.com>
Homepage: https://lanicenter.com
Description: $display
 $description
EOF

  cat >"$work/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true
fi
exit 0
EOF
  cat >"$work/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
exit 0
EOF
  chmod 755 "$work/postinst" "$work/postrm"

  # Normalize permissions for reproducible-ish debs
  find "$stage" -type d -exec chmod 755 {} +
  find "$stage/usr/share" -type f -exec chmod 644 {} +
  find "$stage/usr/share/doc" -type f -exec chmod 644 {} +
  chmod 755 "$stage/opt/lanicenter/$package/$binary"
  find "$stage/opt/lanicenter/$package/lib" -type f -name '*.so' -exec chmod 755 {} + 2>/dev/null || true
  # data files stay readable
  find "$stage/opt/lanicenter/$package/data" -type f -exec chmod 644 {} + 2>/dev/null || true
  find "$stage/opt/lanicenter/$package/data" -type d -exec chmod 755 {} + 2>/dev/null || true
  chmod 755 "$work/postinst" "$work/postrm"

  local versioned="$OUT_ROOT/${package}_${version}_amd64.deb"
  local deb_path="$OUT_ROOT/$out_deb"
  fakeroot dpkg-deb --build --root-owner-group "$stage" "$versioned"
  cp -f "$versioned" "$deb_path"

  local dest_dir="$ROOT/$publish_dir"
  mkdir -p "$dest_dir"
  cp -f "$versioned" "$dest_dir/"
  cp -f "$deb_path" "$dest_dir/$out_deb"

  echo "Published: $dest_dir/$out_deb ($(du -h "$deb_path" | cut -f1))"
  dpkg-deb -I "$deb_path" || true
  rm -rf "$stage"
  if [[ -n "${cleanup:-}" && -d "$cleanup" ]]; then rm -rf "$cleanup"; fi
  return 0
}

ids=()
case "$APP_FILTER" in
  all) ids=(buyer supplier admin pos) ;;
  buyer|supplier|admin|pos) ids=("$APP_FILTER") ;;
  *) echo "Usage: $0 [buyer|supplier|admin|pos|all]" >&2; exit 1 ;;
esac

for id in "${ids[@]}"; do
  build_one "$id"
done

echo "Done. Artifacts in $OUT_ROOT"
