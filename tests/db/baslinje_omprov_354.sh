#!/bin/sh
# 354: Tobias tidigare ja räcker (Mingle stod still på baslinjen trots ägarens ja). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt (pg_net finns inte).
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet), eftersom selftest.sh-kedjan har 332–350 bara i
# kastbara kopior.
# 1. Basen har källorna från före 354 (md5(prosrc) som i drift 2026-11-24).
# 2. Driftens fel: ett projekt med ägarens verkliga ja (zeus_agarbeslut_svara), ett nekat försök och 337:s ärende i
#    redo_for_omprov står still i tre stoppvaktssvep: ingen ny analys, ingen fråga.
# 3. Stopp innan något ändras: okänd källa i var och en av de ändrade funktionerna, ändrad ACL och en okänd hjälpare.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 5. 354 två gånger: samma avtryck, självtestet 8/8 och 337:s, 332:s och 346:s självtester gröna.
# 6. Det driftlika provet: ett nytt försök en gång på det tidigare jat, ingen ny fråga, nekat försök blir ärende hos
#    Claude med felen, inget tredje försök, en andra ändring av mall eller grind ger inget nytt försök på samma ja,
#    Proceed ges inte; ett projekt utan ja får sin första fråga som förut.
# 7. Mutationer: varje försvagad del fångas av självtestet eller av det driftlika provet.
# Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger före-lägets källor och schema (omprovens logg står kvar som historik) och driftens fel igen,
#    en andra gång ändrar ingenting, och 354 igen ger 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '354 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_oms354_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M354="$REPO/supabase/migrations/354_baslinje_tidigare_ja.sql"
A354="$REPO/supabase/rollback/354_baslinje_tidigare_ja.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "354 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_baslinje_omprov_354()'
P='aaaaaaaa-0354-4000-8000-000000000001'
K='aaaaaaaa-0354-4000-8000-000000000003'
# md5(prosrc) före 354, samma som i drift 2026-11-24 (läst med SELECT).
FORE_K='da9cd8e61a0404d028f9f06113eb591d 116390ea4e2dab19a0fc4cbafb8c9105 88154f0a44b31fbcc5b9cd9a688ce537 25a5bab0da74ed5170f685f847613fc6 1de5daae4ee15a998cc5db687a7e24e7'
EFTER_K='929f0f241eb1a8bb71ec89f63a714041 e58acf6e02eb1ee0756b806c172ceedf 6d2ccbe521a03519eb9cfe5c20660c02 6b312a0e61439674674205b63b9d9475 9af7989f6cae6307e4a852b28b0b2ee4'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce((select md5(prosrc) from pg_proc where oid = to_regprocedure(s)), 'saknas'), ' ' order by o)
  from unnest(array['zeus_projektanalys_ur_uppdrag()', 'zeus_baslinjehinder_arende_337(uuid)', 'zeus_baslinjehinder_svep_270()',
                    'zeus_projektens_lage()', 'zeus_selftest_baslinjehinder_337()']) with ordinality u(s, o)"; }
# De ändrade och de nya funktionerna och de som 354 läser, med källa och rättigheter.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['zeus_projektanalys_ur_uppdrag()', 'zeus_baslinjehinder_arende_337(uuid)', 'zeus_baslinjehinder_svep_270()',
                    'zeus_projektens_lage()', 'zeus_selftest_baslinjehinder_337()',
                    'zeus_gap_agarsteg_354(jsonb)', 'zeus_gap_agarsteg_rattningar_354(jsonb)', 'zeus_baslinje_rattat_arende_354(uuid,uuid,text[])',
                    'zeus_baslinje_omprov_354(uuid)', 'zeus_baslinje_omprov_svep_354()', '$ST',
                    'zeus_baslinjehinder_fraga_270(uuid)', 'zeus_baslinjehinder_signatur_337()', 'zeus_kort_framtid_kontroll_332(jsonb,jsonb)',
                    'zeus_startprofil_332(uuid)', 'zeus_projektanalys_igen(uuid)', 'zeus_projekt_baslinje_godkand(uuid)',
                    'zeus_baslinje_fraga(uuid)', 'zeus_stoppvakt()', 'zeus_arende_oppna(jsonb)']) with ordinality u(s, o)"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
