# Lani Center — `.cursor/` agent OS

Index for Cursor rules, agents, skills, and hooks. Canonical narrative: [`docs/RAND_AGENT_PLAYBOOK.md`](../docs/RAND_AGENT_PLAYBOOK.md). Owner areas: [`docs/SHANKAR_OWNER_AREAS.md`](../docs/SHANKAR_OWNER_AREAS.md). Rolling state: [`docs/agent/SESSION_BRIEF.md`](../docs/agent/SESSION_BRIEF.md). Owner/members: [`docs/OWNER_MEMBER_CONTROL.md`](../docs/OWNER_MEMBER_CONTROL.md). Areas: [`docs/AREA_WORKERS.md`](../docs/AREA_WORKERS.md). Path SoT: [`scripts/area-allowlist.sh`](../scripts/area-allowlist.sh).

**Hosts:** Linux homeserver `lanicenter` (owner Shankar Mardan) + randa-mac (worker Rand Bahadin). Raman/Windows PC retired.

## AlwaysApply rules (`rules/`)

| File | Role |
|------|------|
| `00-core-orchestrator.mdc` | Production bar + subagent router |
| `00-core-zero-mistake-engine.mdc` | Complete edits, strict types, verify until clean |
| `01-bespoke-ui-anti-ai-slop.mdc` | Design-pack UI, RTL, five screen states |
| `02-maximum-security-fortress.mdc` | Secrets, tenant, Prisma, webhook boundaries |
| `always-save-everywhere.mdc` | Commit + push after meaningful edits (Forgejo `origin` first, then `github-backup`) |
| `forgejo-sync-one-area.mdc` | Forgejo sync bus, session pull, one person per area |
| `shankar-owner-areas.mdc` | Owner Shankar: one chat/one area, claim/roster, chat starters |
| `dev-hosts-mac-linux.mdc` | Mac vs Linux host split |
| `area-workers.mdc` | Area branch + path lock (incl. support); meta = owner only |
| `token-quality-pacing.mdc` | Quality + month pacing + anti-loop |
| `rand-working-style.mdc` | CleanShot / Fixed–Not fixed / short replies |
| `job-definition-of-done.mdc` | Zero unfinished / zero residue / verify gate |
| `ai-debugging-playbook.mdc` | Logs, two images, or a stored crash report before a fix |
| `no-auto-flutter-builds.mdc` | No release builds unless user asks |
| `publish-all-three-apks.mdc` | Publish only on explicit ask (randa-mac) |
| `forui-ocean-design.mdc` | Ocean / lani_design chrome |
| `db-conventions.mdc` | Tenant, settings keys, money ledgers |

## On-demand rules (globs)

| File | When |
|------|------|
| `01-flutter-frontend.mdc` | Dart / Flutter |
| `02-backend-prisma-api.mdc` | server / Prisma / TS |
| `03-security-and-auth.mdc` | auth / payments / webhooks |
| `04-testing-and-verification.mdc` | tests |

## Agents (`agents/`)

| Agent | Model | Use |
|-------|-------|-----|
| `codebase-scout` | composer-2.5 | Search (readonly) |
| `precision-builder` | composer-2.5 | Surgical implementation |
| `principal-architect` | grok-4.7 | Design / API / schema (readonly) |
| `root-cause-debugger` | grok-4.7 | Bugs / root cause |
| `staff-code-reviewer` | grok-4.7 | Security / regression audit (readonly) |

## Skills (`skills/`)

| Skill | When |
|-------|------|
| `architect-and-build` | New feature end-to-end |
| `ai-debugging-playbook` | Any bug: backend logs, two images, or crash reports |
| `surgical-debug` | Screenshot / numbered bugs |
| `lani-design-pack` | UI chrome / theme |
| `strict-audit` | Pre-merge security review |
| `zero-mistake-engine` | Complete edit + pack + verify in one pass |
| `lani-motion-craft` | Pack motion and desktop tables; no GSAP/Lenis/React Bits |

## Hooks

[`hooks.json`](hooks.json) → [`hooks/`](hooks/):

- `sessionStart` — owner vs worker context + allowlist
- `beforeShellExecution` — area/checkout/secret/force-push gates
- `beforeReadFile` — secret / owner-home read gate

Workers: `LANI_WORKER=1` + `LANI_AREA=<name>`. Install git guard: `./scripts/install-area-git-hooks.sh`.

## Load order (mental model)

1. AlwaysApply (thin, cached)
2. SESSION_BRIEF + playbook when continuing work
3. Area allowlist / branch
4. Skills / agents on demand
5. DoD gate → commit/push
