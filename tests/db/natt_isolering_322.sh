#!/bin/sh
# 322: nattkörningens isolering, i en kastbar kopia av kedjan (anropas sist av tests/db/selftest.sh).
#   $1 kedjans databas, $2 supabase/migrations/322_natt_isolering.sql, $3 repots rot, $4 319:s, $5 299:s och $6 320:s
#   migration (kedjan prövar 299, 319 och 320 bara i kopior; här installeras de först, som i drift).
# Kedjan har ingen pg_cron: bytet av cronjobbet hoppas över och prövas i paketets prov
# (docs/reviews/nightly-isolation-2026-11-15/, tests/test_nightly_isolation.py).
#   1. 322 i en transaktion (som driftflödet), självtestet 10/10 och inställningstestet 19/19 (st322:10/10, inst:19/19).
#   2. Ett riktigt pass med underhållskommandot i ett libpq-meddelande: alla sviter i katalogen inventeras, 226 körs,
#      passet avslutas och varje svit har ett kvitto (nattpass:...).
#   3. 322 en gång till stannar vid spärren och ändrar inget.
#   4. Återställningen: schemat och självtestet borta, inställningstestet är versionen före 322 (aaaca1c1…).
#   5. 322 igen efter återställningen: självtestet 10/10.
set -eu
DB="$1"; M322="$2"; REPO="$3"; M319="$4"; M299="$5"; M320="$6"
Q="psql -X -v ON_ERROR_STOP=1 -q -A -t"
db="${DB}_322_$$"
createdb --template="$DB" -- "$db"
trap 'dropdb --if-exists -- "$db" >/dev/null 2>&1 || true' EXIT
$Q -1 -d "$db" -f "$M299" >/dev/null
$Q -1 -d "$db" -f "$M319" >/dev/null
$Q -1 -d "$db" -f "$M320" >/dev/null
fail() { echo "322: $*" >&2; exit 1; }
st() {
  $Q -d "$db" -c "select 'st322:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_natt_isolering_322()" \
     -c "select 'inst:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_installningar()"
}
roda() { $Q -d "$db" -c "select string_agg(test || ' (' || detalj || ')', '; ') from zeus_selftest_natt_isolering_322() where not ok"; }

$Q -1 -d "$db" -f "$M322" >/dev/null
u=$(st)
[ "$u" = "$(printf 'st322:10/10\ninst:19/19')" ] || fail "självtesterna efter 322: $u $(roda)"
echo "322: st322:10/10, inst:19/19"

# Passet körs som pg_cron gör det i libpq-läget: ett enda meddelande med flera satser.
# Utan pg_cron finns inställningen inte; den sätts då för kopian (med pg_cron laddat gäller serverns värde).
if [ "$($Q -d "$db" -c "select coalesce(current_setting('cron.use_background_workers', true), '')")" != "off" ]; then
  $Q -d "$db" -c "alter database \"$db\" set cron.use_background_workers = 'off'"
fi
cmd=$($Q -d "$db" -c "select zeus_natt.maintenance_command()")
psql -X -q -d "$db" -c "$cmd" >/dev/null 2>&1 || true
pass=$($Q -d "$db" -c "select p.profile || ':' || p.status || ':' || p.next_index || '/' || jsonb_array_length(p.targets)
    || ':' || (select count(*) from zeus_natt.result r where r.pass_id = p.id)
    || ':' || (select count(*) from zeus_natt.result r where r.pass_id = p.id and r.status <> 'not_scheduled')
    || ':' || (select count(*) from zeus_selftest_logg l where l.funktion = 'zeus_natt_pass')
  from zeus_natt.pass p")
n=$($Q -d "$db" -c "select jsonb_array_length(zeus_natt.catalog())")
case "$pass" in
  "maintenance:maintenance_passed:$n/$n:$n:1:0"|"maintenance:failed:$n/$n:$n:1:0") echo "322: nattpass: $pass" ;;
  *) fail "nattpass: $pass (katalog $n)" ;;
esac

if $Q -d "$db" -f "$M322" >/dev/null 2>&1; then fail "322 gick att köra två gånger"; fi
[ "$($Q -d "$db" -c "select count(*) from zeus_natt.pass")" = "1" ] || fail "en andra körning ändrade passen"
echo "322: en andra körning stannar vid spärren"

# En röd passkontroll som ett ordinarie pass lämnar; återställningen ska lägga en avslutande rad efter den.
$Q -d "$db" -c "insert into zeus_selftest_logg (kord_at, funktion, ok, totalt, fel)
    values (clock_timestamp(), 'zeus_natt_pass', 0, 1, '[{\"control\": \"nightly_pass\", \"reason\": \"nightly_pass_failed\"}]')"
$Q -1 -d "$db" -f "$REPO/supabase/rollback/322_natt_isolering.sql" >/dev/null
efter=$($Q -d "$db" -c "select (to_regnamespace('zeus_natt') is null)::text || ':'
    || (to_regprocedure('public.zeus_selftest_natt_isolering_322()') is null)::text || ':'
    || (select md5(prosrc) from pg_proc where oid = 'public.zeus_selftest_installningar()'::regprocedure)
    || ':' || (select count(*) from zeus_selftest_logg where funktion = 'zeus_natt_pass')
    || ':' || (select ok || '/' || totalt || ':' || (fel -> 0 ->> 'reason') from zeus_selftest_logg
               where funktion = 'zeus_natt_pass' order by kord_at desc limit 1)")
[ "$efter" = "true:true:aaaca1c16a374ade5a82d0802f488652:2:1/1:nightly_runner_rolled_back" ] || fail "återställningen: $efter"
echo "322: återställningen ok ($efter)"

$Q -1 -d "$db" -f "$M322" >/dev/null
u=$(st)
[ "$u" = "$(printf 'st322:10/10\ninst:19/19')" ] || fail "självtesterna efter ny körning: $u $(roda)"
echo "322: igen efter återställningen: st322:10/10, inst:19/19"
