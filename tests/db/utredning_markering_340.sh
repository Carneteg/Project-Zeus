#!/bin/sh
# 340: utredningens mål citerar ärendet utan hakparentesmärkningar, och ett ärende som felar stoppar inte svepet.
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar utöver självtesternas påhittade, inga anrop utåt.
# $1 kedjans databas (mall, utan 340). Mallen kan vara selftest.sh-kedjan (335, 339 och 333 finns bara i kastbara kopior)
# eller en driftlik bas (scripts/isolerat_prov.bas_ordning, med 322, 332 och 333). ZEUS_340_M339 pekar på 339:s
# migration om den inte ligger i repot.
# 1. Före 340: driftens källor (md5(pg_get_functiondef), lästa med SELECT i drift 2026-11-20).
# 2. Reproduktion före 340 (driftens läge 2026-11-20, i en transaktion): med ett [RÅD-DOMARE]-ärende faller svepet på
#    049:s spärr och 306:s självtest blir 1/10; med ett [SYSTEMKARTA]-ärende faller svepet på kartspärren.
# 3. Stopp innan något ändras: okänd källa i målet och i svepet, ändrad ACL på svepet.
# 4. 340 två gånger: samma avtryck, självtestet 6/6, inga nya röda bland de berörda sviterna.
# 5. Reproduktionen efter 340: svepet går igenom, ärendet får en utredning med neutraliserad text, 306 10/10.
# 6. Målet före och efter för samma ärenden: en text utan hakparenteser ger exakt samma mål, en text med dem samma mål
#    utom ［ och ］.
# 7. Ordningen: ett ärende som har felat det senaste dygnet tar ingen av de tio platserna från friska ärenden; ett fel
#    äldre än ett dygn loggas igen.
# 8. Mutationer: var och en fångas av självtestet eller av ordningsprovet.
# 9. 335 före och efter 340 (båda självtesterna gröna, och 340:s återställning lämnar 335), och 339 före och efter 340
#    när 339 och 333 finns.
# 10. Nattpasset (322), om det finns i kedjan: 340:s svit är med och grön.
# 11. Återställningen ger exakt före-läget, en andra gång ändrar ingenting, 340 igen ger efter-läget och 6/6.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '340 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_markering340_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M340="$REPO/supabase/migrations/340_utredning_markering.sql"
A340="$REPO/supabase/rollback/340_utredning_markering.sql"
M335="$REPO/supabase/migrations/335_kontrollprov_skriva.sql"
A335="$REPO/supabase/rollback/335_kontrollprov_skriva.sql"
M339=${ZEUS_340_M339:-$REPO/supabase/migrations/339_stopp_aldrig_tyst.sql}
TMP=$(mktemp -d)
cleanup() {
  for d in "$DB" "${DB}_a" "${DB}_b" "${DB}_c" "${DB}_d" "${DB}_natt"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "340 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
kopia "$BASE" "$DB"

# Definition, ACL, ägare och search_path för de två ersatta funktionerna, de två som 340 inte rör, och självtestet.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), ' ' order by o)
  from unnest(array['zeus_utredning_mal(zeus_arende,integer,integer)', 'zeus_utredning_svep()', 'zeus_utredning_starta(uuid,text)',
                    'zeus_stoppvakt()', 'zeus_selftest_utredning_markering_340()']) with ordinality u(s, o)"; }
md5av() { $Q -At -d "$1" -c "select coalesce(md5(pg_get_functiondef(to_regprocedure('$2'))), 'saknas')"; }
sjalvtest() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_utredning_markering_340()) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: varje självtest som anropar svepet, stoppvakten, starten eller målet, och 309.
berorda() { $Q -At -d "$1" -c "select string_agg(proname, ' ' order by proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proname <> 'zeus_selftest_utredning_markering_340'
    and (p.prosrc like '%zeus_utredning_svep%' or p.prosrc like '%zeus_stoppvakt()%' or p.prosrc like '%zeus_utredning_starta%'
         or p.prosrc like '%zeus_utredning_mal%' or p.proname in ('zeus_selftest_gamla_larm_309', 'zeus_selftest_kontrollprov_335',
                                                                    'zeus_selftest_stopp_339'))"; }
roda() {
  for s in $(berorda "$1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
nyroda() { for s in $2; do case " $1 " in *" $s "*) ;; *) printf '%s ' "$s" ;; esac; done; }

# Arbetsytan zeus med två anropbara leverantörer och färska kvitton (som 261:s och 340:s självtest).
MILJO="select set_config('zeus.incident_261_prov', '', true), set_config('zeus.modellbudget_prov', '', true),
       set_config('zeus.moln_dispatch_av', '1', true), set_config('request.jwt.claims', '', true);
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = standard where nyckel in ('utredning.tak_sek', 'utredning.max_forsok');
update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
       tillatna_leverantorer = array(select distinct y from unnest(tillatna_leverantorer || array['anthropic', 'openai']) y)
 where slug = 'zeus';
select set_config('zeus.secret_fn', '1', true);
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
select gen_random_uuid(), w.id, k, 'prov 340', gen_random_uuid(), 'xxxx', 'fungerar'
  from zeus_workspaces w cross join unnest(array['anthropic', 'openai']) k
 where w.slug = 'zeus' and not exists (select 1 from zeus_secrets s where s.workspace_id = w.id and s.kind = k and s.aktiv
                                          and s.status not in ('fel_nyckel', 'saldo_slut'));
select set_config('zeus.secret_fn', '', true);
select zeus_testhjalp_modellbevis_279('zeus') where to_regprocedure('zeus_testhjalp_modellbevis_279(text)') is not null;
create function pg_temp.prova_svep() returns text language plpgsql as \$f\$
begin
  perform zeus_utredning_svep();
  return 'ok';
exception when others then
  return 'fel: ' || sqlerrm;
end \$f\$;"
arende() {
  # $1 signatur, $2 rubrik, $3 skapad_at
  printf "select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', '%s', 'ansvarig', 'zeus',
    'rubrik', '%s', 'beskrivning', 'Ett uppdrag ligger i felkön (prov 340).', 'nasta_atgard', 'Zeus utreder stoppet (261).')) is not null;
