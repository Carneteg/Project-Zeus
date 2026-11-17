#!/bin/sh
# 329: GitHub-avräkningen över en prisgräns och 323:s dubbelkontroll (Qodo på #860), ovanpå 315 och 323.
# Bara kastbara lokala databaser (zeus_selftest*). Inga anrop till GitHub, inga nycklar.
# Kedjan: 329 utan 323 stoppar; 315 och 323; negativa fall före 329 (jobb över gränsen och jobb på 0 sekunder på
# gränsen blir pris_saknas, ett overifierat utkast gör 323:s del 5 röd); 329: självtest 3/3, 323 och 315 gröna; 329
# igen; spärrar (okänd avräkning, okänt självtest, okänt prisuppslag); slutavräkningar efter 329 (över gränsen med
# kedjans högsta pris och två prisunderlag, inom en rad som före 329, 0 sekunder på gränsen, två jobb, lucka,
# overifierad efterträdare och överlapp ger pris_saknas); 323:s del 5 med utkast (Qodos fall); mutationer;
# återställning till exakt före-läget med kvittot kvar, återställning igen (ingenting), ominstallation.
set -eu
BASE=${ZEUS_TEST_DB:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '329 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_grans329_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M315="$REPO/supabase/migrations/315_github_slutavrakning.sql"
M323="$REPO/supabase/migrations/323_github_prisrad.sql"
M329="$REPO/supabase/migrations/329_github_avrakning_grans.sql"
A329="$REPO/supabase/rollback/329_github_avrakning_grans.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB"; rm -rf "$TMP"; }
trap cleanup EXIT
createdb --template="$BASE" -- "$DB"
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "329 FEL: $1" >&2; exit 1; }
v() { $Q -At -d "$DB" -c "$1"; }
st329() { v "select count(*) filter (where ok)||'/'||count(*) from zeus_selftest_github_avrakning_329()"; }
st323() { v "select count(*) filter (where ok)||'/'||count(*) from zeus_selftest_github_prisrad_323()"; }
# Del 5 i 323 (utgångsvarningen) är röd på riktigt från 2027-02-02 tills nästa prisrad finns.
UT=$(v "select case when now() + interval '14 days' <= '2027-02-16 00:00:00+00'::timestamptz then '' else '323 5' end")
FULLT323=5/5; test -z "$UT" || FULLT323=4/5
# Funktionernas läge (källa, ägare, ACL, attribut) för 315, 323 och 329.
lage() { v "select coalesce(string_agg(p.proname||':'||md5(pg_get_functiondef(p.oid))||':'||coalesce(p.proacl::text,'-'),' ' order by p.proname),'')
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and (p.proname like '%\_315' or p.proname like '%\_323' or p.proname like '%\_329')"; }
kvitton() { v "select count(*)||':'||coalesce(md5(string_agg(k::text,'|' order by k.github_run_id)),'') from zeus_github_kvitton_315 k"; }

# 1. Utan 323 (och utan 315) stoppar 329 före allt.
if $Q -d "$DB" -f "$M329" >"$TMP/utan323" 2>&1; then fel '329 gick igenom utan 315 och 323'; fi
grep -q '329 kräver 315 och 323 i drift' "$TMP/utan323" || fel "fel stopp utan 323: $(tail -1 "$TMP/utan323")"
$Q -d "$DB" -f "$M315" >/dev/null
if $Q -d "$DB" -f "$M329" >"$TMP/utan323b" 2>&1; then fel '329 gick igenom utan 323'; fi
grep -q '329 kräver 315 och 323 i drift' "$TMP/utan323b" || fel "fel stopp utan 323: $(tail -1 "$TMP/utan323b")"
test "$(v "select to_regprocedure('zeus_github_jobbpris_329(text,timestamptz,timestamptz)') is null and to_regprocedure('zeus_selftest_github_avrakning_329()') is null")" = t \
  || fel '329 skapade något utan 323'
$Q -d "$DB" -f "$M323" >/dev/null
test "$(st323)" = "$FULLT323" || fel "323:s självtest $(st323) före 329"
echo '329 OK: utan 315 och 323 stoppar 329 och ingenting ändras'

# Provmiljö: en prisgräns T för ubuntu-22.04 (6,6 öre före, 7,7 öre efter), en timme bakåt i tiden så att jobben är
# avslutade. Molnet är av och provets slutavräkning skapar och binder sin egen körning.
T=$(v "select to_char(date_trunc('minute', now() - interval '1 hour') at time zone 'UTC', 'YYYY-MM-DD HH24:MI:SS')||'+00'")
$Q -d "$DB" >/dev/null <<SQL
update zeus_installningar set varde='false' where nyckel='exekverare.molnet';
insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla) values
  ('ubuntu-22.04', '$T'::timestamptz - interval '10 days', '$T', 6.6, '$T'::timestamptz - interval '10 days', 'https://docs.github.com/prov329-a'),
  ('ubuntu-22.04', '$T', '$T'::timestamptz + interval '10 days', 7.7, '$T'::timestamptz - interval '10 days', 'https://docs.github.com/prov329-b');
