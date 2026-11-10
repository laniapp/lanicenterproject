---
name: no-junk
description: >-
  Remove unreferenced screenshots, temp videos, and debug dumps, and shorten
  files only by cutting unused code. Use when the user asks to clean, optimize,
  or stop junk from landing in the repo.
---

# No junk

1. Inventory tracked images and videos that are not app icons, brand marks, or catalog assets.
2. Search the repo for each filename before deleting. If a screen, route, or stylesheet uses it, keep it.
3. Remove screenshot dumps (`shot_*`, `.glass-verify/`, `store-screenshots/`) and videos nothing links to.
4. Shorten a source file by deleting unused imports and dead branches. Do not drop a used widget, route, or API field to hit a line count.
5. Add the path to `.gitignore` when the same dump would be recreated.
6. Leave `.env`, keystores, and `Package.resolved` unless the task is specifically those files.