update zeus_arende set skapad_at = '%s' where signatur = '%s';\n" "$1" "$2" "$3" "$1"
}
repro() {
  # Driftens läge 2026-11-20: ett [RÅD-DOMARE]-ärende (rad), och för sig ett [SYSTEMKARTA]-ärende (karta).
  { printf 'begin;\n%s\n' "$MILJO"
    arende prov340:rad 'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: prov 340' '2000-01-01T00:00:00Z'
    printf "select 'svep:' || pg_temp.prova_svep();\n"
    printf "select 'utredning:' || count(*) || ':' || coalesce(bool_and(position('［RÅD-DOMARE］' in t.goal) > 0 and t.goal !~ '\\\\[RÅD')::text, '-')
              from zeus_utredning z join zeus_arende a on a.id = z.arende_id join agent_tasks t on t.id = z.task_id
             where a.signatur = 'prov340:rad' and z.status = 'pagar';\n"
    printf "rollback;\nbegin;\n%s\n" "$MILJO"
    arende prov340:rad 'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: prov 340' '2000-01-01T00:00:00Z'
    printf "select 'st306:' || count(*) filter (where ok) || '/' || count(*) || ':' || coalesce(min(detalj) filter (where not ok), '')
              from zeus_selftest_underlagshinder_306();\n"
    printf "rollback;\nbegin;\n%s\n" "$MILJO"
    arende prov340:karta 'Zeus har stannat: [TEXTLÄGE] [SYSTEMKARTA] IDE prov 340' '2000-01-01T00:00:00Z'
    printf "select 'karta:' || pg_temp.prova_svep();\nrollback;\n"
  } | psql -X -v ON_ERROR_STOP=1 -q -At -d "$1" | grep -E '^(svep|utredning|st306|karta):'
}
stopp() {
  # $1 = ändring i en transaktion före 340, $2 = text som felet ska innehålla. Allt rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M340"; printf '\nrollback;\n'; } | psql -X -v ON_ERROR_STOP=1 -q -d "$DB" 2>&1); then
    fel "340 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "340 stoppade av annat skäl än '$2': $ut";; esac
}
funktion() {
  # Funktionsblocket i migrationen: CREATE OR REPLACE FUNCTION public.$1( till och med raden med $function$;.
  awk -v start="CREATE OR REPLACE FUNCTION public.$1(" 'index($0, start) == 1 { p = 1 } p { print } p && /\$function\$;$/ { exit }' "$M340"
}
# Målen för samma ärenden (fasta id, kalla system_ci, samma_fel, stoppvakt och selftest; med och utan hakparenteser).
# $1 databas. Skriver id:md5(mål) och id:md5(mål med ［］ tillbaka till []), en rad var.
mal() {
  { printf "begin;
insert into zeus_arende (id, klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, order_id, task_id) values
  ('34000000-0000-4000-8000-000000000001', 'incident', 'system_ci', 'prov340:1', 'CI är röd i flera ordrar', 'Jobbet test föll.', 'Utred.', null, null),
  ('34000000-0000-4000-8000-000000000002', 'arbete', 'samma_fel', 'prov340:2', 'Samma fel två gånger (del 2)', 'Felet: timeout (bygge).', 'Utred orsaken.', null, null),
  ('34000000-0000-4000-8000-000000000003', 'incident', 'stoppvakt', 'prov340:3', 'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: x', 'Uppdraget [RÅD:ekonom] ligger i felkön.', 'Zeus utreder [BYGGE] stoppet.', null, null),
  ('34000000-0000-4000-8000-000000000004', 'incident', 'stoppvakt', 'prov340:[4]', 'Zeus har stannat: [TEXTLÄGE] [SYSTEMKARTA] IDE y', 'Ett [PROJEKT] och [IDÉUNDERLAG] ] [.', 'Nästa: [KLASS:koda-stor] [UTREDNING 34000000-0000-4000-8000-000000000001]', null, null),
  ('34000000-0000-4000-8000-000000000005', 'incident', 'selftest', 'prov340:5', 'Ett vanligt ärende', 'Inget särskilt (prov 340).', 'Utred händelsen.', null, null);
select a.id || ':' || md5(zeus_utredning_mal(a, 1, 2)) || ':' || md5(translate(zeus_utredning_mal(a, 2, 3), '［］', '[]'))
  from zeus_arende a where a.signatur like 'prov340:%%' order by a.id;
rollback;\n"; } | psql -X -v ON_ERROR_STOP=1 -q -At -d "$1" | grep -E '^34000000-'
}
# Ordningen: ett ärende F som har felat för en timme sedan (loggat) och som felar igen (ett misslyckat försök 2 utan
# försök 1 krockar med det unika villkoret), och tio friska ärenden som är yngre än F. Svepet ska starta alla tio.
# Sedan F ensamt med ett fel loggat för 25 timmar sedan: felet loggas igen. $1 databas; skriver friska:N nya:N.
ordning() {
  { printf 'begin;\n%s\n' "$MILJO"
    printf "select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'prov340:f', 'ansvarig', 'zeus',
      'rubrik', 'Prov 340: ett ärende vars start felar', 'beskrivning', 'Fixtur för prov 340.')) is not null;
update zeus_arende set skapad_at = '1999-01-01T00:00:00Z' where signatur = 'prov340:f';
insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, utfall, avslutad_at)
select id, 2, 'misslyckad', 'selftest', 'prov-340', 20, 'Prov 340: försök 2 utan försök 1.', now() from zeus_arende where signatur = 'prov340:f';
insert into agent_events (event_type, data, created_at)
select 'utredning_261_fel', jsonb_build_object('del', 'svep_arende', 'arende', id, 'felkod', '23505', 'fel', 'prov 340'), now() - interval '1 hour'
  from zeus_arende where signatur = 'prov340:f';
