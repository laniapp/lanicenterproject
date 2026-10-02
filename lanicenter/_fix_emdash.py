from pathlib import Path

p = Path(r"D:\lanicenterproject\lanicenter\lib\screens\product_detail_widgets.dart")
t = p.read_text(encoding="utf-8")
t2 = t.replace("â€”", "—")
if t != t2:
    p.write_text(t2, encoding="utf-8")
    print("fixed widgets comment")
else:
    print("no change", "â€”" in t)
