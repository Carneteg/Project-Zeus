#!/bin/sh
# 342: molnsvepet och avslutet tar begäranslåset (A) före budgetlåset (B), samma ordning som begäran och fyllningen.
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall, utan 342). Mallen kan vara selftest.sh-kedjan eller en driftlik bas
# (scripts/isolerat_prov.bas_ordning, med 315, 322, 335 och 339–341). selftest.sh-kedjan har 315 bara i kastbara
# kopior; saknas 315 i mallen lägger provet den på sin kopia först, så att före-läget är driftens.
# A = pg_advisory_xact_lock(hashtext('zeus_moln_begar')), B = zeus_budget_globalt_lasa().
# 1. Före 342: driftens källor (md5(pg_get_functiondef), lästa med SELECT i drift 2026-11-20).
# 2. Reproduktion före 342 med två samtidiga sessioner: svepet och avslutet väntar på B utan att hålla A, svepet håller
#    B medan det väntar på A, och när fyllningens session (som håller A) begär B bryter Postgres den ena (40P01).
# 3. Stopp innan något ändras: okänd källa i svepet och i avslutet, ändrad ACL på svepet.
# 4. 342 två gånger: samma avtryck, självtestet 5/5, inga nya röda bland de berörda sviterna.
# 5. Två samtidiga sessioner efter 342: svepet, avslutet, fyllningen och begäran väntar på A utan att hålla B, svepet
#    och avslutet håller A när de väntar på B, och samma förlopp som i 2 ger ingen deadlock.
# 6. Driftlikt läge: självtestet är grönt med väntande uppdrag och en pågående molnkörning som har hängt sig, och när
#    anroparen redan håller A; svepet stänger sedan den hängda körningen utan deadlock.
# 7. Mutationer: var och en fångas av självtestet, och två av dem också av provet med två sessioner.
# 8. Nattpasset (322), om det finns i kedjan: 342:s svit är med och grön.
# 9. Återställningen ger exakt före-läget, en andra gång ändrar ingenting, 342 igen ger efter-läget och 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '342 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_lasordning342_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M342="$REPO/supabase/migrations/342_moln_lasordning.sql"
M315="$REPO/supabase/migrations/315_github_slutavrakning.sql"
A342="$REPO/supabase/rollback/342_moln_lasordning.sql"
TMP=$(mktemp -d)
cleanup() {
  for d in "$DB" "${DB}_d" "${DB}_m" "${DB}_natt"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "342 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
kopia "$BASE" "$DB"
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_github_avrakning_315()') is null")" = t ]; then
  PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$M315" >/dev/null
  echo "342 mallen: 315 saknades i kedjans databas och lades på provets kopia"
fi

SVEP='zeus_moln_svep()'
KLAR='zeus_moln_klar(uuid,text,integer,text)'
# Definition, ACL, ägare och search_path för de två ersatta funktionerna, de fyra som 342 inte rör, och självtestet.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), ' ' order by o)
  from unnest(array['$SVEP', '$KLAR', 'zeus_moln_begar_intern()', 'zeus_moln_begar_bygge_intern()', 'zeus_parallelbygge_fyll()',
                    'zeus_budget_globalt_lasa()', 'zeus_selftest_moln_lasordning_342()']) with ordinality u(s, o)"; }
md5av() { $Q -At -d "$1" -c "select coalesce(md5(pg_get_functiondef(to_regprocedure('$2'))), 'saknas')"; }
ST="select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_moln_lasordning_342()) x"
sjalvtest() { $Q -At -d "$1" -c "$ST"; }
roda342() { $Q -At -d "$1" -c "select string_agg(test || ': ' || detalj, ' | ') from zeus_selftest_moln_lasordning_342() where not ok" | head -c 700; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: varje självtest som anropar svepet, avslutet, begäran eller fyllningen.
berorda() { $Q -At -d "$1" -c "select string_agg(proname, ' ' order by proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proname <> 'zeus_selftest_moln_lasordning_342'
    and (p.prosrc like '%zeus_moln_svep(%' or p.prosrc like '%zeus_moln_klar(%' or p.prosrc like '%zeus_moln_begar%'
         or p.prosrc like '%zeus_parallelbygge_fyll(%')"; }
roda() {
  for s in $(berorda "$1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
nyroda() { for s in $2; do case " $1 " in *" $s "*) ;; *) printf '%s ' "$s" ;; esac; done; }
fel40() { $Q -At -d "$1" -c "select count(*) from agent_events where event_type = 'moln_begaran_fel' and data ->> 'sqlstate' = '40P01'"; }
vanta_pa() {
  # $1 databas, $2 villkor i pg_locks. Väntar högst 20 s.
  i=0
  while [ "$($Q -At -d "$1" -c "select count(*) from pg_locks l where l.database = (select oid from pg_database where datname = current_database()) and $2")" = 0 ]; do
    i=$((i + 1)); [ "$i" -lt 400 ] || return 1
    sleep 0.05
  done
}

# Två samtidiga sessioner. Session 2 tar ett av låsen och håller det. Session 1 gör sitt anrop och fastnar på det låset.
# När session 1 väntar svarar session 2 på en fråga om det andra låset och gör sedan commit, så att session 1 går klart.
# $1 databas
# $2 A_nowait: session 2 håller A och prövar B utan att vänta. Svar b_ledigt (session 1 väntar på A utan att hålla B)
#              eller b_upptaget (session 1 håller B medan den väntar på A: omvänd ordning).
#    A_ta:     session 2 håller A och tar sedan B med väntan, som zeus_moln_begar_intern gör i fyllningen. Svar b_taget
#              eller deadlock_s2.
#    B_las:    session 2 håller B och läser om den väntande sessionen håller A. Svar a_hallet eller a_inte_hallet.
# $3 session 1:s anrop (en sats).
# Skriver "<svar> s1:<ok|fel> nya40P01:<antal>".
tva() {
  f40=$(fel40 "$1")
  case "$2" in
    A_*) hall="select pg_advisory_xact_lock(hashtext('zeus_moln_begar'));"
         vantar="l.locktype = 'advisory' and l.objsubid = 1 and ((l.classid::bigint << 32) | l.objid::bigint) = hashtext('zeus_moln_begar')::bigint" ;;
    B_*) hall="select zeus_budget_globalt_lasa();"
         # Den som väntar på en låst rad väntar på radlåsarens transaktions-id (utan databas i pg_locks).
         vantar="l.locktype in ('transactionid', 'tuple')" ;;
  esac
  case "$2" in
    A_nowait) fraga="begin
        perform 1 from zeus_budget_globalt_las where id for update nowait;
        v := 'b_ledigt';
      exception when lock_not_available then v := 'b_upptaget'; end;" ;;
    A_ta) fraga="begin
        perform zeus_budget_globalt_lasa();
        v := 'b_taget';
      exception when deadlock_detected then v := 'deadlock_s2'; end;" ;;
    B_las) fraga="v := case when exists (select 1 from pg_locks l where l.pid = v_pid and l.granted and l.locktype = 'advisory' and l.objsubid = 1
                     and ((l.classid::bigint << 32) | l.objid::bigint) = hashtext('zeus_moln_begar')::bigint)
                then 'a_hallet' else 'a_inte_hallet' end;" ;;
  esac
  printf "begin;\n%s\nselect pg_advisory_xact_lock(342, 2);
