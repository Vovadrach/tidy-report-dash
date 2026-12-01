#!/usr/bin/env bash
# Copies Supabase Cloud (project mtvhfmvlfgespkiorxvg) into the self-hosted
# database on the Coolify host. WIPES the self-hosted database first, so run it
# only before the cutover (rehearsal, then once more right before switching).
# Needs ~/.config/lidiya/cloud-db.env with CLOUD_DB_PASSWORD=... (0600).
set -euo pipefail
[ "${1:-}" = "--wipe-self-hosted" ] || { echo "usage: $0 --wipe-self-hosted   (destroys the self-hosted DB, then copies Cloud into it)" >&2; exit 2; }
cd "$(dirname "$0")"
scp -q migrate-remote.sh coolify-host:/opt/lidiya/migrate-remote.sh
ssh coolify-host 'chmod 700 /opt/lidiya/migrate-remote.sh'
grep '^CLOUD_DB_PASSWORD=' "$HOME/.config/lidiya/cloud-db.env" | cut -d= -f2- \
  | ssh coolify-host /opt/lidiya/migrate-remote.sh
