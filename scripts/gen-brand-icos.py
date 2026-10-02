"""Generate multi-size Windows ICO + PNG from official L-mark geometry."""
from __future__ import annotations

import struct
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(r"D:\lanicenterproject")

SUPPLIER = (0x0F, 0x76, 0x6E)
ADMIN = (0xE1, 0x1D, 0x48)
BUYER = (0x25, 0x63, 0xEB)
POS = (0x4F, 0x46, 0xE5)
SIZES = (16, 24, 32, 48, 64, 128, 256)


def draw_mark(size: int, bg: tuple[int, int, int]) -> Image.Image:
    s = size / 64.0
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    radius = max(1, int(14 * s))
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=radius, fill=bg + (255,))
    white = (255, 255, 255, 255)
    d.rounded_rectangle(
        (13.333 * s, 13.333 * s, (13.333 + 9.333) * s, (13.333 + 37.333) * s),
        radius=max(1, int(4.667 * s)),
        fill=white,
    )
    d.rounded_rectangle(
        (27.333 * s, 41.333 * s, (27.333 + 23.333) * s, (41.333 + 9.333) * s),
        radius=max(1, int(4.667 * s)),
        fill=white,
    )
    d.rounded_rectangle(
        (28 * s, 27.133 * s, (28 + 8.867) * s, (27.133 + 8.867) * s),
        radius=max(1, int(2.483 * s)),
        fill=white,
    )
    return img


def _png_bytes(img: Image.Image) -> bytes:
    from io import BytesIO

    buf = BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def write_ico(path: Path, bg: tuple[int, int, int]) -> None:
    """Write a real multi-size ICO (PNG-compressed entries)."""
    frames = [draw_mark(n, bg) for n in SIZES]
    pngs = [_png_bytes(f) for f in frames]
    count = len(frames)
    # ICONDIR + ICONDIRENTRY * n + payloads
    offset = 6 + 16 * count
    header = struct.pack("<HHH", 0, 1, count)
    entries = bytearray()
    payload = bytearray()
    for img, data in zip(frames, pngs):
        w = 0 if img.width >= 256 else img.width
        h = 0 if img.height >= 256 else img.height
        entries += struct.pack("<BBBBHHII", w, h, 0, 0, 1, 32, len(data), offset)
        payload += data
        offset += len(data)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + entries + payload)
    print(f"wrote {path} ({path.stat().st_size} bytes, {count} sizes)")


def write_png(path: Path, bg: tuple[int, int, int], size: int = 1024) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    draw_mark(size, bg).save(path, format="PNG")
    print(f"wrote {path} ({path.stat().st_size} bytes)")


def main() -> None:
    write_ico(ROOT / "lanicenter_supplier/windows/runner/resources/app_icon.ico", SUPPLIER)
    write_ico(ROOT / "lanicenter_admin/windows/runner/resources/app_icon.ico", ADMIN)
    write_ico(ROOT / "packaging/windows/assets/setup-supplier.ico", SUPPLIER)
    write_ico(ROOT / "packaging/windows/assets/setup-admin.ico", ADMIN)
    write_ico(ROOT / "packaging/windows/assets/setup-buyer.ico", BUYER)
    write_ico(ROOT / "packaging/windows/assets/setup.ico", BUYER)
    write_png(ROOT / "lanicenter_supplier/assets/brand/logo-app-icon.png", SUPPLIER)
    write_png(ROOT / "lanicenter_admin/assets/brand/logo-app-icon.png", ADMIN)
    write_png(ROOT / "lanicenter_pos/assets/brand/logo-app-icon.png", POS)
    write_png(ROOT / "design/brand/exports/lani-supplier-mark-1024.png", SUPPLIER)
    write_png(ROOT / "design/brand/exports/lani-admin-mark-1024.png", ADMIN)
    write_png(ROOT / "design/brand/exports/lani-pos-mark-1024.png", POS)
    write_ico(ROOT / "lanicenter_pos/windows/runner/resources/app_icon.ico", POS)
    # Preview PNGs for visual check
    write_png(ROOT / "packaging/windows/assets/preview-supplier-256.png", SUPPLIER, 256)
    write_png(ROOT / "packaging/windows/assets/preview-admin-256.png", ADMIN, 256)
    write_png(ROOT / "packaging/windows/assets/preview-pos-256.png", POS, 256)
    print("done")


if __name__ == "__main__":
    main()