do \$p\$
declare
  v_pid int;
  i int := 0;
  v text;
begin
  loop
    select l.pid into v_pid from pg_locks l
     where not l.granted and l.pid <> pg_backend_pid()
       and (l.database is null or l.database = (select d.oid from pg_database d where d.datname = current_database())) and %s limit 1;
    exit when v_pid is not null or i > 2000;
    perform pg_sleep(0.01);
    i := i + 1;
  end loop;
  if v_pid is null then
    v := 'ingen_vantar';
  else
    %s
  end if;
  perform set_config('prov342.svar', v, false);
end \$p\$;
select 's2:' || current_setting('prov342.svar');
commit;\n" "$hall" "$vantar" "$fraga" > "$TMP/s2.sql"
  psql -X -v ON_ERROR_STOP=1 -q -At -d "$1" -f "$TMP/s2.sql" > "$TMP/s2.ut" 2> "$TMP/s2.fel" &
  p2=$!
  # Session 1 startar först när session 2 håller sitt lås (markören 342, 2 tas direkt efter det).
  vanta_pa "$1" "l.locktype = 'advisory' and l.classid = 342 and l.objid = 2 and l.granted" || { wait "$p2" || true; fel "session 2 tog inte sitt lås: $(cat "$TMP/s2.fel")"; }
  printf "set lock_timeout = '40s';\nselect set_config('zeus.moln_dispatch_av', '1', false);\nbegin;\n%s\ncommit;\n" "$3" > "$TMP/s1.sql"
  if psql -X -v ON_ERROR_STOP=1 -q -At -d "$1" -f "$TMP/s1.sql" > "$TMP/s1.ut" 2> "$TMP/s1.fel"; then s1=ok; else s1=fel; fi
  wait "$p2" || fel "session 2 föll: $(cat "$TMP/s2.fel")"
  svar=$(grep '^s2:' "$TMP/s2.ut" | cut -d: -f2)
  echo "$svar s1:$s1 nya40P01:$(( $(fel40 "$1") - f40 ))"
}
S1_SVEP="select zeus_moln_svep();"
S1_FYLL="select zeus_parallelbygge_fyll();"
S1_BEGAR="select zeus_moln_begar();"
# Avslutet med en okänd körning: låsen tas före uppslaget, och anropet slutar sedan med "okänd molnkörning" (s1:fel).
S1_KLAR="select set_config('request.jwt.claims', '{\"role\":\"service_role\"}', true); select zeus_moln_klar(gen_random_uuid(), 'klar', 0);"

