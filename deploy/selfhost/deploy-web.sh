#!/usr/bin/env bash
# Build the SPA against the self-hosted API and publish it to the Coolify host.
# Needs: ~/.config/lidiya/selfhost.env (from gen-secrets.mjs) and the
# `coolify-host` SSH alias. Usage: deploy/selfhost/deploy-web.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

ENV_FILE="${LIDIYA_ENV:-$HOME/.config/lidiya/selfhost.env}"
API_HOST=$(grep '^API_HOST=' "$ENV_FILE" | cut -d= -f2-)
ANON_KEY=$(grep '^ANON_KEY=' "$ENV_FILE" | cut -d= -f2-)

rm -rf dist
VITE_SUPABASE_URL="https://$API_HOST" VITE_SUPABASE_ANON_KEY="$ANON_KEY" npm run build
if grep -q 'supabase\.co' dist/assets/*.js; then
  echo "bundle still points at Supabase Cloud, aborting" >&2; exit 1
fi
rsync -az --delete-after --no-owner --no-group dist/ coolify-host:/opt/lidiya/web/dist/
echo "published $(git rev-parse --short HEAD) to https://$(grep '^SITE_HOST=' "$ENV_FILE" | cut -d= -f2-)"
