#!/bin/sh
# 352: underlag från godkänd idé. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet), eftersom 352 kräver 350, som bara finns i den.
# 1. Basen har de fem källorna från före 352 (md5(pg_get_functiondef) i en PG16-kedja) och 237:s kontroll på kalla.
# 2. Driftens läge: ett nytt idéprojekt utan repo och filer får bara frågan om ägarfil; ingen omgång, ingen analys.
# 3. Stopp innan något ändras: okänd källa i var och en av de fem, ändrad ACL, okänd hjälpare, okänd kontroll och
#    ett okänt 350-undantag.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 7/7 två gånger, ingenting kvar.
# 5. 352 två gånger: samma avtryck, bara de fem ändrade bland de befintliga funktionerna, samma rättigheter, självtestet
#    7/7 och inga nya röda bland de berörda sviterna (237, 263, 350 och 343 med).
# 6. Det driftlika provet: idéprojektet får omgången ide/kort och analysen, ingen fråga, och molnet startas inte för det;
#    ett projekt med en ägarfil läses av molnet som förut.
# 7. Mutationer: varje försvagad eller borttagen del fångas av självtestet, 237:s svit eller det driftlika provet;
#    idempotensvillkoret och nödstoppet i zeus_ide_omgang_352 fångas i beteende (del 4), inte bara av md5-vakten.
# Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt före-lägets schema och källor (och driftens läge igen), en andra gång ändrar ingenting,
#    och 352 igen ger 7/7. Med idéutdrag kvar blir kontrollen not valid och 352 går att installera igen.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '352 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_ide352_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M352="$REPO/supabase/migrations/352_underlag_godkand_ide.sql"
A352="$REPO/supabase/rollback/352_underlag_godkand_ide.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "352 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_underlag_ide_352()'
FORE_K='9a028b475d60d6ccd76f2484a1afbdce cf3177db3e71e975786e2ea5a8323177 49ed4c99b568384c0b15f811742a11a1 6f4118222b499b7cf480a2d58f10d088 9107706a439f9c1c76cec4118e69cd69'
EFTER_K='263888e91b79882f31ae2e6b8ef305e5 21731b55c139fcb815dc4143358c3437 8f2bb4a62454a6f0a43f7fe7135b641f 1e33dab9da2456ba46f74f1e0539fc85 3ec066a5f5d2dbfe8522cd109f722c6d'
KONTROLL_FORE="CHECK ((kalla = ANY (ARRAY['repo'::text, 'struktur'::text, 'commits'::text, 'agarfil'::text])))"
KONTROLL_EFTER="CHECK ((kalla = ANY (ARRAY['repo'::text, 'struktur'::text, 'commits'::text, 'agarfil'::text, 'ide'::text])))"
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['zeus_underlag_finns(uuid)', 'zeus_projektforstaelse_svep()', 'zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
                    'zeus_selftest_rokprov_baslinje_350()', 'zeus_selftest_projektimport_237()']) with ordinality u(s, o)"; }
kontroll() { $Q -At -d "$1" -c "select pg_get_constraintdef(oid) from pg_constraint where conrelid = 'zeus_projekt_utdrag'::regclass and conname = 'zeus_projekt_utdrag_kalla_check'"; }
# Funktionerna som 352 ersätter eller läser, med källa och rättigheter; de fem första är de ersatta, sedan de nya.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['zeus_underlag_finns(uuid)', 'zeus_projektforstaelse_svep()', 'zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
                    'zeus_selftest_rokprov_baslinje_350()', 'zeus_selftest_projektimport_237()',
                    'zeus_ide_kalla_352(uuid)', 'zeus_ide_varde_352(jsonb)', 'zeus_ide_text_352(uuid)', 'zeus_ide_last_352(uuid)',
                    'zeus_ide_omgang_352(uuid)', '$ST',
                    'zeus_projekt_underlag_ta(bigint)', 'zeus_projekt_underlag_fil(uuid,uuid,bigint,jsonb)',
                    'zeus_projekt_underlag_klar(uuid,uuid,bigint,jsonb)', 'zeus_underlag_start_vantar()', 'zeus_nasta_plan_hinder(uuid)',
                    'zeus_projektanalys_begar(uuid,text)', 'zeus_import_hinder_fraga(uuid,text,text,text,text)',
                    'zeus_forstaelse_skriv_in(uuid,text)', 'zeus_rokprov_utan_baslinje_350(uuid)', 'zeus_projekt_baslinje_godkand(uuid)',
                    'zeus_fore265_selftest_projektimport_237()', 'zeus_selftest_rokprov_343()']) with ordinality u(s, o)"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: baslinjen, importen, underlaget, analysen, planeringen, rökprovet och 071:s ordvakt.
