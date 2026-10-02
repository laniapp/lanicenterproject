#!/usr/bin/env python3
"""Export Admin brand (exact L tile, rose) into web and Flutter production assets."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from icon_export_lib import (  # noqa: E402
    render_mark_hires,
    render_svg,
    resized,
    write_android_icons,
    write_windows_icon,
)

REPO = Path(__file__).resolve().parents[3]
LOGOS = REPO / "design/brand/logos/admin"
EXACT = LOGOS / "mark-v1-exact.svg"
WEB = REPO / "server/public/staff/assets/brand"
FLUTTER = REPO / "lanicenter_admin"
APP_BRAND = FLUTTER / "assets/brand"
ANDROID_RES = FLUTTER / "android/app/src/main/res"
IOS_ICONS = FLUTTER / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
BRAND_HEX = "#E11D48"
BRAND_RGB = (225, 29, 72)


def main() -> None:
    subprocess.run(
        ["node", str(REPO / "design/brand/scripts/build-logos.mjs")],
        cwd=REPO,
        check=True,
        stdout=subprocess.DEVNULL,
    )

    WEB.mkdir(parents=True, exist_ok=True)
    APP_BRAND.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="lani-admin-assets-") as tmp:
        tmp_dir = Path(tmp)
        micro_png = tmp_dir / "mark-micro-2048.png"
        mono_png = tmp_dir / "mark-mono-2048.png"
        wordmark_png = tmp_dir / "wordmark.png"
        wordmark_dark_png = tmp_dir / "wordmark-on-dark.png"

        mark = render_mark_hires(EXACT, tmp_dir, master=1024)
        render_svg(LOGOS / "mark-micro.svg", micro_png, 2048, 2048)
        micro = Image.open(micro_png).convert("RGBA").resize(
            (1024, 1024), Image.Resampling.LANCZOS
        )
        render_svg(LOGOS / "mark-mono.svg", mono_png, 2048, 2048)
        mono = Image.open(mono_png).convert("RGBA").resize(
            (1024, 1024), Image.Resampling.LANCZOS
        )
        render_svg(LOGOS / "lockup.svg", wordmark_png, 2400, 512)
        render_svg(LOGOS / "lockup-on-dark.svg", wordmark_dark_png, 2400, 512)
        wordmark = Image.open(wordmark_png).convert("RGBA")
        wordmark_dark = Image.open(wordmark_dark_png).convert("RGBA")

        mark.save(WEB / "logo.png", optimize=True)
        wordmark.save(WEB / "logo-wordmark.png", optimize=True)
        wordmark_dark.save(WEB / "logo-wordmark-on-dark.png", optimize=True)
        resized(mark, 64, opaque=True, brand_rgb=BRAND_RGB).save(
            WEB / "favicon.png", optimize=True
        )
        resized(mark, 192, opaque=True, brand_rgb=BRAND_RGB).save(
            WEB / "icon-192.png", optimize=True
        )
        resized(mark, 512, opaque=True, brand_rgb=BRAND_RGB).save(
            WEB / "icon-512.png", optimize=True
        )

        mark.save(APP_BRAND / "logo-mark.png", optimize=True)
        resized(mark, 256).save(APP_BRAND / "logo-mark-sm.png", optimize=True)
        mark.save(APP_BRAND / "logo-app-icon.png", optimize=True)
        wordmark.save(APP_BRAND / "logo-wordmark.png", optimize=True)
        wordmark_dark.save(APP_BRAND / "logo-wordmark-on-dark.png", optimize=True)
        mono.save(APP_BRAND / "logo-mark-on-dark.png", optimize=True)
        resized(mono, 256).save(APP_BRAND / "logo-mark-sm-on-dark.png", optimize=True)

        write_android_icons(
            ANDROID_RES, mark, brand_rgb=BRAND_RGB, brand_hex=BRAND_HEX
        )
        write_windows_icon(
            mark,
            FLUTTER / "windows/runner/resources/app_icon.ico",
            brand_rgb=BRAND_RGB,
        )

        if IOS_ICONS.exists():
            contents = json.loads((IOS_ICONS / "Contents.json").read_text())
            for entry in contents["images"]:
                filename = entry.get("filename")
                if not filename:
                    continue
                point_size = float(entry["size"].split("x")[0])
                scale = float(entry["scale"].removesuffix("x"))
                pixels = round(point_size * scale)
                source = micro if pixels <= 24 else mark
                resized(source, pixels, opaque=True, brand_rgb=BRAND_RGB).save(
                    IOS_ICONS / filename, optimize=True
                )

    shutil.copy2(EXACT, WEB / "logo.svg")
    shutil.copy2(LOGOS / "mark-micro.svg", WEB / "logo-micro.svg")
    shutil.copy2(LOGOS / "lockup.svg", WEB / "logo-wordmark.svg")
    shutil.copy2(LOGOS / "lockup-on-dark.svg", WEB / "logo-wordmark-on-dark.svg")

    print(f"Admin production assets exported to {WEB} and {FLUTTER}")


if __name__ == "__main__":
    main()
