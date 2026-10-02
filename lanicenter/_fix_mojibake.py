from pathlib import Path

p = Path(r"D:\lanicenterproject\lanicenter\lib\screens\product_detail_screen.dart")
text = p.read_text(encoding="utf-8")

# Fix brand placeholder comparisons that were corrupted (UTF-8 misread).
old = """                                      // Hide catalog placeholders (Other / General / â€¦).
                                      final showBrand = brand.isNotEmpty &&
                                          brandLower != 'general' &&
                                          brandLower != 'other' &&
                                          brandLower != 'n/a' &&
                                          brandLower != 'na' &&
                                          brandLower != 'Ú¯Ø´ØªÛŒ' &&
                                          brandLower != 'Ù‡ÛŒØªØ±' &&
                                          brandLower != 'Ø£Ø®Ø±Ù‰' &&
                                          brandLower != 'Ø§Ø®Ø±Ù‰' &&
                                          brandLower != 'Ø¹Ø§Ù…';"""

new = """                                      // Hide catalog placeholders (Other / General / …).
                                      final showBrand = brand.isNotEmpty &&
                                          brandLower != 'general' &&
                                          brandLower != 'other' &&
                                          brandLower != 'n/a' &&
                                          brandLower != 'na' &&
                                          brandLower != 'گشتی' &&
                                          brandLower != 'هیتر' &&
                                          brandLower != 'أخرى' &&
                                          brandLower != 'اخرى' &&
                                          brandLower != 'عام';"""

if old not in text:
    # Try reading exact lines around brandLower
    idx = text.find("brandLower != 'general'")
    print("old block missing; context:")
    print(repr(text[idx - 80 : idx + 400]))
    raise SystemExit(1)

text = text.replace(old, new, 1)

# Fix em-dash mojibake in nearby comments if present
text = text.replace("â€”", "—")
text = text.replace("â€¦", "…")

p.write_text(text, encoding="utf-8")
print("fixed")
