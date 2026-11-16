#!/bin/sh
# 302: tabellåsen i zeus_selftest_utforska_226 och zeus_edge_read_secret_bunden väntar högst 3 s i stället för NOWAIT.
# Bara i en kastbar kopia av självtestdatabasen (ZEUS_TEST_DB, med 302 installerad). Aldrig produktion.
#   ZEUS_TEST_DB=zeus_selftest FORE302_226=<md5> FORE302_KEY=<md5> sh tests/db/las_vantar_kort_302.sh
# FORE302_* är md5 av definition, rättigheter och ägare före 302 (selftest.sh läser av dem före migrationen).
# Prövar: självtestet 302, omkörning (ingen ändring), en annan session som håller SHARE UPDATE EXCLUSIVE (som
# autovacuum) i 0,5 s (låset tas efter väntan) och längre än gränsen (samma fail-closed-utfall som NOWAIT gav; gränsen
# är 3 s, eller anroparens kortare lock_timeout över 0, och 0 ger 3 s), att lock_timeout sätts tillbaka,
# återställningen (exakt samma definitioner som före 302), en ny körning efter återställningen och spärren mot okänd
# källtext.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB=${ZEUS_TEST_DB:-zeus_selftest}
: "${FORE302_226:?}" "${FORE302_KEY:?}"
KOPIA="${DB}_302_$$"
case "$KOPIA" in zeus_*) ;; *) echo "302: kräver en kastbar zeus_*-databas" >&2; exit 1;; esac
M302="$REPO/supabase/migrations/302_las_vantar_kort.sql"
R302="$REPO/supabase/rollback/302_las_vantar_kort.sql"
TMP=$(mktemp -d)
HALLARE=""
Q() { psql -X -q -A -t -v ON_ERROR_STOP=1 -d "$KOPIA" "$@"; }
stada() {
  if [ -n "$HALLARE" ]; then kill "$HALLARE" 2>/dev/null || true; wait "$HALLARE" 2>/dev/null || true; fi
  rm -rf "$TMP"
  dropdb --if-exists -- "$KOPIA" 2>/dev/null || true
}
trap stada EXIT INT TERM
fel() { echo "302: $1" >&2; exit 1; }
nu_ms() { python3 -c 'import time; print(int(time.monotonic()*1000))'; }
definition() {
  Q -c "select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text) from pg_proc p where p.oid = '$1'::regprocedure"
}
F226='zeus_selftest_utforska_226()'
FKEY='zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'

createdb --template="$DB" -- "$KOPIA"

