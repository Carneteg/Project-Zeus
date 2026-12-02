#!/bin/sh
# 367: en stoppad del planeras om (Tobias 2026-11-26: "återigen fastnar zeus", "Ersätt v5, Zeus planerar om
# (Rekommenderas)"). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 367).
# 1. Basen har källorna från före 367 (md5(pg_get_functiondef) i en PG16-kedja).
# 2. Driftens läge, lagt FÖRE installationen i en egen kopia: Polymorphic-läget (plan v5 godkänd, del 1 underkänd tre
#    gånger, en utredning (251), ett fjärde avfärdat försök som står stoppat, 339:s öppna hinderärende hos claude,
#    baslinjen godkänd) och andra projekt med egna stopp och frågor (en väntande 339-fråga, ägarens nej, ett ärende av
#    typen agarens_ja, ett pausat projekt, ett projekt som bygger), med bygge.planera_auto på och molnet på som i drift.
#    Före 367: stoppvakten två gånger ger inget planeringsuppdrag, ingen fråga och ett orört ärende, och pulsen säger
#    "Nästa del har ingen byggorder än.".
# 3. Stopp innan något ändras: okänd källa i var och en av de ersatta funktionerna och i 339:s hantering, en annan ägare,
#    en okänd ny funktion och en saknad funktion.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 5. 367 två gånger: samma avtryck, bara de sju ersatta ändrade, samma rättigheter, självtestet 8/8 i direkt SQL och i
#    ägarens session (request.jwt.claims satt), och ingen ny röd svit bland alla självtester.
# 6. Det driftlika provet: 367 installeras i kopian med driftens läge (efterkontrollen kör självtestet mot läget: 8/8).
#    Stoppvakten en gång: exakt ett planeringsuppdrag för Polymorphic med det som stoppade delen i målet, ärendet
#    uppdaterat, ingen fråga, ingen ny byggorder; en andra gång: inget nytt. De andra projekten är i exakt samma läge
#    som efter samma två körningar utan 367. Sedan förslaget (plan v6) till ägaren, ägarens ja på frågan (befintlig
#    logik ersätter v5) och ärendet stängt; ett tekniskt fel när uppdraget läggs blir ett ärende en gång.
# 7. Mutationer: varje försvagad eller borttagen del fångas av självtestet, också de som bara syns med driftens
#    inställningar.
# 8. Nattpasset (322) med alla sviter före och efter 367: sviten är med och grön, och ingen svit är ny röd.
# 9. Återställningen: en okänd källa stoppar den; sedan exakt före-lägets schema och källor; en andra gång ändrar
#    ingenting; öppna ärenden får typen från före 367; 367 igen ger 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '367 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_omp367_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M367="$REPO/supabase/migrations/367_stoppad_omplanering.sql"
A367="$REPO/supabase/rollback/367_stoppad_omplanering.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "367 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_stoppad_omplanering_367()'
AGARE='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
ERSATTA="zeus_nasta_plan_hinder(uuid) zeus_stopp_svep_339() zeus_projektens_lage() zeus_projekt_puls() zeus_selftest_rokprov_343() zeus_selftest_platstak_355() zeus_selftest_projekt_lage_308()"
FORE_K='fd2e44124654014171ddd6420d9bba91 6f7bec62551176b420f297e705cddefd 333cf82bb0f8f549c94e85c1e2d10f8e 2ac8f704cbe721bd93d85a3a86bfd267 ce5da0b530cbc392f9ceb99823399b22 c0a0a679ad7c2741b37df3f9d86e5741 1c476493d13fa93263fcea33fed70c90 f644178f27f9365aff9aa990f8c84773'
EFTER_K='3d187ee74c1fbe2d0ff2c0ddff64fbd4 a51329f2bcb1bb39077c0ccdb8eeb012 d79a4ad3f8b41ad16434ff3592b1ce26 99a20fba73a2c61ecebab83da24ca98e ed8133d894351b40f7158d5901c34c6f 41f8b58657f591bfeaa51bc21a1c08d0 13ded3d819fa3c46625731fa40478d79 f644178f27f9365aff9aa990f8c84773'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(string_to_array('$ERSATTA zeus_stopp_hantera_339(uuid,boolean)', ' ')) with ordinality u(s, o)"; }
# De ersatta och de nya funktionerna, med källa och rättigheter, sedan de som 367 anropar eller bygger på.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(string_to_array('$ERSATTA', ' ') || array[
                    'zeus_stopp_rensa_367(text,integer)', 'zeus_stopp_omplanerbar_367(uuid)', 'zeus_stopp_omplanera_ordrar_367(uuid)', 'zeus_stopp_omplaneringsnot_367(uuid)',
                    'zeus_stopp_arende_367(uuid,text,text,text,jsonb)', 'zeus_stopp_omplanera_367(uuid)', 'zeus_stopp_omplanera_svep_367()',
                    'zeus_stopp_lage_367(uuid)', '$ST',
                    'zeus_stopp_hantera_339(uuid,boolean)', 'zeus_nasta_plan_lagg(uuid,text)', 'zeus_byggplan_planeringsmal(uuid)',
                    'zeus_stopp_forsok_hinder_339(uuid)', 'zeus_stopp_ja_hinder_339(uuid)', 'zeus_stopp_fraga_339(uuid,text)',
                    'zeus_stopp_arende_339(uuid,text,text)', 'zeus_stopp_svar_339()', 'zeus_stoppvakt()', 'zeus_byggplan_planera()',
                    'zeus_byggplan_godkann_intern(uuid,text)', 'zeus_byggplan_ur_uppdrag()', 'zeus_byggplan_lage(uuid)'])
  with ordinality u(s, o)"; }
