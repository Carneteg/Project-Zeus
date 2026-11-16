#!/bin/sh
# 323: prisraden för GitHub Actions (6,6 öre per minut för ubuntu-latest och ubuntu-24.04) ovanpå 315.
# Bara kastbara lokala databaser (zeus_selftest*). Inga anrop till GitHub, inga nycklar.
# Kedjan: 323 utan 315 stoppar; 315; 323; självtest 4/4; 323 igen utan dubblett; en överlappande rad med annat pris,
# en okänd avräkningskälla och ett okänt självtest stoppar 323 utan ändring; mutationer gör självtestet rött;
# återställning, återställning igen (ingenting), ominstallation; en riktig slutavräkning bokförs med 323:s pris;
# efter den trafiken vägrar återställningen.
set -eu
BASE=${ZEUS_TEST_DB:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '323 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_prisrad323_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M315="$REPO/supabase/migrations/315_github_slutavrakning.sql"
M323="$REPO/supabase/migrations/323_github_prisrad.sql"
A323="$REPO/supabase/rollback/323_github_prisrad.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB"; rm -rf "$TMP"; }
trap cleanup EXIT
createdb --template="$BASE" -- "$DB"
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "323 FEL: $1" >&2; exit 1; }
st() { $Q -At -d "$DB" -c "select count(*) filter (where ok)||'/'||count(*) from zeus_selftest_github_prisrad_323()"; }
rader() { $Q -At -d "$DB" -c "select count(*) from zeus_github_priser_315 where ore_per_minut=6.6
  and kalla='https://docs.github.com/en/billing/reference/actions-runner-pricing'"; }

# 1. Utan 315 stoppar 323 före allt.
if $Q -d "$DB" -f "$M323" >"$TMP/utan315" 2>&1; then fel '323 gick igenom utan 315'; fi
grep -q '323 kräver 315 i drift' "$TMP/utan315" || fel "fel stopp utan 315: $(tail -1 "$TMP/utan315")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_github_prisrad_323()') is null")" = t || fel 'självtestet skapades utan 315'
echo '323 OK: utan 315 stoppar 323 och ingenting ändras'

# 2. 315, sedan 323: självtest 4/4 och exakt två rader.
$Q -d "$DB" -f "$M315" >/dev/null
$Q -d "$DB" -f "$M323"
test "$(st)" = 4/4 || fel "självtest $(st) efter 323"
test "$(rader)" = 2 || fel "$(rader) prisrader efter 323"
# 3. En andra och tredje körning lägger inte till någon dubblett.
$Q -d "$DB" -f "$M323"
$Q -d "$DB" -f "$M323"
test "$(rader)" = 2 || fel "$(rader) prisrader efter tre körningar"
test "$(st)" = 4/4 || fel "självtest $(st) efter tre körningar"
echo '323 OK: självtest 4/4, tre körningar ger exakt två rader (ingen dubblett)'

# 4. Spärrar: varje fall i en egen transaktion som rullas tillbaka; 323 ska stoppa med zeus_spärr.
sparr() { # $1 namn, $2 förberedande SQL, $3 väntad text
  if { echo 'begin;'; echo "$2"; cat "$M323"; echo 'rollback;'; } | $Q -d "$DB" >"$TMP/$1" 2>&1; then
    fel "$1: 323 gick igenom"
  fi
  grep -q "zeus_spärr: 323" "$TMP/$1" || fel "$1: fel stopp: $(tail -1 "$TMP/$1")"
  grep -q "$3" "$TMP/$1" || fel "$1: fel orsak: $(tail -1 "$TMP/$1")"
  echo "323 OK: $1 stoppar 323"
}
sparr annat_pris "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-24.04','2026-12-01','2027-01-01',8,'2026-11-16','https://example.invalid/annat-pris');" 'en annan prisrad'
sparr dubblett "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  select runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla from zeus_github_priser_315 where runner_label='ubuntu-latest';" 'mer än en gång'
sparr okand_avrakning "do \$m\$ declare d text; b text; begin
  select pg_get_functiondef(oid),prosrc into d,b from pg_proc where oid='zeus_github_slutavrakna_315(jsonb)'::regprocedure;
  execute replace(d,b,b||E'\n-- framtida 315'); end \$m\$;" 'okänd källtext'
sparr okant_sjalvtest "do \$m\$ declare d text; b text; begin
  select pg_get_functiondef(oid),prosrc into d,b from pg_proc where oid='zeus_selftest_github_prisrad_323()'::regprocedure;
  execute replace(d,b,b||E'\n-- ändrad'); end \$m\$;" 'zeus_selftest_github_prisrad_323() har en okänd'
test "$(rader)" = 2 || fel 'spärrarna ändrade raderna'

