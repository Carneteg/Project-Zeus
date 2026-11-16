#!/bin/sh
# Only disposable test databases; no provider calls or production credentials.
set -eu
BASE=${ZEUS_TEST_DB:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '324 requires disposable test database' >&2; exit 1;; esac
DB="${BASE}_payment_$$"
VDB="${DB}_versions"
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$VDB"; dropdb --if-exists -- "$DB"; rm -rf "$TMP"; }
trap cleanup EXIT
createdb --template="$BASE" -- "$DB"
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/payment_adapter_324.sql"
# Lock the status clause independently of the cost clause: klar/0 is still final.
createdb --template="$DB" -- "$VDB"
psql -X -v ON_ERROR_STOP=1 -q -d "$VDB" <<'SQL'
do $mutate_status324$
declare definition text; body text; changed text;
begin
  select pg_get_functiondef(oid),prosrc into definition,body from pg_proc
    where oid='zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)'::regprocedure;
  changed:=replace(body,' or v.status<>''fel''','');
  if changed=body then raise exception '324 mutation: status clause not found'; end if;
  execute replace(definition,body,changed);
end $mutate_status324$;
SQL
if psql -X -v ON_ERROR_STOP=1 -q -d "$VDB" -f "$DIR/payment_adapter_324.sql" >"$TMP/status-mutant" 2>&1; then
  echo '324 FAIL: deleting the status condition survived the behavioral cases' >&2; exit 1
fi
grep -q '324 FAIL: expected denial zeus_redan_kort' "$TMP/status-mutant"
grep -q 'free-success-request-324' "$TMP/status-mutant"
echo '324 PASS: zero-cost success catches deletion of the status condition'
dropdb -- "$VDB"
cat >"$TMP/reserve.sql" <<'SQL'
begin;
with r as (
 select jsonb_build_object('workspace_id',w.id,'task_id',null,'klass','granska',
   'provider',p.provider,'model',p.model,'kostnad_sek',0.01,
   'styrkontrakt_version',g.version,'styrkontrakt_sha256',g.sha256) row
 from zeus_workspaces w cross join lateral
   (select * from zeus_model_prices where provider='anthropic' and aktiv and tier<>'abonnemang' order by model limit 1) p
 cross join lateral (select * from zeus_styrkontrakt order by skapad desc limit 1) g
 where w.slug='zeus'
)
select zeus_vaxel_reservera_324(row,'concurrent-request-324',repeat('e',64),1,'00000000-0000-4000-8000-000000000324',true)->>'duplicate' from r;
select pg_sleep(0.3);
commit;
SQL
psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" -f "$TMP/reserve.sql" >"$TMP/a" &
A=$!
psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" -f "$TMP/reserve.sql" >"$TMP/b" &
B=$!
wait "$A"; wait "$B"
ROWS=$(psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" -c "select count(*) from zeus_vaxel_forsok_324 where request_key='concurrent-request-324'")
RESULT=$(cat "$TMP/a" "$TMP/b" | sed '/^$/d' | sort | tr '\n' ' ')
if [ "$ROWS" != 1 ] || [ "$RESULT" != 'false true ' ]; then
  echo '324 FAIL: concurrency did not yield exactly one new reservation and one duplicate' >&2
  exit 1
fi
echo '324 PASS: two sessions yield one new reservation and one duplicate'
REPO=$(cd "$DIR/../.." && pwd)
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$REPO/supabase/rollback/324_vaxel_betaladapter.sql"
RESTORED=$(psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" -c "select
  (select md5(prosrc)='87e2d840ca810d9bced1619ba977db94' from pg_proc where oid='zeus_v5_vaxel_guard()'::regprocedure)
  and not has_function_privilege('service_role','zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)','EXECUTE')
  and to_regprocedure('zeus_selftest_betaladapter_324()') is null
  and (select count(*)=1 from zeus_vaxel_forsok_324 where request_key='concurrent-request-324')")
test "$RESTORED" = t
echo '324 PASS: rollback restores old guard, disables route and preserves receipt'
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$REPO/supabase/migrations/324_vaxel_betaladapter.sql"
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$REPO/supabase/migrations/324_vaxel_betaladapter.sql"
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/payment_adapter_324.sql"
BOUNDARIES=$(psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" -c 'select count(*) filter(where ok)||'"'/'"'||count(*) from zeus_selftest_betaladapter_324()')
test "$BOUNDARIES" = 6/6
echo '324 PASS: reinstall twice, behavioral tests and 6/6 boundary selftests'
# Reproduce plain psql -f (without -1): the source fence must run before DDL.
createdb --template="$DB" -- "$VDB"
psql -X -v ON_ERROR_STOP=1 -q -d "$VDB" <<'SQL'
drop table zeus_vaxel_forsok_324;
do $mutate$
declare definition text; body text;
begin
  select pg_get_functiondef(oid),prosrc into definition,body from pg_proc
   where oid='zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)'::regprocedure;
  execute replace(definition,body,'begin return jsonb_build_object(''future'',true); end');
end $mutate$;
SQL
if psql -X -v ON_ERROR_STOP=1 -q -d "$VDB" -f "$REPO/supabase/migrations/324_vaxel_betaladapter.sql" >"$TMP/unknown-rpc" 2>&1; then
  echo '324 FAIL: unknown future RPC was overwritten' >&2; exit 1
fi
grep -q 'okänd betaladapter-föreversion' "$TMP/unknown-rpc"
NO_TABLE=$(psql -X -v ON_ERROR_STOP=1 -q -At -d "$VDB" -c "select to_regclass('zeus_vaxel_forsok_324') is null")
test "$NO_TABLE" = t
echo '324 PASS: unknown future RPC stops plain psql before table creation'
dropdb -- "$VDB"
createdb --template="$DB" -- "$VDB"
psql -X -v ON_ERROR_STOP=1 -q -d "$VDB" <<'SQL'
drop function zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean);
drop table zeus_vaxel_forsok_324;
do $mutate$
declare definition text; body text;
begin
  select pg_get_functiondef(oid),prosrc into definition,body from pg_proc
   where oid='zeus_v5_vaxel_guard()'::regprocedure;
  execute replace(definition,body,'begin return new; end');
end $mutate$;
SQL
if psql -X -v ON_ERROR_STOP=1 -q -d "$VDB" -f "$REPO/supabase/migrations/324_vaxel_betaladapter.sql" >"$TMP/unknown-v5" 2>&1; then
  echo '324 FAIL: unknown V5 guard was overwritten' >&2; exit 1
fi
grep -q 'okänd V5-föreversion' "$TMP/unknown-v5"
NO_DDL=$(psql -X -v ON_ERROR_STOP=1 -q -At -d "$VDB" -c "select to_regclass('zeus_vaxel_forsok_324') is null and to_regprocedure('zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)') is null")
test "$NO_DDL" = t
echo '324 PASS: unknown V5 guard stops plain psql before table or RPC creation'
