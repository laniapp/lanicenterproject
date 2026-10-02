# AI policy — homeserver g4f (OpenAI-compatible)

Paid cloud AI (Google AI Studio, OpenAI billed API, etc.) is **not** used by the app.
**Pollinations** is not used.

Local **g4f** on `:1337` powers:

- Product title/description localization (`productI18n.ts`)
- Category label translate
- Shopper **search query expand** (`searchGeminiExpand.ts` → then local lexicon/BM25/embeddings)
- Dropship explore / AI import

```bash
GEMINI_ENABLED=1
GEMINI_API_KEY=g4f
GEMINI_BASE_URL=http://127.0.0.1:1337/v1
GEMINI_MODEL=gpt-4o-mini
GEMINI_PROVIDER=Yqcloud
GEMINI_FALLBACK_MODELS=
```

Start the proxy: `server/scripts/start-g4f.sh` (listens with `--g4f-api-key g4f`).

g4f may still call free upstream providers (e.g. Yqcloud). For fully offline models, install Ollama later and point `GEMINI_BASE_URL` at it.

Free Google Translate is **off** by default (`FREE_GOOGLE_TRANSLATE=0`).

## Hard rules

1. **No Google AI Studio** for catalog or search.
2. Search: AI expands query → local ranker (lexicon + BM25 + optional ONNX).
3. **Concept hit → strict** — only products matching that concept.
4. **Unknown Latin slang → empty** — never invent unrelated catalog hits.
5. **Trigrams never alone** — only boost when a real token/name already matched.
6. Dense embeddings stay **local ONNX** (`localEmbedder.ts`), not cloud vectors.

## Env

```bash
GEMINI_ENABLED=1
GEMINI_API_KEY=g4f
GEMINI_BASE_URL=http://127.0.0.1:1337/v1
GEMINI_MODEL=gpt-4o-mini
GEMINI_PROVIDER=Yqcloud
GEMINI_FALLBACK_MODELS=
```