svep() { $Q -At -d "$1" -c "select set_config('request.jwt.claims', '', false)" -c "select zeus_baslinjehinder_svep_270()" >/dev/null; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 354): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/346_validerade_startsteg.sql$' "$TMP/ordning" || fel 'basen saknar 346'
! grep -q '354_' "$TMP/ordning" || fel 'basen har redan 354'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null and to_regclass('zeus_baslinje_omprov_354') is null")" = t \
  || fel 'självtestet eller tabellen finns redan'

# ---------------------------------------------------------------- 2. driftens fel
# Projektet P som Mingle: ägarens verkliga ja på "Baslinjerapport saknas", ett nytt nekat försök (337:s ärende), sedan
# en ändrad grind (345) så att ärendet står i redo_for_omprov. Kontrollprojektet K har ett nekat försök men inget ja.
$Q -d "$DB" >/dev/null <<SQL
select set_config('zeus.moln_dispatch_av', '1', false);
create table pg_temp.fall354(b uuid);
do \$f\$
declare ws uuid; ide uuid; b uuid; x uuid;
begin
  select id into ws from zeus_workspaces where slug = 'projekt';
  foreach x in array array['$P'::uuid, '$K'::uuid] loop
    insert into board_projects(id, name, thesis, status, workspace_id)
    values (x, 'Prov354 ' || x, 'Ingen modelltrafik', 'aktiv', ws);
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer(workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Prov354', '{"problem":"Prov av baslinjen"}', 'import', 'godkand', x) returning id into ide;
    insert into zeus_projektmandat(project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
                                   budget_utskick_sek, mandat, kommentar, kalla)
    values (x, ide, 100, 0, 0, 0, '{}', 'Prov354', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_forstaelse(project_id, kalla) values (x, 'migration');
    insert into zeus_projekt_underlag_ko(project_id, behovs, omgang, begaran) values (x, false, 1, 1);
    insert into agent_tasks(goal, workspace_id, status)
    values ('[TEXTLÄGE] [PROJEKTANALYS ' || x || '] omgång 1 mall 3 Prov354', ws, 'cancelled');
    perform set_config('zeus.forstaelse_fn', '', true);
    b := zeus_baslinjehinder_fraga_270(x);
    if b is null then raise exception '354: första frågan saknas'; end if;
    if x = '$P' then insert into pg_temp.fall354 values (b); end if;
  end loop;
end \$f\$;
grant select on pg_temp.fall354 to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid, text, text) to authenticator;
begin;
set local session authorization authenticator;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
select zeus_agarbeslut_svara(b, 'ja', null) from pg_temp.fall354;
commit;
revoke execute on function zeus_agarbeslut_svara(uuid, text, text) from authenticator;
select set_config('request.jwt.claims', '', false);
do \$f\$
declare ws uuid; t uuid;
begin
  select id into ws from zeus_workspaces where slug = 'projekt';
  perform set_config('zeus.forstaelse_fn', '1', true);
  update zeus_projekt_underlag_ko set behovs = false, omgang = 2, pagaende_omgang = null where project_id = '$P';
  insert into agent_tasks(goal, workspace_id)
  values ('[TEXTLÄGE] [PROJEKTANALYS $P] omgång 2 mall 4 [KORT_STARTUNDERLAG_332] Prov354', ws) returning id into t;
  perform set_config('zeus.forstaelse_fn', '', true);
  update agent_tasks set status = 'completed', result = 'Ingen rapport, verklig grind skall neka.', completed_at = clock_timestamp()
   where id = t;
end \$f\$;
SQL
svep "$DB"
# 345 ändrade grinden efter försöket: ärendet blir redo_for_omprov.
$Q -d "$DB" -c "update zeus_baslinjehinder_arenden_337 set kallsignatur = md5('före 345') where project_id = '$P'" >/dev/null
svep "$DB"
stilla() { $Q -At -d "$1" -c "select (select h.status || '|' || h.ansvarig from zeus_baslinjehinder_arenden_337 h where h.project_id = '$P')
  || '|' || (select behovs || '/' || begaran from zeus_projekt_underlag_ko where project_id = '$P')
  || '|' || (select count(*) from zeus_agarbeslut where project_id = '$P' and status = 'vantar')
  || '|' || (select count(*) from zeus_agarbeslut where project_id = '$P' and bunt like 'baslinjehinder270:%')
  || '|' || (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS $P]%' and status not in ('completed', 'failed', 'cancelled'))"; }
for i in 1 2 3; do svep "$DB"; done
test "$(stilla "$DB")" = 'redo_for_omprov|codex|false/2|0|1|0' || fel "driftens fel återskapades inte: $(stilla "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_agarbeslut where project_id = '$K' and status = 'vantar' and bunt like 'baslinjehinder270:%'")" = 1 \
  || fel 'kontrollprojektet har inte sin första fråga'
kopia "$DB" "${DB}_fore"
schema "${DB}_fore" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")
echo "354 OK: driftens fel återskapat (ägarens ja, nekat försök, ärendet redo_for_omprov hos Codex; tre svep: ingen analys, ingen fråga: $(stilla "$DB"))"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M354"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "354 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "354 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_ur_uppdrag()'::regprocedure), 'det korta startunderlaget underkändes', 'underkänt'); end \$m\$;" \
  'zeus_spärr: 354: okänd källa för public.zeus_projektanalys_ur_uppdrag()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_baslinjehinder_arende_337(uuid)'::regprocedure), 'P0001', 'P0002'); end \$m\$;" \
  'zeus_spärr: 354: okänd källa för public.zeus_baslinjehinder_arende_337(uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_baslinjehinder_svep_270()'::regprocedure), 'kunde inte säkerställas', 'föll'); end \$m\$;" \
  'zeus_spärr: 354: okänd källa för public.zeus_baslinjehinder_svep_270()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projektens_lage()'::regprocedure), 'Tekniskt ärende hos Codex', 'Tekniskt ärende'); end \$m\$;" \
  'zeus_spärr: 354: okänd källa för public.zeus_projektens_lage()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_baslinjehinder_fraga_270(uuid)'::regprocedure), 'Baslinjerapport saknas', 'Rapport saknas'); end \$m\$;" \
  'zeus_spärr: 354: okänd källa för public.zeus_baslinjehinder_fraga_270(uuid)'
