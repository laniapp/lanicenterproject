---
name: minimum-change
description: >-
  Karpathy minimum-diff rule for every code change. List assumptions before
  editing, write only what was asked, keep the diff small, do not delete code
  you do not understand, and for a bug write a failing check then make it
  pass. Use on any edit, refactor, bug fix, or "apply this to the whole
  project".
---

# Minimum change

From Andrej Karpathy's note on AI coding mistakes (cited by @agenticfact):

1. List assumptions first. If any are unclear, stop and ask. Do not start the wide edit.
2. Write the minimum. Nothing that was not asked for.
3. If 200 lines could be 50, cut before shipping.
4. Touch only the lines this change needs. Do not delete code you do not understand.
5. For a bug: reproduce it with a test or the same user action, then make that check pass. Do not call it fixed from a reading of the code.
6. "The whole project" means the skill is on for every area chat. It does not mean rewrite every app in one pass.
