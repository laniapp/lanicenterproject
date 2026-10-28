---
name: strict-audit
description: Run a Staff-level security and regression review on uncommitted Lani Center changes
---
1. Launch `staff-code-reviewer` (`grok-4.7`, readonly) on `git diff`.
2. Review for tenant/`sellerId` leaks, Prisma transaction safety, N+1, Flutter edge cases.
3. Flag cross-area path edits vs `area-workers` / `scripts/area-allowlist.sh`.
4. Flag Design Pack violations and any secret or retired Raman/Windows sync rituals.
5. Require DoD gaps fixed before merge advice.
