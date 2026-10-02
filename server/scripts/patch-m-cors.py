from pathlib import Path

p = Path("/opt/lanicenter/server/.env")
t = p.read_text()
needle = "https://lanicenter.com,"
add = "https://lanicenter.com,https://m.lanicenter.com,http://m.lanicenter.com,"
print("before", "https://m.lanicenter.com" in t)
if "https://m.lanicenter.com" not in t:
    if needle not in t:
        raise SystemExit("needle missing")
    p.write_text(t.replace(needle, add, 1))
print("after", "https://m.lanicenter.com" in p.read_text())
