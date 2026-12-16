#!/bin/bash
# =============================================================================
# seed_db.sh — Database Seeding Script for inQuran
#
# Runs ON the remote VPS (called via SSH from release.sh).
#
# Modes:
#   Default (FULL_RESEED=false):
#     Tracks applied migrations in _migration_history table.
#     Only applies NEW migration files. Safe for production.
#
#   Full Reseed (FULL_RESEED=true):
#     Drops public schema, re-applies ALL migrations, then re-seeds all data.
#     Use for staging resets or when migrations change existing table structure.
#
# Usage:
#   bash seed_db.sh                     # idempotent mode
#   FULL_RESEED=true bash seed_db.sh    # full wipe + reseed
# =============================================================================
set -euo pipefail

APP_DIR="$HOME/inquran-app"
SUPABASE_DOCKER_DIR="$HOME/supabase/docker"
MIGRATIONS_DIR="$APP_DIR/supabase/migrations"
FULL_RESEED="${FULL_RESEED:-false}"

log()  { echo "  [seed_db] $*"; }
ok()   { echo "  [seed_db] ✅ $*"; }
fail() { echo "  [seed_db] ❌ $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Load Supabase credentials from its own .env
# ---------------------------------------------------------------------------
if [ ! -f "$SUPABASE_DOCKER_DIR/.env" ]; then
    fail "Supabase .env not found at $SUPABASE_DOCKER_DIR/.env — is Supabase running?"
fi

POSTGRES_PASS=$(grep "^POSTGRES_PASSWORD=" "$SUPABASE_DOCKER_DIR/.env" | cut -d= -f2-)
POOLER_TENANT_ID=$(grep "^POOLER_TENANT_ID=" "$SUPABASE_DOCKER_DIR/.env" | cut -d= -f2- || true)
SERVICE_KEY=$(grep "^SERVICE_ROLE_KEY=" "$SUPABASE_DOCKER_DIR/.env" | cut -d= -f2-)

# Self-hosted Supabase routes port 5432 through Supavisor (supabase-pooler),
# which requires a tenant-qualified username (postgres.<POOLER_TENANT_ID>).
DB_USER="postgres"
if [ -n "$POOLER_TENANT_ID" ]; then
    DB_USER="postgres.${POOLER_TENANT_ID}"
fi
POSTGRES_PASS_ENC=$(POSTGRES_PASS="$POSTGRES_PASS" node -e "process.stdout.write(encodeURIComponent(process.env.POSTGRES_PASS || ''))" 2>/dev/null || printf '%s' "$POSTGRES_PASS")

export PUBLIC_SUPABASE_URL="http://127.0.0.1:8000"
export DATABASE_URL="postgresql://${DB_USER}:${POSTGRES_PASS_ENC}@127.0.0.1:5432/postgres"
export SUPABASE_SERVICE_ROLE_KEY="$SERVICE_KEY"

log "Using Supabase at $PUBLIC_SUPABASE_URL"

# ---------------------------------------------------------------------------
# Helper functions
# ---------------------------------------------------------------------------
run_sql() {
    docker exec supabase-db psql -U postgres -d postgres -c "$1" -q
}
run_sql_file() {
    docker exec -i supabase-db psql -v ON_ERROR_STOP=1 -U postgres -d postgres -f - < "$1"
}
run_sql_scalar() {
    docker exec supabase-db psql -U postgres -d postgres -t -c "$1" | tr -d '[:space:]'
}

# ---------------------------------------------------------------------------
# Wait for DB to be ready
# ---------------------------------------------------------------------------
log "Waiting for Postgres to be ready..."
for i in $(seq 1 30); do
    if docker exec supabase-db pg_isready -U postgres -q 2>/dev/null; then
        ok "Postgres is ready."
        break
    fi
    if [ "$i" -eq 30 ]; then
        fail "Postgres did not become ready in 30 seconds."
    fi
    sleep 1
done

# ---------------------------------------------------------------------------
# FULL RESEED: wipe and rebuild everything
# ---------------------------------------------------------------------------
if [ "$FULL_RESEED" = "true" ]; then
    echo ""
    echo "  ⚠️  ====================================================="
    echo "  ⚠️   FULL RESEED MODE — ALL DATA WILL BE DESTROYED"
    echo "  ⚠️  ====================================================="
    echo ""

    log "Dropping and recreating public schema..."
    run_sql "DROP SCHEMA public CASCADE;"
    run_sql "CREATE SCHEMA public;"
    run_sql "GRANT ALL ON SCHEMA public TO postgres, anon, authenticated, service_role;"

    if [ ! -d "$MIGRATIONS_DIR" ]; then
        fail "Migrations directory not found at $MIGRATIONS_DIR"
    fi

    log "Applying all migrations..."
    for file in $(ls "$MIGRATIONS_DIR"/*.sql | sort); do
        log "  -> Applying $(basename "$file")..."
        run_sql_file "$file" || fail "Migration failed: $(basename "$file")"
    done
    ok "All migrations applied."

# ---------------------------------------------------------------------------
# IDEMPOTENT MODE: only apply new migration files (default)
# ---------------------------------------------------------------------------
else
    log "Idempotent mode: checking for new migrations..."

    run_sql "CREATE TABLE IF NOT EXISTS _migration_history (
        filename TEXT PRIMARY KEY,
        applied_at TIMESTAMPTZ DEFAULT NOW()
    );" 2>/dev/null || true

    if [ ! -d "$MIGRATIONS_DIR" ]; then
        fail "Migrations directory not found at $MIGRATIONS_DIR"
    fi

    APPLIED=0
    SKIPPED=0
    for file in $(ls "$MIGRATIONS_DIR"/*.sql | sort); do
        fname=$(basename "$file")
        already_applied=$(run_sql_scalar "SELECT COUNT(*) FROM _migration_history WHERE filename='$fname';")
        if [ "$already_applied" -gt 0 ]; then
            log "  -> Skipping (already applied): $fname"
            SKIPPED=$((SKIPPED + 1))
        else
            log "  -> Applying: $fname..."
            run_sql_file "$file" || fail "Migration failed: $fname"
            run_sql "INSERT INTO _migration_history (filename) VALUES ('$fname') ON CONFLICT DO NOTHING;"
            APPLIED=$((APPLIED + 1))
        fi
    done
    ok "$APPLIED new migrations applied, $SKIPPED skipped."
fi

# ---------------------------------------------------------------------------
# Fix permissions (always safe to re-run)
# ---------------------------------------------------------------------------
log "Fixing schema permissions..."
run_sql "GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;"
run_sql "GRANT SELECT ON ALL TABLES IN SCHEMA public TO anon, authenticated;"
run_sql "DO \$\$ BEGIN IF to_regclass('public.user_feedback') IS NOT NULL THEN REVOKE ALL ON TABLE public.user_feedback FROM anon, authenticated; END IF; END \$\$;"
run_sql "GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;"
run_sql "GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO service_role;"
run_sql "GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO anon, authenticated, service_role;"

# Grant SELECT on all materialized views (GRANT ON ALL TABLES does not cover them)
log "Granting SELECT on materialized views..."
run_sql "DO \$\$
DECLARE r RECORD;
BEGIN
  FOR r IN (SELECT matviewname FROM pg_matviews WHERE schemaname = 'public')
  LOOP
    EXECUTE 'GRANT SELECT ON ' || quote_ident(r.matviewname) || ' TO anon, authenticated, service_role';
  END LOOP;
END;
\$\$;"
ok "Materialized view permissions granted."


# ---------------------------------------------------------------------------
# Seed data (scripts use upserts — safe to re-run)
# ---------------------------------------------------------------------------
cd "$APP_DIR"


if [ ! -d node_modules ]; then
    log "Installing npm dependencies..."
    npm install --silent
fi

# Patch the app .env with the local Supabase keys so that dotenvx in seed scripts
# uses the correct JWT tokens, not stale cloud keys from developer machines.
log "Syncing app .env with local Supabase credentials..."
ANON_KEY=$(grep "^ANON_KEY=" "$SUPABASE_DOCKER_DIR/.env" | cut -d= -f2)
DB_PASS=$(grep "^POSTGRES_PASSWORD=" "$SUPABASE_DOCKER_DIR/.env" | cut -d= -f2)

# Helper to upsert a key=value in the app .env
patch_env() {
    local KEY="$1" VAL="$2"
    if grep -q "^${KEY}=" .env 2>/dev/null; then
        sed -i "s|^${KEY}=.*|${KEY}=${VAL}|" .env
    else
        echo "${KEY}=${VAL}" >> .env
    fi
}

patch_env "SUPABASE_SERVICE_ROLE_KEY" "$SERVICE_KEY"
patch_env "DATABASE_URL"              "postgresql://${DB_USER}:${POSTGRES_PASS_ENC}@127.0.0.1:5432/postgres"
patch_env "PUBLIC_SUPABASE_URL"       "http://127.0.0.1:8000"
# CRITICAL: patch the public anon key used by the frontend/client.
# The .env checked in from dev machines may contain a stale cloud-project key
# (e.g. sb_publishable_...) which the local Supabase Kong will reject with 401.
patch_env "PUBLIC_SUPABASE_ANON_KEY" "$ANON_KEY"
ok "App .env synced with local Supabase credentials."

EXISTING_VERSES=$(run_sql_scalar "SELECT COUNT(*) FROM verses;" 2>/dev/null || echo "0")
if [ "$FULL_RESEED" = "true" ] || [ "${FORCE_SEED_VERSES:-false}" = "true" ] || [ "${EXISTING_VERSES:-0}" -lt 6000 ]; then
    log "Seeding verses..."
    npx tsx scripts/seed.ts
else
    log "Verses already seeded (${EXISTING_VERSES} rows) — skipping destructive seed.ts to preserve verse embeddings."
fi

log "Seeding dictionary..."
npx tsx scripts/seed_dictionary.ts

log "Populating stems..."
npx tsx scripts/populate_stems.ts

log "Populating lemmas..."
npx tsx scripts/populate_lemmas.ts

log "Populating root English text..."
npx tsx scripts/populate_root_en.ts

if [ -f "scripts/seed_exegesis.ts" ]; then
    log "Seeding exegesis (cross-references, Tarjamatul Quran videos, classical tafsir links)..."
    npx tsx scripts/seed_exegesis.ts
fi

# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------
log "Verifying seeded data..."
VERSE_COUNT=$(run_sql_scalar "SELECT COUNT(*) FROM verses;")
ROOT_COUNT=$(run_sql_scalar  "SELECT COUNT(*) FROM dictionary_roots;")
WORD_COUNT=$(run_sql_scalar  "SELECT COUNT(*) FROM dictionary_words;")
XREF_COUNT=$(run_sql_scalar  "SELECT COUNT(*) FROM verse_cross_references;" 2>/dev/null || echo "0")
VIDEO_COUNT=$(run_sql_scalar "SELECT COUNT(*) FROM verse_videos;" 2>/dev/null || echo "0")
TAFSIR_LINK_COUNT=$(run_sql_scalar "SELECT COUNT(*) FROM verse_tafsir_links;" 2>/dev/null || echo "0")

if [ "${VERSE_COUNT:-0}" -lt 100 ]; then
    fail "Verse count too low: ${VERSE_COUNT:-0} (expected ~6348)"
fi
if [ "${ROOT_COUNT:-0}" -lt 100 ]; then
    fail "Root count too low: ${ROOT_COUNT:-0}"
fi
if [ "${WORD_COUNT:-0}" -lt 1000 ]; then
    fail "Word count too low: ${WORD_COUNT:-0}"
fi

ok "Seeding verified: $VERSE_COUNT verses | $WORD_COUNT words | $ROOT_COUNT roots | $XREF_COUNT cross-refs | $VIDEO_COUNT videos | $TAFSIR_LINK_COUNT tafsir links"

log "Reloading PostgREST schema cache..."
run_sql "NOTIFY pgrst, 'reload schema';"
ok "Schema cache reloaded."

if [ "${GENERATE_EMBEDDINGS:-no-touch}" = "true" ]; then
    log "Generating embeddings (this may take a few minutes)..."
    npx tsx scripts/generate_embeddings.ts
    ok "Embeddings generated."
elif [ "${GENERATE_EMBEDDINGS:-no-touch}" = "false" ]; then
    log "Skipping embeddings generation."
else
    log "Embeddings left untouched."
fi

log "Refreshing materialized views (for spelling autocorrect)..."
run_sql "REFRESH MATERIALIZED VIEW CONCURRENTLY unique_english_words;" || run_sql "REFRESH MATERIALIZED VIEW unique_english_words;"
ok "Materialized views refreshed."

