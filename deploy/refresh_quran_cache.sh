#!/usr/bin/env bash
# Polite, low-frequency background refresh for cached external Quran corpora.
# Only re-checks files older than MAX_AGE_DAYS (default: 30), capped at MAX_REFRESH
# files per run (default: 400) so the ~2,500-file corpus is verified smoothly every month
# without bursting upstream APIs or overwriting healthy cache files on failures.
set -euo pipefail

CACHE_DIR="${QURAN_CACHE_DIR:-$HOME/deployments/inquran/quran-cache}"
APP_DIR="${APP_DIR:-$HOME/inquran-app}"
LOG_FILE="${CACHE_REFRESH_LOG:-$HOME/deployments/inquran/cache-refresh.log}"
LOCK_FILE="${CACHE_REFRESH_LOCK:-/tmp/inquran-cache-refresh.lock}"

MAX_AGE_DAYS="${MAX_AGE_DAYS:-30}"
MAX_REFRESH="${MAX_REFRESH:-400}"
DELAY_MS="${DELAY_MS:-250}"
ONLY="${ONLY:-surah-info,translations,tafsirs,tajweed,wbw,wbw-extra,audio-segments,khulafa-citations}"

mkdir -p "$(dirname "$LOG_FILE")" "$CACHE_DIR"

# Keep log bounded at ~5 MB
if [ -f "$LOG_FILE" ]; then
    LOG_SIZE=$(stat -c%s "$LOG_FILE" 2>/dev/null || stat -f%z "$LOG_FILE" 2>/dev/null || echo 0)
    if [ "${LOG_SIZE:-0}" -gt 5242880 ]; then
        tail -n 2000 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv "${LOG_FILE}.tmp" "$LOG_FILE"
    fi
fi

SYNC_SCRIPT="$APP_DIR/scripts/sync_external_cache.mjs"
if [ ! -f "$SYNC_SCRIPT" ]; then
    echo "[cache-refresh] $(date -u +%FT%TZ) script missing: $SYNC_SCRIPT" >&2
    exit 0
fi

run_sync() {
    local EXTRA_ARGS=()
    if [ "$#" -gt 0 ]; then
        EXTRA_ARGS=("$@")
    fi
    echo "[cache-refresh] $(date -u +%FT%TZ) start (maxAge=${MAX_AGE_DAYS}d, maxRefresh=${MAX_REFRESH}, delay=${DELAY_MS}ms)"
    if command -v ionice >/dev/null 2>&1; then
        QURAN_CACHE_DIR="$CACHE_DIR" nice -n 19 ionice -c3 node "$SYNC_SCRIPT" \
            --refresh-stale \
            --max-age-days="$MAX_AGE_DAYS" \
            --max-refresh="$MAX_REFRESH" \
            --delay="$DELAY_MS" \
            --only="$ONLY" \
            "${EXTRA_ARGS[@]}"
    else
        QURAN_CACHE_DIR="$CACHE_DIR" nice -n 19 node "$SYNC_SCRIPT" \
            --refresh-stale \
            --max-age-days="$MAX_AGE_DAYS" \
            --max-refresh="$MAX_REFRESH" \
            --delay="$DELAY_MS" \
            --only="$ONLY" \
            "${EXTRA_ARGS[@]}"
    fi
}

if command -v flock >/dev/null 2>&1; then
    exec 9>"$LOCK_FILE"
    if ! flock -n 9; then
        echo "[cache-refresh] $(date -u +%FT%TZ) another refresh is already running; skipping."
        exit 0
    fi
fi

run_sync "$@"