stopp "grant execute on function zeus_baslinjehinder_arende_337(uuid) to service_role;" \
  'zeus_spärr: 354: oväntad ägare, ACL, security eller search_path för public.zeus_baslinjehinder_arende_337(uuid)'
stopp "create function zeus_baslinje_omprov_354(uuid) returns text language sql as \$f\$ select 'x' \$f\$;" \
  'zeus_spärr: 354: okänd källa för public.zeus_baslinje_omprov_354(uuid)'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '354 OK: stopp vid okänd källa i de ändrade och lästa funktionerna, ändrad ACL och en okänd hjälpare, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M354"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR354:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR354:\(.*\)/\1/p' || true)
test "$t" = " 8/8 8/8" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
test "$(stilla "$DB")" = 'redo_for_omprov|codex|false/2|0|1|0' || fel 'torrkörningen ändrade driftläget'
echo "354 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 354 två gånger
$Q -1 -d "$DB" -f "$M354" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '354 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 354: $(kallor "$DB")"
# Installationen beställer inget: nästa stoppvaktssvep gör det.
test "$(stilla "$DB")" = 'redo_for_omprov|claude|false/2|0|1|0' || fel "installationen ändrade mer än ansvaret: $(stilla "$DB")"
$Q -1 -d "$DB" -f "$M354" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '354 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | sed -n '12,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '12,$p')" || fel 'en annan befintlig funktion ändrades'
for i in 1 2 3 4 5; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
for i in 6 7 8 9 10 11; do
  printf '%s\n' "$EFTER" | sed -n "${i}p" | grep -q '|{postgres=X/postgres}|postgres|' || fel "ny funktion med fel rättigheter: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 354: $r $($Q -At -d "$DB" -c "select string_agg(test || ': ' || coalesce(detalj, ''), ' | ') from $ST where not ok")"