create function provavrakna_grans(p_run bigint, p_jobb jsonb) returns text language plpgsql as \$f\$
declare kid uuid; r jsonb; t0 timestamptz; t1 timestamptz; jobb jsonb;
begin
  perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
  perform set_config('zeus.moln_korning_fn','1',true);
  with t as (insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] grans329 '||p_run,id from zeus_workspaces where slug='zeus' returning id)
  insert into zeus_moln_korningar(task_id,forsok) select id,0 from t returning id into kid;
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform zeus_github_koppla_315(kid, p_run);
  select jsonb_agg(jsonb_build_object('id',p_run*10+o,'run_id',p_run,'attempt',1,'status','completed','conclusion','success',
           'runner_id',123,'runner_group_id',0,'runner_group_name','GitHub Actions','runner_label',x->>'etikett',
           'started_at',x->>'s','completed_at',x->>'e') order by o),
         min((x->>'s')::timestamptz), max((x->>'e')::timestamptz)
    into jobb, t0, t1 from jsonb_array_elements(p_jobb) with ordinality a(x,o);
  r := zeus_github_slutavrakna_315(jsonb_build_object('repository','Carneteg/Project-Zeus','run_id',p_run,'attempt',1,'branch','main',
    'workflow','.github/workflows/zeus-cloud-run.yml','event','workflow_dispatch','sha',repeat('b',40),
    'created_at',t0-interval '1 minute','updated_at',t1,'status','completed','conclusion','success',
    'total_count',jsonb_array_length(jobb),'jobs',jobb));
  return (r->>'status')||'|'||coalesce(r->>'kostnad_sek','')||'|'
    ||coalesce((select jsonb_array_length(priser)::text||'|'||md5(priser::text) from zeus_github_kvitton_315 where github_run_id=p_run),'|')||'|'
    ||coalesce((select sekunder::text from zeus_moln_korningar where id=kid and slutavraknad_at_315 is not null),'');
end \$f\$;
SQL
# jobb ETIKETT START SLUT: ett jobb som JSON (tider relativt T).
jobb() { echo "jsonb_build_object('etikett','$1','s',('$T'::timestamptz + interval '$2'),'e',('$T'::timestamptz + interval '$3'))"; }
# avr RUN FÖRBEREDANDE_SQL JOBB...: en slutavräkning i en transaktion som rullas tillbaka; ger status|kr|antal|md5|sek.
avr() {
  run=$1; forb=$2; shift 2; lista=$(printf '%s,' "$@"); lista=${lista%,}
  { echo 'begin;'; echo "$forb"; echo "select provavrakna_grans($run, jsonb_build_array($lista));"; echo 'rollback;'; } \
    | $Q -At -d "$DB" 2>&1 | tail -1
}
INOM=$(jobb ubuntu-22.04 '-20 minutes' '-10 minutes -30 seconds')
OVER=$(jobb ubuntu-22.04 '-5 minutes' '5 minutes')
NOLL=$(jobb ubuntu-22.04 '0 seconds' '0 seconds')
PA_GRANS=$(jobb ubuntu-22.04 '-10 minutes' '0 seconds')
# Granskningens L1 (datafel): en dyrare verifierad rad (9,9 öre) överlappar en del av ett jobb som A ensam täcker.
DYR="insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-22.04','$T'::timestamptz-interval '15 minutes','$T'::timestamptz-interval '12 minutes',9.9,'2026-01-01','https://docs.github.com/prov329-dyr');"