stopp() {
  # $1 = ändring i en transaktion före 342, $2 = text som felet ska innehålla. Allt rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M342"; printf '\nrollback;\n'; } | psql -X -v ON_ERROR_STOP=1 -q -d "$DB" 2>&1); then
    fel "342 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "342 stoppade av annat skäl än '$2': $ut";; esac
}
funktion() {
  # Funktionsblocket i filen $2: CREATE OR REPLACE FUNCTION public.$1( till och med raden med $function$;.
  awk -v start="CREATE OR REPLACE FUNCTION public.$1(" 'index($0, start) == 1 { p = 1 } p { print } p && /\$function\$;$/ { exit }' "$2"
}
def() { $Q -At -d "$DB" -c "select pg_get_functiondef(to_regprocedure('$1')) || ';'"; }
mutant() {
  # $1 = SQL som ersätter eller lägger till en funktion, $2 = självtestets väntade rader, $3 = originalet (eller tomt).
  # Körs i en transaktion som rullas tillbaka.
  [ "$1" != "$3" ] || fel "mutationen träffade inte: $(printf '%s' "$1" | head -c 160)"
  r=$( { printf 'begin;\n%s\n%s;\nrollback;\n' "$1" "$ST"; } | psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" | grep -E '^[01]{5}$' || true)
  [ "$r" = "$2" ] || fel "mutanten gav självtest '$r', väntat $2: $(printf '%s' "$1" | head -c 200)"
  [ "$r" != 11111 ] || fel "mutanten fångades inte: $(printf '%s' "$1" | head -c 200)"
}

# 1.
FORE=$(avtryck "$DB")
[ "$(md5av "$DB" "$SVEP")" = 987694119de954cbb36d5d2c85ee080c ] || fel "svepet är inte driftens: $FORE"
[ "$(md5av "$DB" "$KLAR")" = 6516c3561f317e3d20f8a76244dc3d15 ] || fel "avslutet är inte driftens: $FORE"
case "$FORE" in *"zeus_selftest_moln_lasordning_342()=saknas") ;; *) fel "självtestet finns redan före 342: $FORE";; esac
RODA_FORE=$(roda "$DB")
echo "342 före: driftens svep (98769411) och avslut (6516c356); röda berörda sviter före: ${RODA_FORE:-inga}"

# 2.
R=$(tva "$DB" B_las "$S1_SVEP");   [ "$R" = "a_inte_hallet s1:ok nya40P01:0" ] || fel "före 342, svepet mot B: $R"
R=$(tva "$DB" B_las "$S1_KLAR");   [ "$R" = "a_inte_hallet s1:fel nya40P01:0" ] || fel "före 342, avslutet mot B: $R"
R=$(tva "$DB" A_nowait "$S1_SVEP"); [ "$R" = "b_upptaget s1:ok nya40P01:0" ] || fel "före 342, svepet mot A: $R"
R=$(tva "$DB" A_ta "$S1_SVEP")
case "$R" in
  "b_taget s1:ok nya40P01:1") D="svepet bröts (moln_begaran_fel 40P01, som i drift)" ;;
  "deadlock_s2 s1:ok nya40P01:0") D="sessionen som höll A bröts (som zeus-parallelbygge-fyll i drift)" ;;
  *) fel "före 342 gav förloppet ingen deadlock: $R" ;;
esac
echo "342 reproduktion före: svepet och avslutet tar B utan A, svepet håller B när det väntar på A, och deadlock: $D"

