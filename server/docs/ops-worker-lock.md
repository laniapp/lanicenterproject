# Worker lock (hire-ready — do not invite yet)

Control we will use when we hire. **Do not open Cursor seats or invite workers from this doc alone.**

## Cursor

- **Rand** creates the worker’s Cursor account. Shankar does not need to.
- Only **Rand** and **Shankar** are Cursor admins.
- Only Rand and Shankar merge, deploy, hold the office machine, and the support desk.

## Device

Stored on the employee record at creation:

- `own_laptop` — worker’s own computer
- `rand_handed` — computer Rand hands them

## Exactly one area

Chosen when the account is created — one of:

- `buyer`
- `supplier`
- `admin`
- `register` (POS)

The account **cannot** open: server, database, secrets, ops, deploy, or any other area.

## Implementation hooks

- Constants / validation: `src/modules/opsWorkerLock.ts` (+ `opsPrincipals.ts` area list)
- Persistence key when created later: Setting `ops:worker:{id}` (JSON `OpsWorkerRecord`)