select count(zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'prov340:frisk:' || g, 'ansvarig', 'zeus',
      'rubrik', 'Prov 340: friskt ärende ' || g, 'beskrivning', 'Fixtur för prov 340.'))) from generate_series(1, 10) g;
update zeus_arende set skapad_at = '2000-01-01T00:00:00Z'::timestamptz + make_interval(mins => split_part(signatur, ':', 3)::int)
 where signatur like 'prov340:frisk:%%';
select 'svep:' || pg_temp.prova_svep();
select 'friska:' || count(*) from zeus_utredning z join zeus_arende a on a.id = z.arende_id
 where a.signatur like 'prov340:frisk:%%' and z.status = 'pagar';
rollback;
begin;
%s
select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'prov340:f', 'ansvarig', 'zeus',
  'rubrik', 'Prov 340: ett ärende vars start felar', 'beskrivning', 'Fixtur för prov 340.')) is not null;
update zeus_arende set skapad_at = '1999-01-01T00:00:00Z' where signatur = 'prov340:f';
insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, utfall, avslutad_at)
select id, 2, 'misslyckad', 'selftest', 'prov-340', 20, 'Prov 340: försök 2 utan försök 1.', now() from zeus_arende where signatur = 'prov340:f';
insert into agent_events (event_type, data, created_at)
select 'utredning_261_fel', jsonb_build_object('del', 'svep_arende', 'arende', id, 'felkod', '23505', 'fel', 'prov 340'), now() - interval '25 hours'
  from zeus_arende where signatur = 'prov340:f';