# 3.
SVEPD=$(funktion zeus_moln_svep "$A342")
KLARD=$(funktion zeus_moln_klar "$A342")
[ -n "$SVEPD" ] && [ -n "$KLARD" ] || fel "funktionsblocken hittades inte i återställningen"
stopp "$(printf '%s' "$SVEPD" | sed 's/^  h record;$/  h record; -- ändrad/')" "okänd källa för zeus_moln_svep()"
stopp "$(printf '%s' "$KLARD" | sed 's/^  k zeus_moln_korningar;$/  k zeus_moln_korningar; -- ändrad/')" "okänd källa för zeus_moln_klar(uuid,text,integer,text)"
stopp "grant execute on function zeus_moln_svep() to service_role;" "oväntad ägare, ACL, security"
[ "$(avtryck "$DB")" = "$FORE" ] || fel "ett stopp ändrade något"
echo "342 stopp: 3/3 (okänd källa i svepet och i avslutet, ändrad ACL på svepet), inget ändrat"

# 4.
$Q -d "$DB" -f "$M342" >/dev/null
EFTER=$(avtryck "$DB")
[ "$(md5av "$DB" "$SVEP")" = c7b3e23f3489abbad28bf35d62ab81c5 ] || fel "svepet efter 342: $EFTER"
[ "$(md5av "$DB" "$KLAR")" = ebbf8deb2dd364560c746608b8f777db ] || fel "avslutet efter 342: $EFTER"
[ "$(sjalvtest "$DB")" = 11111 ] || fel "självtestet: $(roda342 "$DB")"
# Bara svepet, avslutet och självtestet ändras; begäran, byggbegäran, fyllningen, budgetlåset och rättigheterna står kvar.
[ "$(printf '%s' "$EFTER" | cut -d' ' -f3-6)" = "$(printf '%s' "$FORE" | cut -d' ' -f3-6)" ] || fel "begäran, byggbegäran, fyllningen eller budgetlåset ändrades"
[ "$(printf '%s' "$EFTER" | cut -d' ' -f1 | cut -d'|' -f2-)" = "$(printf '%s' "$FORE" | cut -d' ' -f1 | cut -d'|' -f2-)" ] \
  && [ "$(printf '%s' "$EFTER" | cut -d' ' -f2 | cut -d'|' -f2-)" = "$(printf '%s' "$FORE" | cut -d' ' -f2 | cut -d'|' -f2-)" ] || fel "ACL, ägare eller search_path ändrades"
$Q -d "$DB" -f "$M342" >/dev/null
[ "$(avtryck "$DB")" = "$EFTER" ] && [ "$(sjalvtest "$DB")" = 11111 ] || fel "342 en gång till ändrade något"
NYA=$(nyroda "$RODA_FORE" "$(roda "$DB")")
[ -z "$NYA" ] || fel "nya röda berörda sviter efter 342: $NYA"
echo "342: självtest 5/5, 342 igen utan ändring, inga nya röda bland de berörda sviterna ($(berorda "$DB" | wc -w) st)"

# 5.
R=$(tva "$DB" A_nowait "$S1_SVEP");  [ "$R" = "b_ledigt s1:ok nya40P01:0" ] || fel "efter 342, svepet mot A: $R"
R=$(tva "$DB" A_nowait "$S1_KLAR");  [ "$R" = "b_ledigt s1:fel nya40P01:0" ] || fel "efter 342, avslutet mot A: $R"
R=$(tva "$DB" A_nowait "$S1_FYLL");  [ "$R" = "b_ledigt s1:ok nya40P01:0" ] || fel "efter 342, fyllningen mot A: $R"
R=$(tva "$DB" A_nowait "$S1_BEGAR"); [ "$R" = "b_ledigt s1:ok nya40P01:0" ] || fel "efter 342, begäran mot A: $R"
R=$(tva "$DB" B_las "$S1_SVEP");     [ "$R" = "a_hallet s1:ok nya40P01:0" ] || fel "efter 342, svepet mot B: $R"
R=$(tva "$DB" B_las "$S1_KLAR");     [ "$R" = "a_hallet s1:fel nya40P01:0" ] || fel "efter 342, avslutet mot B: $R"
R=$(tva "$DB" A_ta "$S1_SVEP");      [ "$R" = "b_taget s1:ok nya40P01:0" ] || fel "efter 342 gav förloppet en deadlock: $R"
echo "342 två sessioner efter: svepet, avslutet, fyllningen och begäran väntar på A utan B (4/4), svepet och avslutet håller A när de väntar på B (2/2), ingen deadlock"