# 2. Negativa fall före 329 (felen finns): över gränsen och 0 sekunder på gränsen ger pris_saknas.
FORE_INOM=$(avr 32901 '' "$INOM")
case "$FORE_INOM" in 'bokford|0.66|1|'*'|570') ;; *) fel "före 329, jobb inom en rad: $FORE_INOM";; esac
r=$(avr 32902 '' "$OVER"); test "$r" = 'pris_saknas||||' || fel "före 329, jobb över gränsen: $r"
r=$(avr 32903 '' "$NOLL"); test "$r" = 'pris_saknas||||' || fel "före 329, jobb på 0 sekunder på gränsen: $r"
FORE_GRANS=$(avr 32904 '' "$PA_GRANS")
case "$FORE_GRANS" in 'bokford|0.66|1|'*'|600') ;; *) fel "före 329, jobb som slutar på gränsen: $FORE_GRANS";; esac
r=$(avr 32905 "$DYR" "$INOM"); case "$r" in 'bokford|0.66|1|'*) ;; *) fel "före 329, dyrare överlappande rad: $r";; esac
echo "329 OK: före 329 ger ett jobb över gränsen och ett jobb på 0 sekunder på gränsen pris_saknas (Qodo High, D-L2)"
echo "329 OK: före 329 får ett jobb som A täcker 6,6 öre fast en dyrare verifierad rad (9,9) överlappar det (granskningens L1)"

# Qodos fall för 323:s del 5: en verifierad efterträdare från 2027-02-16 och ett overifierat utkast som överlappar den,
# med tiden simulerad till 2027-02-10. Före 329 rött (falsklarm), efter 329 grönt.
QODO="insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  select e,'2027-02-16 00:00:00+00','2027-05-17 00:00:00+00',6.6,'2026-11-16','https://docs.github.com/en/billing/reference/actions-runner-pricing'
    from unnest(array['ubuntu-latest','ubuntu-24.04']) e;
  insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-latest','2027-02-20 00:00:00+00','2027-03-01 00:00:00+00',7.7,'2027-03-01 00:00:00+00','https://docs.github.com/utkast');
  set local zeus.prov_nu_323 = '2027-02-10 00:00:00+00';"
del323() { # $1 SQL; ger de röda delarna i 323:s självtest
  { echo 'begin;'; echo "$1"; echo "select string_agg(case when ok then '' else left(test,5) end,'') from zeus_selftest_github_prisrad_323();"; echo 'rollback;'; } \
    | $Q -At -d "$DB" 2>&1 | tail -1
}
if [ -z "$UT" ]; then
  r=$(del323 "$QODO"); test "$r" = '323 5' || fel "före 329 gav Qodos utkastfall '$r', väntat '323 5'"
  echo '329 OK: före 329 gör ett overifierat utkast 323:s del 5 röd (Qodo Medium)'
fi

# 3. 329: självtest 3/3; 323 och 315 gröna; en andra körning ändrar inget.
FORE=$(lage)
$Q -d "$DB" -f "$M329"
test "$(st329)" = 3/3 || fel "329:s självtest $(st329): $(v "select string_agg(test||': '||coalesce(detalj,''),'; ') from zeus_selftest_github_avrakning_329() where not ok")"
test "$(st323)" = "$FULLT323" || fel "323:s självtest $(st323) efter 329"
test "$(v "select bool_and(ok) from zeus_selftest_github_avrakning_315()")" = t || fel '315:s självtest rött efter 329'
EFTER=$(lage)
$Q -d "$DB" -f "$M329"
test "$(lage)" = "$EFTER" || fel 'en andra körning av 329 ändrade funktionerna'
test "$(st329)" = 3/3 || fel "329:s självtest $(st329) efter andra körningen"
test "$(v "select proacl::text from pg_proc where oid='zeus_github_slutavrakna_315(jsonb)'::regprocedure")" = '{postgres=X/postgres,service_role=X/postgres}' \
  || fel 'avräkningens ACL ändrades'
echo "329 OK: självtest 3/3, 323 $FULLT323, 315 grönt, två körningar ger samma läge"