installningar() { $Q -At -d "$1" -c "select md5(string_agg(nyckel || '=' || varde::text || '=' || standard::text, '|' order by nyckel)) from zeus_installningar"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
roda_text() { $Q -At -d "$1" -c "select string_agg(test || ': ' || detalj, ' | ') from $ST where not ok"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# Hela självtestkatalogen (utom 367:s eget): röda före och efter jämförs.
roda() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_stoppad_omplanering_367' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
rad() { printf '%s\n' "$1" | grep "^$2|" | tail -1; }

# Driftens läge. Polymorphic-läget och fem andra projekt med egna stopp och frågor; inställningarna som i drift.
fixtur_lage() { $Q -At -d "$1" <<'SQL'
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');
update agent_workers set enabled = (name = 'zeus-cloud');
-- Ett projekt med mandat, en godkänd plan v5 (v4 ersatt) och del 1 med p_underkanda underkända försök och sedan ett
-- stoppat (p_stoppad) eller planerat. p_utredd: 251:s utredning är gjord, så Zeus har inget eget försök kvar.
create function pg_temp.prov367(p_namn text, p_underkanda int, p_stoppad boolean, p_utredd boolean) returns uuid language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Skelett med CI","mal":"Driftprov 367: minsta sida med CI.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"},
                   {"nr":2,"titel":"Del två","mal":"Driftprov 367: del två.","klart_nar":["a"],"sokvagar":["tva/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, next_action)
  values (p_namn, 'Driftprov 367.', 'aktiv', 'Validering', 'Driftprov 367.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"problem": "Driftprov 367."}'::jsonb, 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
                                  budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Driftprov 367.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, created_at, beslutad_at)
  values (pid, 4, delar, 20, repeat('b', 64), 'ersatt', 'Driftprov 367: plan v4.', now() - interval '40 days', now() - interval '30 days');
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, created_at, beslutad_at)
  values (pid, 5, delar, 20, repeat('c', 64), 'godkand', 'Driftprov 367: plan v5.', now() - interval '31 days', now() - interval '30 days')
  returning id into plan;
  for k in 0..p_underkanda loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall, klass,
                                bygg_leverantor, bygg_modell, created_at, uppdaterad_at)
    values (plan, pid, 1, k, f, 'Skelett med CI', 'Driftprov 367: minsta sida med CI.', array['CI är grön'], array['ett/a'], 10,
            case when k < p_underkanda then 'underkand' when p_stoppad then 'stoppad' else 'planerad' end,
            case when k < p_underkanda then 'Underkänd: CI är röd i projektets repo (driftprov367-rod-ci).'
                 when p_stoppad then 'Ägaren avfärdade orderns uppdrag (driftprov367-avfardat).' end,
            'koda-liten', case when k < p_underkanda then 'anthropic' else 'openai' end,
            case when k < p_underkanda then 'claude-sonnet-5-5' else 'gpt-6-luna' end,
            now() - interval '19 days', now() - interval '19 days')
    returning id into f;
  end loop;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  if p_utredd then
    insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis, skapad_at)
    values ('nasta_atgard', pid, 'utredning:' || f, 'stopp', 'utredningsorder med en annan leverantör',
            'Driftprov 367: samma fel i CI oavsett modell (driftprov367-utredning).',
            jsonb_build_object('typ', 'order', 'order', f, 'plan', plan, 'del_nr', 1, 'klass', 'A'), now() - interval '10 days');
  end if;
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Driftprov 367: uppställningen.'
   where project_id = pid and status = 'vantar';
  perform zeus_arende_uppdatera(a.id, 'lost', 'Driftprov 367: uppställningen.') from zeus_arende a where a.project_id = pid and a.status in ('oppen', 'pagar');
  return f;
end $f$;
-- Polymorphic-läget: 339:s hinderärende från 20/11, då ett ja inte gick att verkställa.
select set_config('prov.o', pg_temp.prov367('Polymorphic 367', 3, true, true)::text, false);
select zeus_stopp_arende_339(current_setting('prov.o')::uuid, 'hinder',
  'Därför inget nytt försök: Zeus har redan utrett delen med en annan leverantör (251: 1 utredning, högst 1 per del enligt bygge.utredning_max).'
  || E'\n' || 'Därför ingen fråga till ägaren: ett ja kan inte verkställas i dag. Projektets baslinje är inte godkänd (237/332).');
update zeus_arende set skapad_at = now() - interval '6 days', uppdaterad_at = now() - interval '6 days', senast_sedd_at = now() - interval '6 days'
 where order_id = current_setting('prov.o')::uuid;
-- Andra projekt: en väntande 339-fråga, ägarens nej, ett ärende av typen agarens_ja, ett pausat projekt, ett som bygger.
select zeus_stopp_fraga_339(pg_temp.prov367('Annat 367 fråga', 3, true, true), 'Driftprov 367: Zeus har redan utrett delen.');
select set_config('prov.nej', zeus_stopp_fraga_339(pg_temp.prov367('Annat 367 nej', 3, true, true), 'Driftprov 367: Zeus har redan utrett delen.')::text, false);
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
update zeus_agarbeslut set status = 'nej', besvarad_at = now() where id = current_setting('prov.nej')::uuid;
select set_config('request.jwt.claims', '', false);
select zeus_stopp_arende_339(pg_temp.prov367('Annat 367 agarja', 3, true, true), 'agarens_ja', 'Driftprov 367: ägarens ja på en äldre fråga.');
select pg_temp.prov367('Annat 367 pausat', 3, true, true);
update board_projects set phase = 'Pausat' where name = 'Annat 367 pausat';
select pg_temp.prov367('Annat 367 bygger', 0, false, false);
-- Öppna ärenden från andra vakter, som i drift.
select count(zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', k, 'signatur', 'driftprov367:' || k || ':' || g, 'ansvarig', a,
         'rubrik', 'Driftprov 367', 'beskrivning', 'Driftprov 367: ett öppet ärende som i drift.')))
  from (values ('halsa', 'claude'), ('merge_vakt', 'claude'), ('stoppvakt', 'zeus')) v(k, a), generate_series(1, 2) g;
select 'lage|' || (select count(*) from board_projects where name like 'Polymorphic 367' or name like 'Annat 367%')
       || '|' || coalesce(zeus_stopp_forsok_hinder_339(current_setting('prov.o')::uuid), 'null')
       || '|' || coalesce(zeus_stopp_ja_hinder_339((select id from board_projects where name = 'Polymorphic 367')), 'null')
       || '|' || coalesce(zeus_nasta_plan_hinder((select id from board_projects where name = 'Polymorphic 367')), 'null')
       || '|' || (select string_agg(a.status || '/' || a.ansvarig || '/' || (a.underlag ->> 'typ'), ',') from zeus_arende a where a.order_id = current_setting('prov.o')::uuid)
       || '|' || (select string_agg(nyckel || '=' || (varde #>> '{}'), ',' order by nyckel) from zeus_installningar
                   where nyckel in ('bygge.planera_auto', 'bygge.utredning_max', 'exekverare.molnet', 'nodstopp'));
SQL
}
# Polymorphics läge: planeringsuppdrag, frågor, ärendet, ordrar och planer.
poly() { $Q -At -d "$1" <<'SQL'
select 'poly|' || (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || b.id || ']%')
       || '|' || (select count(*) from zeus_agarbeslut q where q.project_id = b.id and q.status = 'vantar')
       || '|' || (select string_agg(a.status || '/' || a.ansvarig || '/' || (a.underlag ->> 'typ') || '/' || coalesce(a.underlag -> 'omplanering_367' ->> 'fas', '-') || '/' || a.antal, ',')
                    from zeus_arende a where a.project_id = b.id and a.kalla = 'stoppad_del')
       || '|' || (select string_agg(o.status, ',' order by o.del_nr, o.forsok) from zeus_byggorder o where o.project_id = b.id)
       || '|' || (select string_agg('v' || p.version || '=' || p.status, ',' order by p.version) from zeus_byggplaner p where p.project_id = b.id)
  from board_projects b where b.name = 'Polymorphic 367';
SQL
}
# De andra projektens läge, utan id och tider: frågor, ärenden, ordrar, planer och planeringsuppdrag.
andra() { $Q -At -d "$1" <<'SQL'
select md5(coalesce(string_agg(x, chr(10) order by x), '')) from (
  select 'fraga|' || b.name || '|' || q.status || '|' || q.rubrik || '|' || coalesce(q.svar, '') || '|' || coalesce(q.bunt, '') as x
    from zeus_agarbeslut q join board_projects b on b.id = q.project_id where b.name like 'Annat 367%'
  union all
  select 'arende|' || b.name || '|' || a.kalla || '|' || a.status || '|' || a.ansvarig || '|' || a.antal || '|' || a.nasta_atgard || '|' || a.underlag::text
    from zeus_arende a join board_projects b on b.id = a.project_id where b.name like 'Annat 367%'
  union all
  select 'order|' || b.name || '|' || o.del_nr || '|' || o.forsok || '|' || o.status || '|' || coalesce(o.utfall, '')
    from zeus_byggorder o join board_projects b on b.id = o.project_id where b.name like 'Annat 367%'
  union all
  select 'plan|' || b.name || '|' || p.version || '|' || p.status
    from zeus_byggplaner p join board_projects b on b.id = p.project_id where b.name like 'Annat 367%'
  union all
  select 'uppdrag|' || b.name || '|' || t.status || '|' || left(t.goal, 80)
    from agent_tasks t join board_projects b on t.goal like '[TEXTLÄGE] [BYGGPLAN ' || b.id || ']%' or t.projekt_id = b.id where b.name like 'Annat 367%'
  union all
  select 'handelse|' || e.event_type || '|' || count(*) from agent_events e where e.event_type like 'stopp339\_%' group by e.event_type) y;
SQL
}

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 367): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/356_plan_omforsok.sql$' "$TMP/ordning" || fel 'basen saknar 356'
grep -q '^supabase/migrations/339_stopp_aldrig_tyst.sql$' "$TMP/ordning" || fel 'basen saknar 339'
! grep -q '367_' "$TMP/ordning" || fel 'basen har redan 367'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
# 367 kräver 363 (kritisk planering). Står 363 (och 365) inte i repot än tas filerna ur ZEUS_367_FORE (sökvägar i ordning).
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_kritisk_planering_363()') is null")" = t ]; then
  for f in ${ZEUS_367_FORE:-}; do
    mig "$DB" "$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f (ZEUS_367_FORE) gick inte att köra i basen"; }
  done
fi
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure))")" = c6cdb782b7b3cb1fb257071a4a6baeed \
  || fel 'basen saknar 363 (zeus_byggplan_planeringsmal har inte 363:s källa): 367 kräver 363; sätt ZEUS_367_FORE till 363:s fil tills den finns på main'
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte de från före 367: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname like 'zeus\_%\_367'")" = 0 \
  || fel 'en 367-funktion finns redan'
echo "367 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 367"

