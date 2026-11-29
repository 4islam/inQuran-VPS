# inQuran-VPS Rules

## Deployment Mechanics
1. **Target Branch:** The deployment scripts (`release.sh`, `deploy_app.sh`, etc.) clone the `inQuran-Astro` repository directly from the remote `main` branch (NOT `dev`).
2. **Execution:** Before triggering any release scripts here, ensure that the application code you intend to deploy has been successfully merged into `main` and pushed to `origin/main` in the `inQuran-Astro` repository. Pushing to `dev` is insufficient for deployment.

## Mandatory Scheduled Review, Documentation & Roadmap Protocol
1. **Automatic Pickup & Archival of Pending Action Items:**
   - At the start of every scheduled daily 2:00 AM run, inspect `## Pending Action Items` at the top of `PROMPT_SUGGESTIONS.md`. Automatically execute any unchecked `- [ ]` user prompts/tasks, verify and deploy them.
   - Immediately after execution and verification, **remove the completed item from `## Pending Action Items` in `PROMPT_SUGGESTIONS.md`** (leaving `_No pending items._` if none remain) and **archive it at the top of `PROMPT_SUGGESTIONS_ARCHIVE.md`** under a `## YYYY-MM-DD` heading with `[x]`, completion date, release version/commit, and a concise outcome summary.
2. **Developer Documentation Synchronization:**
   - Always update `PROMPT_SUGGESTIONS.md` with detailed findings, root-cause analyses, latency benchmarks, and remediations for each iteration.
   - Ensure corresponding developer notes are logged in `inQuran-Astro/CHANGELOG.md`.
3. **Public-Facing Milestone Evaluation:**
   - When fixes, cluster adjustments, or architectural enhancements are deployed, determine whether they are noteworthy for public users. If so, update the changelog in `inQuran-Astro/src/pages/about.astro`.
4. **Weekly Feature Research & Roadmap Progress Tracking:**
   - Regularly track roadmap milestones and record research for upcoming features in `inQuran-Astro/ROADMAP.md`.
5. **Periodic Library Updates:**
   - Periodically inspect dependencies with `npm outdated`, update safe packages, and verify zero downtime via staging smoke tests.
6. **Zero-Freeze & Cancellable UX Verification:**
   - During every audit and release, verify that no endpoint, search query, or worker recycle can freeze the UI or strand a user. Enforce bounded timeouts, cancellable busy indicators (`AbortController` / `window.stop()`), and clean non-blocking degradation across both `inQuran-Astro` and Nginx/PM2 infrastructure.