SVITER='projektimport_237 baslinje_263 avsikt_265 underlagshinder_306 projekt_lage_308 projekt_lage_313 rapport_loppande_318
  rapport_uppfoljning_319 fortsattning_nekad_328 kort_startunderlag_332 baslinje_utfall_331 kallrepo_import_330 importbygge_240
  nasta_steg_230 nasta_atgard_251 projektfiler underlag_budget underlag_utkast underlag_arkiv_300 rokprov_baslinje_350
  rokprov_343 halsa_341 stopp_339 elpris_bort multiprojekt'
roda() {
  for s in $SVITER; do
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = 'zeus_selftest_$s'" | grep -q 1 || { printf '%s(saknas) ' "$s"; continue; }
    r=$(svit "$1" "zeus_selftest_$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 352): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/350_rokprov_baslinje.sql$' "$TMP/ordning" || fel 'basen saknar 350'
! grep -q '352_' "$TMP/ordning" || fel 'basen har redan 352'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$(kontroll "$DB")" = "$KONTROLL_FORE" || fel "kontrollen på kalla är inte 237:s: $(kontroll "$DB")"
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('zeus_rokprov_utan_baslinje_350(uuid)'::regprocedure))")" = e0e4f6bbac21da0d42682610c01b61b3 \
  || fel 'zeus_rokprov_utan_baslinje_350 är inte 350:s'
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_ide_omgang_352(uuid)') is null and to_regprocedure('$ST') is null")" = t \
  || fel 'hjälparna eller självtestet finns redan'
# Driftens inställningar för svepet och planeringen; ett idéprojekt (godkänd idé, mandat, låsta kriterier, inget repo och
# inga filer) och ett projekt med en ägarfil, båda nya och aktiva.
$Q -d "$DB" >/dev/null <<'SQL'
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
insert into board_projects (id, name, thesis, status, phase, next_action, slug) values
  ('aaaaaaaa-0352-4000-8000-000000000001', 'Idéprov 352', 'Prov 352: ett nytt idéprojekt.', 'aktiv', 'Validering', 'Prov 352.', 'ideprov-352'),
  ('aaaaaaaa-0352-4000-8000-000000000011', 'Filprov 352', 'Prov 352: ett projekt med ägarfil.', 'aktiv', 'Validering', 'Prov 352.', 'filprov-352');
select set_config('request.jwt.claims', '', false);
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
select x.ide, w.id, x.titel, '{"problem": "Prov 352: hushåll vet inte när tvätten blir billigast.", "malgrupp": "Hushåll med timpris"}'::jsonb,
       'tobias', 'godkand', x.pid
  from zeus_workspaces w, (values ('aaaaaaaa-0352-4000-8000-000000000002'::uuid, 'Idéprov 352', 'aaaaaaaa-0352-4000-8000-000000000001'::uuid),
                                  ('aaaaaaaa-0352-4000-8000-000000000012'::uuid, 'Filprov 352', 'aaaaaaaa-0352-4000-8000-000000000011'::uuid)) x(ide, titel, pid)
 where w.slug = 'projekt';
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla, acceptanskriterier)
values ('aaaaaaaa-0352-4000-8000-000000000001', 'aaaaaaaa-0352-4000-8000-000000000002', 500, 0, 0, '{}', 'Prov 352.', 'import',
        '["Prov 352: billigaste timmen visas för SE3.", "Prov 352: sidan laddar under två sekunder.", "Prov 352: valet av elområde sparas."]'),
       ('aaaaaaaa-0352-4000-8000-000000000011', 'aaaaaaaa-0352-4000-8000-000000000012', 500, 0, 0, '{}', 'Prov 352.', 'import', null);