# ---------------------------------------------------------------- 2. driftens läge före 367
FORE=$(avtryck "$DB")
FORE_I=$(installningar "$DB")
schema "$DB" >"$TMP/fore.sql"
R0=$(roda "$DB")
LAGE="${DB}_lage"
kopia "$DB" "$LAGE"
r=$(fixtur_lage "$LAGE")
test "$(rad "$r" lage)" = 'lage|6|Zeus har redan utrett delen med en annan leverantör (251: 1 utredning, högst 1 per del enligt bygge.utredning_max).|null|vantar: en plan väntar på ja eller byggs|oppen/claude/hinder|bygge.planera_auto=true,bygge.utredning_max=1,exekverare.molnet=true,nodstopp=false' \
  || fel "driftens läge byggdes inte: $(rad "$r" lage)"
P0=$(poly "$LAGE")
test "$P0" = 'poly|0|0|oppen/claude/hinder/-/1|underkand,underkand,underkand,stoppad|v4=ersatt,v5=godkand' || fel "Polymorphic-läget: $P0"
kopia "$LAGE" "${DB}_fore"
$Q -d "${DB}_fore" -c "select zeus_stoppvakt()" -c "select zeus_stoppvakt()" -c "select zeus_stopp_svep_339()" >/dev/null
test "$(poly "${DB}_fore")" = "$P0" || fel "före 367 ändrade stoppvakten Polymorphic-läget: $(poly "${DB}_fore")"
test "$($Q -At -d "${DB}_fore" -c "select count(*) from zeus_arende a join board_projects b on b.id = a.project_id where b.name = 'Polymorphic 367' and a.kalla = 'stoppad_del' and a.uppdaterad_at > now() - interval '1 day'")" = 0 \
  || fel 'före 367 rördes hinderärendet'
p=$($Q -At -d "${DB}_fore" -c "select set_config('request.jwt.claims', '$AGARE', false)" -c "select (x ->> 'lage') || '|' || (x ->> 'orsak') from jsonb_array_elements(zeus_projekt_puls()) x where x ->> 'projekt' = 'Polymorphic 367'" | tail -1)
test "$p" = 'star_still|Nästa del har ingen byggorder än.' || fel "pulsen före 367: $p"
A_FORE=$(andra "${DB}_fore")
slang "${DB}_fore"
echo "367 OK: före 367 står Polymorphic-läget still: stoppvakten två gånger och svepet en gång till ger inget planeringsuppdrag och ingen fråga, ärendet är orört och pulsen säger 'Nästa del har ingen byggorder än.'; röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M367"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "367 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "367 stoppade av annat skäl än '$2': $ut" ;; esac
}
ers() { printf "do \$m\$ begin execute replace(pg_get_functiondef('%s'::regprocedure), %s, %s); end \$m\$;" "$1" "$2" "$3"; }
stopp "$(ers 'zeus_nasta_plan_hinder(uuid)' "'vantar: nödstoppet är på'" "'vantar: nödstoppet är på.'")" 'zeus_spärr: 367: okänd källa för public.zeus_nasta_plan_hinder(uuid)'
stopp "$(ers 'zeus_stopp_svep_339()' "'limit 20'" "'limit 21'")" 'zeus_spärr: 367: okänd källa för public.zeus_stopp_svep_339()'
stopp "$(ers 'zeus_projektens_lage()' "'Projektet är pausat'" "'Projektet är pausat.'")" 'zeus_spärr: 367: okänd källa för public.zeus_projektens_lage()'
stopp "$(ers 'zeus_projekt_puls()' "'Ingen byggplan'" "'Ingen plan'")" 'zeus_spärr: 367: okänd källa för public.zeus_projekt_puls()'
stopp "$(ers 'zeus_selftest_rokprov_343()' "'Nattens rökprov'" "'Nattens prov'")" 'zeus_spärr: 367: okänd källa för public.zeus_selftest_rokprov_343()'
stopp "$(ers 'zeus_selftest_platstak_355()' "'fore_inst'" "'fore_i'")" 'zeus_spärr: 367: okänd källa för public.zeus_selftest_platstak_355()'
stopp "$(ers 'zeus_selftest_projekt_lage_308()' "'stoppad del gav '" "'en stoppad del gav '")" 'zeus_spärr: 367: okänd källa för public.zeus_selftest_projekt_lage_308()'
stopp "$(ers 'zeus_stopp_hantera_339(uuid,boolean)' "'redan hanterat'" "'hanterat'")" 'zeus_spärr: 367: okänd källa för public.zeus_stopp_hantera_339(uuid,boolean)'
stopp "$(ers 'zeus_byggplan_planeringsmal(uuid)' "'[KRITISK]'" "'[VIKTIG]'")" 'zeus_spärr: 367: okänd källa för public.zeus_byggplan_planeringsmal(uuid)'
stopp "alter function zeus_stopp_svep_339() owner to service_role;" \
  'zeus_spärr: 367: oväntad ägare eller search_path för public.zeus_stopp_svep_339()'
stopp "create function zeus_stopp_lage_367(p uuid) returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  'zeus_spärr: 367: okänd källa för public.zeus_stopp_lage_367(uuid)'
stopp "drop function zeus_stopp_agarsvar_339(uuid);" 'zeus_spärr: 367: public.zeus_stopp_agarsvar_339(uuid) saknas'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '367 OK: stopp vid okänd källa i hindret, svepet, projektläget, pulsen, 343:s, 355:s och 308:s självtest och 339:s hantering, vid en annan ägare, en okänd ny funktion och en saknad funktion, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M367"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR367:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR367:\(.*\)/\1/p' || true)
test "$t" = " 8/8 8/8" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
schema "$DB" | cmp -s - "$TMP/fore.sql" || fel 'torrkörningen lämnade schemat ändrat'
echo "367 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 367 två gånger
inst "$DB" "$M367" '367 gick inte att installera'
EFTER=$(avtryck "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 367: $(kallor "$DB")"
inst "$DB" "$M367" '367 gick inte att installera en andra gång'
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | sed -n '17,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '17,$p')" || fel 'en funktion som 367 inte ersätter ändrades'
for i in 1 2 3 4 5 6 7; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f1)" != "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f1)" \
    || fel "en funktion som skulle ersättas är oförändrad: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
for i in 8 9 10 11 12 13 14 15 16; do
  printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-3 | grep -qx '{postgres=X/postgres}|postgres' \
    || fel "en ny funktion har fel ägare eller ACL: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
test "$(installningar "$DB")" = "$FORE_I" || fel '367 ändrade inställningarna'
test "$($Q -At -d "$DB" -c "select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname like '%367%'")" = 0 || fel '367 lade en tabell eller vy'
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 367 (direkt SQL): $r $(roda_text "$DB")"
# Ägarens session: request.jwt.claims är ägarens när självtestet anropas.
r=$($Q -At -d "$DB" -c "select set_config('request.jwt.claims', '$AGARE', false)" \
      -c "select 'm|' || string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
      -c "select 'c|' || current_setting('request.jwt.claims')")
test "$(rad "$r" m)" = 'm|11111111' || fel "självtestet i ägarens session: $(rad "$r" m)"
test "$(rad "$r" c)" = "c|$AGARE" || fel 'självtestet återställde inte ägarens session'
R1=$(roda "$DB")
for s in $R1; do
  case " $R0 " in *" $s "*) ;; *) fel "en ny röd svit efter 367: $s (före '$R0', efter '$R1')" ;; esac
done
echo "367 OK: 367 två gånger (samma avtryck, bara de sju ersatta ändrade, samma rättigheter, inga nya inställningar eller tabeller), självtestet 8/8 i direkt SQL och i ägarens session; röda sviter efter: '${R1:-inga}'"

