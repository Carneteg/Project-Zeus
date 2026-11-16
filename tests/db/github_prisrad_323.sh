#!/bin/sh
# 323: prisraden för GitHub Actions (6,6 öre per minut för ubuntu-latest och ubuntu-24.04) ovanpå 315.
# Bara kastbara lokala databaser (zeus_selftest*). Inga anrop till GitHub, inga nycklar.
# Kedjan: 323 utan 315 stoppar; 315; 323; självtest 5/5; 323 igen utan dubblett; en överlappande rad med annat pris,
# en okänd avräkningskälla och ett okänt självtest stoppar 323 utan ändring; en efterföljande rad från 2027-02-16 00:00
# stoppar inte 323; mutationer (också kolumnrättigheter och utgångsvarningen med simulerad tid) gör självtestet rött;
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
# Del 5 (utgångsvarningen) är röd på riktigt från 2027-02-02 tills nästa prisrad finns; då väntas den röd i provet.
UT=$($Q -At -d "$DB" -c "select case when now() + interval '14 days' <= '2027-02-16 00:00:00+00'::timestamptz then '' else '323 5' end")
FULLT=5/5; test -z "$UT" || FULLT=4/5
rader() { $Q -At -d "$DB" -c "select count(*) from zeus_github_priser_315 where ore_per_minut=6.6
  and kalla='https://docs.github.com/en/billing/reference/actions-runner-pricing'"; }

# 1. Utan 315 stoppar 323 före allt.
if $Q -d "$DB" -f "$M323" >"$TMP/utan315" 2>&1; then fel '323 gick igenom utan 315'; fi
grep -q '323 kräver 315 i drift' "$TMP/utan315" || fel "fel stopp utan 315: $(tail -1 "$TMP/utan315")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_github_prisrad_323()') is null")" = t || fel 'självtestet skapades utan 315'
echo '323 OK: utan 315 stoppar 323 och ingenting ändras'

# 2. 315, sedan 323: självtest 5/5 och exakt två rader.
$Q -d "$DB" -f "$M315" >/dev/null
$Q -d "$DB" -f "$M323"
test "$(st)" = "$FULLT" || fel "självtest $(st) efter 323"
test "$(rader)" = 2 || fel "$(rader) prisrader efter 323"
# 3. En andra och tredje körning lägger inte till någon dubblett.
$Q -d "$DB" -f "$M323"
$Q -d "$DB" -f "$M323"
test "$(rader)" = 2 || fel "$(rader) prisrader efter tre körningar"
test "$(st)" = "$FULLT" || fel "självtest $(st) efter tre körningar"
echo "323 OK: självtest $FULLT, tre körningar ger exakt två rader (ingen dubblett)"

EFTER="insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  select e,'2027-02-16 00:00:00+00','2027-05-17 00:00:00+00',6.6,'2026-11-16','https://docs.github.com/en/billing/reference/actions-runner-pricing'
    from unnest(array['ubuntu-latest','ubuntu-24.04']) e;"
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
# En efterföljande rad som börjar exakt när 323:s fönster slutar (halvöppet) stoppar inte 323 (granskarens L1).
{ echo 'begin;'; echo "$EFTER"; cat "$M323"; echo "select count(*) filter (where ok)||'/'||count(*) from zeus_selftest_github_prisrad_323();"; echo 'rollback;'; } \
  | $Q -At -d "$DB" >"$TMP/efterfoljare" 2>&1 || fel "323 stoppade med en efterföljande rad: $(tail -1 "$TMP/efterfoljare")"
test "$(tail -1 "$TMP/efterfoljare")" = 5/5 || fel "självtest $(tail -1 "$TMP/efterfoljare") med en efterföljande rad"
echo '323 OK: en efterföljande rad från 2027-02-16 00:00 stoppar inte 323, självtest 5/5'