for s in 'zeus_selftest_baslinjehinder_337:4/4' 'zeus_selftest_k2_345:1/1' 'zeus_selftest_k2_346:1/1' 'zeus_selftest_kort_startunderlag_332:53/53'; do
  test "$(svit "$DB" "${s%%:*}")" = "${s#*:}" || fel "${s%%:*} efter 354: $(svit "$DB" "${s%%:*}")"
done
echo "354 OK: 354 två gånger (samma avtryck, bara de fem ändrade funktionerna, samma rättigheter, nya hjälpare utan API-rättigheter), självtestet 8/8, 337:s, 345:s, 346:s och 332:s gröna"

# ---------------------------------------------------------------- 6. det driftlika provet
# Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>".
REPRO=7
repro() {
  svep "$1"
  $Q -At -d "$1" <<SQL 2>&1 | grep '^repro ' || true
select 'repro forsok ' || case when (select behovs and begaran = 3 from zeus_projekt_underlag_ko where project_id = '$P')
   and (select count(*) from zeus_baslinje_omprov_354 where project_id = '$P' and status = 'bestalld') = 1
   and exists (select 1 from zeus_arende where project_id = '$P' and kalla = 'baslinjehinder' and status = 'pagar' and ansvarig = 'claude')
   and not exists (select 1 from zeus_agarbeslut where project_id = '$P' and status = 'vantar')
   and (select count(*) from zeus_agarbeslut where project_id = '$P' and bunt like 'baslinjehinder270:%') = 1
  then 'ok' else 'FEL ' || coalesce((select behovs || '/' || begaran from zeus_projekt_underlag_ko where project_id = '$P'), '?') end;
SQL
  svep "$1"
  $Q -At -d "$1" <<SQL 2>&1 | grep '^repro ' || true
select 'repro en_gang ' || case when (select begaran = 3 from zeus_projekt_underlag_ko where project_id = '$P')
   and (select count(*) from zeus_baslinje_omprov_354 where project_id = '$P') = 1 then 'ok' else 'FEL' end;
select 'repro kontroll ' || case when (select count(*) from zeus_agarbeslut where project_id = '$K' and status = 'vantar'
   and bunt like 'baslinjehinder270:%') = 1 and not exists (select 1 from zeus_baslinje_omprov_354 where project_id = '$K')
   and (select not behovs and begaran = 1 from zeus_projekt_underlag_ko where project_id = '$K') then 'ok' else 'FEL' end;
-- Underlaget läses och det nya försöket nekas av den verkliga grinden.
do \$f\$
declare ws uuid; t uuid;
begin
  select id into ws from zeus_workspaces where slug = 'projekt';
  perform set_config('zeus.forstaelse_fn', '1', true);
  update zeus_projekt_underlag_ko set behovs = false, omgang = 3, pagaende_omgang = null where project_id = '$P';
  insert into agent_tasks(goal, workspace_id)
  values ('[TEXTLÄGE] [PROJEKTANALYS $P] omgång 3 mall 5 [KORT_STARTUNDERLAG_332] Prov354', ws) returning id into t;
  perform set_config('zeus.forstaelse_fn', '', true);
  update agent_tasks set status = 'completed', result = 'Ingen rapport, verklig grind skall neka.', completed_at = clock_timestamp()
   where id = t;
end \$f\$;
SQL
  svep "$1"
  $Q -At -d "$1" <<SQL 2>&1 | grep '^repro ' || true
select 'repro nekad ' || case when exists (select 1 from zeus_baslinje_omprov_354 where project_id = '$P' and status = 'nekad')
   and exists (select 1 from zeus_baslinjehinder_arenden_337 h join agent_tasks t on t.id = h.task_id
               where h.project_id = '$P' and h.status = 'oppen' and h.ansvarig = 'claude' and t.goal like '% omgång 3 mall 5 %')
   and exists (select 1 from zeus_arende where project_id = '$P' and kalla = 'baslinjehinder' and status in ('oppen', 'pagar')
               and ansvarig = 'claude' and beskrivning like 'Fel: zeus_spärr: %')
   and exists (select 1 from jsonb_array_elements(zeus_projektens_lage()) l where l->>'project_id' = '$P'
               and l->>'lage' = 'blockerad' and l->>'nasta_steg' = 'Tekniskt ärende hos Claude')
  then 'ok' else 'FEL ' || coalesce((select string_agg(status, ',') from zeus_baslinje_omprov_354 where project_id = '$P'), '?') end;
SQL
  svep "$1"; svep "$1"
  $Q -At -d "$1" <<SQL 2>&1 | grep '^repro ' || true
select 'repro inget_tredje ' || case when (select not behovs and begaran = 3 from zeus_projekt_underlag_ko where project_id = '$P')
   and not exists (select 1 from zeus_agarbeslut where project_id = '$P' and status = 'vantar')
   and (select count(*) from zeus_baslinje_omprov_354 where project_id = '$P') = 1 then 'ok' else 'FEL' end;
-- En andra ändring av mall eller grind (ny signatur) ger inget nytt försök på samma ja.
update zeus_baslinjehinder_arenden_337 set kallsignatur = md5('före nästa grind') where project_id = '$P';
SQL
  svep "$1"; svep "$1"
  $Q -At -d "$1" <<SQL 2>&1 | grep '^repro ' || true
select 'repro samma_ja ' || case when (select status from zeus_baslinjehinder_arenden_337 where project_id = '$P') = 'redo_for_omprov'
   and (select not behovs and begaran = 3 from zeus_projekt_underlag_ko where project_id = '$P')
   and (select count(*) from zeus_baslinje_omprov_354 where project_id = '$P') = 1
   and not exists (select 1 from zeus_agarbeslut where project_id = '$P' and status = 'vantar')
   -- Svepet frågar efter jat; loggens nyckel (projekt, ja) är bara en sista spärr och får inte behövas.
   and not exists (select 1 from agent_events where event_type = 'baslinje_omprov_354_fel')
   and not exists (select 1 from zeus_arende where project_id = '$P' and kalla = 'baslinje_omprov') then 'ok'
  else 'FEL ' || coalesce((select behovs || '/' || begaran from zeus_projekt_underlag_ko where project_id = '$P'), '?') end;
select 'repro proceed ' || case when not zeus_projekt_baslinje_godkand('$P')
   and not exists (select 1 from zeus_malprofil where project_id = '$P') then 'ok' else 'FEL' end;
SQL
}
kopia "$DB" "${DB}_repro"
ut=$(repro "${DB}_repro")
slang "${DB}_repro"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "det driftlika provet: $ut"
test "$(avtryck "$DB")" = "$EFTER" || fel 'det driftlika provet lämnade något kvar i mallen'
echo "354 OK: det driftlika provet $n/$REPRO (ett nytt försök en gång på det tidigare jat, ingen ny fråga; nekat försök blir ärende hos Claude med felen och syns i projektläget; inget tredje försök, inte heller efter en andra ändring av mall eller grind; Proceed ges inte; projektet utan ja får sin första fråga som förut)"

