import re

xml = open(r"D:\lanicenterproject\lanicenter\ui.xml", encoding="utf-8", errors="ignore").read()
print("=== clickables ===")
for m in re.finditer(
    r'clickable="true"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml
):
    x1, y1, x2, y2 = map(int, m.groups())
    print(f"  [{x1},{y1}][{x2},{y2}] cy={(y1+y2)//2} w={x2-x1} h={y2-y1}")

print("=== content-desc ===")
for m in re.finditer(
    r'content-desc="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml
):
    cd, x1, y1, x2, y2 = m.group(1), *map(int, m.group(2, 3, 4, 5))
    if cd.strip():
        print(f"  {cd!r} [{x1},{y1}][{x2},{y2}]")
