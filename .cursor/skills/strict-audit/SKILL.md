---
name: strict-audit
description: Run a Staff-level security and regression review on uncommitted Lani Center changes
---
1. Launch `staff-code-reviewer` (`grok-4.7`, readonly) to inspect `git diff`.
2. Review for multi-vendor permission leaks, Prisma transaction safety, and Flutter UI edge cases.
