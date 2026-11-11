---
name: surgical-debug
description: Zero-loop root-cause debugging workflow for Lani Center using Grok 4.7
---
1. Follow `ai-debugging-playbook` first: exact error, two images, or a stored crash report. Then map CleanShot / numbered bugs (`N Fixed` / `N Not fixed`); fix only open IDs.
2. Delegate to `root-cause-debugger` (`grok-4.7`) with the exact log, screenshot, or stack.
3. Anti-loop: max 2 identical fails without new evidence → new hypothesis or blocker report.
4. Apply surgical patch inside claimed area paths only.
5. Verify those IDs; pass DoD (no residue); commit/push; update SESSION_BRIEF.
