"""Rebuild brand PNGs into assets/brand/ and server/public/.

Optional masters: assets/brand/source/logo-*-master.png
If masters are missing, syncs from existing optimized assets/brand/*.png into server/public only.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image

import os

ROOT = Path(__file__).resolve().parents[1]
BRAND = ROOT / "assets" / "brand"
SOURCE = BRAND / "source"
# After moving server/: LANICENTER_SERVER_ROOT=/path/to/server
_SERVER = Path(os.environ.get("LANICENTER_SERVER_ROOT", str(ROOT / "server"))).expanduser().resolve()
PUBLIC = _SERVER / "public"


def near_black_to_alpha(im: Image.Image, threshold: int = 20) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    assert px is not None
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and r <= threshold and g <= threshold and b <= threshold:
                px[x, y] = (0, 0, 0, 0)
    return im


def trim_transparent(im: Image.Image, pad: int = 0) -> Image.Image:
    im = im.convert("RGBA")
    bbox = im.getbbox()
    if not bbox:
        return im
    l, t, r, b = bbox
    return im.crop(
        (
            max(0, l - pad),
            max(0, t - pad),
            min(im.width, r + pad),
            min(im.height, b + pad),
        )
    )


def fit_square(im: Image.Image, size: int, pad_ratio: float = 0.08) -> Image.Image:
    im = trim_transparent(im)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    pad = int(size * pad_ratio)
    box = max(1, size - 2 * pad)
    w, h = im.size
    scale = min(box / w, box / h)
    nw, nh = max(1, int(w * scale)), max(1, int(h * scale))
    resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas.paste(resized, ((size - nw) // 2, (size - nh) // 2), resized)
    return canvas


def save_png(im: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, format="PNG", optimize=True, compress_level=9)
    rel = path.relative_to(ROOT)
    print(f"Wrote {rel}  {im.size[0]}x{im.size[1]}  {path.stat().st_size / 1024:.1f} KB")


def write_server_icons(mark: Image.Image, word: Image.Image) -> None:
    save_png(fit_square(mark, 512, 0.08), PUBLIC / "logo.png")
    save_png(fit_square(mark, 64, 0.08), PUBLIC / "favicon.png")
    web_word = word.convert("RGBA")
    if web_word.width > 1200:
        ratio = 1200 / web_word.width
        web_word = web_word.resize(
            (1200, max(1, int(web_word.height * ratio))),
            Image.Resampling.LANCZOS,
        )
    save_png(web_word, PUBLIC / "logo-wordmark.png")
    try:
        fit_square(mark, 32, 0.08).save(
            PUBLIC / "favicon.ico",
            format="ICO",
            sizes=[(16, 16), (32, 32), (48, 48)],
        )
        print(f"Wrote {(PUBLIC / 'favicon.ico').relative_to(ROOT)}")
    except Exception as exc:  # noqa: BLE001
        print(f"favicon.ico skipped: {exc}")


def main() -> None:
    mark_master = SOURCE / "logo-mark-master.png"
    word_master = SOURCE / "logo-wordmark-master.png"
    mark_opt = BRAND / "logo-mark.png"
    word_opt = BRAND / "logo-wordmark.png"

    if mark_master.exists() and word_master.exists():
        print("Processing masters → assets/brand + server/public...")
        mark = Image.open(mark_master)
        work = mark.resize((2048, 2048), Image.Resampling.LANCZOS)
        work = near_black_to_alpha(work, threshold=20)
        work = trim_transparent(work, pad=4)
        save_png(fit_square(work, 1024, 0.08), BRAND / "logo-mark.png")
        save_png(fit_square(work, 256, 0.08), BRAND / "logo-mark-sm.png")

        word = Image.open(word_master).convert("RGBA")
        word = trim_transparent(word, pad=24)
        max_w = 2048
        if word.width > max_w:
            ratio = max_w / word.width
            word = word.resize(
                (max_w, max(1, int(word.height * ratio))),
                Image.Resampling.LANCZOS,
            )
        save_png(word, BRAND / "logo-wordmark.png")
        write_server_icons(work, word)
    elif mark_opt.exists() and word_opt.exists():
        print("No masters — syncing existing assets/brand → server/public...")
        write_server_icons(Image.open(mark_opt), Image.open(word_opt))
    else:
        raise SystemExit(
            "Nothing to do: need either assets/brand/source/*-master.png "
            "or existing assets/brand/logo-mark.png + logo-wordmark.png"
        )

    print("Done.")


if __name__ == "__main__":
    main()
