#!/usr/bin/env bash
# Nightly logical backup of the Lidiya database (all schemas, incl. auth).
# Installed on the Coolify host as /opt/lidiya/backup/lidiya-backup.sh.
set -euo pipefail
DIR=/var/backups/lidiya
KEEP_DAYS=14
mkdir -p "$DIR"; chmod 700 "$DIR"
OUT="$DIR/lidiya-$(date -u +%Y%m%dT%H%M%SZ).dump"
docker exec lidiya-db pg_dump -U supabase_admin -d postgres -Fc > "$OUT.part"
mv "$OUT.part" "$OUT"
# Sanity: a dump must list the auth.users data, otherwise keep the old ones.
# (Read the TOC into a variable first: `pg_restore -l | grep -q` trips
# pipefail with SIGPIPE as soon as grep matches.)
toc=$(docker exec -i lidiya-db pg_restore -l < "$OUT")
grep -q 'TABLE DATA auth users' <<<"$toc" \
  || { echo "backup $OUT looks incomplete" >&2; exit 1; }
find "$DIR" -name 'lidiya-*.dump' -mtime +"$KEEP_DAYS" -delete
echo "ok $OUT $(du -h "$OUT" | cut -f1)"
