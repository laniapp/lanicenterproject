#!/usr/bin/env python3
"""Export the locked Customer v1 brand into web and Flutter production assets."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from icon_export_lib import (  # noqa: E402
    pad_maskable,
    render_mark_hires,
    render_svg,
    resized,
    write_android_icons,
)

REPO = Path(__file__).resolve().parents[3]
LOGOS = REPO / "design/brand/logos/customer"
EXACT = LOGOS / "mark-v1-exact.svg"
PUBLIC = REPO / "server/public"
SITE = REPO / "server/public/site"
FLUTTER = REPO / "lanicenter"
APP_BRAND = FLUTTER / "assets/brand"
ANDROID_RES = FLUTTER / "android/app/src/main/res"
IOS_ICONS = FLUTTER / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
IOS_LAUNCH = FLUTTER / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
WEB = FLUTTER / "web"
BRAND_HEX = "#2563EB"
BRAND_RGB = (37, 99, 235)


def main() -> None:
    subprocess.run(
        ["node", str(REPO / "design/brand/scripts/build-logos.mjs")],
        cwd=REPO,
        check=True,
        stdout=subprocess.DEVNULL,
    )

    APP_BRAND.mkdir(parents=True, exist_ok=True)
    WEB.mkdir(parents=True, exist_ok=True)
    (WEB / "icons").mkdir(parents=True, exist_ok=True)
    SITE.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="lani-customer-assets-") as tmp:
        tmp_dir = Path(tmp)
        micro_png = tmp_dir / "mark-micro-2048.png"
        wordmark_png = tmp_dir / "wordmark.png"
        wordmark_dark_png = tmp_dir / "wordmark-on-dark.png"
        mono_png = tmp_dir / "mark-mono-2048.png"

        mark = render_mark_hires(EXACT, tmp_dir, master=1024)
        render_svg(LOGOS / "mark-micro.svg", micro_png, 2048, 2048)
        micro = Image.open(micro_png).convert("RGBA").resize(
            (1024, 1024), Image.Resampling.LANCZOS
        )
        render_svg(LOGOS / "lockup.svg", wordmark_png, 2400, 512)
        render_svg(LOGOS / "lockup-on-dark.svg", wordmark_dark_png, 2400, 512)
        wordmark = Image.open(wordmark_png).convert("RGBA")
        wordmark_dark = Image.open(wordmark_dark_png).convert("RGBA")
        render_svg(LOGOS / "mark-mono.svg", mono_png, 2048, 2048)
        mono = Image.open(mono_png).convert("RGBA").resize(
            (1024, 1024), Image.Resampling.LANCZOS
        )

        mark.save(PUBLIC / "logo.png", optimize=True)
        wordmark.save(PUBLIC / "logo-wordmark.png", optimize=True)
        wordmark_dark.save(PUBLIC / "logo-wordmark-on-dark.png", optimize=True)
        resized(mark, 64, opaque=True, brand_rgb=BRAND_RGB).save(
            PUBLIC / "favicon.png", optimize=True
        )
        resized(mark, 192, opaque=True, brand_rgb=BRAND_RGB).save(
            PUBLIC / "icon-192.png", optimize=True
        )
        resized(mark, 512, opaque=True, brand_rgb=BRAND_RGB).save(
            PUBLIC / "icon-512.png", optimize=True
        )
        shutil.copy2(PUBLIC / "favicon.png", SITE / "favicon.png")
        shutil.copy2(EXACT, PUBLIC / "logo.svg")
        shutil.copy2(LOGOS / "lockup.svg", PUBLIC / "logo-wordmark.svg")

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

        colors = ANDROID_RES / "values" / "colors.xml"
        if colors.exists():
            text = colors.read_text()
            text = re.sub(
                r'(<color name="splash_bg">)[^<]+',
                r"\g<1>#F5F7FB",
                text,
            )
            colors.write_text(text)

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

        if IOS_LAUNCH.exists():
            for name, size in (
                ("LaunchImage.png", 168),
                ("LaunchImage@2x.png", 336),
                ("LaunchImage@3x.png", 504),
            ):
                resized(mark, size).save(IOS_LAUNCH / name, optimize=True)

        resized(mark, 48, opaque=True, brand_rgb=BRAND_RGB).save(
            WEB / "favicon.png", optimize=True
        )
        resized(mark, 192, opaque=True, brand_rgb=BRAND_RGB).save(
            WEB / "icons" / "Icon-192.png", optimize=True
        )
        resized(mark, 512, opaque=True, brand_rgb=BRAND_RGB).save(
            WEB / "icons" / "Icon-512.png", optimize=True
        )
        pad_maskable(mark, 192, (*BRAND_RGB, 255)).save(
            WEB / "icons" / "Icon-maskable-192.png", optimize=True
        )
        pad_maskable(mark, 512, (*BRAND_RGB, 255)).save(
            WEB / "icons" / "Icon-maskable-512.png", optimize=True
        )

    print(f"Customer production assets exported to {PUBLIC}, {SITE}, and {FLUTTER}")


if __name__ == "__main__":
    main()