# 6. Driftlikt läge i en egen kopia: molnet på, väntande uppdrag och en pågående körning som har hängt sig.
kopia "$DB" "${DB}_d"
$Q -d "${DB}_d" >/dev/null <<'SQL'
begin;
select set_config('zeus.moln_dispatch_av', '1', true), set_config('request.jwt.claims', '', true);
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
insert into agent_workers (name, enabled, capabilities)
select 'zeus-cloud', true, array['board', 'cloud'] where not exists (select 1 from agent_workers where name = 'zeus-cloud');
update agent_workers set enabled = (name = 'zeus-cloud');
-- Tre uppdrag i arbetsytan zeus. Flaggan håller triggerns begäran borta, så att körningarna nedan kan läggas för hand.
select set_config('zeus.moln_bygge_uppdrag', '1', true);
insert into agent_tasks (goal, workspace_id, created_at)
select '[TEXTLÄGE] prov 342 ' || g, (select id from zeus_workspaces where slug = 'zeus'), now() - make_interval(hours => 4 - g)
  from generate_series(1, 3) g;
select set_config('zeus.moln_bygge_uppdrag', '', true);
-- En hängd körning: begärd och startad för tre timmar sedan, för det äldsta av uppdragen (vakten kräver att en
-- körning börjar som begärd).
select set_config('zeus.moln_korning_fn', '1', true);
insert into zeus_moln_korningar (task_id, forsok, begard_at)
select t.id, t.forsok, now() - interval '3 hours' from agent_tasks t where t.goal like '[TEXTLÄGE] prov 342 %' order by t.created_at limit 1;
update zeus_moln_korningar set status = 'startad', github_run_id = 342001, startad_at = now() - interval '3 hours'
 where status = 'begard' and task_id in (select id from agent_tasks where goal like '[TEXTLÄGE] prov 342 %');
select set_config('zeus.moln_korning_fn', '', true);
commit;
SQL
L=$($Q -At -d "${DB}_d" -c "select (select count(*) from zeus_moln_korningar where status = 'startad') || ':' ||
  (select count(*) from zeus_moln_korningar k where k.status = 'startad' and k.startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id) + 5)) || ':' ||
  (select count(*) from agent_tasks where status = 'pending' and goal like '[TEXTLÄGE] prov 342 %')")
[ "$L" = "1:1:3" ] || fel "det driftlika läget blev inte som tänkt (startade:hängda:väntande): $L"
[ "$(sjalvtest "${DB}_d")" = 11111 ] || fel "självtestet i det driftlika läget: $(roda342 "${DB}_d")"
# Svepet stänger den hängda körningen utanför självtestet också (läget är verkligt), och självtestet lämnade den orörd.
[ "$($Q -At -d "${DB}_d" -c "select count(*) from zeus_moln_korningar where status = 'startad'")" = 1 ] || fel "självtestet lämnade spår i det driftlika läget"
R=$( { printf "begin;\nselect pg_advisory_xact_lock(hashtext('zeus_moln_begar'));\n%s;\nrollback;\n" "$ST"; } | psql -X -v ON_ERROR_STOP=1 -q -At -d "${DB}_d" | grep -E '^[01]{5}$' || true)
[ "$R" = 11111 ] || fel "självtestet när anroparen redan håller A: '$R'"
R=$(tva "${DB}_d" A_ta "$S1_SVEP"); [ "$R" = "b_taget s1:ok nya40P01:0" ] || fel "det driftlika läget gav en deadlock: $R"
[ "$($Q -At -d "${DB}_d" -c "select count(*) from zeus_moln_korningar where status = 'avbruten' and orsak like 'hangd%'")" = 1 ] || fel "svepet stängde inte den hängda körningen i det driftlika läget"
dropdb -- "${DB}_d"
echo "342 driftlikt läge: självtest 5/5 med väntande uppdrag och en hängd pågående körning, och när anroparen håller A; svepet utan deadlock"