# 4. Spärrar: okänd avräkning, okänt 323-självtest och okänt prisuppslag stoppar 329 utan ändring.
sparr() { # $1 namn, $2 förberedande SQL, $3 väntad text
  if { echo 'begin;'; echo "$2"; cat "$M329"; echo 'rollback;'; } | $Q -d "$DB" >"$TMP/$1" 2>&1; then fel "$1: 329 gick igenom"; fi
  grep -q "zeus_spärr: 329" "$TMP/$1" || fel "$1: fel stopp: $(tail -1 "$TMP/$1")"
  grep -q "$3" "$TMP/$1" || fel "$1: fel orsak: $(tail -1 "$TMP/$1")"
  echo "329 OK: $1 stoppar 329"
}
andra() { echo "do \$m\$ declare d text; b text; begin
  select pg_get_functiondef(oid),prosrc into d,b from pg_proc where oid='$1'::regprocedure;
  execute replace(d,b,b||E'\n-- annan'); end \$m\$;"; }
sparr okand_avrakning "$(andra 'zeus_github_slutavrakna_315(jsonb)')" 'zeus_github_slutavrakna_315 har en okänd källtext'
sparr okant_sjalvtest_323 "$(andra 'zeus_selftest_github_prisrad_323()')" 'zeus_selftest_github_prisrad_323() har en okänd källtext'
sparr okant_prisuppslag "$(andra 'zeus_github_jobbpris_329(text,timestamptz,timestamptz)')" 'zeus_github_jobbpris_329 har en okänd källtext'
sparr annan_acl "grant execute on function zeus_github_slutavrakna_315(jsonb) to authenticated;" 'fel ägare, security, search_path eller ACL'
test "$(lage)" = "$EFTER" || fel 'spärrarna ändrade funktionerna'

# 5. Slutavräkningar efter 329.
r=$(avr 32911 '' "$INOM"); test "$r" = "$FORE_INOM" || fel "jobb inom en rad: '$r', före 329 '$FORE_INOM'"
r=$(avr 32914 '' "$PA_GRANS"); test "$r" = "$FORE_GRANS" || fel "jobb som slutar på gränsen: '$r', före 329 '$FORE_GRANS'"
r=$(avr 32912 '' "$OVER"); case "$r" in 'bokford|0.77|2|'*'|600') ;; *) fel "jobb över gränsen: $r";; esac
r=$(avr 32913 '' "$NOLL"); case "$r" in 'bokford|0.00|1|'*'|0') ;; *) fel "jobb på 0 sekunder på gränsen: $r";; esac
r=$(avr 32915 '' "$INOM" "$OVER"); case "$r" in 'bokford|1.43|3|'*'|1170') ;; *) fel "två jobb: $r";; esac
r=$(avr 32916 "update zeus_github_priser_315 set giltig_fran=giltig_fran+interval '1 minute' where kalla='https://docs.github.com/prov329-b';" "$OVER")
test "$r" = 'pris_saknas||||' || fel "lucka i kedjan: $r"
r=$(avr 32917 "update zeus_github_priser_315 set verifierad_at=now()+interval '1 day' where kalla='https://docs.github.com/prov329-b';" "$OVER")
test "$r" = 'pris_saknas||||' || fel "overifierad efterträdare: $r"
r=$(avr 32918 "insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
  values('ubuntu-22.04','$T'::timestamptz-interval '2 minutes','$T'::timestamptz+interval '2 minutes',1,'2026-01-01','https://docs.github.com/prov329-x');" "$OVER")
test "$r" = 'pris_saknas||||' || fel "överlappande rader i kedjan: $r"
r=$(avr 32922 "$DYR" "$INOM"); test "$r" = 'pris_saknas||||' || fel "dyrare verifierad rad överlappar ett täckt jobb (L1): $r"
echo '329 OK: över gränsen 0,77 kr (10 min x högsta priset 7,7 öre, två prisunderlag); inom en rad och på gränsen som före 329;'
echo '329 OK: 0 sekunder på gränsen 0,00 kr; två jobb 1,43 kr; lucka, overifierad efterträdare, överlapp i kedjan och en dyrare
  överlappande rad över ett täckt jobb (L1) ger pris_saknas'
# Prisunderlaget för jobbet över gränsen är båda raderna, i tidsordning.
r=$({ echo 'begin;'; echo "select provavrakna_grans(32919, jsonb_build_array($OVER));";
      echo "select string_agg(x->>'kalla',',' order by o) from zeus_github_kvitton_315 k, jsonb_array_elements(k.priser) with ordinality a(x,o) where k.github_run_id=32919;"; echo 'rollback;'; } \
    | $Q -At -d "$DB" | tail -1)
test "$r" = 'https://docs.github.com/prov329-a,https://docs.github.com/prov329-b' || fel "prisunderlaget över gränsen: $r"

# Qodos utkastfall efter 329: grönt (bara verifierade rader räknas som dubbla); en verifierad överlappande rad är röd.
if [ -z "$UT" ]; then
  r=$(del323 "$QODO"); test "$r" = '' || fel "efter 329 gav Qodos utkastfall '$r', väntat grönt"
  r=$(del323 "$(echo "$QODO" | sed "s/'2027-03-01 00:00:00+00','https:\/\/docs.github.com\/utkast'/'2026-11-16','https:\/\/docs.github.com\/utkast'/")")
  test "$r" = '323 5' || fel "efter 329 gav en verifierad överlappande rad '$r', väntat '323 5'"
  echo '329 OK: efter 329 är Qodos utkastfall grönt och en verifierad överlappande rad fortfarande röd'
fi

# 6. Mutationer: självtestet ser 315:s gamla uppslag, en rättighet på prisuppslaget och 323:s gamla v_dubbel.
mutera() { # $1 namn, $2 SQL, $3 delarna som ska bli röda
  r=$({ echo 'begin;'; echo "$2"; echo "select string_agg(case when ok then '' else left(test,5) end,'') from zeus_selftest_github_avrakning_329();"; echo 'rollback;'; } \
      | $Q -At -d "$DB" 2>&1 | tail -1)
  test "$r" = "$3" || fel "mutation $1 gav '$r', väntat '$3'"
  echo "329 OK: mutation $1 fångas ($3)"
}
mutera bara_en_rad "do \$m\$ begin execute replace(pg_get_functiondef('zeus_github_jobbpris_329(text,timestamptz,timestamptz)'::regprocedure),
  'if p_start is null or p_slut is null or p_slut < p_start then', 'if true then'); end \$m\$;" '329 1329 2'
