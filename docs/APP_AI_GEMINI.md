# App AI vs classical search

## Product search (default) — classical, fast

Buyer search (`POST /api/storefront/ai-search`) is **not** live Gemini.

It uses:

1. Kurdish dialect alias expand (local — Kurmanji Latin, Badînî, Hawrami, …)
2. Concept lexicon (CKB / AR / EN / KMR / HAC surfaces)
3. BM25 over search documents
4. Optional local ONNX embeddings (`LOCAL_EMBEDDINGS=1`)
5. Reciprocal Rank Fusion (RRF)

`SEARCH_AI_EXPAND` defaults to `0`. Logs tagged `[search]`.

## AI mode — shopping chatbot (paid limits)

| Layer | Detail |
|-------|--------|
| API | `POST /api/storefront/ai-chat` (**requires buyer login**) |
| Quotas | Guest `0` · Free `AI_CHAT_FREE_DAILY` (10) · Market Plus `AI_CHAT_PLUS_DAILY` (100) |
| Body | `{ message, locale?, history? }` |
| Model | MWAPI 2-tier — chat default **Haiku** (`AI_CHAT_TASK=fast`); Sonnet reserved for product i18n / optional `AI_CHAT_TASK=kurdish` |
| Cheap path | Local intents (greet/cart/orders/support/wishlist/plus = $0); history ≤4; compact glossary; catalog rank only when `searchQuery` set |
| Dialects | Understands Kurmanji + Sorani + Southern + Zazaki + Gorani/Hawrami families (see `server/data/kurdish-dialects.json`) |
| Reply UI locales | `en` `ar` `ckb` `kmr` `bad` `hac` |
| App | Flutter `/ai` (AuthRequiredGate) — sparkles on Search + Settings |

Response includes `remaining`, `limit`, `plusActive`, `dialectDetected`.

Quota errors: `err_ai_login` (401), `err_ai_quota` / `err_ai_plus_required` (429).

## Language jobs — always Gemini

Catalog / category / admin translate and dialect normalize use **Gemini only**.

- `FREE_GOOGLE_TRANSLATE` default `0` (emergency only)
- `translateTrilingual` → Gemini first
- `geminiNormalizeDialectQuery` for chat (+ optional search)

## Kurdish coverage

**UI picker:** English, Arabic, Sorani (`ckb`), Kurmanji Hawar (`kmr`), Badînî (`bad`), Hawrami (`hac`).

**AI understanding:** all major families and sub-dialect aliases (Badini, Hekarî, Botanî, …, Hewlêrî, Slemani, Feylî, Hewramî, Shabaki, Zazaki, …). Micro-accents are **not** separate UI packs.

## Secure Gemini API key (important)

**Never put the key in the Flutter/Android/Browser app.** Only `server/.env` → `GEMINI_API_KEY` (gitignored). Buyer apps call our API; our API calls Google.

### Preferred (simplest + free tier)

1. Open [Google AI Studio → API keys](https://aistudio.google.com/apikey)
2. Create a key in project **Lani Center** (`lanicenter-com`)
3. Paste into prod `GEMINI_API_KEY`
4. Do **not** reuse Firebase **Android key** / **Browser key**

### If creating the key in Google Cloud Console (Credentials)

Fix these before Create:

| Setting | Secure choice |
|---------|----------------|
| **Name** | `Lani Center Gemini server` (dedicated; not Firebase keys) |
| **API restrictions** | **Restrict key** → select **only** Generative Language API (Gemini). **Not** “39 APIs” |
| **Application restrictions** | **IP addresses** → your production API server IP(s) only. Leave **None** only for short local tests |
| **Service account bind** | If Console says bind is required for Gemini/Agent Platform, create a **dedicated** SA (not `firebase-adminsdk-…`) and bind this key to it. Org policy may force this |
| **Firebase keys** | Leave Android/Browser keys alone — they are for FCM/Firebase clients |

After create: copy once into server env, rotate if it ever leaked in chat/git.

### App-side protections already in code

- Key only read from server env; Flutter never sees it
- `crsr_` Cursor keys rejected
- AI chat requires login + daily quotas + Market Plus soft paywall
- Logs redact key (`abcd…wxyz`)
- Platform health-ops exposes `gemini.configured` / `keyHint` only (never the raw secret)

## Env

| Var | Role |
|-----|------|
| `MWAPI_API_KEY` / `GEMINI_API_KEY` | Server-only gateway key |
| `GEMINI_ENABLED` | `1` / `0` |
| `AI_MODEL_FAST` | default `claude-haiku-5-5` (chat JSON) |
| `AI_MODEL_KURDISH` | default `claude-sonnet-5-5` (product localize) |
| `AI_CHAT_TASK` | default `fast` — set `kurdish` for Sonnet chat |
| `AI_CHAT_MAX_TOKENS` | default `420` |
| `AI_CHAT_DIALECT_NORMALIZE` | default `0` (local lexicon) |
| `SEARCH_AI_EXPAND` | default `0` |
| `AI_CHAT_GUEST_DAILY` | default `0` |
| `AI_CHAT_FREE_DAILY` | default `10` |
| `AI_CHAT_PLUS_DAILY` | default `100` |
| `LOCAL_EMBEDDINGS` | default `1` |
| `FREE_GOOGLE_TRANSLATE` | default `0` |

## Cursor API keys

Cursor Cloud Agent keys (`crsr_…`) cannot power in-app chat. Use Google AI Studio / Generative Language for `GEMINI_API_KEY`.