# ---------------------------------------------------------------- 7. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd (eller 'repro'), $5 namn. Allt rullas tillbaka.
mutera() {
  if [ "$4" = repro ]; then
    kopia "$DB" "${DB}_mut"
    $Q -d "${DB}_mut" -c "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('$1')); n text;
        begin n := replace(d, \$a\$$2\$a\$, \$b\$$3\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" >/dev/null \
      || fel "mutationen $5 gick inte att köra"
    ut=$(repro "${DB}_mut")
    slang "${DB}_mut"
    n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
    [ "$n" != "$REPRO" ] || fel "mutationen $5 fångades inte av det driftlika provet"
    echo "354 OK: mutationen $5 fångas av det driftlika provet ($(printf '%s\n' "$ut" | grep -v ' ok$' | head -1 | cut -c1-120))"
    return
  fi
  ut=$($Q -At -d "$DB" -c begin \
    -c "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('$1')); n text;
        begin n := replace(d, \$a\$$2\$a\$, \$b\$$3\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "354 OK: mutationen $5 fångas ($ut)"
}
mutera 'zeus_gap_agarsteg_354(jsonb)' "when jsonb_typeof(s) = 'object' and s->>'typ' = 'agare' and" "when jsonb_typeof(s) = 'object' and" 1 'rättning också av byggsteg'
mutera 'zeus_gap_agarsteg_354(jsonb)' "and jsonb_array_length(s->'vantar_pa') > 0" "and true" 1 'rättning utan ägarberoende i vantar_pa'
mutera 'zeus_projektanalys_ur_uppdrag()' "j := jsonb_set(j, '{gap}', zeus_gap_agarsteg_354(j->'gap'));" "null;" 2 'grinden utan rättningen'
mutera 'zeus_projektanalys_ur_uppdrag()' "perform zeus_baslinje_rattat_arende_354(p, new.id, v_rattat);" "null;" 2 'rättning utan ärende'
mutera 'zeus_baslinjehinder_arende_337(uuid)' "'signatur','baslinjehinder337:'||p,'ansvarig','claude'" "'signatur','baslinjehinder337:'||p,'ansvarig','codex'" 4 'ärendet hos Codex'
mutera 'zeus_baslinjehinder_arende_337(uuid)' "then e.data->'orsaker' else" "then jsonb_build_array(e.data->'orsaker'->0) else" 6 'bara första felet'
mutera 'zeus_baslinje_omprov_354(uuid)' "if h.project_id is null or h.status <> 'redo_for_omprov' then return null; end if;" "if h.project_id is null then return null; end if;" 4 'omprov utan ändrad mall eller grind'
mutera 'zeus_baslinje_omprov_354(uuid)' "update zeus_projekt_underlag_ko set behovs = true, orsak = 'agaren', begaran = begaran + 1" "update zeus_projekt_underlag_ko set orsak = 'agaren'" 5 'omprov utan beställning'
mutera 'zeus_baslinje_omprov_354(uuid)' "interval '12 hours'" "interval '100 hours'" 7 'fastnat först efter 100 timmar'
mutera 'zeus_baslinje_omprov_354(uuid)' "if o.status = 'bestalld' and o.bestalld_at" "if false and o.bestalld_at" 7 'tystnad när försöket inte körs'
mutera 'zeus_baslinjehinder_svep_270()' 'perform zeus_baslinje_omprov_svep_354();' 'null;' repro 'svepet utan omprovet'
mutera 'zeus_baslinje_omprov_svep_354()' "select project_id from zeus_baslinjehinder_arenden_337 where status = 'redo_for_omprov'" "select project_id from zeus_baslinjehinder_arenden_337 where false" repro 'omprovssvepet utan redo_for_omprov'
mutera 'zeus_baslinje_omprov_354(uuid)' "where r.project_id = p and r.agarsvar_id = b.id) then" "where false) then" repro 'nytt försök på samma ja efter en andra ändring av mall eller grind'
mutera 'zeus_projektens_lage()' "v_nasta := 'Tekniskt ärende hos Claude';" "v_nasta := 'Tekniskt ärende hos Codex';" repro 'projektläget säger Codex'

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_baslinje_omprov_354' and r.status = 'passed' and r.ok = 8 and r.totalt = 8")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 354:s svit är inte med och grön ($n)"
  echo '354 OK: nattpasset har sviten med och grön (8/8)'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A354" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$(printf '%s\n' "$FORE")" || fel "återställningen gav inte före-läget: $(avtryck "$DB" | head -5)"
test "$($Q -At -d "$DB" -c "select to_regclass('zeus_baslinje_omprov_354') is not null")" = t || fel 'omprovens logg ska stå kvar'
kopia "$DB" "${DB}_utan"
$Q -d "${DB}_utan" -c "drop table zeus_baslinje_omprov_354" >/dev/null
schema "${DB}_utan" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
slang "${DB}_utan"
test "$(stilla "$DB")" = 'redo_for_omprov|codex|false/2|0|1|0' || fel "efter återställningen: $(stilla "$DB")"
for i in 1 2; do svep "$DB"; done
test "$(stilla "$DB")" = 'redo_for_omprov|codex|false/2|0|1|0' || fel "driftens fel efter återställningen: $(stilla "$DB")"
$Q -1 -d "$DB" -f "$A354" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M354" >/dev/null 2>&1 || fel '354 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '354 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 11111111 || fel "354 efter återställningen: $r"
echo '354 OK: återställningen ger före-lägets källor och schema (omprovens logg kvar som historik) och driftens fel igen, en andra gång ändrar ingenting, 354 igen ger 8/8'
echo 'prov 354: ok'