select set_config('zeus.projektfil_fn', '1', false);
insert into zeus_projektfiler (project_id, storage_sokvag, filnamn, typ, storlek, sha256)
values ('aaaaaaaa-0352-4000-8000-000000000011', 'aaaaaaaa-0352-4000-8000-000000000011/aaaaaaaa-0352-4000-8000-000000000099/beskrivning.md', 'beskrivning.md', 'md', 100, repeat('3', 64));
select set_config('zeus.projektfil_fn', '', false);
SQL
echo "352 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 352 ($FORE_K)"

# ---------------------------------------------------------------- 2. driftens läge och det driftlika provet
# Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>". $2 fore eller efter.
REPRO=5
repro() {
  $Q -At -v lage="$2" -d "$1" <<'SQL' 2>&1 | grep '^repro ' || true
\set P '\'aaaaaaaa-0352-4000-8000-000000000001\''
\set F '\'aaaaaaaa-0352-4000-8000-000000000011\''
select set_config('request.jwt.claims', '', false) is null;
create temp table sv as select zeus_projektforstaelse_svep() as n;
select 'repro inskriven ' || case when (select count(*) from zeus_projekt_forstaelse where project_id in (:P::uuid, :F::uuid)) = 2
  then 'ok' else 'FEL svepet skrev inte in projekten' end;
-- Före 352: idéprojektet får frågan om ägarfil, ingen omgång och ingen analys. Efter 352: omgången ide/kort och analysen.
select 'repro ideprojektet ' || case
  when :'lage' = 'fore' and exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid and b.bunt = 'projekt_las_hinder'
                                     and b.status = 'vantar' and b.rubrik like 'Underlag saknas för %')
       and (select omgang from zeus_projekt_underlag_ko where project_id = :P::uuid) = 0
       and not exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :P || ']%') then 'ok'
  when :'lage' = 'efter' and exists (select 1 from zeus_projekt_utdrag u where u.project_id = :P::uuid and u.omgang = 1 and u.kalla = 'ide'
                                      and u.sokvag = 'ide/kort' and strpos(u.text, 'Prov 352: valet av elområde sparas.') > 0)
       and (select omgang || '/' || behovs from zeus_projekt_underlag_ko where project_id = :P::uuid) = '1/false'
       and exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :P || '] omgång 1 %'
                     and strpos(t.goal, '=== IDE: ide/kort (') > 0)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid and b.bunt = 'projekt_las_hinder' and b.status = 'vantar') then 'ok'
  else 'FEL ' || coalesce((select omgang || '/' || behovs from zeus_projekt_underlag_ko where project_id = :P::uuid), 'ingen kö') || ' frågor '
       || (select count(*) from zeus_agarbeslut b where b.project_id = :P::uuid and b.bunt = 'projekt_las_hinder' and b.status = 'vantar') end;
select 'repro planeringen ' || case
  when :'lage' = 'fore' and zeus_nasta_plan_hinder(:P::uuid) like 'vantar: projektets baslinje behöver en ägarfil%' then 'ok'
  when :'lage' = 'efter' and coalesce(zeus_nasta_plan_hinder(:P::uuid), '') not like '%ägarfil%' then 'ok'
  else 'FEL ' || coalesce(zeus_nasta_plan_hinder(:P::uuid), 'inget hinder') end;
-- Molnet: idéprojektet tas aldrig (inget att läsa för molnet), filprojektet tas som förut.
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
create temp table ta as select zeus_projekt_underlag_ta(352001) as r;
select set_config('request.jwt.claims', '', false) is null;
select 'repro molnet ' || case when (select r ->> 'project_id' from ta) = :F
    and (select jsonb_array_length(r -> 'filer') from ta) = 1
  then 'ok' else 'FEL ' || coalesce((select r::text from ta), 'inget jobb') end;
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
create temp table ta2 as select zeus_projekt_underlag_ta(352002) as r;
select set_config('request.jwt.claims', '', false) is null;
select 'repro molnet_ide ' || case when (select r from ta2) is null and zeus_underlag_start_vantar() is distinct from :P::uuid
  then 'ok' else 'FEL ' || coalesce((select r::text from ta2), '-') end;
