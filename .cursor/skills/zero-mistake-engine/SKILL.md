---
name: zero-mistake-engine
description: Finish a Lani Center change with complete code, the design pack, and a clean analyzer before calling it done.
---

# Zero-mistake engine

Use this when a task must land production-ready in one pass.

1. Read the existing always-on rules first. They win on conflicts: `00-global-standards` (no Zod, no new design system), `forui-ocean-design`, `db-conventions`, `03-security-and-auth`, `kurdish-sorani-badini`, `area-workers`.
2. Follow `.cursor/rules/00-core-zero-mistake-engine.mdc` for the edit and the verify command.
3. Follow `.cursor/rules/01-bespoke-ui-anti-ai-slop.mdc` for any UI. Tokens live in `packages/lani_design`.
4. Follow `.cursor/rules/02-maximum-security-fortress.mdc` for API, Prisma, auth, and tokens.
5. Do not replace or delete the other rules, skills, or agents. Add only the lines the task needs.