select 'svep2:' || pg_temp.prova_svep();
select 'nya:' || count(*) from agent_events e join zeus_arende a on e.data ->> 'arende' = a.id::text
 where a.signatur = 'prov340:f' and e.event_type = 'utredning_261_fel' and e.created_at > now() - interval '24 hours';
rollback;\n" "$MILJO"
  } | psql -X -v ON_ERROR_STOP=1 -q -At -d "$1" | grep -E '^(svep2?|friska|nya):' | tr '\n' ' '
}
mutant() {
  # $1 = SQL som ersätter en funktion (i en kopia), $2 = förväntat självtest, $3 = förväntad ordning, $4 = 340:s
  # funktion som mutanten utgår från. Mutanten ska fångas: självtestet eller ordningen avviker från 340:s.
  [ -n "$1" ] && [ "$1" != "$4" ] || fel "mutanten är tom eller ändrade ingenting: $(printf '%s' "$1" | head -c 120)"
  printf '%s\n' "$1" > "$TMP/mutant.sql"
  kopia "$DB" "${DB}_d"
  $Q -d "${DB}_d" -f "$TMP/mutant.sql" >/dev/null
  r=$(sjalvtest "${DB}_d")
  o=$(ordning "${DB}_d")
  if [ "$r" != "$2" ] || [ "$o" != "$3" ]; then
    d=$($Q -At -d "${DB}_d" -c "select string_agg(test || ': ' || detalj, ' | ') from zeus_selftest_utredning_markering_340() where not ok" | head -c 600)
    fel "mutanten gav självtest $r och ordning '$o', väntat $2 och '$3' ($d): $(head -c 160 "$TMP/mutant.sql")"
  fi
  dropdb -- "${DB}_d"
  [ "$r" != 111111 ] || [ "$o" != "$ORDNING340" ] || fel "mutanten fångades inte: $(head -c 160 "$TMP/mutant.sql")"
}

# 1.
FORE=$(avtryck "$DB")
[ "$(md5av "$DB" 'zeus_utredning_mal(zeus_arende,integer,integer)')" = 93878d7d73d7c92f59ebec56dbb7f72a ] || fel "målet är inte driftens: $FORE"
[ "$(md5av "$DB" 'zeus_utredning_svep()')" = 183d3ed3cbe5e9449327f82766df9643 ] || fel "svepet är inte driftens: $FORE"
case "$FORE" in *"zeus_selftest_utredning_markering_340()=saknas") ;; *) fel "självtestet finns redan före 340: $FORE";; esac
RODA_FORE=$(roda "$DB")
MAL_FORE=$(mal "$DB")
echo "340 före: driftens mål (93878d7d) och svep (183d3ed3); röda berörda sviter före: ${RODA_FORE:-inga}"

# 2.
R=$(repro "$DB")
printf '%s\n' "$R" | grep -qx 'svep:fel: zeus_spärr: märkningen \[RÅD används bara av rådets uppdrag' || fel "reproduktionen före 340 (svepet): $R"
printf '%s\n' "$R" | grep -qx 'st306:1/10:avbröts: zeus_spärr: märkningen \[RÅD används bara av rådets uppdrag' || fel "reproduktionen före 340 (306): $R"
printf '%s\n' "$R" | grep -qx 'karta:fel: zeus_spärr: märkningen \[SYSTEMKARTA\] används bara av kartuppdrag' || fel "reproduktionen före 340 (karta): $R"
echo "340 reproduktion före: svepet faller på [RÅD och [SYSTEMKARTA], 306 1/10 (avbröts: zeus_spärr: märkningen [RÅD ...)"

