#!/usr/bin/env bash
# Idempotently installs or updates a weekly low-priority crontab entry
# to gently verify stale (>30d) cached external Quran corpora.
set -euo pipefail

MARKER="# inquran-cache-refresh"
REFRESH_SCRIPT="$HOME/deploy/refresh_quran_cache.sh"
LOG_FILE="$HOME/deployments/inquran/cache-refresh.log"
CRON_SCHEDULE="${CACHE_REFRESH_CRON:-30 3 * * 0}"

if ! command -v crontab >/dev/null 2>&1; then
    echo "  [cron] crontab command not found — skipping automatic cache refresh schedule."
    exit 0
fi

chmod +x "$REFRESH_SCRIPT" 2>/dev/null || true
mkdir -p "$HOME/deployments/inquran"

CRON_LINE="$CRON_SCHEDULE bash \"$REFRESH_SCRIPT\" >> \"$LOG_FILE\" 2>&1 $MARKER"

EXISTING=$(crontab -l 2>/dev/null || true)
FILTERED=$(printf '%s\n' "$EXISTING" | grep -v "$MARKER" || true)

{
    if [ -n "$FILTERED" ]; then
        printf '%s\n' "$FILTERED"
    fi
    printf '%s\n' "$CRON_LINE"
} | crontab -

echo "  [cron] ✅ Installed cache refresh schedule: $CRON_SCHEDULE (marker: $MARKER)"
