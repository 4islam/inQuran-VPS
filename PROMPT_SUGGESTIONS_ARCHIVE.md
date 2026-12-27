# Archived Prompt Suggestions

Executed prompts, bug reports, and feature requests from `PROMPT_SUGGESTIONS.md` (`## Pending Action Items`) are automatically moved here once implemented, verified, and deployed by the Antigravity workflow / daily 2:00 AM daemon.

## 2026-12-27

- [x] **(2026-12-27 | `v9.3.7` | `9d873b2`)** Add explicit `OPTIONS` (`204 No Content` with appropriate `Allow` / CORS headers) route handlers to `/api/track-root-view` and `/api/exegesis` (with unit tests) to eliminate daily `OPTIONS` `404` responses and Astro router warnings in Production logs.
  - **Outcome:** Added `OPTIONS` (`204 No Content` with `Allow` + CORS headers) and `Access-Control-Allow-Origin: *` response headers on `/api/track-root-view`, `/api/exegesis`, and `/api/word-gloss` (which also had `162` `OPTIONS` router warnings in Prod logs), added unit tests (`track-root-view.test.ts`, `exegesis.test.ts`, `word-gloss.test.ts`), verified `astro check` (`0` errors) and Vitest + Node build, deployed to Staging (`20261227_080703`) and Production (`20261227_080805`) with `8/8` smoke tests passing on both, and verified `HTTP/2 204` preflight responses live on both hosts.
- [x] **(2026-12-27 | `v9.3.7` | `9d873b2`)** Replace `.single()` with `.maybeSingle()` on verse lookup paths (single-verse SSR/API fetchers and `VerseOfTheDay`) so bot 404 probes for non-existent chapter/verse coordinates handle 0-row results cleanly without logging noisy `PGRST116` ("The result contains 0 rows") errors to PM2 stderr; add unit tests covering missing-verse lookups.
  - **Outcome:** Added shared `fetchSingleVerse()` helper (`src/lib/verse-lookup.ts`) using `.maybeSingle()` with out-of-range coordinate short-circuiting (`1..114`, `1..300`), wired it into `src/pages/chapter/[chapter]/verse/[verse].astro` (also setting HTTP `404` when missing), `src/components/VerseOfTheDay.astro`, and `src/components/RamadhanReflection.tsx`, updated `src/pages/topic/[...slug].astro` to `.maybeSingle()`, added missing-verse unit tests (`verse-lookup.test.ts`, `exegesis.test.ts`), aligned `SurahIntroCard.test.tsx`, and verified clean `404` responses on Staging and Production with zero new `PGRST116` stderr errors.

## 2026-12-23

- [x] **(2026-12-23 | `v9.0.16` | `639bc41`, `93923ad`)** Audit Production `inquran-astro` worker RSS memory (~1.1–1.3 GiB per worker despite the shared `inquran-inference` sidecar): verify whether `/api/books-search` or `/api/summarize` loads `@xenova/transformers` in-process or whether `LRU_CACHE`/SSR caching drives heap growth, and route/cap memory if confirmed.
  - **Outcome:** Confirmed via `/proc/<pid>/maps` and empirical Staging heap profiling (`PORT=4399`) that unbounded/non-pruned `LRU_CACHE` (`500` entries × `~2.2 MB`), `CONTEXT_CACHE`, SSR `SANITIZE_CACHE`, and `--max-old-space-size=2560` drove worker RSS to `1.4–2.3 GiB`, while `/api/books-search` and `/api/summarize` carried latent in-process `@xenova/transformers` loaders. Bounded all server caches with active TTL pruning + `slimVersesForSSR()`, routed MiniLM embeddings to `inquran-inference`, switched sidecar-backed `/api/summarize` to zero-ONNX extractive summaries, right-sized PM2 worker caps (`768 MB` old-space / `900M` restart), verified `npx astro check` (`0` errors), `vitest` (`5/5` targeted suites / `34/34` tests), and deployed to Staging (`20261223_081843`) and Production (`20261223_082102`) with `8/8` smoke tests passing on both, reducing Production worker RSS from `1,362–1,646 MB` to `146–160 MB` (`+3.2 GiB` host RAM reclaimed).

## 2026-12-05

- [x] **(2026-12-05 | `v8.10.0` | `27c3612`)** Add distraction-free contextual search across Topics, Chapters, Juz, Ruku, Morphology (Root/Lemma/Stem/Word), and iterative search-within-results refinement (`?within=`), strictly scoped to selected View Aspects and active Search Scopes, plus restore `topic_filter` and add `ruku_filter` in `public.search_verses`.
  - **Outcome:** Added 26 new unit/API/component tests (`108/108` passing, `0` `astro check` errors), applied `20261205000000_restore_topic_and_ruku_filters.sql` on Staging & Production Supabase, deployed zero-downtime to Staging (`20261205_160209`) and Production (`20261205_160305`) with `6/6` smoke tests passing on both, verified live `Angels + satan` (`2/85`) and `islam + allah + deem` (`49:18` only), and restarted the daily 2:00 AM standing daemon.

## 2026-11-28

- [x] **(2026-11-28 | `v8.9.6`)** Create permanent Zero-Freeze & Cancellable UX skills/rules (`inquran-zero-freeze-ux`, `non-blocking-resilient-ux`, `AGENTS.md`) and harden all interactive search/AI/SSR flows with busy indicators, one-click Cancel/Stop controls, `AbortController` timeouts, and hard 6s SSR timeout guards.
  - **Outcome:** Deployed to Staging (`20261129_023207`) and Production (`20261129_023414`) with `0` `astro check` errors and `6/6` smoke tests passing.
- [x] **(2026-11-28 | `v8.9.5`)** Enable automatic daily pickup of `PROMPT_SUGGESTIONS.md` pending items in the 2:00 AM daemon and resolve Production Arabic search outage & 0-result bug for `بكه`.
  - **Outcome:** Bypassed English-only ONNX model for non-Latin queries, applied Arabic/Urdu orthographic normalization migration (`20261128000000_normalize_arabic_orthography_in_search.sql`) + `REINDEX` on Staging & Production Supabase, and verified `بكه` / `بکہ` → `3:97` live.
