# Self-hosted backend and site (krutar.xyz)

Replaces Supabase Cloud project `mtvhfmvlfgespkiorxvg` ("Lidiya"), whose free
tier pauses the database after a week without traffic.

| Address | Container | What |
|---|---|---|
| `https://krutar.xyz`, `https://www.krutar.xyz` | `lidiya-web` | nginx serving the built SPA from `/opt/lidiya/web/dist` |
| `https://api.krutar.xyz` | `lidiya-kong` | Supabase-compatible gateway: `/auth/v1` → `lidiya-auth` (GoTrue), `/rest/v1` → `lidiya-rest` (PostgREST) |
| — | `lidiya-db` | `supabase/postgres`, no host port; reach it with `docker exec` |

Host: the Coolify server `159.69.91.7` (SSH alias `coolify-host`), directory
`/opt/lidiya`. TLS and routing come from the existing `coolify-proxy`
(Traefik + Let's Encrypt) through container labels, so nothing here is managed
in the Coolify UI. The app uses only auth, tables and RPCs, so storage,
realtime, edge functions and Studio are left out.

## Secrets

`gen-secrets.mjs` writes a complete `.env` (Postgres password, JWT secret,
anon and service_role keys). The live copy is `/opt/lidiya/.env` (root, 0600);
the operator copy is `~/.config/lidiya/selfhost.env`. Never commit either.
Rotating `JWT_SECRET` invalidates both keys and every session, so the site
must be rebuilt afterwards.

Signup: Supabase Cloud required email confirmation. There is no SMTP yet, so
`ENABLE_EMAIL_AUTOCONFIRM=true`. Fill the `SMTP_*` values and set it to
`false` to restore confirmation emails.

## Everyday commands

```bash
deploy/selfhost/deploy-web.sh                       # build + publish the site
ssh coolify-host 'cd /opt/lidiya && docker compose ps'
ssh coolify-host 'cd /opt/lidiya && docker compose logs --tail 50 auth'
ssh coolify-host 'docker exec -it lidiya-db psql -U postgres'
```

To change the stack: edit the files here, copy them to `/opt/lidiya`, then
run `docker compose up -d` there.

## Backups

`lidiya-backup.timer` runs `backup/lidiya-backup.sh` every night at 03:45 UTC.
It writes `pg_dump -Fc` files of the whole database (including `auth`) to
`/var/backups/lidiya` and keeps 14 days. The dumps live on the same host:
copy them off the server if the host itself must be survivable.

To restore into a fresh stack, start the stack and let `auth` finish its
migrations, then run the command below. It is untested: rehearse it on a
scratch container before relying on it.

```bash
docker exec -i lidiya-db pg_restore -U supabase_admin -d postgres --clean --if-exists < lidiya-<stamp>.dump
```

## Moving the data from Supabase Cloud

`migrate/migrate-from-cloud.sh --wipe-self-hosted` rebuilds the self-hosted
database from scratch, then copies Cloud's `public` schema (schema + data) and
`auth.users`/`auth.identities` (bcrypt hashes, so passwords keep working). It
finishes by comparing row counts per table. It needs the Cloud DB password in
`~/.config/lidiya/cloud-db.env` (`CLOUD_DB_PASSWORD=...`, 0600). It connects
through the session pooler `aws-1-eu-north-1`, because the direct DB host is
IPv6-only. Dumps are kept on the server under `/root/lidiya-migration/<stamp>`.

It wipes the self-hosted DB, so it is only for rehearsals and for the final
copy right before switching users over. The cutover was done on 2026-12-02:
`/opt/lidiya/.cutover-done` now makes the script refuse to run (exit 3), and the
Cloud password file was deleted.

Cloud runs Postgres 17 and this stack runs 15. The script strips the two
pg_dump 17 lines that 15 does not understand (`\restrict`,
`SET transaction_timeout`). The only remaining restore message is the
harmless `schema "public" already exists`.

## Gotchas met while setting this up

- `db/roles.sql` must only touch roles that exist. One failing statement
  aborts the image's own init migrations, and GoTrue then dies with `must be
  owner of function uid`. Recover with `docker compose down -v` (only while
  the database is still empty).
- Kong 3.x cannot write to `/home/kong`, so the rendered config goes to
  `/tmp/kong.yml`. Keep `kong.yml` free of double quotes: the entrypoint
  expands it inside `echo "..."`.
- Kong and PostgREST do not compress responses. The full `work_days` list is
  about 300 KB, so the API router goes through Traefik's `compress` middleware.
  br and zstd work; Traefik 3.1 leaves gzip-only clients uncompressed.