# 5. Mutationer: självtestet ser en andra täckande rad, ett annat pris, en annan källa och en API-rättighet.
mutera() { # $1 namn, $2 SQL, $3 delen som ska bli röd
  r=$({ echo 'begin;'; echo "$2"; echo "select string_agg(case when ok then '' else left(test,5) end,'') from zeus_selftest_github_prisrad_323();"; echo 'rollback;'; } \
      | $Q -At -d "$DB" 2>&1 | tail -1)
  test "$r" = "$3" || fel "mutation $1 gav '$r', väntat '$3'"
  echo "323 OK: mutation $1 fångas ($3)"
}
mutera andra_raden "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-latest','2026-11-01','2027-03-01',6.6,'2026-11-16','https://docs.github.com/x');" '323 1'
mutera pris "update zeus_github_priser_315 set ore_per_minut=6.5 where runner_label='ubuntu-24.04';" '323 2'
mutera kalla "update zeus_github_priser_315 set kalla='https://example.invalid/pris' where runner_label='ubuntu-latest';" '323 3'
mutera anon "grant select on zeus_github_priser_315 to anon;" '323 4'
mutera service_role "grant insert on zeus_github_priser_315 to service_role;" '323 4'

# 6. Återställning före trafik, en andra återställning (ingenting) och ominstallation. En annan prisrad står kvar.
$Q -d "$DB" -c "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-22.04','2026-11-16','2027-02-16',6.6,'2026-11-16','https://docs.github.com/en/billing/reference/actions-runner-pricing')"
$Q -d "$DB" -f "$A323"
test "$($Q -At -d "$DB" -c "select count(*) filter (where runner_label in ('ubuntu-latest','ubuntu-24.04'))||':'||count(*)
  ||':'||(to_regprocedure('zeus_selftest_github_prisrad_323()') is null) from zeus_github_priser_315")" = '0:1:true' || fel 'återställningen tog inte bort exakt 323:s rader och självtest'
$Q -d "$DB" -f "$A323"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_github_priser_315")" = 1 || fel 'andra återställningen ändrade något'
$Q -d "$DB" -f "$M323"
test "$(st)" = 4/4 || fel "självtest $(st) efter ominstallation"
test "$(rader)" = 3 || fel "$(rader) rader efter ominstallation (två från 323 och den kvarstående)"
$Q -d "$DB" -c "delete from zeus_github_priser_315 where runner_label='ubuntu-22.04'"
echo '323 OK: återställning tar bort just 323:s två rader och självtestet, andra gången ingenting, ominstallation 4/4'

# 7. En riktig slutavräkning med 323:s pris: ett jobb på 9 min 30 s blir 10 minuter x 6,6 öre = 0,66 kr.
$Q -d "$DB" <<'SQL'
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',false);
update zeus_installningar set varde='false' where nyckel='exekverare.molnet';
select set_config('zeus.moln_korning_fn','1',false);
with t as (insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] prisrad323',id from zeus_workspaces where slug='zeus' returning id)
insert into zeus_moln_korningar(task_id,forsok) select id,0 from t;
SQL
UTFALL=$($Q -At -d "$DB" <<'SQL'
select set_config('request.jwt.claims','{"role":"service_role"}',false) is null;
select zeus_github_koppla_315((select id from zeus_moln_korningar where avrakning_kravs_315),32301);
-- Jobbet ligger i 323:s fönster, också när provet körs efter 2027-02-16.
with t as (select least(now(), '2027-02-15 00:00:00+00'::timestamptz) - interval '1 minute' as slut)
select zeus_github_slutavrakna_315(jsonb_build_object('repository','Carneteg/Project-Zeus','run_id',32301,'attempt',1,'branch','main',
  'workflow','.github/workflows/zeus-cloud-run.yml','event','workflow_dispatch','sha',repeat('b',40),
  'created_at',slut-interval '11 minutes','updated_at',slut,'status','completed','conclusion','success','total_count',1,
  'jobs',jsonb_build_array(jsonb_build_object('id',1,'run_id',32301,'attempt',1,'status','completed','conclusion','success',
    'runner_id',123,'runner_group_id',0,'runner_group_name','GitHub Actions','runner_label','ubuntu-latest',
    'started_at',slut-interval '9 minutes 30 seconds','completed_at',slut))))->>'kostnad_sek' from t;
SQL
)
test "$(echo "$UTFALL" | sed '/^$/d;/^f$/d' | tail -1)" = 0.66 || fel "slutavräkningen gav '$UTFALL', väntat 0.66"
echo '323 OK: slutavräkning med ubuntu-latest bokförs med 6,6 öre per minut (10 min = 0,66 kr), inte pris_saknas'

# 8. Efter trafik vägrar återställningen, och raderna och självtestet står kvar.
if $Q -d "$DB" -f "$A323" >"$TMP/efter_trafik" 2>&1; then fel 'återställningen gick igenom efter trafik'; fi
grep -q 'zeus_spärr: återställning 323: slutkvitton bygger på' "$TMP/efter_trafik" || fel "fel stopp: $(tail -1 "$TMP/efter_trafik")"
test "$(rader)" = 2 || fel 'återställningen ändrade raderna efter trafik'
test "$(st)" = 4/4 || fel 'självtestet ändrades efter trafik'
echo '323 OK: efter trafik vägrar återställningen; prisbeviset står kvar'
echo '323 PASS'