mutera lagsta_pris "do \$m\$ begin execute replace(pg_get_functiondef('zeus_github_jobbpris_329(text,timestamptz,timestamptz)'::regprocedure),
  'max(p.ore_per_minut)', 'min(p.ore_per_minut)'); end \$m\$;" '329 1329 2'
mutera rattighet "grant execute on function zeus_github_jobbpris_329(text,timestamptz,timestamptz) to service_role;" '329 1'
if [ -z "$UT" ]; then V3='329 1329 3'; else V3='329 1'; fi
mutera gammal_v_dubbel "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_github_prisrad_323()'::regprocedure),
  'and a.verifierad_at <= now() and b.verifierad_at <= now()', 'and true'); end \$m\$;" "$V3"
test "$(lage)" = "$EFTER" || fel 'mutationerna ändrade funktionerna'

# 7. Återställning före trafik: exakt före-läget, och ett jobb över gränsen blir pris_saknas igen; sedan 329 igen.
$Q -d "$DB" -f "$A329"
test "$(lage)" = "$FORE" || fel "återställningen gav inte före-läget: $(lage)"
test "$(st323)" = "$FULLT323" || fel "323:s självtest $(st323) efter återställningen"
r=$(avr 32921 '' "$OVER"); test "$r" = 'pris_saknas||||' || fel "efter återställningen: jobb över gränsen gav $r"
$Q -d "$DB" -f "$M329"
test "$(lage)" = "$EFTER" || fel '329 efter återställningen gav inte 329:s läge'
# Trafik efter 329 (ett kvitto över gränsen, bokfört; körningen står kvar som enda aktiva), sedan återställning till
# exakt före-läget: kvittot står kvar.
r=$(v "select provavrakna_grans(32920, jsonb_build_array($OVER))" | tail -1)
case "$r" in 'bokford|0.77|2|'*) ;; *) fel "bokfört kvitto över gränsen: $r";; esac
KV=$(kvitton)
$Q -d "$DB" -f "$A329"
test "$(lage)" = "$FORE" || fel "återställningen efter trafik gav inte före-läget: $(lage)"
test "$(kvitton)" = "$KV" || fel 'återställningen ändrade kvittona'
$Q -d "$DB" -f "$A329"
test "$(lage)" = "$FORE" || fel 'andra återställningen ändrade något'
test "$(kvitton)" = "$KV" || fel 'andra återställningen ändrade kvittona'
# Okänd källa stoppar återställningen före allt.
if { echo 'begin;'; andra 'zeus_github_slutavrakna_315(jsonb)'; cat "$A329"; echo 'rollback;'; } | $Q -d "$DB" >"$TMP/ater_okand" 2>&1; then
  fel 'återställningen gick igenom med okänd avräkning'
fi
grep -q 'zeus_spärr: återställning 329: zeus_github_slutavrakna_315 har en okänd källtext' "$TMP/ater_okand" || fel "fel stopp: $(tail -1 "$TMP/ater_okand")"
echo '329 OK: återställningen ger exakt före-läget (källa, ägare, ACL), kvittot står kvar; andra gången ingenting; okänd källa stoppar'
$Q -d "$DB" -f "$M329"
test "$(lage)" = "$EFTER" || fel 'ominstallationen gav inte 329:s läge'
test "$(st329)" = 3/3 || fel "329:s självtest $(st329) efter ominstallation"
test "$(kvitton)" = "$KV" || fel 'ominstallationen ändrade kvittona'
echo '329 OK: ominstallation 3/3'
echo '329 PASS'