# 5. Mutationer: självtestet ser en andra täckande rad, ett annat pris, en annan källa, en API-rättighet på tabellen
#    eller en kolumn, och en prisrad som går ut inom 14 dagar. Varje mutation i en transaktion som rullas tillbaka.
#    Tiden simuleras med zeus.prov_nu_323 (bara framåt från now()); systemklockan rörs inte.
mutera() { # $1 namn, $2 SQL, $3 delarna som ska bli röda
  r=$({ echo 'begin;'; echo "$2"; echo "select string_agg(case when ok then '' else left(test,5) end,'') from zeus_selftest_github_prisrad_323();"; echo 'rollback;'; } \
      | $Q -At -d "$DB" 2>&1 | tail -1)
  test "$r" = "$3" || fel "mutation $1 gav '$r', väntat '$3'"
  echo "323 OK: mutation $1 fångas ($3)"
}
mutera andra_raden "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-latest','2026-11-01','2027-03-01',6.6,'2026-11-16','https://docs.github.com/x');" '323 1323 5'
mutera pris "update zeus_github_priser_315 set ore_per_minut=6.5 where runner_label='ubuntu-24.04';" '323 2'"$UT"
mutera kalla "update zeus_github_priser_315 set kalla='https://example.invalid/pris' where runner_label='ubuntu-latest';" '323 3'"$UT"
mutera anon "grant select on zeus_github_priser_315 to anon;" '323 4'"$UT"
mutera service_role "grant insert on zeus_github_priser_315 to service_role;" '323 4'"$UT"
mutera delete "grant delete on zeus_github_priser_315 to authenticated;" '323 4'"$UT"
mutera truncate "grant truncate on zeus_github_priser_315 to service_role;" '323 4'"$UT"
mutera kolumn_anon "grant select (kalla) on zeus_github_priser_315 to anon;" '323 4'"$UT"
mutera kolumn_authenticated "grant update (ore_per_minut) on zeus_github_priser_315 to authenticated;" '323 4'"$UT"
mutera kolumn_service_role "grant insert (runner_label) on zeus_github_priser_315 to service_role;" '323 4'"$UT"
mutera kolumn_public "grant references (id) on zeus_github_priser_315 to public;" '323 4'"$UT"
mutera utgang "set local zeus.prov_nu_323 = '2027-02-03 00:00:00+00';" '323 5'
mutera efterfoljare_gransen "$EFTER set local zeus.prov_nu_323 = '2027-02-10 00:00:00+00';" ''
mutera efterfoljare_lucka "$(echo "$EFTER" | sed "s/'2027-02-16 00:00:00+00','2027-05-17/'2027-02-17 00:00:00+00','2027-05-17/")
  set local zeus.prov_nu_323 = '2027-02-10 00:00:00+00';" '323 5'
mutera efterfoljare_overlapp "$(echo "$EFTER" | sed "s/'2027-02-16 00:00:00+00','2027-05-17/'2027-02-15 00:00:00+00','2027-05-17/")
  set local zeus.prov_nu_323 = '2027-02-10 00:00:00+00';" '323 1323 5'
mutera tid_bakat "set local zeus.prov_nu_323 = '2026-01-01 00:00:00+00';" "$UT"
# Utgångsvarningens text är tydlig, och ingen kolumngrant står kvar efter återrullningarna.
D5=$({ echo 'begin;'; echo "set local zeus.prov_nu_323 = '2027-02-03 00:00:00+00';"; echo "select detalj from zeus_selftest_github_prisrad_323() where test like '323 5.%';"; echo 'rollback;'; } | $Q -At -d "$DB" | tail -1)
V5='GitHub-priset går ut: verifierad prisrad täcker bara till '
test -n "$UT" || V5="${V5}2027-02-16 00:00 UTC, mindre än 14 dagar efter 2027-02-03 00:00 UTC. Läs av GitHubs prislista"
case "$D5" in "$V5"*) ;; *) fel "utgångsvarningen gav '$D5'";; esac
test "$($Q -At -d "$DB" -c "select count(*) from pg_attribute where attrelid='zeus_github_priser_315'::regclass and attacl is not null")" = 0 || fel 'en kolumngrant stod kvar'
test "$(st)" = "$FULLT" || fel "självtest $(st) efter mutationerna"
echo "323 OK: utgångsvarningen: $D5"

# 6. Återställning före trafik, en andra återställning (ingenting) och ominstallation. En annan prisrad står kvar.
$Q -d "$DB" -c "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-22.04','2026-11-16','2027-02-16',6.6,'2026-11-16','https://docs.github.com/en/billing/reference/actions-runner-pricing')"
$Q -d "$DB" -f "$A323"
test "$($Q -At -d "$DB" -c "select count(*) filter (where runner_label in ('ubuntu-latest','ubuntu-24.04'))||':'||count(*)
  ||':'||(to_regprocedure('zeus_selftest_github_prisrad_323()') is null) from zeus_github_priser_315")" = '0:1:true' || fel 'återställningen tog inte bort exakt 323:s rader och självtest'
$Q -d "$DB" -f "$A323"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_github_priser_315")" = 1 || fel 'andra återställningen ändrade något'
$Q -d "$DB" -f "$M323"
test "$(st)" = "$FULLT" || fel "självtest $(st) efter ominstallation"
test "$(rader)" = 3 || fel "$(rader) rader efter ominstallation (två från 323 och den kvarstående)"
$Q -d "$DB" -c "delete from zeus_github_priser_315 where runner_label='ubuntu-22.04'"
echo "323 OK: återställning tar bort just 323:s två rader och självtestet, andra gången ingenting, ominstallation $FULLT"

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
test "$(st)" = "$FULLT" || fel 'självtestet ändrades efter trafik'
echo '323 OK: efter trafik vägrar återställningen; prisbeviset står kvar'
echo '323 PASS'
