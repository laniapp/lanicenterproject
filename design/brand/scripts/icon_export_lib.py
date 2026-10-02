"""Shared high-quality icon raster helpers for Lani brand exports."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image


# Standard launcher densities (48dp).
LAUNCHER_MIPMAPS = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

# Adaptive foreground is 108dp (safe zone lives inside).
ADAPTIVE_FOREGROUNDS = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}

# Status-bar / notification small icon is 24dp white silhouette.
NOTIFICATION_DRAWABLES = {
    "drawable-mdpi": 24,
    "drawable-hdpi": 36,
    "drawable-xhdpi": 48,
    "drawable-xxhdpi": 72,
    "drawable-xxxhdpi": 96,
}

ADAPTIVE_XML = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
"""


def chrome_executable() -> str:
    """Resolve headless Chrome/Chromium across Linux and Windows."""
    env = os.environ.get("CHROME_PATH") or os.environ.get("GOOGLE_CHROME_BIN")
    if env and Path(env).exists():
        return env
    if os.name == "nt":
        for candidate in (
            r"C:\Program Files\Google\Chrome\Application\chrome.exe",
            r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
        ):
            if Path(candidate).exists():
                return candidate
    for name in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome"):
        found = shutil.which(name)
        if found:
            return found
    return "google-chrome"