# 7.
SVEP342=$(funktion zeus_moln_svep "$M342")
KLAR342=$(funktion zeus_moln_klar "$M342")
LA="  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));"
flytta() { printf '%s\n' "$1" | awk -v la="$LA" '$0 == la { next } { print } index($0, "  perform public.zeus_budget_globalt_lasa();") == 1 { print la }'; }
BEGAR=$(def 'zeus_moln_begar_intern()')
FYLL=$(def 'zeus_parallelbygge_fyll()')
SVEP_OMVAND=$(flytta "$SVEP342")
BEGAR_OMVAND=$(printf '%s\n' "$BEGAR" | awk -v la="$LA" '$0 == la { print "  perform zeus_budget_globalt_lasa();" } { print }')
mutant "$SVEP_OMVAND" 10101 "$SVEP342"
mutant "$SVEPD" 10100 "$SVEP342"
mutant "$(flytta "$KLAR342")" 11001 "$KLAR342"
mutant "$KLARD" 11001 "$KLAR342"
mutant "$BEGAR_OMVAND" 11101 "$BEGAR"
mutant "$(printf '%s\n' "$FYLL" | sed 's/^  perform zeus_byggorder_fyll_ko();$/  perform zeus_budget_globalt_lasa();\n  perform zeus_byggorder_fyll_ko();/')" 11101 "$FYLL"
mutant "create function public.zeus_prov342_anropare() returns void language plpgsql as \$f\$
begin
  perform zeus_budget_globalt_lasa();
  perform zeus_moln_begar_intern();
end \$f\$;" 11101 ""
mutant "create function public.zeus_prov342_bygge() returns uuid language sql as \$f\$ select zeus_moln_begar_bygge_intern() \$f\$;" 11101 ""
# Två av mutanterna i en egen kopia, med två samtidiga sessioner.
kopia "$DB" "${DB}_m"
printf '%s\n' "$SVEP_OMVAND" | $Q -d "${DB}_m" >/dev/null
R=$(tva "${DB}_m" B_las "$S1_SVEP"); [ "$R" = "a_inte_hallet s1:ok nya40P01:0" ] || fel "mutanten omvänt svep fångades inte av två sessioner: $R"
printf '%s\n%s\n' "$SVEP342" "$BEGAR_OMVAND" | $Q -d "${DB}_m" >/dev/null
R=$(tva "${DB}_m" A_nowait "$S1_FYLL"); [ "$R" = "b_upptaget s1:ok nya40P01:0" ] || fel "mutanten omvänd begäran fångades inte av två sessioner: $R"
dropdb -- "${DB}_m"
echo "342 mutationer: 8/8 i självtestet (omvänt svep, driftens svep, omvänt avslut, driftens avslut, omvänd begäran, fyllningen med B, ny anropare efter B, byggbegäran utanför begäran), 2/2 med två sessioner"

# 8.
if [ "$($Q -At -d "$DB" -c "select to_regnamespace('zeus_natt') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  if [ "$($Q -At -d "${DB}_natt" -c "select coalesce(current_setting('cron.use_background_workers', true), '')")" != "off" ]; then
    $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  fi
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_moln_lasordning_342'")
  g=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_selftest_logg where funktion = 'zeus_selftest_moln_lasordning_342' and ok = 5 and totalt = 5")
  [ "$n" = 1 ] && [ "$g" = 1 ] || fel "nattpasset: 342:s svit $n gånger i passet, $g gröna kvitton"
  [ "$(sjalvtest "${DB}_natt")" = 11111 ] || fel "nattpasset lämnade något kvar"
  dropdb -- "${DB}_natt"
  echo "342 nattpass: sviten med i katalogen och grön (5/5)"
else
  echo "342 nattpass: 322 finns inte i kedjans databas; sviten hittas av zeus_natt.catalog() (zeus_selftest_%, inga argument)"
fi

# 9.
$Q -1 -d "$DB" -f "$A342" >/dev/null
[ "$(avtryck "$DB")" = "$FORE" ] || fel "återställningen: $(avtryck "$DB")"
R=$(tva "$DB" A_nowait "$S1_SVEP"); [ "$R" = "b_upptaget s1:ok nya40P01:0" ] || fel "efter återställningen håller svepet inte B före A som före 342: $R"
$Q -1 -d "$DB" -f "$A342" >/dev/null 2>&1
[ "$(avtryck "$DB")" = "$FORE" ] || fel "återställningen igen ändrade något"
$Q -d "$DB" -f "$M342" >/dev/null
[ "$(avtryck "$DB")" = "$EFTER" ] && [ "$(sjalvtest "$DB")" = 11111 ] || fel "342 efter återställningen"
echo "342 återställning: före-läget (och den omvända ordningen), igen utan ändring, 342 igen 5/5"
echo "prov 342: ok"
