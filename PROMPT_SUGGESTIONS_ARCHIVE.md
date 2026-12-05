# Archived Prompt Suggestions

Executed prompts, bug reports, and feature requests from `PROMPT_SUGGESTIONS.md` (`## Pending Action Items`) are automatically moved here once implemented, verified, and deployed by the Antigravity workflow / daily 2:00 AM daemon.

## 2026-12-05

- [x] **(2026-12-05 | `v8.10.0` | `27c3612`)** Add distraction-free contextual search across Topics, Chapters, Juz, Ruku, Morphology (Root/Lemma/Stem/Word), and iterative search-within-results refinement (`?within=`), strictly scoped to selected View Aspects and active Search Scopes, plus restore `topic_filter` and add `ruku_filter` in `public.search_verses`.
  - **Outcome:** Added 26 new unit/API/component tests (`108/108` passing, `0` `astro check` errors), applied `20261205000000_restore_topic_and_ruku_filters.sql` on Staging & Production Supabase, deployed zero-downtime to Staging (`20261205_160209`) and Production (`20261205_160305`) with `6/6` smoke tests passing on both, verified live `Angels + satan` (`2/85`) and `islam + allah + deem` (`49:18` only), and restarted the daily 2:00 AM standing daemon.

## 2026-11-28

- [x] **(2026-11-28 | `v8.9.6`)** Create permanent Zero-Freeze & Cancellable UX skills/rules (`inquran-zero-freeze-ux`, `non-blocking-resilient-ux`, `AGENTS.md`) and harden all interactive search/AI/SSR flows with busy indicators, one-click Cancel/Stop controls, `AbortController` timeouts, and hard 6s SSR timeout guards.
  - **Outcome:** Deployed to Staging (`20261129_023207`) and Production (`20261129_023414`) with `0` `astro check` errors and `6/6` smoke tests passing.
- [x] **(2026-11-28 | `v8.9.5`)** Enable automatic daily pickup of `PROMPT_SUGGESTIONS.md` pending items in the 2:00 AM daemon and resolve Production Arabic search outage & 0-result bug for `بكه`.
  - **Outcome:** Bypassed English-only ONNX model for non-Latin queries, applied Arabic/Urdu orthographic normalization migration (`20261128000000_normalize_arabic_orthography_in_search.sql`) + `REINDEX` on Staging & Production Supabase, and verified `بكه` / `بکہ` → `3:97` live.