def render_svg(svg: Path, output: Path, width: int, height: int) -> None:
    """Rasterize SVG via headless Chrome at an explicit pixel size."""
    output.parent.mkdir(parents=True, exist_ok=True)
    raw = svg.read_text(encoding="utf-8")
    rewritten = re.sub(r'\swidth="[^"]*"', f' width="{width}"', raw, count=1)
    rewritten = re.sub(r'\sheight="[^"]*"', f' height="{height}"', rewritten, count=1)
    if "viewBox=" not in rewritten:
        rewritten = rewritten.replace("<svg", '<svg viewBox="0 0 96 96"', 1)
    if 'width="' not in rewritten:
        rewritten = rewritten.replace(
            "<svg", f'<svg width="{width}" height="{height}"', 1
        )

    with tempfile.TemporaryDirectory(prefix="lani-logo-chrome-") as profile:
        tmp_svg = Path(profile) / "render.svg"
        tmp_svg.write_text(rewritten, encoding="utf-8")
        subprocess.run(
            [
                chrome_executable(),
                "--headless",
                "--disable-gpu",
                "--hide-scrollbars",
                "--default-background-color=00000000",
                f"--user-data-dir={profile}/chrome",
                f"--window-size={width},{height}",
                f"--screenshot={output}",
                tmp_svg.resolve().as_uri(),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def render_mark_hires(svg: Path, tmp_dir: Path, *, master: int = 1024) -> Image.Image:
    """Supersample at 2× then LANCZOS-downscale for crisp mipmaps."""
    hi = tmp_dir / f"mark-{master * 2}.png"
    render_svg(svg, hi, master * 2, master * 2)
    image = Image.open(hi).convert("RGBA")
    if image.size != (master, master):
        image = image.resize((master, master), Image.Resampling.LANCZOS)
    return image


def resized(
    source: Image.Image,
    size: int,
    *,
    opaque: bool = False,
    brand_rgb: tuple[int, int, int] = (37, 99, 235),
) -> Image.Image:
    image = source.resize((size, size), Image.Resampling.LANCZOS)
    if not opaque:
        return image
    flattened = Image.new("RGB", image.size, brand_rgb)
    flattened.paste(image, mask=image.getchannel("A"))
    return flattened


def pad_maskable(
    source: Image.Image,
    size: int,
    brand_rgba: tuple[int, int, int, int],
    pad_ratio: float = 0.18,
) -> Image.Image:
    """Inset mark into adaptive safe zone on a solid brand canvas."""
    canvas = Image.new("RGBA", (size, size), brand_rgba)
    inner = int(round(size * (1 - 2 * pad_ratio)))
    icon = source.resize((inner, inner), Image.Resampling.LANCZOS)
    offset = (size - inner) // 2
    canvas.paste(icon, (offset, offset), icon)
    return canvas


def notification_glyph(source: Image.Image, size: int) -> Image.Image:
    """White-on-transparent L for Android status-bar / notification small icon."""
    img = source.resize((size, size), Image.Resampling.LANCZOS).convert("RGBA")
    pixels = img.load()
    assert pixels is not None
    for y in range(size):
        for x in range(size):
            r, g, b, a = pixels[x, y]
            if a > 40 and r > 200 and g > 200 and b > 200:
                pixels[x, y] = (255, 255, 255, a)
            else:
                pixels[x, y] = (255, 255, 255, 0)
    return img


def write_windows_icon(
    mark: Image.Image,
    ico_path: Path,
    *,
    brand_rgb: tuple[int, int, int],
) -> None:
    """Write multi-size .ico for Flutter Windows runner resources."""
    sizes = [256, 128, 64, 48, 32, 16]
    images = [resized(mark, size, opaque=True, brand_rgb=brand_rgb) for size in sizes]
    ico_path.parent.mkdir(parents=True, exist_ok=True)
    images[0].save(
        ico_path,
        format="ICO",
        sizes=[(img.width, img.height) for img in images],
        append_images=images[1:],
    )


def write_android_icons(
    android_res: Path,
    mark: Image.Image,
    *,
    brand_rgb: tuple[int, int, int],
    brand_hex: str,
) -> None:
    """Write crisp launcher, adaptive, splash, and notification icons."""
    brand_rgba = (*brand_rgb, 255)

    for folder, size in LAUNCHER_MIPMAPS.items():
        dest = android_res / folder
        dest.mkdir(parents=True, exist_ok=True)
        icon = resized(mark, size, opaque=True, brand_rgb=brand_rgb)
        icon.save(dest / "ic_launcher.png", optimize=True)
        icon.save(dest / "ic_launcher_round.png", optimize=True)

    for folder, size in ADAPTIVE_FOREGROUNDS.items():
        dest = android_res / folder
        dest.mkdir(parents=True, exist_ok=True)
        pad_maskable(mark, size, brand_rgba).save(
            dest / "ic_launcher_foreground.png", optimize=True
        )

    drawable = android_res / "drawable"
    drawable.mkdir(parents=True, exist_ok=True)
    # Fallback adaptive layer + splash (opaque tile).
    pad_maskable(mark, 432, brand_rgba).save(
        drawable / "ic_launcher_foreground.png", optimize=True
    )
    resized(mark, 512, opaque=True, brand_rgb=brand_rgb).save(
        drawable / "splash_logo.png", optimize=True
    )
    # Large notification bitmap (colored tile).
    resized(mark, 256, opaque=True, brand_rgb=brand_rgb).save(
        drawable / "ic_notification_large.png", optimize=True
    )

    for folder, size in NOTIFICATION_DRAWABLES.items():
        dest = android_res / folder
        dest.mkdir(parents=True, exist_ok=True)
        notification_glyph(mark, size).save(dest / "ic_stat_lani.png", optimize=True)

    anydpi = android_res / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(ADAPTIVE_XML)
    (anydpi / "ic_launcher_round.xml").write_text(ADAPTIVE_XML)

    colors = android_res / "values" / "colors.xml"
    if colors.exists():
        text = colors.read_text()
        text = re.sub(
            r'(<color name="ic_launcher_background">)[^<]+',
            rf"\g<1>{brand_hex}",
            text,
        )
        text = re.sub(
            r'(</color>)\s*<!--[^>]*(?:</color>)?',
            r"\1",
            text,
        )
        if "ic_launcher_background" not in text:
            text = text.replace(
                "</resources>",
                f'    <color name="ic_launcher_background">{brand_hex}</color>\n</resources>',
            )
        colors.write_text(text)
    else:
        colors.parent.mkdir(parents=True, exist_ok=True)
        colors.write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            "<resources>\n"
            f'    <color name="ic_launcher_background">{brand_hex}</color>\n'
            "</resources>\n"
        )