# 3.
MAL=$(funktion zeus_utredning_mal)
SVEP=$(funktion zeus_utredning_svep)
[ -n "$MAL" ] && [ -n "$SVEP" ] || fel "funktionsblocken hittades inte i 340"
MALD=$(sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_utredning_mal(/,/^\$function\$;$/p' "$A340")
SVEPD=$(sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_utredning_svep(/,/^end \$function\$;$/p' "$A340")
stopp "$(printf '%s' "$MALD" | sed 's/^  select left(/  select left( -- ändrad\n/')" "okänd källa för zeus_utredning_mal"
stopp "$(printf '%s' "$SVEPD" | sed 's/^  v_antal int;$/  v_antal int; -- ändrad/')" "okänd källa för zeus_utredning_svep"
stopp "grant execute on function zeus_utredning_svep() to authenticated;" "oväntad ägare, ACL, security"
[ "$(avtryck "$DB")" = "$FORE" ] || fel "ett stopp ändrade något"
echo "340 stopp: 3/3 (okänd källa i målet och i svepet, ändrad ACL på svepet), inget ändrat"

# 4.
$Q -d "$DB" -f "$M340" >/dev/null
EFTER=$(avtryck "$DB")
[ "$(md5av "$DB" 'zeus_utredning_mal(zeus_arende,integer,integer)')" = b24725c284e773c21b70aae38fe04db3 ] || fel "målet efter 340: $EFTER"
[ "$(md5av "$DB" 'zeus_utredning_svep()')" = 801085db0d40febf364815ce8e5e5c8f ] || fel "svepet efter 340: $EFTER"
[ "$(sjalvtest "$DB")" = 111111 ] || fel "självtestet: $(sjalvtest "$DB")"
# Bara målet, svepet och självtestet ändras; starten, stoppvakten och rättigheterna står kvar.
[ "$(printf '%s' "$EFTER" | cut -d' ' -f3-4)" = "$(printf '%s' "$FORE" | cut -d' ' -f3-4)" ] || fel "starten eller stoppvakten ändrades"
[ "$(printf '%s' "$EFTER" | cut -d' ' -f1 | cut -d'|' -f2-)" = "$(printf '%s' "$FORE" | cut -d' ' -f1 | cut -d'|' -f2-)" ] \
  && [ "$(printf '%s' "$EFTER" | cut -d' ' -f2 | cut -d'|' -f2-)" = "$(printf '%s' "$FORE" | cut -d' ' -f2 | cut -d'|' -f2-)" ] || fel "ACL, ägare eller search_path ändrades"
$Q -d "$DB" -f "$M340" >/dev/null
[ "$(avtryck "$DB")" = "$EFTER" ] && [ "$(sjalvtest "$DB")" = 111111 ] || fel "340 en gång till ändrade något"
NYA=$(nyroda "$RODA_FORE" "$(roda "$DB")")
[ -z "$NYA" ] || fel "nya röda berörda sviter efter 340: $NYA"
echo "340: självtest 6/6, 340 igen utan ändring, inga nya röda bland de berörda sviterna ($(berorda "$DB" | wc -w) st)"

# 5.
R=$(repro "$DB")
[ "$R" = "$(printf 'svep:ok\nutredning:1:true\nst306:10/10:\nkarta:ok')" ] || fel "reproduktionen efter 340: $R"
echo "340 reproduktion efter: svepet går igenom, [RÅD-ärendet får en utredning med ［RÅD-DOMARE］ och utan [RÅD, 306 10/10, kartärendet går igenom"

# 6.
MAL_EFTER=$(mal "$DB")
[ "$(printf '%s\n' "$MAL_FORE" | wc -l)" = 5 ] || fel "målprovet: $MAL_FORE"
# Kolumn 2 (målet som det är) ska vara lika för ärenden utan hakparenteser (1, 2 och 5); kolumn 3 (［］ tillbaka till [])
# ska vara lika för alla fem.
[ "$(printf '%s\n' "$MAL_FORE" | cut -d: -f1,3)" = "$(printf '%s\n' "$MAL_EFTER" | cut -d: -f1,3)" ] || fel "målen skiljer i mer än ［ och ］"
[ "$(printf '%s\n' "$MAL_FORE" | grep -E '0000000[125]:' | cut -d: -f1,2)" = "$(printf '%s\n' "$MAL_EFTER" | grep -E '0000000[125]:' | cut -d: -f1,2)" ] \
  || fel "ett mål utan hakparenteser ändrades"
[ "$(printf '%s\n' "$MAL_FORE" | grep -E '0000000[34]:' | cut -d: -f1,2)" != "$(printf '%s\n' "$MAL_EFTER" | grep -E '0000000[34]:' | cut -d: -f1,2)" ] \
  || fel "ett mål med hakparenteser ändrades inte"
echo "340 målen: utan hakparenteser lika före och efter (3/3), med hakparenteser lika utom ［ och ］ (2/2)"

# 7.
ORDNING340="svep:ok friska:10 svep2:ok nya:1 "
O=$(ordning "$DB")
[ "$O" = "$ORDNING340" ] || fel "ordningen: '$O'"
echo "340 ordningen: ett ärende som felade nyss tar ingen plats från tio friska (10/10), ett fel äldre än ett dygn loggas igen"

# 8.
mutant "$(printf '%s' "$MAL" | sed "s/, '\[\]', '［］'))$/, '', ''))/")" 100101 "$ORDNING340" "$MAL"
mutant "$MALD" 100101 "$ORDNING340" "$MAL"
mutant "$(printf '%s' "$MAL" | sed "s/, '\[\]', '［］'))$/, '[', '［'))/")" 100111 "$ORDNING340" "$MAL"
mutant "$(printf '%s' "$SVEP" | sed 's/^    exception when others then$/    exception when division_by_zero then/')" 111011 "svep:ok friska:10 svep2:fel: duplicate key value violates unique constraint \"zeus_utredning_arende_id_forsok_key\" nya:0 " "$SVEP"
mutant "$(printf '%s' "$SVEP" | sed 's/^      if not r.id::text = any(v_felade_fore) then$/      if true then/')" 111011 "svep:ok friska:10 svep2:ok nya:1 " "$SVEP"
mutant "$(printf '%s' "$SVEP" | sed 's/^     order by a.id::text = any(v_felade_fore), a.skapad_at limit 10$/     order by a.skapad_at limit 10/')" 111111 "svep:ok friska:9 svep2:ok nya:1 " "$SVEP"
mutant "$(printf '%s' "$SVEP" | sed "s/and e.created_at > now() - interval '24 hours');$/);/")" 111111 "svep:ok friska:10 svep2:ok nya:0 " "$SVEP"
echo "340 mutationer: 7/7 (målet utan översättning, driftens mål, bara [, svepet utan felhantering per ärende, varje fel loggas, utan ordningen, utan dygnsgränsen)"