# ---------------------------------------------------------------- 6. det driftlika provet
# Installationen i en transaktion: efterkontrollen kör självtestet mot läget och stoppar allt om det inte är 8/8.
inst "$LAGE" "$M367" '367 gick inte att installera i driftens läge (självtestet ska vara 8/8 också med driftens data)'
r=$(monster "$LAGE"); test "$r" = 11111111 || fel "självtestet i driftens läge: $r $(roda_text "$LAGE")"
test "$(poly "$LAGE")" = "$P0" || fel "installationen eller självtestet ändrade Polymorphic-läget: $(poly "$LAGE")"
kopia "$LAGE" "${DB}_tekn"
kopia "$LAGE" "${DB}_mutlage"
kopia "$LAGE" "${DB}_ater"
kopia "$LAGE" "${DB}_las"
kopia "$LAGE" "${DB}_lasmut"
kopia "$LAGE" "${DB}_eget"
r=$($Q -At -d "$LAGE" <<'SQL'
select set_config('prov.pid', (select id from board_projects where name = 'Polymorphic 367')::text, false);
select 'fore|' || coalesce(zeus_stopp_omplanerbar_367(o.id), 'null') || '|' || coalesce(zeus_nasta_plan_hinder(o.project_id), 'null')
  from zeus_byggorder o where o.project_id = current_setting('prov.pid')::uuid and o.status = 'stoppad';
select zeus_stoppvakt();
select 'ett|' || count(*) || '|' || string_agg(t.status, ',')
       || '|' || bool_and(t.goal like '%Omplanering (367): plan v5 är godkänd men låst, eftersom del 1 "Skelett med CI" är stoppad%'
                          and t.goal like '%4 försök, varav 3 underkända%' and t.goal like '%driftprov367-avfardat%' and t.goal like '%driftprov367-rod-ci%'
                          and t.goal like '%Utredningens slutsats (251): %driftprov367-utredning%' and t.goal like '%delas upp i mindre steg%'
                          and strpos(t.goal, 'Omplanering (367)') < strpos(t.goal, E'\n\nRegler:') and t.goal like '%```json och ```%'
                          and t.goal like '[TEXTLÄGE] [BYGGPLAN %] [KLASS:skriva] [KRITISK] %' and t.goal like '%' || E'\nDATA BÖRJAR\n- Del 1 %' || E'\nDATA SLUTAR\n\nRegler:%')
       || '|' || min(t.budget_sek)::numeric(10,2)
       || '|' || (select count(*) from agent_events e where e.event_type = 'stopp367_omplanering' and e.data ->> 'project_id' = current_setting('prov.pid'))
       || '|' || (select count(*) from agent_events e join agent_tasks x on x.id = e.task_id where e.event_type = 'byggplan_planering' and e.data ->> 'via' = 'stoppad_367'
                    and x.goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%')
  from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%';
select 'arende|' || (a.beskrivning like 'Del 1 i plan v5 (koda-liten) har stoppats efter 4 försök med %' || E'\n' || 'Zeus har lagt ett planeringsuppdrag för en ny version av planen (%')
       || '|' || (a.beskrivning not like '%ett ja kan inte verkställas i dag%') || '|' || a.nasta_atgard
  from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del';
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select 'lage|' || (x ->> 'station') || '|' || (x ->> 'lage') || '|' || (x ->> 'vem') || '|' || (x ->> 'nasta_steg') || '|' || (x ->> 'varfor' like 'Del 1 är stoppad efter 4 försök. Zeus tar fram en ny plan (planeringsuppdraget lades %); du godkänner den innan något byggs. 0 av 2 delar är klara.')
  from jsonb_array_elements(zeus_projektens_lage()) x where x ->> 'project_id' = current_setting('prov.pid');
select 'puls|' || (x ->> 'lage') || '|' || (x ->> 'rubrik') || '|' || (x ->> 'orsak')
  from jsonb_array_elements(zeus_projekt_puls()) x where x ->> 'project_id' = current_setting('prov.pid');
select set_config('request.jwt.claims', '', false);
select zeus_stoppvakt();
select zeus_stopp_svep_339();
select 'tva|' || (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%')
       || '|' || (select count(*) from agent_events e where e.event_type = 'stopp367_arende')
       || '|' || (select count(*) from agent_events e where e.event_type = 'stopp367_fel')
       || '|' || coalesce(zeus_stopp_omplanerbar_367(o.id), 'null')
  from zeus_byggorder o where o.project_id = current_setting('prov.pid')::uuid and o.status = 'stoppad';
select 'st|' || string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_stoppad_omplanering_367()) x;
SQL
)
test "$(rad "$r" fore)" = 'fore|null|vantar: en plan väntar på ja eller byggs' || fel "före svepet: $(rad "$r" fore)"
test "$(rad "$r" ett)" = 'ett|1|pending|true|10.00|1|1' || fel "första svepet lade inte exakt ett planeringsuppdrag med det som stoppade delen: $(rad "$r" ett)"
test "$(rad "$r" arende)" = 'arende|true|true|Inget för Claude att göra nu. Zeus följer planeringsuppdraget: förslaget går till ägaren i beslutskön, och ärendet stängs när den nya planen är godkänd (367).' \
  || fel "ärendet efter första svepet: $(rad "$r" arende)"
test "$(rad "$r" lage)" = 'lage|bygg|zeus_arbetar|zeus|Zeus tar fram en ny plan|true' || fel "projektläget efter första svepet: $(rad "$r" lage)"
test "$(rad "$r" puls)" = 'puls|arbetar|Zeus planerar om: del 1 är stoppad efter 4 försök|Zeus tar fram en ny plan. Du godkänner den innan något byggs.' || fel "pulsen efter första svepet: $(rad "$r" puls)"
test "$(rad "$r" tva)" = 'tva|1|1|0|Delen har redan fått sitt omplaneringsuppdrag (367).' || fel "andra svepet: $(rad "$r" tva)"
test "$(rad "$r" st)" = 'st|11111111' || fel "självtestet efter ett riktigt svep: $(rad "$r" st) $(roda_text "$LAGE")"
test "$(poly "$LAGE")" = 'poly|1|0|oppen/claude/omplanering/planerar/1|underkand,underkand,underkand,stoppad|v4=ersatt,v5=godkand' || fel "Polymorphic efter svepen: $(poly "$LAGE")"
# De andra projekten: samma läge som efter samma körningar utan 367 (stoppvakten två gånger och svepet en gång till).
A_EFTER=$(andra "$LAGE")
test "$A_EFTER" = "$A_FORE" || fel 'de andra projektens stopp, frågor och ärenden är inte i samma läge som utan 367'
echo '367 OK: det driftlika provet: 367 installeras med driftens läge (självtestet 8/8), första svepet lägger exakt ett planeringsuppdrag för Polymorphic med det som stoppade delen, ärendet, projektläget och pulsen säger vad som händer, andra svepet lägger inget nytt, ingen fråga och ingen byggorder skapas, och de andra projektens stopp och frågor är i samma läge som utan 367'
# Förslaget, ägarens ja på frågan (befintlig logik ersätter v5) och ärendet stängt.
r=$($Q -At -d "$LAGE" <<'SQL'
select set_config('prov.pid', (select id from board_projects where name = 'Polymorphic 367')::text, false);
select set_config('zeus.modellbudget_prov', '1', false);
update agent_tasks set status = 'completed', result = 'Motivering. ```json {"motivering": "Driftprov 367: den stoppade delen delas upp i två.", "delar": '
  || '[{"nr":1,"titel":"Skelett utan CI","mal":"Driftprov 367: första halvan av den stoppade delen.","klart_nar":["sidan svarar"],"sokvagar":["ett/a"],"uppskattad_sek":5,"klass":"koda-liten"},'
  || '{"nr":2,"titel":"CI för skelettet","mal":"Driftprov 367: andra halvan av den stoppade delen.","klart_nar":["CI är grön"],"sokvagar":["ett/b"],"uppskattad_sek":5,"klass":"koda-liten"}]} ```'
 where goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%';
select zeus_stoppvakt();
select 'forslag|' || (select string_agg('v' || p.version || '=' || p.status, ',' order by p.version) from zeus_byggplaner p where p.project_id = current_setting('prov.pid')::uuid)
       || '|' || (select count(*) from zeus_agarbeslut q where q.project_id = current_setting('prov.pid')::uuid and q.status = 'vantar' and q.rubrik like 'Godkänn byggplanen för Polymorphic 367 (version 6)%')
       || '|' || (select count(*) from zeus_agarbeslut q where q.project_id = current_setting('prov.pid')::uuid and q.status = 'vantar')
       || '|' || (select a.underlag -> 'omplanering_367' ->> 'fas' from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del')
       || '|' || (select a.nasta_atgard from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del');
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select 'lage|' || (x ->> 'lage') || '|' || (x ->> 'vem') || '|' || (x ->> 'nasta_steg') || '|' || (x ->> 'varfor')
  from jsonb_array_elements(zeus_projektens_lage()) x where x ->> 'project_id' = current_setting('prov.pid');
select 'puls|' || (x ->> 'lage') || '|' || (x ->> 'vantande_beslut')
  from jsonb_array_elements(zeus_projekt_puls()) x where x ->> 'project_id' = current_setting('prov.pid');
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where project_id = current_setting('prov.pid')::uuid and status = 'vantar' and rubrik like 'Godkänn byggplanen för Polymorphic 367 (version 6)%';
select set_config('request.jwt.claims', '', false);
select zeus_stoppvakt();
select 'ja|' || (select string_agg('v' || p.version || '=' || p.status, ',' order by p.version) from zeus_byggplaner p where p.project_id = current_setting('prov.pid')::uuid)
       || '|' || (select string_agg(a.status, ',') from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del')
       || '|' || (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%')
       || '|' || (select count(*) from zeus_byggorder o join zeus_byggplaner p on p.id = o.plan_id where o.project_id = current_setting('prov.pid')::uuid and p.version = 6 and o.status in ('byggs', 'granskas'))
       || '|' || coalesce(zeus_stopp_lage_367(current_setting('prov.pid')::uuid)::text, 'null');
select 'st|' || string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_stoppad_omplanering_367()) x;
SQL
)
test "$(rad "$r" forslag)" = 'forslag|v4=ersatt,v5=godkand,v6=forslag|1|1|forslag|Zeus har lagt ett förslag till ny plan; ägaren godkänner den i beslutskön. Inget för Claude att göra nu. Ärendet stängs när den nya planen är godkänd (367).' \
  || fel "förslaget gick inte till ägaren som vanligt: $(rad "$r" forslag)"
test "$(rad "$r" lage)" = 'lage|vantar_dig|tobias|Godkänn plan v6|Del 1 är stoppad efter 4 försök. Zeus har tagit fram plan v6; den ersätter plan v5 när du godkänner den. 0 av 2 delar är klara.' \
  || fel "projektläget när förslaget väntar: $(rad "$r" lage)"
test "$(rad "$r" puls)" = 'puls|vantar|1' || fel "pulsen när förslaget väntar: $(rad "$r" puls)"
test "$(rad "$r" ja)" = 'ja|v4=ersatt,v5=ersatt,v6=godkand|lost|1|0|null' || fel "ägarens ja: $(rad "$r" ja)"
test "$(rad "$r" st)" = 'st|11111111' || fel "självtestet efter godkännandet: $(rad "$r" st)"
slang "$LAGE"
echo '367 OK: planförslaget (v6) går till ägaren som en fråga, läget säger "Godkänn plan v6" med vem tobias, ägarens ja ersätter v5 genom befintlig logik, ärendet stängs, och 367 startar inget bygge'
# Ett tekniskt fel när uppdraget läggs: ett ärende, en gång, ingen fråga och inget halvt uppdrag.
r=$($Q -At -d "${DB}_tekn" <<'SQL'
select set_config('prov.pid', (select id from board_projects where name = 'Polymorphic 367')::text, false);
alter table agent_tasks add constraint prov367_fel check (goal not like '[TEXTLÄGE] [BYGGPLAN %') not valid;
select zeus_stoppvakt();
select 'forsta|' || (select count(*) from agent_events e where e.event_type = 'stopp367_fel' and e.data ->> 'del' = 'lagg')
       || '|' || (select a.underlag ->> 'typ' || '/' || coalesce(a.underlag -> 'omplanering_367' ->> 'fas', '-') from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del')
       || '|' || coalesce(zeus_stopp_omplanerbar_367((select o.id from zeus_byggorder o where o.project_id = current_setting('prov.pid')::uuid and o.status = 'stoppad')), 'null');
select zeus_stoppvakt();
select zeus_stoppvakt();
select zeus_stoppvakt();
select 'tekn|' || (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%')
       || '|' || (select count(*) from agent_events e where e.event_type = 'stopp367_fel' and e.data ->> 'del' = 'lagg')
       || '|' || (select count(*) from zeus_agarbeslut q where q.project_id = current_setting('prov.pid')::uuid and q.status = 'vantar')
       || '|' || (select a.status || '/' || a.ansvarig || '/' || (a.underlag ->> 'typ') || '/' || (a.underlag -> 'omplanering_367' ->> 'fas') || '/' || (a.beskrivning like '%planeringsuppdraget kunde inte läggas två gånger i rad (tekniskt fel): %prov367_fel%')
                    from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del')
       || '|' || (select count(*) from agent_events e where e.event_type = 'stopp367_arende')
       || '|' || coalesce(current_setting('zeus.omplanering_367', true), '');
SQL
)
test "$(rad "$r" forsta)" = 'forsta|1|hinder/-|null' || fel "det första tekniska felet ska ge ett nytt försök, inget ärende: $(rad "$r" forsta)"
test "$(rad "$r" tekn)" = 'tekn|0|2|0|oppen/claude/hinder/tekniskt_fel/true|1|' || fel "ett upprepat tekniskt fel när uppdraget läggs: $(rad "$r" tekn)"
slang "${DB}_tekn"
echo '367 OK: ett tekniskt fel när planeringsuppdraget läggs ger ett nytt försök vid nästa svep, och det andra felet blir ett ärende hos claude en gång: inget uppdrag, ingen fråga, inget tredje försök'
# Två samtidiga svep: det rådgivande låset per projekt håller "ett uppdrag". Utan låset (muterat) blir det två.
samtidigt() {  # $1 databas: två sessioner kör omplaneringens svep samtidigt; skriver antalet planeringsuppdrag för Polymorphic
  psql -X -q -d "$1" -c "begin" -c "select zeus_stopp_omplanera_svep_367()" -c "select pg_sleep(3)" -c "commit" >/dev/null 2>&1 &
  sam_pid=$!
  sleep 1
  psql -X -q -d "$1" -c "begin" -c "select zeus_stopp_omplanera_svep_367()" -c "commit" >/dev/null 2>&1
  wait "$sam_pid"
  $Q -At -d "$1" -c "select count(*) from agent_tasks t join board_projects b on t.goal like '[TEXTLÄGE] [BYGGPLAN ' || b.id || ']%' where b.name = 'Polymorphic 367'"
}
n=$(samtidigt "${DB}_las"); test "$n" = 1 || fel "två samtidiga svep lade $n planeringsuppdrag"
$Q -d "${DB}_lasmut" -c "$(ers 'zeus_stopp_omplanera_367(uuid)' "'perform pg_advisory_xact_lock(367367, hashtext(o.project_id::text));'" "'null;'")" >/dev/null
n=$(samtidigt "${DB}_lasmut"); test "$n" = 2 || fel "mutationen utan låset fångades inte av provet med två sessioner ($n uppdrag)"
slang "${DB}_las"; slang "${DB}_lasmut"
ANTAL_PROV=1
echo '367 OK: två samtidiga svep lägger exakt ett planeringsuppdrag, och mutationen utan låset fångas (två uppdrag)'
# Zeus har ett eget försök kvar (339): ingen omplanering. Hindret för försöket ersätts av en stubbe i en kopia.
$Q -d "${DB}_eget" -c "create or replace function zeus_stopp_forsok_hinder_339(p_order uuid) returns text language sql stable security definer set search_path = public as \$f\$ select null::text \$f\$" >/dev/null
eget() { $Q -At -d "${DB}_eget" -c "select coalesce(zeus_stopp_omplanerbar_367(o.id), 'null') from zeus_byggorder o join board_projects b on b.id = o.project_id where b.name = 'Polymorphic 367' and o.status = 'stoppad'"; }
test "$(eget)" = 'Zeus har ett eget försök med en annan modellfamilj kvar (339).' || fel "en del där Zeus har ett eget försök kvar kan planeras om: $(eget)"
$Q -d "${DB}_eget" -c "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'if zeus_stopp_forsok_hinder_339(o.id) is null then'" "'if false then'")" >/dev/null
test "$(eget)" = null || fel "mutationen utan villkoret om eget försök fångades inte: $(eget)"
slang "${DB}_eget"
ANTAL_PROV=2
echo '367 OK: en del där Zeus har ett eget försök kvar planeras inte om, och mutationen utan villkoret fångas'

# ---------------------------------------------------------------- 7. mutationer
ANTAL=0
mutera() {  # $1 namn, $2 SQL i en transaktion, $3 del som ska bli röd (2-7)
  m=$( { printf 'begin;\n%s\n' "$2"
         printf "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from public.$ST) x;\nrollback;\n"; } \
       | $Q -At -d "${MDB:-$DB}" 2>&1 | grep -E '^[01]{8}$' || true)
  case "$m" in
    ????????) [ "$(printf '%s' "$m" | cut -c"$3")" = 0 ] || fel "mutationen '$1' fångades inte i del $3 ($m)" ;;
    *) fel "mutationen '$1' gav inget mönster" ;;
  esac
  ANTAL=$((ANTAL + 1))
  echo "367 OK: mutationen '$1' fångas ($m)"
}
mutera 'planspärren utan undantag' "$(ers 'zeus_nasta_plan_hinder(uuid)' "'and zeus_stopp_omplanera_ordrar_367(p_projekt) is not null) then'" "'and false) then'")" 2
mutera 'undantaget gäller alla vägar' "$(ers 'zeus_nasta_plan_hinder(uuid)' "'coalesce(current_setting(''zeus.omplanering_367'', true), '''') = p_projekt::text'" "'true'")" 3
mutera 'undantaget utan villkoret om stoppad del' "$(ers 'zeus_nasta_plan_hinder(uuid)' "'and zeus_stopp_omplanera_ordrar_367(p_projekt) is not null) then'" "') then'")" 3
mutera 'svepet utan omplanering' "$(ers 'zeus_stopp_svep_339()' "'perform zeus_stopp_omplanera_svep_367();'" "'null;'")" 2
mutera 'undantaget står kvar efter anropet' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'perform set_config(''zeus.omplanering_367'', '''', true);'" "'null;'")" 2
mutera 'målet utan stycket om den stoppade delen' "$(ers 'zeus_stopp_omplanera_367(uuid)' "' where t.id = v_task;'" "' where false;'")" 2
mutera 'stycket efter reglerna' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'set goal = v_mal || v_not || v_svans'" "'set goal = v_mal || v_svans || v_not'")" 2
mutera 'stycket utan utredningens slutsats' "$(ers 'zeus_stopp_omplaneringsnot_367(uuid)' "''' Utredningens slutsats (251): '''" "''' Utredning: '''")" 2
mutera 'stycket utan senaste underkännande' "$(ers 'zeus_stopp_omplaneringsnot_367(uuid)' "'and x.status = ''underkand'' and x.utfall is not null'" "'and false'")" 2
mutera 'händelsen utan ordrarna' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'''ordrar'', to_jsonb(v_ordrar), ''uppdrag'', v_task));'" "'''ordrar'', ''[]''::jsonb, ''uppdrag'', v_task));'")" 2
mutera 'fler än ett uppdrag per stoppad order' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'return ''Delen har redan fått sitt omplaneringsuppdrag (367).'';'" "'return null;'")" 5
mutera 'ärendets nästa åtgärd uppdateras inte' "$(ers 'zeus_stopp_arende_367(uuid,text,text,text,jsonb)' "'nasta_atgard = left(p_nasta, 1000),'" "''")" 2
mutera 'ärendets beskrivning behåller 339:s skäl' "$(ers 'zeus_stopp_arende_367(uuid,text,text,text,jsonb)' "'split_part(x.beskrivning, E''\\n'', 1)'" "'x.beskrivning'")" 2
mutera 'ärendets typ blir aldrig omplanering' "$(ers 'zeus_stopp_arende_367(uuid,text,text,text,jsonb)' "'? ''uppdrag'' then ''omplanering'' else ''hinder'' end;'" "'? ''uppdrag'' then ''hinder'' else ''hinder'' end;'")" 2
mutera 'ärendet uppdateras varje svep' "$(ers 'zeus_stopp_arende_367(uuid,text,text,text,jsonb)' "'if a.underlag -> ''omplanering_367'' = v_ny then'" "'if false then'")" 5
mutera 'omplanering trots en väntande fråga' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and b.status <> ''inaktuell'') then'" "'and false) then'")" 4
mutera 'omplanering trots ett ärende av annan typ' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'or coalesce(a.underlag ->> ''typ'', '''') not in (''hinder'', ''omplanering''))'" "')'")" 4
mutera 'omplanering trots ett stängt ärende' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'(a.status not in (''oppen'', ''pagar'') or'" "'(false or'")" 4
mutera 'omplanering medan en annan del byggs' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'x.status in (''byggs'', ''granskas'')) then'" "'false) then'")" 4
mutera 'omplanering av ett pausat projekt' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and bp.phase not in (''Pausat'', ''Avvecklat'') and not zeus_projekt_pausar(bp.id)'" "''")" 3
mutera 'ett nej utan kommentar ger ett nytt uppdrag' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and nullif(btrim(coalesce(b.kommentar, '''')), '''') is not null) then'" "') then'")" 6
mutera 'ett nej med kommentar ger inget nytt uppdrag' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and nullif(btrim(coalesce(b.kommentar, '''')), '''') is not null) then'" "'and false) then'")" 6
mutera 'planeringens spärrar kringgås' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'if v_hinder is null then'" "'if true then'")" 3
mutera 'en del utan ärende får ett ärende under ägarens spärr' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'if v_arende or v_tillfalligt then'" "'if true then'")" 3
mutera 'en misslyckad planering följs inte upp' "$(ers 'zeus_stopp_omplanera_svep_367()' "'t.status in (''failed'', ''cancelled'', ''completed'')'" "'t.status in (''failed'', ''cancelled'')'")" 5
mutera 'förslaget följs inte upp i ärendet' "$(ers 'zeus_stopp_omplanera_svep_367()' "'if p2.id is not null and p2.status = ''forslag'' then'" "'if false then'")" 6
mutera 'projektläget utan 367' "$(ers 'zeus_projektens_lage()' "'h := zeus_stopp_lage_367(bp.id);'" "'h := null;'")" 7
mutera 'pulsen utan 367' "$(ers 'zeus_projekt_puls()' "'v_senaste := zeus_stopp_lage_367(bp.id);'" "'v_senaste := null;'")" 7
mutera 'förslaget väntar på zeus i läget' "$(ers 'zeus_stopp_lage_367(uuid)' "'''lage'', ''vantar_dig'', ''vem'', ''tobias'', ''nasta'', ''Godkänn plan v'''" "'''lage'', ''zeus_arbetar'', ''vem'', ''zeus'', ''nasta'', ''Zeus väntar på plan v'''")" 7
mutera 'läget räknar inte försöken' "$(ers 'zeus_stopp_lage_367(uuid)' "'where x.plan_id = o.plan_id and x.del_nr = o.del_nr;'" "'where x.id = o.id;'")" 7
# L1: villkoren som saknade prov, rensningen (M2), 356:s omförsök (M3) och läget (L2, L4, L8).
mutera 'omplanering trots ett senare försök' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and x.forsok > o.forsok) then'" "'and false) then'")" 4
mutera 'omplanering fast ett ja inte kan verkställas' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'  if v is not null then'" "'  if false then'")" 4
mutera 'omplanering trots ägarens fråga om delen' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'g ->> ''beslut'' in (''vantar'', ''ja'')'" "'false'")" 4
mutera 'ett andra planförslag medan ett väntar' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'pl.project_id = o.project_id and pl.status = ''forslag'') then'" "'pl.project_id = o.project_id and false) then'")" 4
mutera 'tekniska fel stoppar aldrig' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and y.data -> ''ordrar'' ? o.id::text), 0)) >= 2 then'" "'and y.data -> ''ordrar'' ? o.id::text), 0)) >= 99 then'")" 4
mutera 'ett enda tekniskt fel stoppar för gott' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and y.data -> ''ordrar'' ? o.id::text), 0)) >= 2 then'" "'and y.data -> ''ordrar'' ? o.id::text), 0)) >= 1 then'")" 4
mutera 'stycket utan längdtak' "$(ers 'zeus_stopp_omplaneringsnot_367(uuid)' "'left(v_rader, 980)'" "'v_rader'")" 2
mutera 'stycket med fler än tre delar' "$(ers 'zeus_stopp_omplaneringsnot_367(uuid)' "'order by x.del_nr limit 3) o;'" "'order by x.del_nr limit 9) o;'")" 2
mutera 'fälten utan längdtak' "$(ers 'zeus_stopp_rensa_367(text,integer)' "'greatest(coalesce(p_max, 0), 0))'" "'100000)'")" 2
mutera 'titeln rensas inte' "$(ers 'zeus_stopp_omplaneringsnot_367(uuid)' "'zeus_stopp_rensa_367(o.titel, 80)'" "'left(o.titel, 80)'")" 4
mutera 'hakparenteser, klammer och grav accent behålls' "$(ers 'zeus_stopp_rensa_367(text,integer)' "'translate(coalesce(p, ''''), ''[]{}<>\`'', ''()()()'''''')'" "'coalesce(p, '''')'")" 4
mutera 'radbrytningar behålls' "$(ers 'zeus_stopp_rensa_367(text,integer)' "''' '', ''g'')'" "'E''\n'', ''g'')'")" 4
mutera '356:s omförsök gäller inte omplaneringen' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'p2.id is null and zeus_plan_formatfel_356(e.task_id)'" "'p2.id is null and false'")" 5
mutera 'omförsöken utan tak per order' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'<= least(greatest('" "'>= 0 or 0 <= least(greatest('")" 5
mutera 'pulsen står still medan Zeus planerar om' "$(ers 'zeus_projekt_puls()' "'v_lage := ''arbetar''; '" "''")" 7
mutera 'läget säger inte vad ägaren ska göra' "$(ers 'zeus_stopp_lage_367(uuid)' "'''Slå på Zeus egen planering; sedan tar Zeus fram en ny plan'''" "'''Zeus tar fram en ny plan när hindret är borta'''")" 7
mutera 'läget visar inställningens namn' "$(ers 'zeus_stopp_lage_367(uuid)' "'''^[a-z_]+: '', ''''), '" "'''^[a-z_]+: '', ''''), ''zzzz'' || '")" 7
mutera 'en väntetid visas som arbete' "$(ers 'zeus_stopp_lage_367(uuid)' "'if v_vantan like ''vantar: högst ett planeringsuppdrag%'' then'" "'if false then'")" 7
# Granskningen av bc3cabf9 (M1): förankringen vid den sista regelraden (b), lärdomarna rensade (c) och fixturens lärdom
# nyast av alla ordrar, så att självtestet inte beror på radernas ordning (a).
mutera 'stycket vid första regelraden' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'v_pos := length(v_mal) - v_pos - length(v_regler) + 2;'" "'v_pos := strpos(v_mal, v_regler);'")" 4
mutera 'stycket vid första Regler: (som i bc3cabf9)' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'v_pos := length(v_mal) - v_pos - length(v_regler) + 2;'" "'v_pos := strpos(v_mal, E''\\n\\nRegler:'');'")" 4
mutera 'lärdomarna rensas inte' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'zeus_stopp_rensa_367(x.s, 310)'" "'x.s'")" 4
# Granskningen av 19ccc7de: ett kapat planeringsmål (M1) och fel i rad (L1).
mutera 'kapat mål ger tekniskt fel (som i 19ccc7de)' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'      if v_pos > 0 then'" "'      if true then'")" 2
mutera 'kraven kapas inte' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'v_krav := left(v_krav, greatest(v_q, 0));'" "'null;'")" 2
mutera 'kraven kapas mitt i en rad' "$(ers 'zeus_stopp_omplanera_367(uuid)' "'v_krav := left(v_krav, length(v_krav) - strpos(reverse(v_krav), E''\\n''));'" "'null;'")" 2
mutera 'felen räknas inte i rad' "$(ers 'zeus_stopp_omplanerbar_367(uuid)' "'and x.id > coalesce('" "'and 0 <= coalesce('")" 4
mutera 'fixturens lärdom är inte nyast' "$(ers "$ST" "'nyast constant timestamptz := now();'" "'nyast constant timestamptz := now() - interval ''500 days'';'")" 4
# Grenarna som bara syns med driftens inställningar och data (364:s lärdom): självtestet utan sina låsta inställningar
# faller när databasen har andra värden, och fixturerna får inte bero på driftens rader.
MDB="${DB}_mutlage"
r=$(monster "$MDB"); test "$r" = 11111111 || fel "självtestet i mutationskopian med driftens läge: $r"
$Q -d "$MDB" -c "update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto'" \
   -c "update zeus_installningar set varde = '1' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start')" >/dev/null
r=$(monster "$MDB"); test "$r" = 11111111 || fel "självtestet med bygge.planera_auto av och fullt platstak i databasen: $r $(roda_text "$MDB")"
mutera 'driftens läge: självtestet låser inte bygge.planera_auto' "$(ers "$ST" "'    update zeus_installningar set varde = ''true'' where nyckel = ''bygge.planera_auto'';
    for i in 1..3 loop'" "'    for i in 1..3 loop'")" 2
$Q -d "$MDB" -c "update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'nodstopp')" >/dev/null
r=$(monster "$MDB"); test "$r" = 11111111 || fel "självtestet med nödstoppet på i databasen: $r $(roda_text "$MDB")"
mutera 'driftens läge: självtestet låser inte nödstoppet' "$(ers "$ST" "'update zeus_installningar set varde = ''false'' where nyckel in (''nodstopp'', ''exekverare.molnet'');'" "'update zeus_installningar set varde = ''false'' where nyckel in (''exekverare.molnet'');'")" 2
MDB=""
slang "${DB}_mutlage"
[ "$ANTAL" -ge 15 ] || fel "bara $ANTAL mutationer kördes"
ANTAL=$((ANTAL + ANTAL_PROV))
echo "367 OK: $ANTAL mutationer fångas av självtestet, och självtestet är 8/8 också med bygge.planera_auto av, fullt platstak eller nödstoppet på i databasen"

# ---------------------------------------------------------------- 8. nattpasset (322) före och efter
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  natt() {  # $1 databas: kör nattpasset och skriver de sviter som inte är passed, sorterade
    $Q -d "$1" -c "alter database \"$1\" set cron.use_background_workers = 'off'"
    cmd=$($Q -At -d "$1" -c "select zeus_natt.command()")
    psql -X -q -d "$1" -c "$cmd" >/dev/null 2>&1 || true
    $Q -At -d "$1" -c "select coalesce(string_agg(r.funktion || '=' || r.status, ' ' order by r.funktion), '') from zeus_natt.result r where r.status <> 'passed'"
  }
  kopia "$DB" "${DB}_natt"
  kopia "$DB" "${DB}_nattfore"
  inst "${DB}_nattfore" "$A367" 'återställningen gick inte att köra i nattkopian'
  N0=$(natt "${DB}_nattfore")
  n0=$($Q -At -d "${DB}_nattfore" -c "select count(*) from zeus_natt.result")
  N1=$(natt "${DB}_natt")
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_stoppad_omplanering_367' and r.status = 'passed' and r.ok = 8 and r.totalt = 8")
  n1=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result")
  slang "${DB}_natt"; slang "${DB}_nattfore"
  [ "$n" = 1 ] || fel "nattpasset: 367:s svit är inte med och grön ($n)"
  [ "$n1" = "$((n0 + 1))" ] || fel "nattpasset: $n0 sviter före och $n1 efter (väntat en till)"
  for s in $N1; do
    case " $N0 " in *" $s "*) ;; *) fel "nattpasset: en ny röd svit efter 367: $s (före '$N0', efter '$N1')" ;; esac
  done
  echo "367 OK: nattpasset med alla sviter före ($n0) och efter ($n1): 367:s svit är med och grön (8/8) och ingen svit är ny röd (inte passed före: '${N0:-inga}', efter: '${N1:-inga}')"
fi

# ---------------------------------------------------------------- 9. återställningen
if ut=$( { printf 'begin;\n%s\n' "$(ers 'zeus_stopp_omplanera_svep_367()' "'limit 20'" "'limit 21'")"
           cat "$A367"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
  fel 'återställningen gick igenom med en okänd källa'
fi
case "$ut" in *'återställning 367: public.zeus_stopp_omplanera_svep_367() har en okänd källa'*) ;; *) fel "återställningen stoppade av annat skäl: $ut" ;; esac
if ut=$( { printf 'begin;\n%s\n' "$(ers 'zeus_projekt_puls()' "'Ingen byggplan'" "'Ingen plan'")"
           cat "$A367"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
  fel 'återställningen gick igenom med en okänd källa i pulsen'
fi
case "$ut" in *'återställning 367: public.zeus_projekt_puls() har en okänd källa'*) ;; *) fel "återställningen stoppade av annat skäl: $ut" ;; esac
test "$(avtryck "$DB")" = "$EFTER" || fel 'den stoppade återställningen ändrade något'
inst "$DB" "$A367" 'återställningen gick inte att köra'
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-lägets källor: $(avtryck "$DB")"
test "$(kallor "$DB")" = "$FORE_K" || fel 'återställningen gav inte källorna från före 367 ordagrant'
test "$(installningar "$DB")" = "$FORE_I" || fel 'återställningen gav inte före-lägets inställningar'
schema "$DB" >"$TMP/efter.sql"
diff "$TMP/fore.sql" "$TMP/efter.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A367" 'återställningen gick inte att köra en andra gång'
schema "$DB" | cmp -s - "$TMP/efter.sql" || fel 'den andra återställningen ändrade schemat'
test "$(avtryck "$DB")" = "$FORE" || fel 'den andra återställningen ändrade källorna'
R2=$(roda "$DB")
test "$R2" = "$R0" || fel "röda sviter efter återställningen: '$R2' (före 367: '$R0')"
# Data: ett ärende som 367 har satt till typen omplanering får typen från före 367, och 339 hanterar det som förut.
r=$($Q -At -d "${DB}_ater" <<'SQL'
select set_config('prov.pid', (select id from board_projects where name = 'Polymorphic 367')::text, false);
select zeus_stoppvakt();
select 'fore|' || (a.underlag ->> 'typ') || '|' || (a.underlag ->> 'typ_fore_367') from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del';
SQL
)
test "$(rad "$r" fore)" = 'fore|omplanering|hinder' || fel "ärendet före återställningen: $(rad "$r" fore)"
inst "${DB}_ater" "$A367" 'återställningen gick inte att köra med ett omplaneringsärende'
r=$($Q -At -d "${DB}_ater" <<'SQL'
select set_config('prov.pid', (select id from board_projects where name = 'Polymorphic 367')::text, false);
select zeus_stoppvakt();
select 'efter|' || a.status || '|' || (a.underlag ->> 'typ') || '|' || (a.underlag ? 'typ_fore_367') || '|' || (a.underlag -> 'omplanering_367' ->> 'fas') || '|' || (a.nasta_atgard like '%Migration 367 är återställd%')
       || '|' || (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || current_setting('prov.pid') || ']%')
       || '|' || (select count(*) from zeus_agarbeslut q where q.project_id = current_setting('prov.pid')::uuid and q.status = 'vantar')
       || '|' || coalesce(zeus_nasta_plan_hinder(current_setting('prov.pid')::uuid), 'null')
  from zeus_arende a where a.project_id = current_setting('prov.pid')::uuid and a.kalla = 'stoppad_del';
SQL
)
test "$(rad "$r" efter)" = 'efter|oppen|hinder|false|planerar|true|1|0|vantar: en plan väntar på ja eller byggs' || fel "ärendet efter återställningen: $(rad "$r" efter)"
slang "${DB}_ater"
inst "$DB" "$M367" '367 gick inte att installera efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '367 igen gav inte samma avtryck'
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 367 igen: $r"
echo '367 OK: återställningen stoppar vid okänd källa, ger exakt före-lägets schema, källor och inställningar (de sju funktionerna ordagrant), ändrar ingenting en andra gång, ger öppna ärenden typen från före 367 och lämnar det lagda planeringsuppdraget, och 367 igen ger 8/8'
# 370–372: kör tillägg på exakt den driftlika databasformen efter 367.
shift || true
for extra in "$@"; do
  nr=$(basename "$extra" | cut -c1-3)
  if [ "$nr" = 370 ]; then
    schema "$DB" >"$TMP/fore370.sql"
  fi
  if [ "$nr" = 372 ]; then
    if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_granskas_aterhamtning_371()') is not null")" != t ]; then
      fel '372 måste provas efter 371'
    fi
    inst "$DB" "$REPO/supabase/migrations/376_leveranskvitto.sql" '376:s leveranskvitto saknas i provbasen för 372'
    schema "$DB" >"$TMP/fore372.sql"
  fi
  inst "$DB" "$extra" "$(basename "$extra") gick inte att installera efter 367"
  fn=$($Q -At -d "$DB" -c "select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'zeus_selftest_%_' || '$nr' order by p.proname limit 1")
  test -n "$fn" || fel "$nr saknar självtest efter installation"
  r=$($Q -At -F'|' -d "$DB" -c "select count(*) filter (where ok), count(*) from $fn")
  test "${r%%|*}" = "${r#*|}" || fel "$nr självtest: $r"
  if [ "$nr" = 370 ]; then
    PROV370="${DB}_prov370"
    kopia "$DB" "$PROV370"
    fixtur_lage "$PROV370" >/dev/null
    $Q -d "$PROV370" -f "$DIR/omplanering_370.sql" >/dev/null
    R370="$REPO/supabase/rollback/370_omplanering_utan_syskonlas.sql"
    $Q -d "$PROV370" -c "do \$\$ begin execute replace(pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure), 'return v_n;', 'return v_n; /* prov 370 */'); end \$\$;" >/dev/null
    if $Q -1 -d "$PROV370" -f "$R370" >"$TMP/rollback370-fel" 2>&1; then
      fel '370:s återställning accepterade okänd källa'
    fi
    grep -q '370 rollback: okänd källa' "$TMP/rollback370-fel" || fel 'fel orsak vid stopp i 370:s återställning'
    slang "$PROV370"
    kopia "$DB" "$PROV370"
    inst "$PROV370" "$R370" '370 gick inte att återställa'
    schema "$PROV370" >"$TMP/ater370.sql"
    cmp -s "$TMP/fore370.sql" "$TMP/ater370.sql" || fel '370:s återställning ändrade det tidigare schemat'
    inst "$PROV370" "$R370" '370:s andra återställning misslyckades'
    schema "$PROV370" >"$TMP/ater370-igen.sql"
    cmp -s "$TMP/ater370.sql" "$TMP/ater370-igen.sql" || fel '370:s andra återställning ändrade schemat'
    inst "$PROV370" "$A367" '367 gick inte att återställa efter 370'
    slang "$PROV370"
  fi
  if [ "$nr" = 371 ]; then
    PROV371="${DB}_prov371"
    kopia "$DB" "$PROV371"
    fixtur_lage "$PROV371" >/dev/null
    $Q -d "$PROV371" -f "$DIR/granskas_371.sql" >/dev/null
    inst "$PROV371" "$REPO/supabase/rollback/371_granskas_aterhamtning.sql" '371 gick inte att återställa'
    test "$($Q -At -d "$PROV371" -c "select md5(pg_get_functiondef('zeus_stopp_svep_339()'::regprocedure))")" = a51329f2bcb1bb39077c0ccdb8eeb012 \
      || fel '371 återställde inte stoppvaktens källa'
    test "$(monster "$PROV371")" = 11111111 || fel '367:s självtest efter återställning av 371'
    slang "$PROV371"
  fi
  if [ "$nr" = 372 ]; then
    PROV372="${DB}_prov372"
    kopia "$DB" "$PROV372"
    fixtur_lage "$PROV372" >/dev/null
    $Q -d "$PROV372" -f "$DIR/statuspar_372.sql" >/dev/null
    slang "$PROV372"
    inst "$DB" "$REPO/supabase/rollback/372_tva_statusar_per_steg.sql" '372 gick inte att återställa'
    schema "$DB" >"$TMP/ater372.sql"
    cmp -s "$TMP/fore372.sql" "$TMP/ater372.sql" || fel '372:s återställning ändrade det tidigare schemat'
    inst "$DB" "$extra" '372 gick inte att installera efter återställning'
    test "$($Q -At -F'|' -d "$DB" -c "select count(*) filter (where ok), count(*) from $fn")" = "$r" \
      || fel '372:s självtest ändrades efter återinstallation'
  fi
  if [ "$nr" = 383 ]; then
    $Q -d "$DB" -c 'begin' -f "$DIR/planens_repokvitto_383.sql" -c 'rollback'
    $Q -d "$DB" -c 'begin' \
      -c "create temp table fore383 as with rad as (
          insert into zeus_planrepo_383(project_id, repo, lease, run_id)
          select id, 'zeus-projekt-prov/rollback-383', gen_random_uuid(), 1 from board_projects limit 1
          returning setup_token) select setup_token from rad" \
      -f "$REPO/supabase/rollback/383_planens_repokvitto.sql" -f "$extra" \
      -c "do \$\$ begin
         if (select count(*) from fore383 f join zeus_planrepo_383 r using (setup_token)) <> 1
         then raise exception '383: repots markör överlevde inte återställning och ominstallation'; end if;
       end \$\$" -c 'rollback'
    inst "$DB" "$REPO/supabase/rollback/383_planens_repokvitto.sql" '383 gick inte att återställa'
    inst "$DB" "$extra" '383 gick inte att installera igen'
    # Prova 390 med 383:s driftlika källor i en separat kopia, utan att ändra basen för 367.
    PROV390="zeus_selftest_367p390_$$"
    kopia "$DB" "$PROV390"
    inst "$PROV390" "$REPO/supabase/migrations/377_projektledare.sql" '377 saknas i basen för tvåprojektsprovet'
    test "$($Q -At -d "$PROV390" -c "select to_regclass('public.zeus_planrepo_383') is not null")" = t \
      || fel 'tvåprojektsprovet kräver installerad 383'
    sh "$DIR/acceptansprov_3.sh" "$PROV390" "$AGARE"
    slang "$PROV390"
  fi
  echo "$nr OK: installerad efter 367 i driftlik kedja; självtest $r"
done
echo '367 OK: alla prov gröna'
