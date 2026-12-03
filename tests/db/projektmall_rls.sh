#!/bin/sh
# Projektmallen supabase-app (projektmallar/supabase-app/supabase/migrations): mallens migrationer mot en riktig
# Postgres 16 med Supabase-stubbar (rollerna anon och authenticated, auth.users, auth.uid() som läser
# request.jwt.claim.sub och Supabases standardrättigheter i public). Kostar inget av mallens MALL_MAX.
#   A lägger in en rad; B ser 0 rader, kan inte uppdatera, ta bort eller skriva i A:s namn; anon läser inget.
#   Mutationsprov: samma scenario mot en avsiktligt trasig kopia (select-policyn using (true)) ska falla.
# Egen databas (ZEUS_RLS_DB, standard zeus_projektmall_rls), skapas och tas bort; rör aldrig kedjans databas.
# Körs av tests/db/selftest.sh (delarna alla och bas) och lokalt: PGHOST=/tmp PGPORT=55432 PGUSER=postgres sh tests/db/projektmall_rls.sh
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
MIG=${1:-$REPO/projektmallar/supabase-app/supabase/migrations}
DB=${ZEUS_RLS_DB:-zeus_projektmall_rls}
TMP=$(mktemp -d)
stada() { rm -rf "$TMP"; dropdb --if-exists "$DB" >/dev/null 2>&1 || true; }
trap 'stada' EXIT
trap 'stada; exit 1' INT TERM HUP
A=aaaaaaaa-0000-4000-8000-000000000001
B=bbbbbbbb-0000-4000-8000-000000000002

# som <roll> <sub> <sql>: kör sql som rollen med JWT-subjektet, i en transaktion; skriver resultatet.
som() {
  psql -X -A -t -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
begin;
set local role $1;
select set_config('request.jwt.claim.sub', '$2', true) is not null as _ \gset
$3;
commit;
SQL
}

# prova <migrationsmapp>: 0 när alla krav håller, annars 1 (skriver vilka som föll).
prova() {
  dropdb --if-exists "$DB" >/dev/null 2>&1 || true
  createdb "$DB" || return 1
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" >/dev/null <<'SQL' || return 1
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
end $$;
create schema auth;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable
  as $f$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $f$;
grant usage on schema auth, public to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;
alter default privileges in schema public grant all on tables to anon, authenticated;
alter default privileges in schema public grant all on sequences to anon, authenticated;
SQL
  f=0
  nej() { echo "projektmall_rls: $1"; f=1; }
  # prova körs i if-sammanhang (set -e gäller inte där), så varje steg prövas uttryckligen.
  for m in "$1"/*.sql; do psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$m" >/dev/null || nej "migrationen $(basename "$m") föll"; done
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -c "insert into auth.users values ('$A'), ('$B')" >/dev/null || nej "stubbarna saknas"
  utan_rls=$(psql -X -A -t -q -d "$DB" -c "select string_agg(relname, ',') from pg_class
    where relnamespace = 'public'::regnamespace and relkind in ('r', 'p') and not relrowsecurity")
  [ -z "$utan_rls" ] || nej "tabeller utan RLS: $utan_rls"
  som authenticated "$A" "insert into public.anteckningar (text) values ('A:s rad')" >/dev/null || nej "A kunde inte lägga in en rad"
  [ "$(som authenticated "$A" 'select count(*) from public.anteckningar')" = 1 ] || nej "A ser inte sin rad"
  [ "$(som authenticated "$B" 'select count(*) from public.anteckningar')" = 0 ] || nej "B ser A:s rad"
  # Utan returning: RETURNING tillämpar select-policyn och skulle dölja en öppen update- eller delete-policy.
  # Utfallet kontrolleras i stället som superuser efteråt (A:s rad finns och är oförändrad).
  som authenticated "$B" "update public.anteckningar set text = 'B'" >/dev/null 2>&1 || true
  som authenticated "$B" "update public.anteckningar set user_id = '$B'" >/dev/null 2>&1 || true
  som authenticated "$B" "delete from public.anteckningar" >/dev/null 2>&1 || true
  # B:s egen rad får inte flyttas över till A (with check på update).
  som authenticated "$B" "insert into public.anteckningar (text) values ('B:s rad')" >/dev/null || nej "B kunde inte lägga in en egen rad"
  # Med where läser satsen kolumner och Postgres prövar då också select-policyn mot den nya raden; utan where gäller
  # bara update-policyn (using och with check). Båda formerna körs, så att en öppen with check inte döljs.
  som authenticated "$B" "update public.anteckningar set user_id = '$A' where user_id = '$B'" >/dev/null 2>&1 || true
  som authenticated "$B" "update public.anteckningar set user_id = '$A'" >/dev/null 2>&1 || true
  if som authenticated "$B" "insert into public.anteckningar (user_id, text) values ('$A', 'falsk')" >/dev/null 2>&1; then
    nej "B skrev en rad i A:s namn"
  fi
  if som anon "" 'select count(*) from public.anteckningar' >"$TMP/a" 2>&1; then
    [ "$(cat "$TMP/a")" = 0 ] || nej "anon läser rader"
  else
    grep -q 'permission denied' "$TMP/a" || nej "anon nekades av fel orsak: $(cat "$TMP/a")"
  fi
  # Som superuser: på A står exakt A:s oförändrade rad (ingen övertagen, borttagen eller ditflyttad rad).
  rad=$(psql -X -A -t -q -d "$DB" -c "select count(*) || ':' || coalesce(string_agg(user_id || '/' || text, ','), '')
    from public.anteckningar where user_id = '$A'")
  [ "$rad" = "1:$A/A:s rad" ] || nej "A:s rader är fel efter B:s försök ($rad)"
  [ "$(psql -X -A -t -q -d "$DB" -c "select count(*) from public.anteckningar where text <> 'A:s rad' and user_id = '$A'")" = 0 ] \
    || nej "en av B:s rader står på A"
  return $f
}

fail=0
if prova "$MIG"; then echo "projektmall_rls: mallens migrationer: ok"; else fail=1; fi
# Mutationsprov: varje öppen policy ska fällas. sed-uttrycket gäller raden med policyns kommando.
mutera() { # mutera <namn> <sed-uttryck>
  rm -rf "$TMP/trasig"; mkdir "$TMP/trasig"
  for m in "$MIG"/*.sql; do sed "$2" "$m" >"$TMP/trasig/$(basename "$m")"; done
  if diff -rq "$MIG" "$TMP/trasig" >/dev/null; then
    echo "projektmall_rls: mutationen $1 ändrade ingenting" >&2; fail=1
  elif prova "$TMP/trasig" >"$TMP/mut" 2>&1; then
    echo "projektmall_rls: mutationen $1 gick igenom" >&2; fail=1
  else
    echo "projektmall_rls: mutationen $1 fälld: $(tr '\n' ' ' <"$TMP/mut")"
  fi
}
U='using ((select auth.uid()) = user_id)'
C='with check ((select auth.uid()) = user_id)'
mutera 'select using (true)' "/for select to authenticated/s/$U/using (true)/"
mutera 'delete using (true)' "/for delete to authenticated/s/$U/using (true)/"
mutera 'update using (true) with check (true)' "/for update to authenticated/s/$U $C/using (true) with check (true)/"
mutera 'insert with check (true)' "/for insert to authenticated/s/$C/with check (true)/"
mutera 'update med bara using (true)' "/for update to authenticated/s/$U $C/using (true) $C/"
mutera 'update med bara with check (true)' "/for update to authenticated/s/$U $C/$U with check (true)/"
exit $fail