# 9. 335 före och efter 340.
if [ -f "$M335" ]; then
  kopia "$DB" "${DB}_a"
  $Q -d "${DB}_a" -f "$M335" >/dev/null
  [ "$(svit "${DB}_a" zeus_selftest_kontrollprov_335)" = 18/18 ] && [ "$(sjalvtest "${DB}_a")" = 111111 ] \
    || fel "340 före 335: 335 $(svit "${DB}_a" zeus_selftest_kontrollprov_335), 340 $(sjalvtest "${DB}_a")"
  dropdb -- "${DB}_a"
  kopia "$BASE" "${DB}_b"
  $Q -d "${DB}_b" -f "$M335" >/dev/null
  STARTA335=$(md5av "${DB}_b" 'zeus_utredning_starta(uuid,text)')
  $Q -d "${DB}_b" -f "$M340" >/dev/null
  [ "$(svit "${DB}_b" zeus_selftest_kontrollprov_335)" = 18/18 ] && [ "$(sjalvtest "${DB}_b")" = 111111 ] \
    || fel "335 före 340: 335 $(svit "${DB}_b" zeus_selftest_kontrollprov_335), 340 $(sjalvtest "${DB}_b")"
  [ "$(repro "${DB}_b")" = "$(printf 'svep:ok\nutredning:1:true\nst306:10/10:\nkarta:ok')" ] || fel "reproduktionen med 335 och 340: $(repro "${DB}_b")"
  $Q -1 -d "${DB}_b" -f "$A340" >/dev/null
  [ "$(md5av "${DB}_b" 'zeus_utredning_starta(uuid,text)')" = "$STARTA335" ] && [ "$(svit "${DB}_b" zeus_selftest_kontrollprov_335)" = 18/18 ] \
    || fel "340:s återställning med 335: $(svit "${DB}_b" zeus_selftest_kontrollprov_335)"
  dropdb -- "${DB}_b"
  echo "340 och 335: 340 före 335 och 335 före 340 ger 335 18/18 och 340 6/6; reproduktionen grön med båda; 340:s återställning lämnar 335 (18/18)"
