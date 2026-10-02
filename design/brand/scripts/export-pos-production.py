#!/usr/bin/env python3
"""Export POS brand (exact L tile, indigo) into Flutter production assets."""

from __future__ import annotations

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
LOGOS = REPO / "design/brand/logos/pos"
EXACT = LOGOS / "mark-v1-exact.svg"
FLUTTER = REPO / "lanicenter_pos"
APP_BRAND = FLUTTER / "assets/brand"
ANDROID_RES = FLUTTER / "android/app/src/main/res"
POS_PKG_IMAGES = REPO / "packages/lani_pos/assets/images"
BRAND_HEX = "#4F46E5"
BRAND_RGB = (79, 70, 229)


def main() -> None:
    subprocess.run(
        ["node", str(REPO / "design/brand/scripts/build-logos.mjs")],
        cwd=REPO,
        check=True,
        stdout=subprocess.DEVNULL,
    )

    APP_BRAND.mkdir(parents=True, exist_ok=True)
    POS_PKG_IMAGES.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="lani-pos-assets-") as tmp:
        tmp_dir = Path(tmp)
        mark = render_mark_hires(EXACT, tmp_dir, master=1024)

        mark.save(APP_BRAND / "logo-mark.png", optimize=True)
        resized(mark, 256).save(APP_BRAND / "logo-mark-sm.png", optimize=True)
        mark.save(APP_BRAND / "logo-app-icon.png", optimize=True)

        # Splash / in-app logo used by ElegantLogoAnimation.
        resized(mark, 512, opaque=True, brand_rgb=BRAND_RGB).save(
            POS_PKG_IMAGES / "logo.png", optimize=True
        )
        resized(mark, 512, opaque=True, brand_rgb=BRAND_RGB).save(
            POS_PKG_IMAGES / "icon.PNG", optimize=True
        )

        write_android_icons(
            ANDROID_RES, mark, brand_rgb=BRAND_RGB, brand_hex=BRAND_HEX
        )
        write_windows_icon(
            mark,
            FLUTTER / "windows/runner/resources/app_icon.ico",
            brand_rgb=BRAND_RGB,
        )

        mark.save(REPO / "design/brand/exports/lani-pos-mark-1024.png", optimize=True)

    shutil.copy2(EXACT, APP_BRAND / "logo.svg")
    print(f"POS production assets exported to {FLUTTER} and {POS_PKG_IMAGES}")


if __name__ == "__main__":
    main()
