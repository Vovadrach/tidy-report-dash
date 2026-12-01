-- Runs once on first init of the data volume (supabase/postgres init-scripts).
-- Gives the service roles the same password as POSTGRES_PASSWORD.
\set pgpass `echo "$POSTGRES_PASSWORD"`

ALTER USER authenticator WITH PASSWORD :'pgpass';
ALTER USER pgbouncer WITH PASSWORD :'pgpass';
ALTER USER supabase_auth_admin WITH PASSWORD :'pgpass';
ALTER USER supabase_storage_admin WITH PASSWORD :'pgpass';
-- No supabase_functions_admin here: that role only exists when the edge
-- functions/webhooks init script runs, and an error in this file aborts the
-- image's own migrations (auth.* functions then stay owned by supabase_admin).