else
  echo "340 och 335: 335 finns inte i repot"
fi
# 339 före och efter 340, när 339 och 333 (som 339 kräver) finns.
if [ -f "$M339" ] && [ "$($Q -At -d "$BASE" -c "select to_regprocedure('zeus_selftest_l_stadning_333()') is not null")" = t ]; then
  kopia "$DB" "${DB}_c"
  $Q -d "${DB}_c" -f "$M339" >/dev/null
  [ "$(svit "${DB}_c" zeus_selftest_stopp_339)" = 11/11 ] && [ "$(sjalvtest "${DB}_c")" = 111111 ] \
    || fel "340 före 339: 339 $(svit "${DB}_c" zeus_selftest_stopp_339), 340 $(sjalvtest "${DB}_c")"
  dropdb -- "${DB}_c"
  kopia "$BASE" "${DB}_c"
  $Q -d "${DB}_c" -f "$M339" >/dev/null
  $Q -d "${DB}_c" -f "$M340" >/dev/null
  [ "$(svit "${DB}_c" zeus_selftest_stopp_339)" = 11/11 ] && [ "$(sjalvtest "${DB}_c")" = 111111 ] \
    || fel "339 före 340: 339 $(svit "${DB}_c" zeus_selftest_stopp_339), 340 $(sjalvtest "${DB}_c")"
  [ "$(repro "${DB}_c")" = "$(printf 'svep:ok\nutredning:1:true\nst306:10/10:\nkarta:ok')" ] || fel "reproduktionen med 339 och 340: $(repro "${DB}_c")"
  dropdb -- "${DB}_c"
  echo "340 och 339: 340 före 339 och 339 före 340 ger 339 11/11 och 340 6/6; reproduktionen grön med båda"
else
  echo "340 och 339: 339 eller 333 finns inte i kedjans databas (provas i en driftlik bas)"
fi

# 10.
if [ "$($Q -At -d "$DB" -c "select to_regnamespace('zeus_natt') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  if [ "$($Q -At -d "${DB}_natt" -c "select coalesce(current_setting('cron.use_background_workers', true), '')")" != "off" ]; then
    $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  fi
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_utredning_markering_340'")
  g=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_selftest_logg where funktion = 'zeus_selftest_utredning_markering_340' and ok = 6 and totalt = 6")
  g306=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_selftest_logg where funktion = 'zeus_selftest_underlagshinder_306' and ok = 10 and totalt = 10")
  [ "$n" = 1 ] && [ "$g" = 1 ] && [ "$g306" = 1 ] || fel "nattpasset: 340:s svit $n gånger i passet, $g gröna kvitton, 306 $g306 gröna"
  [ "$(sjalvtest "${DB}_natt")" = 111111 ] || fel "nattpasset lämnade något kvar"
  dropdb -- "${DB}_natt"
  echo "340 nattpass: sviten med i katalogen och grön (6/6), 306 grön (10/10)"
else
  echo "340 nattpass: 322 finns inte i kedjans databas; sviten hittas av zeus_natt.catalog() (zeus_selftest_%, inga argument)"
fi

# 11.
$Q -1 -d "$DB" -f "$A340" >/dev/null
[ "$(avtryck "$DB")" = "$FORE" ] || fel "återställningen: $(avtryck "$DB")"
[ "$(repro "$DB" | head -1)" = "svep:fel: zeus_spärr: märkningen [RÅD används bara av rådets uppdrag" ] || fel "efter återställningen faller svepet inte som före 340"
$Q -1 -d "$DB" -f "$A340" >/dev/null 2>&1
[ "$(avtryck "$DB")" = "$FORE" ] || fel "återställningen igen ändrade något"
$Q -d "$DB" -f "$M340" >/dev/null
[ "$(avtryck "$DB")" = "$EFTER" ] && [ "$(sjalvtest "$DB")" = 111111 ] || fel "340 efter återställningen"
echo "340 återställning: före-läget (och felet), igen utan ändring, 340 igen 6/6"
echo "prov 340: ok"