# 1. Självtestet och omkörningen.
s=$(Q -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_las_vantar_kort_302()")
[ "$s" = "5/5" ] || fel "självtestet gav $s: $(Q -c "select test || ': ' || detalj from zeus_selftest_las_vantar_kort_302() where not ok")"
efter_226=$(definition "$F226"); efter_key=$(definition "$FKEY")
[ "$efter_226" != "$FORE302_226" ] && [ "$efter_key" != "$FORE302_KEY" ] || fel "302 ändrade inte båda funktionerna"
ut=$(psql -X -q -v ON_ERROR_STOP=1 -d "$KOPIA" -f "$M302" 2>&1) || fel "omkörningen föll: $ut"
[ "$(printf '%s\n' "$ut" | grep -c 'Ingen ändring')" = "2" ] || fel "omkörningen sade inte två gånger Ingen ändring: $ut"
[ "$(definition "$F226")" = "$efter_226" ] && [ "$(definition "$FKEY")" = "$efter_key" ] || fel "omkörningen ändrade en funktion"
echo "302: självtest 5/5, omkörning utan ändring"

# En annan session håller SHARE UPDATE EXCLUSIVE (autovacuums låsläge) på $1. Den väntar (högst 5 s) tills någon
# annan står i kö för ett lås på tabellen och håller sedan låset $2 sekunder till. Hållaren skriver vantande:N, så att
# provet vet att anropet faktiskt väntade på låset.
hall() {
  : > "$TMP/hallare"
  PGAPPNAME=hall302 psql -X -q -A -t -v ON_ERROR_STOP=1 -d "$KOPIA" > "$TMP/hallare" 2>&1 <<SQL &
begin;
lock table $1 in share update exclusive mode;
do \$\$ declare i int := 0; begin
  while i < 250 and not exists (select 1 from pg_locks where relation = '$1'::regclass and not granted
                                    and database = (select oid from pg_database where datname = current_database())) loop
    perform pg_sleep(0.02); i := i + 1;
  end loop;
end \$\$;
select 'vantande:' || count(*) from pg_locks where relation = '$1'::regclass and not granted
  and database = (select oid from pg_database where datname = current_database());
do \$\$ declare slut timestamptz := clock_timestamp() + interval '$2 seconds'; begin
  -- Låset hålls $2 s, men inte längre än någon står i kö för det: när anropet har gett upp (tidsgränsen) eller fått
  -- låset finns inget kvar att pröva (Actions-kostnad 4b; tidigare sov hållaren alltid $2 s).
  while clock_timestamp() < slut and exists (select 1 from pg_locks where relation = '$1'::regclass and not granted
                                              and database = (select oid from pg_database where datname = current_database())) loop
    perform pg_sleep(0.02);
  end loop;
end \$\$;
commit;
SQL
  HALLARE=$!
  i=0
  until [ "$(Q -c "select count(*) from pg_locks l join pg_stat_activity a on a.pid = l.pid where a.application_name = 'hall302' and a.datname = current_database() and l.relation = '$1'::regclass and l.mode = 'ShareUpdateExclusiveLock' and l.granted")" = "1" ]; do
    i=$((i + 1)); [ "$i" -lt 200 ] || fel "hållaren fick inte låset: $(cat "$TMP/hallare")"
    sleep 0.05
  done
}
slapp() {
  wait "$HALLARE" || fel "hållaren föll: $(cat "$TMP/hallare")"; HALLARE=""
  grep -qx 'vantande:1' "$TMP/hallare" || fel "anropet stod aldrig i kö för låset: $(cat "$TMP/hallare")"
}

# 2. Självtestet 226 medan agent_workers hålls 0,5 s: låset tas efter väntan och självtestet ger 36/36.
#    lock_timeout är 7s före och efter anropet.
hall agent_workers 0.5
t0=$(nu_ms)
ut=$(Q -c "set lock_timeout = '7s'" -c "set statement_timeout = '110s'" \
       -c "select 'r226:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_utforska_226()" \
       -c "select 'lt:' || current_setting('lock_timeout')" 2>&1) || fel "självtestet 226 föll under ett kort lås: $ut"
t1=$(nu_ms); slapp
printf '%s\n' "$ut" | grep -qx 'r226:36/36' || fel "självtestet 226 under ett kort lås: $ut"
printf '%s\n' "$ut" | grep -qx 'lt:7s' || fel "lock_timeout sattes inte tillbaka: $ut"
echo "302: 226 under 0,5 s lås: 36/36 efter $((t1 - t0)) ms, lock_timeout tillbaka"

# 3. Självtestet 226 när låset hålls längre än gränsen: en rad uppställning med lock timeout, som NOWAIT gav (fast med
#    en annan text), och anroparens lock_timeout tillbaka efteråt. Gränsen är 3 s, eller anroparens kortare
#    lock_timeout över 0; 0 (obegränsat) ger 3 s.
#    $1 = anroparens lock_timeout, $2 = sekunder som låset hålls, $3/$4 = väntad tid i ms (från, till).
lang226() {
  hall agent_workers "$2"
  t0=$(nu_ms)
  ut=$(Q -c "set lock_timeout = '$1'" \
         -c "select 'r226:' || count(*) || ':' || bool_and(test = 'uppställning' and ok is false and detalj like '%lock timeout%') from zeus_selftest_utforska_226()" \
         -c "select 'lt:' || current_setting('lock_timeout')" 2>&1) || fel "självtestet 226 föll (lock_timeout $1): $ut"
  t1=$(nu_ms); slapp
  printf '%s\n' "$ut" | grep -qx 'r226:1:true' || fel "självtestet 226 under ett långt lås (lock_timeout $1): $ut"
  printf '%s\n' "$ut" | grep -qx "lt:$1" || fel "lock_timeout $1 sattes inte tillbaka efter tidsgränsen: $ut"
  [ $((t1 - t0)) -ge "$3" ] && [ $((t1 - t0)) -lt "$4" ] || fel "självtestet 226 (lock_timeout $1) gav upp efter $((t1 - t0)) ms, väntade $3–$4"
  echo "302: 226 med lock_timeout $1 under $2 s lås: uppställning (lock timeout) efter $((t1 - t0)) ms, lock_timeout $1 efteråt"
}
lang226 7s 5 2800 4800
lang226 0 5 2800 4800
lang226 200ms 1 150 900

# 4. Nyckelläsningen. Syntetisk nyckel i Vault-stubben (committad i kopian); inget anrop lämnar databasen.
Q >/dev/null <<'SQL'
select zeus_testhjalp_projekt_nycklar();
do $f302$
declare k zeus_secrets; vid uuid;
begin
  select * into k from zeus_secrets s where s.workspace_id = (select id from zeus_workspaces where slug = 'projekt')
     and s.kind = 'anthropic' and s.aktiv order by s.nyckel_satt_den desc, s.id limit 1;
  if k.id is null then raise exception '302: nyckelfixturen saknas'; end if;
  vid := vault.create_secret('selftest302-bunden', 'selftest302-bunden', 'syntetiskt provvärde');
  perform set_config('zeus.secret_fn', '1', true);
  update zeus_secrets set vault_secret_id = vid where id = k.id;
  update zeus_workspaces set status = 'aktiv' where slug = 'projekt';
end $f302$;
SQL
las() {
  # $1 = lock_timeout före anropet. Skriver nyckelns värde (bara det syntetiska) och lock_timeout efter.
  Q -v lt="$1" <<'SQL'
set lock_timeout = :'lt';
begin;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select 'nyckel:' || zeus_edge_read_secret_bunden('projekt', 'anthropic', k.id, k.nyckel_satt_den)
  from zeus_secrets k where k.workspace_id = (select id from zeus_workspaces where slug = 'projekt')
   and k.kind = 'anthropic' and k.aktiv order by k.nyckel_satt_den desc, k.id limit 1;
select 'lt:' || current_setting('lock_timeout');
commit;
SQL
}
lasta() { Q -c "select count(*) from zeus_secret_audit a join zeus_secrets s on s.id = a.secret_id where a.handling = 'läst' and s.vault_secret_id in (select id from vault.secrets where name = 'selftest302-bunden')"; }
ut=$(las 7s 2>&1) || fel "nyckelläsningen utan lås föll: $ut"
printf '%s\n' "$ut" | grep -qx 'nyckel:selftest302-bunden' || fel "nyckelläsningen utan lås: $ut"
fore_last=$(lasta)
hall zeus_secrets 0.5
t0=$(nu_ms)
ut=$(las 7s 2>&1) || fel "nyckelläsningen under ett kort lås föll: $ut"
t1=$(nu_ms); slapp
printf '%s\n' "$ut" | grep -qx 'nyckel:selftest302-bunden' || fel "nyckelläsningen under ett kort lås: $ut"
printf '%s\n' "$ut" | grep -qx 'lt:7s' || fel "lock_timeout sattes inte tillbaka i nyckelläsningen: $ut"
[ $((t1 - t0)) -ge 300 ] || fel "nyckelläsningen väntade inte på låset ($((t1 - t0)) ms)"
[ "$(lasta)" = "$((fore_last + 1))" ] || fel "läsningen under ett kort lås loggades inte en gång"
echo "302: nyckelläsning under 0,5 s lås: nyckeln efter $((t1 - t0)) ms, lock_timeout tillbaka"
# lock_timeout 0 (standard, ingen gräns) före: 0 efter.
ut=$(las 0 2>&1) || fel "nyckelläsningen med lock_timeout 0 föll: $ut"
printf '%s\n' "$ut" | grep -qx 'lt:0' || fel "lock_timeout 0 sattes inte tillbaka: $ut"
# En kortare lock_timeout hos anroparen (200ms) före: 200ms efter.
ut=$(las 200ms 2>&1) || fel "nyckelläsningen med lock_timeout 200ms föll: $ut"
printf '%s\n' "$ut" | grep -qx 'lt:200ms' || fel "lock_timeout 200ms sattes inte tillbaka: $ut"
# En läsning som ska nekas: felet, inget värde, ingen läslogg, och anroparens lock_timeout efteråt (felet rullar
# tillbaka transaktionen, och därmed 302:s lokala värde). $1 = lock_timeout, $2 = sekunder, $3/$4 = väntad tid i ms.
las_fel() {
  fore_last=$(lasta)
  hall zeus_secrets "$2"
  t0=$(nu_ms)
  ut=$(psql -X -q -A -t -d "$KOPIA" -v lt="$1" 2>&1 <<'SQL'
set lock_timeout = :'lt';
begin;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select 'nyckel:' || zeus_edge_read_secret_bunden('projekt', 'anthropic', k.id, k.nyckel_satt_den)
  from zeus_secrets k where k.workspace_id = (select id from zeus_workspaces where slug = 'projekt')
   and k.kind = 'anthropic' and k.aktiv order by k.nyckel_satt_den desc, k.id limit 1;
rollback;
select 'lt:' || current_setting('lock_timeout');
SQL
)
  t1=$(nu_ms); slapp
  case "$ut" in *"lock timeout"*) ;; *) fel "nyckelläsningen (lock_timeout $1) föll inte på tidsgränsen: $ut";; esac
  case "$ut" in *"nyckel:"*) fel "nyckelläsningen skrev ett värde: $ut";; esac
  printf '%s\n' "$ut" | grep -qx "lt:$1" || fel "lock_timeout $1 var inte tillbaka efter den nekade läsningen: $ut"
  [ $((t1 - t0)) -ge "$3" ] && [ $((t1 - t0)) -lt "$4" ] || fel "nyckelläsningen (lock_timeout $1) gav upp efter $((t1 - t0)) ms, väntade $3–$4"
  [ "$(lasta)" = "$fore_last" ] || fel "en nekad läsning loggades som läst"
  echo "302: nyckelläsning med lock_timeout $1 under $2 s lås: fel (lock timeout) efter $((t1 - t0)) ms, ingen nyckel, ingen läslogg, lock_timeout $1 efteråt"
}
las_fel 0 5 2800 4800
las_fel 7s 5 2800 4800
las_fel 200ms 1 150 900