SQL
}
kopia "$DB" "${DB}_r0"
ut=$(repro "${DB}_r0" fore)
slang "${DB}_r0"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "driftens läge återskapades inte ($n/$REPRO): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
kopia "$DB" "${DB}_fore"
schema "${DB}_fore" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")
R0=$(roda "$DB")
echo "352 OK: driftens läge återskapat (idéprojektet får bara frågan om ägarfil, ingen omgång, ingen analys); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 352, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M352"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "352 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "352 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_underlag_finns(uuid)'::regprocedure), 'not f.radering_begard', 'true'); end \$m\$;" \
  'zeus_spärr: 352: okänd källa för public.zeus_underlag_finns(uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projektforstaelse_svep()'::regprocedure), 'return 0;', 'return 1;'); end \$m\$;" \
  'zeus_spärr: 352: okänd källa för public.zeus_projektforstaelse_svep()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)'::regprocedure), 'between 20 and 300', 'between 10 and 300'); end \$m\$;" \
  'zeus_spärr: 352: okänd källa för public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_rokprov_baslinje_350()'::regprocedure), 'rulla constant', 'rulla2 constant text := null; rulla constant'); end \$m\$;" \
  'zeus_spärr: 352: okänd källa för public.zeus_selftest_rokprov_baslinje_350()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_projektimport_237()'::regprocedure), '''zeus.fore265_prov'', ''1''', '''zeus.fore265_prov'', ''0'''); end \$m\$;" \
  'zeus_spärr: 352: okänd källa för public.zeus_selftest_projektimport_237()'
stopp "grant execute on function zeus_projektforstaelse_svep() to service_role;" \
  'zeus_spärr: 352: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_projektforstaelse_svep()'
stopp "create function zeus_ide_kalla_352(uuid) returns uuid language sql as \$f\$ select null::uuid \$f\$;" \
  'zeus_spärr: 352: okänd källa för public.zeus_ide_kalla_352(uuid)'
stopp "alter table zeus_projekt_utdrag drop constraint zeus_projekt_utdrag_kalla_check, add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil', 'annat'));" \
  'zeus_spärr: 352: okänd kontroll på zeus_projekt_utdrag.kalla'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_rokprov_utan_baslinje_350(uuid)'::regprocedure), 'return false;', 'return null;'); end \$m\$;" \
  'zeus_spärr: 352 kräver 350:s zeus_rokprov_utan_baslinje_350'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
test "$(kontroll "$DB")" = "$KONTROLL_FORE" || fel 'kontrollen ändrades trots stoppen'
echo '352 OK: stopp vid okänd källa i var och en av de fem, ändrad ACL, en okänd hjälpare, en okänd kontroll och ett okänt 350-undantag, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M352"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR352:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR352:\(.*\)/\1/p' || true)
test "$t" = " 7/7 7/7" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
test "$(kontroll "$DB")" = "$KONTROLL_FORE" || fel 'torrkörningen lämnade kontrollen ändrad'
echo "352 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 352 två gånger
$Q -1 -d "$DB" -f "$M352" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '352 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 352: $(kallor "$DB")"
test "$(kontroll "$DB")" = "$KONTROLL_EFTER" || fel "kontrollen efter 352: $(kontroll "$DB")"
$Q -1 -d "$DB" -f "$M352" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '352 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | sed -n '12,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '12,$p')" || fel 'en annan befintlig funktion än de fem ändrades'
for i in 1 2 3 4 5; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
for i in 6 7 8 9 10 11; do
  case "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" in
    '{postgres=X/postgres}|postgres|false|'?'|search_path=public') ;;
    *) fel "en ny funktions rättigheter: $(printf '%s\n' "$EFTER" | sed -n "${i}p")" ;;
  esac
done
r=$(monster "$DB"); test "$r" = 1111111 || fel "självtestet efter 352: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "berörda sviter ändrades: före '$R0', efter '$R1'"
for s in projektimport_237 rokprov_baslinje_350 baslinje_263 elpris_bort; do
  r=$(svit "$DB" "zeus_selftest_$s"); [ "${r%/*}" = "${r#*/}" ] || fel "zeus_selftest_$s efter 352: $r"
done
echo "352 OK: 352 två gånger (samma avtryck, bara de fem ändrade, samma rättigheter), självtestet 7/7, 237, 263, 350 och 071 gröna, inga nya röda bland de berörda sviterna"

# ---------------------------------------------------------------- 6. det driftlika provet
kopia "$DB" "${DB}_x"
ut=$(repro "${DB}_x" efter)
slang "${DB}_x"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "det driftlika provet ($n/$REPRO): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "352 OK: det driftlika provet $n/$REPRO (idéprojektet får ide/kort och analysen, ingen fråga, planeringen väntar inte på en ägarfil, molnet tar filprojektet men aldrig idéprojektet)"
test "$(avtryck "$DB")" = "$EFTER" || fel 'det driftlika provet lämnade något kvar i mallen'

# ---------------------------------------------------------------- 7. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd ('237' för 237:s svit, 'repro' för det driftlika
# provet), $5 namn. Allt rullas tillbaka eller görs i en kopia.
MUT=0
andra() { printf "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('%s')); n text;
  begin n := replace(d, \$a\$%s\$a\$, \$b\$%s\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" "$1" "$2" "$3"; }
mutera() {
  MUT=$((MUT + 1))
  if [ "$1" = kontroll ]; then
    sats="alter table zeus_projekt_utdrag drop constraint zeus_projekt_utdrag_kalla_check, add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil'))"
  else
    sats=$(andra "$1" "$2" "$3")
  fi
  if [ "$4" = repro ]; then
    kopia "$DB" "${DB}_mut"
    $Q -d "${DB}_mut" -c "$sats" >/dev/null || fel "mutationen $5 gick inte att köra"
    ut=$(repro "${DB}_mut" efter)
    slang "${DB}_mut"
    n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
    [ "$n" != "$REPRO" ] || fel "mutationen $5 fångades inte av det driftlika provet"
    echo "352 OK: mutationen $5 fångas av det driftlika provet ($(printf '%s\n' "$ut" | grep -v ' ok$' | head -1 | cut -c1-120))"
    return
  fi
  if [ "$4" = 237 ]; then
    ut=$($Q -At -d "$DB" -c begin -c "$sats" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_projektimport_237()" -c rollback 2>&1) \
      || fel "mutationen $5 gick inte att köra: $ut"
    [ "${ut%/*}" != "${ut#*/}" ] || fel "mutationen $5 fångades inte av 237:s svit: $ut"
    echo "352 OK: mutationen $5 fångas av 237:s svit ($ut)"
    return
  fi
  ut=$($Q -At -d "$DB" -c begin -c "$sats" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "352 OK: mutationen $5 fångas ($ut)"
}
mutera 'zeus_ide_kalla_352(uuid)' '     and not zeus_rokprov_utan_baslinje_350(p)
' '' 7 'idén utan sandlådans undantag'
mutera 'zeus_underlag_finns(uuid)' '      or zeus_ide_last_352(p))' '      )' 2 'underlaget utan idégrenen'
mutera kontroll - - 2 'kontrollen utan källan ide'
mutera 'zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)' "(u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort') or" "(u.kalla in ('repo', 'agarfil') or" 3 'citaten utan källan ide'
mutera 'zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)' "(u.kalla = 'ide' and u.sokvag = 'ide/kort')" "u.kalla = 'ide'" 3 'nuläget belagt ur efterfrågan'
mutera 'zeus_ide_text_352(uuid)' "              where x.k not in ('efterfragan', 'github')
" '' 2 'efterfrågan och GitHub-delen i ide/kort'
mutera 'zeus_ide_omgang_352(uuid)' 'v_text := left(v_text, 12000);' 'v_text := right(v_text, 12000);' 2 'kapningen i kriterierna i stället för i kortet'
mutera 'zeus_ide_omgang_352(uuid)' 'if not found or not (k.behovs or k.omgang < 1)' 'if not found' 4 'omgången utan idempotensvillkoret'
mutera 'zeus_ide_omgang_352(uuid)' "if p is null or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then" 'if p is null then' 4 'omgången utan nödstoppet'
mutera 'zeus_ide_omgang_352(uuid)' '     or zeus_underlag_finns(p) then' '     then' 5 'omgången trots en ägarfil'
mutera 'zeus_projektforstaelse_svep()' 'if zeus_ide_omgang_352(r.project_id) is not null then n := n + 1; end if;' 'null;' 2 'svepet utan idéns omgång'
mutera 'zeus_ide_kalla_352(uuid)' "and i.kalla <> 'import'" '' 6 'idén med importens platshållare'
mutera 'zeus_ide_omgang_352(uuid)' 'behovs = false, tagen_begaran' 'tagen_begaran' 2 'omgången som lämnar behovs'
mutera 'zeus_ide_last_352(uuid)' 'where k.project_id = p and not k.behovs and' 'where k.project_id = p and' 4 'idégrenen även när en ny begäran väntar'
mutera 'zeus_ide_kalla_352(uuid)' "and not exists (select 1 from zeus_projekt_infra x where x.project_id = p and (x.sjalv or x.importerad or x.status <> 'klar'))" '' 7 'idén för ett importerat repo'
mutera 'zeus_ide_kalla_352(uuid)' " or x.status <> 'klar'" '' 7 'idén för ett eget repo som inte är klart'
mutera 'zeus_selftest_projektimport_237()' "  perform set_config('zeus.fore352_prov', '1', true);
" '' 237 '237:s omslag utan världen före 352'
mutera 'zeus_underlag_finns(uuid)' '      or zeus_ide_last_352(p))' '      )' repro 'underlaget utan idégrenen (frågan om ägarfil i svepet)'
mutera 'zeus_projektforstaelse_svep()' 'if zeus_ide_omgang_352(r.project_id) is not null then n := n + 1; end if;' 'null;' repro 'svepet utan idéns omgång (frågan om ägarfil, ingen analys)'
echo "352 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_underlag_ide_352' and r.status = 'passed' and r.ok = 7 and r.totalt = 7")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 352:s svit är inte med och grön ($n)"
  echo '352 OK: nattpasset har sviten med och grön (7/7)'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A352" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget: $(avtryck "$DB" | head -5)"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
ut=$(repro "${DB}_fore" fore); n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "före-lägets kopia: $ut"
$Q -1 -d "$DB" -f "$A352" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M352" >/dev/null 2>&1 || fel '352 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '352 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 1111111 || fel "352 efter återställningen: $r"
# Med ett idéutdrag kvar: återställningen lägger kontrollen not valid, och 352 går att installera igen.
$Q -d "$DB" -c "select zeus_projektforstaelse_svep()" >/dev/null
test "$($Q -At -d "$DB" -c "select count(*) from zeus_projekt_utdrag where kalla = 'ide'")" = 1 || fel 'svepet skrev inget idéutdrag'
$Q -1 -d "$DB" -f "$A352" >/dev/null 2>&1 || fel 'återställningen med ett idéutdrag kvar'
test "$(kontroll "$DB")" = "$KONTROLL_FORE NOT VALID" || fel "kontrollen efter återställningen med idéutdrag: $(kontroll "$DB")"
test "$(kallor "$DB")" = "$FORE_K" || fel 'återställningen med idéutdrag gav inte före-lägets källor'
$Q -1 -d "$DB" -f "$M352" >/dev/null 2>&1 || fel '352 efter återställningen med idéutdrag'
r=$(monster "$DB"); test "$r" = 1111111 || fel "352 efter återställningen med idéutdrag: $r"
echo '352 OK: återställningen ger före-lägets schema och källor, en andra gång ändrar ingenting, 352 igen ger 7/7; med idéutdrag kvar blir kontrollen not valid och 352 går att installera igen'
# 360 återanvänder basen i en transaktion för att slippa bygga en andra databas.
if [ -f "$REPO/supabase/migrations/360_rokprov_lagevy.sql" ]; then
  $Q -d "$DB" -f "$DIR/rokprov_lagevy_360.sql" || fel 'projektlägesprovet för 360'
fi
echo 'prov 352: ok'
