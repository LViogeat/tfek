#!/bin/sh
# Applique les migrations de supabase/migrations qui ne l'ont pas encore été,
# dans l'ordre, chacune dans une transaction. Même table de suivi que la CLI Supabase.
set -eu
export PGHOST=db PGUSER=postgres PGDATABASE=postgres PGPASSWORD="$POSTGRES_PASSWORD"
psql_q() { psql -v ON_ERROR_STOP=1 -qtAX "$@"; }

# Le schéma de tfek référence auth.users.is_anonymous : attendre que GoTrue ait créé ses tables
i=0
until [ "$(psql_q -c "select count(*) from information_schema.columns where table_schema = 'auth' and table_name = 'users' and column_name = 'is_anonymous'" 2>/dev/null || echo 0)" = "1" ]; do
  i=$((i + 1)); [ $i -gt 120 ] && { echo "GoTrue n'a pas préparé auth.users" >&2; exit 1; }
  sleep 2
done

psql_q <<'SQL'
create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (
  version text primary key, statements text[], name text
);
SQL

for f in /migrations/*.sql; do
  base=$(basename "$f" .sql)
  version=${base%%_*}
  name=${base#*_}
  if [ "$(psql_q -c "select count(*) from supabase_migrations.schema_migrations where version = '$version'")" = "1" ]; then
    continue
  fi
  echo "Migration $base"
  psql -v ON_ERROR_STOP=1 -qX -1 -f "$f"
  psql_q -c "insert into supabase_migrations.schema_migrations (version, name) values ('$version', '$name')"
done

# PostgREST relit le schéma (nouvelles fonctions RPC)
psql_q -c "notify pgrst, 'reload schema'"
echo "Base à jour"