# 5. Återställningen: exakt samma definitioner, rättigheter och ägare som före 302; en andra körning ändrar inget.
psql -X -q -v ON_ERROR_STOP=1 -d "$KOPIA" -f "$R302" >/dev/null 2>&1 || fel "återställningen föll"
[ "$(definition "$F226")" = "$FORE302_226" ] || fel "återställningen gav inte 226:s definition före 302"
[ "$(definition "$FKEY")" = "$FORE302_KEY" ] || fel "återställningen gav inte nyckelläsningens definition före 302"
[ "$(Q -c "select count(*) from pg_proc where proname = 'zeus_selftest_las_vantar_kort_302'")" = "0" ] || fel "självtestet 302 finns kvar"
ut=$(psql -X -q -v ON_ERROR_STOP=1 -d "$KOPIA" -f "$R302" 2>&1) || fel "en andra återställning föll: $ut"
[ "$(definition "$F226")" = "$FORE302_226" ] && [ "$(definition "$FKEY")" = "$FORE302_KEY" ] || fel "en andra återställning ändrade något"
echo "302: återställning exakt som före 302, två gånger"

# 6. Spärren: med en okänd källtext i den ena funktionen stannar 302 och ingen av dem ändras.
Q -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure), 'lock table agent_workers in share mode nowait;', 'lock table agent_workers in share mode nowait; -- x'); end \$\$"
andrad_226=$(definition "$F226")
if ut=$(psql -X -q -v ON_ERROR_STOP=1 -d "$KOPIA" -f "$M302" 2>&1); then fel "302 gick igenom på en okänd källtext"; fi
case "$ut" in *"har en okänd källtext"*) ;; *) fel "302 stannade av annat skäl: $ut";; esac
[ "$(definition "$F226")" = "$andrad_226" ] && [ "$(definition "$FKEY")" = "$FORE302_KEY" ] || fel "302 ändrade något fast den stannade"
Q -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure), 'lock table agent_workers in share mode nowait; -- x', 'lock table agent_workers in share mode nowait;'); end \$\$"
[ "$(definition "$F226")" = "$FORE302_226" ] || fel "provets ändring gick inte att ta tillbaka"
echo "302: spärren mot okänd källtext, ingenting ändrat"

# 7. 302 efter återställningen: självtestet 5/5 och samma definitioner som efter den första körningen.
psql -X -q -v ON_ERROR_STOP=1 -d "$KOPIA" -f "$M302" >/dev/null 2>&1 || fel "302 efter återställningen föll"
s=$(Q -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_las_vantar_kort_302()")
[ "$s" = "5/5" ] || fel "självtestet efter återställningen gav $s"
[ "$(definition "$F226")" = "$efter_226" ] && [ "$(definition "$FKEY")" = "$efter_key" ] || fel "302 efter återställningen gav andra definitioner"
echo "302: ny körning efter återställningen 5/5"
echo "302: prov klart"
