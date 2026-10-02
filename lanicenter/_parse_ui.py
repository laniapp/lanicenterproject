import re
import sys

path = sys.argv[1] if len(sys.argv) > 1 else "ui_m3.xml"
t = open(path, encoding="utf-8", errors="ignore").read()
items = re.findall(
    r'content-desc="([^"]*)".*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',
    t,
)
for d, a, b, c, e in items:
    if d.strip():
        print(f"{d} @ {a},{b}-{c},{e}")
