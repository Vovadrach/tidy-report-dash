#!/usr/bin/env bash
# Runs ON the Coolify host. Reads the Supabase Cloud DB password from stdin.
# Rebuilds the self-hosted database from scratch and copies Supabase Cloud's
# public schema (schema + data) and auth.users/auth.identities into it.
# DESTROYS the self-hosted database: only for the initial move and rehearsals.
set -euo pipefail
# After the cutover the self-hosted DB is the only live copy: refuse to wipe it.
if [ -e /opt/lidiya/.cutover-done ]; then
  echo "cutover already done ($(cat /opt/lidiya/.cutover-done)); refusing to wipe the live database" >&2
  exit 3
fi
read -r PGPASSWORD; export PGPASSWORD
CLOUD="host=aws-1-eu-north-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.mtvhfmvlfgespkiorxvg sslmode=require"
PGCLIENT=postgres:17-alpine          # Cloud runs Postgres 17
cd /opt/lidiya
set -a; . ./.env; set +a

DIR=/root/lidiya-migration/$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$DIR"; chmod 700 /root/lidiya-migration "$DIR"
cloud() { docker run --rm -i -e PGPASSWORD "$PGCLIENT" "$@"; }
local_psql() { docker exec -i lidiya-db psql -U supabase_admin -d postgres -X "$@"; }
# pg_dump 17 emits psql \restrict lines and SET transaction_timeout, which the
# Postgres 15 server/psql in lidiya-db do not know.
clean() { sed -e '/^\\restrict /d' -e '/^\\unrestrict /d' -e '/^SET transaction_timeout/d'; }

COUNTS="select 'auth.users', count(*) from auth.users union all select 'auth.identities', count(*) from auth.identities
union all select format('public.%s', c.relname), (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from public.%I', c.relname), false, true, '')))[1]::text::bigint
from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in ('r','p') order by 1"

echo "1/5 dump from Supabase Cloud -> $DIR"
cloud pg_dump "$CLOUD" --data-only --disable-triggers --table=auth.users --table=auth.identities > "$DIR/auth-data.sql"
cloud pg_dump "$CLOUD" --schema=public > "$DIR/public.sql"
cloud psql "$CLOUD" -XAt -F' ' -c "$COUNTS" > "$DIR/counts-cloud.txt"
echo "   cloud: $(tr '\n' ';' < "$DIR/counts-cloud.txt")"

echo "2/5 recreate the self-hosted database"
docker compose down -v --remove-orphans >/dev/null 2>&1
docker compose up -d >/dev/null 2>&1
for i in $(seq 1 60); do
  if docker run --rm --network lidiya_internal curlimages/curl:8.11.1 -sf -o /dev/null \
       -H "apikey: $ANON_KEY" http://kong:8000/auth/v1/health 2>/dev/null; then break; fi
  sleep 2
  [ "$i" = 60 ] && { echo "auth did not come up" >&2; exit 1; }
done

echo "3/5 restore auth users and identities"
clean < "$DIR/auth-data.sql" | local_psql -q -v ON_ERROR_STOP=1

echo "4/5 restore public schema"
clean < "$DIR/public.sql" | local_psql -q 2> "$DIR/public-restore.err" || true
echo "   restore messages: $(grep -c ERROR "$DIR/public-restore.err" || true) errors (see $DIR/public-restore.err)"
docker compose restart rest >/dev/null 2>&1   # reload PostgREST schema cache

echo "5/5 compare row counts"
local_psql -At -F' ' -c "$COUNTS" > "$DIR/counts-local.txt"
if diff -u "$DIR/counts-cloud.txt" "$DIR/counts-local.txt"; then
  echo "   counts match: $(tr '\n' ';' < "$DIR/counts-local.txt")"
else
  echo "   COUNTS DIFFER" >&2; exit 1
fi
