#!/bin/sh
# 364: arbetsfördelaren och självständighetsmåttet (Tobias 2026-11-25). Bara kastbara lokala databaser (zeus_selftest*).
# Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 364).
# 1. Basen har källorna från före 364 (md5(pg_get_functiondef) i en PG16-kedja): zeus_parallelbygge_fyll (212), och de
#    som 364 inte ändrar men bygger på: zeus_projekt_dispatch (210/343) och 042:s zeus_uppdrag_forsok_guard.
# 2. Driftens läge före 364: ett [PROJEKT]-uppdrag i arbetsytan projekt (som 5f5f21d6) ligger kvar i kö utan exekverare,
#    och fyllningen gör ingenting åt det.
# 3. Stopp innan något ändras: okänd källa i fyllningen och 042:s vakt, ändrad ACL, en okänd ny funktion, en annan
#    trigger med samma namn, ett okänt kommando i dispatchens cron-jobb, ett avstängt jobb, ett jobb som en annan roll äger
#    och två jobb med samma namn (cron.job som i pg_cron: unikt på namn och roll).
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 5. 364 två gånger: samma avtryck, bara fyllningen ändrad bland de befintliga, självtestet 8/8 och inga nya röda bland
#    självtesterna. Med ett cron.job som i pg_cron (jobid, username, active, unikt på namn och roll; cron.schedule gör upsert
#    på namn och roll, cron.alter_job ändrar på id): dispatcharnas kommandon får villkoret med exakt ett jobb per namn,
#    självtestet är 8/8, och återställningen ger 081:s och 097:s kommandon igen; komponentjobbet får saknas; en 364 som
#    använder cron.schedule på ett jobb som en annan roll äger stoppas av efterkontrollen (två jobb med namnet).
# 6. Det driftlika provet: fyllningen avbryter uppdraget vid första svepet och öppnar ärendet hos zeus, nästa minut
#    sveps inget, dispatchen skapar inget nytt [PROJEKT]-uppdrag; familjebytet med en annan familj (växelns val ersatt
#    av en stubbe i en kopia), en omstart efter bytet lämnas åt 042, och det andra misslyckandet som ärende hos claude.
#    Ägarens uppdrag från godkännandet (gammalt mandat) och ett uppdrag med en V5-pilot avbryts inte; dispatchens gör det.
#    Köärendet för ett projektuppdrag är hos claude, och stängt medan uppdraget ligger kvar i kö öppnas det inte igen.
# 6b. Vyn mot den gamla formen (13b2dc25) på driftlika data: samma tal i de oförändrade kolumnerna, varje tabell läses en
#    gång, och den beräknade kostnaden (EXPLAIN) är lägre.
# 7. Mutationer: varje försvagad eller borttagen del fångas av självtestet (V5-pilotvillkoret och 042:s omförsök utan annan
#    familj också av det driftlika provet i 6).
# 7b. Driftens läge före installationen (rättat 2026-11-26: torrkörningen mot drift gav 6/8, CI 8/8). En egen kopia av
#    basen med driftens data, lagda FÖRE 364: molnexekveraren på (exekverare.molnet, exekverare.via_vaxel, zeus-cloud
#    påslagen, ingen annan arbetare, ingen med förmågan projekt, zeus_moln_hinder null), tre valbara modellfamiljer med
#    färska skriva-kvitton (zeus_utredning_valj_modell väljer en annan familj), ägarens [PROJEKT]-uppdrag i kö i arbetsytan
#    projekt (från godkännandet, created_at = mandatets godkand_at, två dygn gammalt), fyra aktiva projekt till med
#    planhinder, avslutade projekt- och planeringsuppdrag, bygge.planera_auto true, projekt.uppdrag_per_dygn 1, öppna
#    ärenden från andra vakter, och dispatcharnas cron-jobb. 364 installeras i en transaktion (efterkontrollen kör
#    självtestet, som i driftens torrkörning) och ska ge 8/8. Mutationerna visar att grenarna som bara körs med driftens
#    data är med: självtestets gamla "= any ((select ...))", köfixturen med molnet på, kön utan molnvillkoret och
#    familjebytet utan uteslutna eller modell. Sedan ett riktigt svep (köärendet för ägarens uppdrag, en planering, en
#    begärd molnkörning) och ett riktigt familjeärende vars orsak är borta: självtestet är fortfarande 8/8.
# 8. Nattpasset (322): sviten är med och grön.
# 9. Återställningen: en okänd källa stoppar den; sedan exakt före-lägets schema, källor och inställningar; en andra
#    gång ändrar ingenting; 364 igen ger 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '364 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_ford364_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M364="$REPO/supabase/migrations/364_arbetsfordelare.sql"
A364="$REPO/supabase/rollback/364_arbetsfordelare.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "364 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_arbetsfordelare_364()'
FORE_K='527cc0141c0af82cf6be7e3e28740aaf 20ae529d987c69022ca80652abd2b48f 94fa7c6c5fd7c0236852f7f984c54a2c'
EFTER_K='ed529829fce0d932640d8c7bab41cf57 20ae529d987c69022ca80652abd2b48f 94fa7c6c5fd7c0236852f7f984c54a2c'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['zeus_parallelbygge_fyll()', 'zeus_projekt_dispatch()', 'zeus_uppdrag_forsok_guard()']) with ordinality u(s, o)"; }
# De ersatta och de nya funktionerna, med källa och rättigheter, sedan de som 364 läser.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['zeus_parallelbygge_fyll()', 'zeus_projekt_dispatch()',
                    'zeus_projekt_exekverare_finns_364()', 'zeus_fordelare_modellfel_364(text)', 'zeus_fordelare_lediga_364()',
                    'zeus_fordelare_projekt_364()', 'zeus_fordelare_planera_364()', 'zeus_fordelare_ko_364()', 'zeus_fordelare_svep_364()',
                    'zeus_uppdrag_familj_364()', '$ST', 'zeus_fordelare_avbrytbart_364(uuid)', 'zeus_fordelare_stang_364()',
                    'zeus_uppdrag_forsok_guard()', 'zeus_byggplan_planera()', 'zeus_moln_hinder(uuid)', 'zeus_moln_bygghinder(uuid)',
                    'zeus_arende_oppna(jsonb)', 'zeus_utredning_valj_modell(jsonb)', 'zeus_projekt_uppdrag(uuid,text)',
                    'zeus_moln_nasta_uppdrag()', 'zeus_moln_begar_intern()'])
  with ordinality u(s, o)"; }
triggrar() { $Q -At -d "$1" -c "select string_agg(t.tgname || ':' || t.tgfoid::regproc || ':' || t.tgtype || ':' || t.tgenabled::text, ',' order by t.tgname)
  from pg_trigger t where t.tgrelid = 'agent_tasks'::regclass and not t.tgisinternal"; }
installningar() { $Q -At -d "$1" -c "select md5(string_agg(nyckel || '=' || varde::text || '=' || standard::text, '|' order by nyckel)) from zeus_installningar"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# Hela självtestkatalogen (utom 364:s eget): röda före och efter jämförs.
roda() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_arbetsfordelare_364' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
# cron.job och cron.schedule/alter_job som i pg_cron 1.6: unikt på (jobname, username); schedule gör upsert på namn och
# roll (current_user), alter_job ändrar ett jobb på dess id. $1: jobben som SQL-rader (jobname, schedule, command, username, active).
cronstubbe() { cat <<SQL
create table cron.job (jobid bigint generated always as identity primary key, schedule text not null, command text not null,
  nodename text not null default 'localhost', nodeport int not null default 5432, database text not null default current_database(),
  username text not null default current_user, active boolean not null default true, jobname text, unique (jobname, username));
drop function if exists cron.schedule(text, text, text);
create function cron.schedule(job_name text, schedule text, command text) returns bigint language sql as \$f\$
  insert into cron.job (jobname, schedule, command) values (job_name, schedule, command)
  on conflict (jobname, username) do update set schedule = excluded.schedule, command = excluded.command returning jobid \$f\$;
create or replace function cron.alter_job(job_id bigint, schedule text default null, command text default null, database text default null,
  username text default null, active boolean default null) returns void language plpgsql as \$f\$
begin
  update cron.job j set schedule = coalesce(alter_job.schedule, j.schedule), command = coalesce(alter_job.command, j.command),
         database = coalesce(alter_job.database, j.database), username = coalesce(alter_job.username, j.username),
         active = coalesce(alter_job.active, j.active)
   where j.jobid = job_id;
  if not found then raise exception 'Could not find valid entry for job %', job_id; end if;
end \$f\$;
insert into cron.job (jobname, schedule, command, username, active) values $1;
SQL
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
# Driftens fall: ett aktivt projekt med ett [PROJEKT]-uppdrag skapat i går, ingen datorarbetare påslagen.
fixtur_5f5f() { $Q -At -d "$1" <<'SQL'
update agent_workers set enabled = false where name <> 'zeus-cloud';
insert into board_projects (name, thesis, status, phase, next_action, slug)
values ('Firecrawl 364', 'Prov 364: som firecrawl i drift.', 'aktiv', 'Validering', 'Prov 364.', 'firecrawl-364');
select set_config('zeus.projekt_fn', '1', false);
insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
select '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet firecrawl-364 i mappen firecrawl-364/ med projekt_lage som underlag.',
       (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 25, b.id, 'bygg', now() - interval '1 day'
  from board_projects b where b.slug = 'firecrawl-364'
returning id;
SQL
}

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 364): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/357_fasgrind_agaren_avgor.sql$' "$TMP/ordning" || fel 'basen saknar 357'
! grep -q '364_' "$TMP/ordning" || fel 'basen har redan 364'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte de från före 364: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null and to_regclass('zeus_sjalvstandighet_dygn') is null")" = t \
  || fel 'självtestet eller vyn finns redan'
echo "364 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 364 ($FORE_K)"

# ---------------------------------------------------------------- 2. driftens läge före 364
kopia "$DB" "${DB}_fore"
t=$(fixtur_5f5f "${DB}_fore" | grep -E '^[0-9a-f-]{36}$')
$Q -d "${DB}_fore" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_fore" -c "select status from agent_tasks where id = '$t'")" = pending || fel 'före 364 ändrade fyllningen uppdraget'
test "$($Q -At -d "${DB}_fore" -c "select zeus_moln_nasta_uppdrag() is distinct from '$t'::uuid")" = t || fel 'före 364 valde molnet projektuppdraget'
slang "${DB}_fore"
FORE=$(avtryck "$DB")
FORE_T=$(triggrar "$DB")
FORE_I=$(installningar "$DB")
schema "$DB" >"$TMP/fore.sql"
R0=$(roda "$DB")
echo "364 OK: före 364 ligger ett [PROJEKT]-uppdrag i arbetsytan projekt kvar i kö (molnet väljer det inte, fyllningen gör inget); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M364"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "364 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "364 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_parallelbygge_fyll()'::regprocedure), 'exit when v is null;', 'exit when v is null or n > 9;'); end \$m\$;" \
  'zeus_spärr: 364: okänd källa för public.zeus_parallelbygge_fyll()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_uppdrag_forsok_guard()'::regprocedure), 'power(4, ', 'power(5, '); end \$m\$;" \
  'zeus_spärr: 364: okänd källa för public.zeus_uppdrag_forsok_guard()'
stopp "grant execute on function zeus_parallelbygge_fyll() to service_role;" \
  'zeus_spärr: 364: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_parallelbygge_fyll()'
stopp "create function zeus_fordelare_svep_364() returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  'zeus_spärr: 364: okänd källa för public.zeus_fordelare_svep_364()'
stopp "create function pg_temp.t364() returns trigger language plpgsql as \$f\$ begin return new; end \$f\$; create trigger zeus_uppdrag_zz_familj_364 before update on agent_tasks for each row execute function pg_temp.t364();" \
  'zeus_spärr: 364: en annan trigger heter zeus_uppdrag_zz_familj_364'
stopp "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch(); select 1', 'postgres', true)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch har inte sitt schema och kommando (081/097)'
stopp "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', false)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch är avstängt eller ägs av en annan roll än postgres'
stopp "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'supabase_admin', true)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch är avstängt eller ägs av en annan roll än postgres'
stopp "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true), ('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'supabase_admin', true)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch finns 2 gånger'
stopp "$(cronstubbe "('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', 'postgres', true)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch finns 0 gånger (rollen postgres ser alla jobb i cron.job)'
stopp "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true), ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', 'supabase_admin', true)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-komponenter är avstängt eller ägs av en annan roll än postgres'
stopp "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true), ('zeus-projekt-komponenter', '15 12 * * 3', 'select 1', 'postgres', true)")" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-komponenter har inte sitt schema och kommando (081/097)'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
test "$(triggrar "$DB")" = "$FORE_T" || fel 'triggrarna ändrades trots stoppen'
echo '364 OK: stopp vid okänd källa i fyllningen och 042:s vakt, ändrad ACL, en okänd ny funktion, en annan trigger med samma namn, ett okänt kommando i dispatcharnas cron-jobb, ett avstängt jobb, ett jobb som en annan roll äger (också komponentjobbet), två jobb med samma namn och ett saknat dispatchjobb (rollen ser alla jobb), innan något ändras'
kopia "$DB" "${DB}_cron"
kopia "$DB" "${DB}_lage"  # 7b: driftens läge läggs före installationen

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M364"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR364:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR364:\(.*\)/\1/p' || true)
test "$t" = " 8/8 8/8" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
schema "$DB" | cmp -s - "$TMP/fore.sql" || fel 'torrkörningen lämnade schemat ändrat'
echo "364 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 364 två gånger
inst "$DB" "$M364" '364 gick inte att installera'
EFTER=$(avtryck "$DB")
EFTER_T=$(triggrar "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 364: $(kallor "$DB")"
inst "$DB" "$M364" '364 gick inte att installera en andra gång'
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(triggrar "$DB")" = "$EFTER_T" || fel 'den andra installationen ändrade triggrarna'
test "$(printf '%s\n' "$FORE" | sed -n '2p;14,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '2p;14,$p')" || fel 'en annan befintlig funktion än fyllningen ändrades'
for i in 1; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
for i in 3 4 5 6 7 8 9 10 11 12 13; do
  printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-3 | grep -qx '{postgres=X/postgres}|postgres' \
    || fel "en ny funktion har fel ägare eller ACL: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
test "$(printf '%s' "$EFTER_T" | tr ',' '\n' | grep -v '^zeus_uppdrag_zz_familj_364:' | paste -sd, -)" = "$FORE_T" || fel "en befintlig trigger ändrades: $EFTER_T"
printf '%s' "$EFTER_T" | tr ',' '\n' | grep -qx 'zeus_uppdrag_zz_familj_364:zeus_uppdrag_familj_364:19:O' || fel "triggern saknas eller har fel form: $EFTER_T"
test "$($Q -At -d "$DB" -c "select c.reloptions::text || '|' || c.relacl::text from pg_class c where c.oid = 'zeus_sjalvstandighet_dygn'::regclass")" \
  = '{security_invoker=true}|{postgres=arwdDxt/postgres,authenticated=r/postgres}' || fel 'vyn har fel rättigheter'
test "$($Q -At -d "$DB" -c "select string_agg(nyckel || '=' || varde::text, ' ' order by nyckel) from zeus_installningar where nyckel like 'fordelare.%' and nyckel <> 'fordelare.modellfel'")" \
  = 'fordelare.ko_max_min=30 fordelare.max_nya_per_svep=10 fordelare.pa=true' || fel 'inställningarna har fel värden'
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 364: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
for s in $R1; do
  case " $R0 " in *" $s "*) ;; *) fel "en ny röd svit efter 364: $s (före '$R0', efter '$R1')" ;; esac
done
echo "364 OK: 364 två gånger (samma avtryck, bara fyllningen ändrad, samma rättigheter, en ny trigger efter 042:s vakt, vyn bara för authenticated), självtestet 8/8; röda sviter efter: '${R1:-inga}'"

# Dispatcharnas cron-jobb som i drift (pg_cron: unikt på namn och roll, alter_job på id).
kopia "${DB}_cron" "${DB}_cron2"
kopia "${DB}_cron" "${DB}_cron3"
$Q -d "${DB}_cron" >/dev/null <<SQL
$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true), ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', 'postgres', true), ('zeus-parallelbygge-fyll', '* * * * *', 'select zeus_parallelbygge_fyll()', 'postgres', true)")
SQL
jobb() { $Q -At -d "$1" -c "select string_agg(jobid || '=' || jobname || '=' || schedule || '=' || command || '=' || username || '=' || active, ' | ' order by jobname, jobid) from cron.job"; }
J0=$(jobb "${DB}_cron")
inst "${DB}_cron" "$M364" '364 gick inte att installera med cron.job'
test "$(jobb "${DB}_cron")" = '3=zeus-parallelbygge-fyll=* * * * *=select zeus_parallelbygge_fyll()=postgres=true | 1=zeus-projekt-dispatch=15 7 * * *=select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()=postgres=true | 2=zeus-projekt-komponenter=15 12 * * 3=select zeus_projekt_komponent_dispatch() where zeus_projekt_exekverare_finns_364()=postgres=true' \
  || fel "dispatcharnas cron-jobb efter 364: $(jobb "${DB}_cron")"
r=$(monster "${DB}_cron"); test "$r" = 11111111 || fel "självtestet med cron.job: $r"
inst "${DB}_cron" "$M364" '364 gick inte att installera en andra gång med cron.job'
test "$($Q -At -d "${DB}_cron" -c "select count(*) from cron.job")" = 3 || fel 'den andra installationen lade till ett cron-jobb'
inst "${DB}_cron" "$A364" 'återställningen gick inte att köra med cron.job'
test "$(jobb "${DB}_cron")" = "$J0" || fel "återställningen gav inte 081:s och 097:s cron-jobb: $(jobb "${DB}_cron")"
inst "${DB}_cron" "$A364" 'återställningen gick inte att köra en andra gång med cron.job'
test "$(jobb "${DB}_cron")" = "$J0" || fel 'den andra återställningen ändrade cron-jobben'
slang "${DB}_cron"
# Komponentjobbet saknas: bara dispatchens jobb ändras.
$Q -d "${DB}_cron2" >/dev/null <<SQL
$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true)")
SQL
inst "${DB}_cron2" "$M364" '364 gick inte att installera utan komponentjobbet'
test "$(jobb "${DB}_cron2")" = '1=zeus-projekt-dispatch=15 7 * * *=select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()=postgres=true' \
  || fel "dispatchens cron-jobb utan komponentjobbet: $(jobb "${DB}_cron2")"
r=$(monster "${DB}_cron2"); test "$r" = 11111111 || fel "självtestet utan komponentjobbet: $r"
slang "${DB}_cron2"
# Stubben fångar dubbla jobb: en 364 utan rollkontroll som använder cron.schedule på ett jobb som en annan roll äger ger
# ett andra jobb, och efterkontrollen (exakt ett jobb med namnet) stoppar den.
$Q -d "${DB}_cron3" >/dev/null <<SQL
$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'supabase_admin', true)")
SQL
sed -e "s/where jobname = \$1 and active and username = current_user' into v using r.namn;/where jobname = \$1 and active' into v using r.namn;/" \
    -e "s/where jobname = \$1 and active and username = current_user and schedule = \$2 and command in (\$3, \$4)'/where jobname = \$1 and active and schedule = \$2 and command in (\$3, \$4)'/" \
    -e "s/perform cron.alter_job(job_id := v_id, command := v_ny);/perform cron.schedule(r.namn, r.tid, v_ny);/" "$M364" >"$TMP/m364_schedule.sql"
test "$(grep -c 'perform cron.schedule(r.namn, r.tid, v_ny);' "$TMP/m364_schedule.sql")" = 1 || fel 'mutanten med cron.schedule byggdes inte'
if ut=$(PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "${DB}_cron3" -f "$TMP/m364_schedule.sql" 2>&1); then
  fel '364 med cron.schedule på ett jobb som en annan roll äger gick igenom'
fi
case "$ut" in *'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch finns 2 gånger efter ändringen'*) ;; *) fel "mutanten med cron.schedule stoppade av annat skäl: $ut" ;; esac
test "$($Q -At -d "${DB}_cron3" -c "select count(*) from cron.job")" = 1 || fel 'den stoppade mutanten lämnade ett andra jobb'
slang "${DB}_cron3"
echo '364 OK: med cron.job som i pg_cron får dispatcharnas jobb villkoret med cron.alter_job (exakt ett jobb per namn, två installationer), självtestet är 8/8, komponentjobbet får saknas, återställningen ger 081:s och 097:s kommandon igen, och en 364 med cron.schedule på en annan rolls jobb stoppas av efterkontrollen'

# ---------------------------------------------------------------- 6. det driftlika provet
kopia "$DB" "${DB}_drift"
t=$(fixtur_5f5f "${DB}_drift" | grep -E '^[0-9a-f-]{36}$')
n0=$($Q -At -d "${DB}_drift" -c "select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKT]%'")
$Q -d "${DB}_drift" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select status from agent_tasks where id = '$t'")" = cancelled || fel 'första svepet avbröt inte projektuppdraget'
a=$($Q -At -d "${DB}_drift" -c "select a.ansvarig || '|' || a.klass || '|' || a.status || '|' || a.antal from zeus_arende a join board_projects b on b.id = a.project_id
  where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || b.id and b.slug = 'firecrawl-364'")
test "$a" = 'zeus|arbete|oppen|1' || fel "ärendet hos zeus saknas: '$a'"
$Q -At -d "${DB}_drift" -c "select beskrivning from zeus_arende where kalla = 'fordelare' and signatur like 'fordelare364:projekt:%'" | grep -q 'Vägen framåt: ' || fel 'ärendet saknar vägen framåt'
test "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_fordelare_logg")" = 1 || fel 'svepet loggades inte en gång'
$Q -d "${DB}_drift" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_fordelare_logg")" = 1 || fel 'fyllningen svepte igen inom tio minuter'
$Q -d "${DB}_drift" -c "update zeus_fordelare_logg set at = at - interval '10 minutes'" >/dev/null
$Q -d "${DB}_drift" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_fordelare_logg")" = 2 || fel 'fyllningen svepte inte efter tio minuter'
$Q -d "${DB}_drift" -c "select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKT]%'")" = "$n0" || fel 'dispatchen skapade ett [PROJEKT]-uppdrag utan exekverare'
slang "${DB}_drift"
# Familjebytet med en annan familj: växelns val ersätts i en kopia av en stubbe som väljer stubfamilj när den inte är inblandad.
kopia "$DB" "${DB}_familj"
r=$($Q -At -d "${DB}_familj" <<'SQL'
create or replace function zeus_utredning_valj_modell(p_inblandade jsonb) returns jsonb language sql stable as $f$
  select case when p_inblandade -> 'leverantorer' ? 'stubfamilj' then null
              else '{"leverantor": "stubfamilj", "modell": "stub-1", "avslappad": false}'::jsonb end $f$;
insert into agent_workers (name, enabled) values ('prov-364', false);
select set_config('prov.arende', (select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_fordelare', 'signatur', 'prov364:familj',
  'ansvarig', 'claude', 'rubrik', 'Prov 364', 'beskrivning', 'Prov 364.')))::text, false);
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 364 utredning', (select id from zeus_workspaces where slug = 'zeus'));
select set_config('prov.task', (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 utredning')::text, false);
insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
values (current_setting('prov.arende')::uuid, 1, current_setting('prov.task')::uuid, 'anthropic', 'claude-sonnet-5-5', 20);
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'claude-sonnet-5-5: HTTP 529 overloaded_error' where id = current_setting('prov.task')::uuid;
select t.status || '|' || t.i_felko || '|' || u.leverantor || '/' || u.modell || '|' || array_to_string(u.uteslutna, ',')
       || '|' || (select count(*) from zeus_familjebyte_364 f where f.task_id = t.id and f.fran_familj = 'anthropic' and f.till_familj = 'stubfamilj')
  from agent_tasks t join zeus_utredning u on u.task_id = t.id where t.id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'stub-1: HTTP 500 api_error' where id = current_setting('prov.task')::uuid;
select t.status || '|' || t.i_felko || '|' || (select a.ansvarig || '/' || a.status from zeus_arende a where a.kalla = 'fordelare'
       and a.signatur = 'fordelare364:familj:' || t.id) from agent_tasks t where t.id = current_setting('prov.task')::uuid;
SQL
)
test "$(printf '%s\n' "$r" | grep '|' | sed -n 1p)" = 'pending|false|stubfamilj/stub-1|anthropic|1' || fel "familjebytet: $(printf '%s\n' "$r" | grep '|' | sed -n 1p)"
test "$(printf '%s\n' "$r" | grep '|' | sed -n 2p)" = 'failed|true|claude/oppen' || fel "det andra misslyckandet: $(printf '%s\n' "$r" | grep '|' | sed -n 2p)"
slang "${DB}_familj"
# En omstart efter bytet (running -> pending, [avbrutet av omstart]) lämnas åt 042: inget ärende, uppdraget ligger kvar i kö.
kopia "$DB" "${DB}_omstart"
r=$($Q -At -d "${DB}_omstart" <<'SQL'
create or replace function zeus_utredning_valj_modell(p_inblandade jsonb) returns jsonb language sql stable as $f$
  select case when p_inblandade -> 'leverantorer' ? 'stubfamilj' then null
              else '{"leverantor": "stubfamilj", "modell": "stub-1", "avslappad": false}'::jsonb end $f$;
insert into agent_workers (name, enabled) values ('prov-364', false);
select set_config('prov.arende', (select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_fordelare', 'signatur', 'prov364:omstart',
  'ansvarig', 'claude', 'rubrik', 'Prov 364', 'beskrivning', 'Prov 364.')))::text, false);
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 364 omstart', (select id from zeus_workspaces where slug = 'zeus'));
select set_config('prov.task', (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 omstart')::text, false);
insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
values (current_setting('prov.arende')::uuid, 1, current_setting('prov.task')::uuid, 'anthropic', 'claude-sonnet-5-5', 20);
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'claude-sonnet-5-5: HTTP 529 overloaded_error' where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'pending', claimed_by = null, claimed_at = null, error = '[avbrutet av omstart]' where id = current_setting('prov.task')::uuid;
select t.status || '|' || t.i_felko || '|' || (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t.id)
  from agent_tasks t where t.id = current_setting('prov.task')::uuid;
SQL
)
test "$(printf '%s\n' "$r" | grep '|' | tail -1)" = 'pending|false|0' || fel "omstarten efter familjebytet: $(printf '%s\n' "$r" | grep '|' | tail -1)"
slang "${DB}_omstart"
# N-M2: ingen annan familj (växelns val ersatt av en stubbe som aldrig ger någon). Ett tillfälligt modellfel som 042 lägger
# för omförsök lämnas åt 042 (inget ärende, inget byte); när det sedan fallerar till felkön blir det ett ärende hos claude.
# Mutationen som tvingar felkön också vid 042:s omförsök fångas.
ensam_prov() { $Q -At -d "$1" <<'SQL'
create or replace function zeus_utredning_valj_modell(p_inblandade jsonb) returns jsonb language sql stable as $f$ select null::jsonb $f$;
insert into agent_workers (name, enabled) values ('prov-364', false);
select set_config('prov.arende', (select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_fordelare', 'signatur', 'prov364:ensam',
  'ansvarig', 'claude', 'rubrik', 'Prov 364', 'beskrivning', 'Prov 364.')))::text, false);
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 364 ensam', (select id from zeus_workspaces where slug = 'zeus'));
select set_config('prov.task', (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 ensam')::text, false);
insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
values (current_setting('prov.arende')::uuid, 1, current_setting('prov.task')::uuid, 'anthropic', 'claude-sonnet-5-5', 20);
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'claude-sonnet-5-5: HTTP 529 overloaded_error' where id = current_setting('prov.task')::uuid;
select 'ett|' || t.status || '|' || t.i_felko || '|' || (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:familj:' || t.id)
       || '|' || (select count(*) from zeus_familjebyte_364 f where f.task_id = t.id)
  from agent_tasks t where t.id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'claude-sonnet-5-5: model_invalid' where id = current_setting('prov.task')::uuid;
select 'tva|' || t.status || '|' || t.i_felko || '|' || (select a.ansvarig || '/' || a.status from zeus_arende a where a.kalla = 'fordelare'
       and a.signatur = 'fordelare364:familj:' || t.id) from agent_tasks t where t.id = current_setting('prov.task')::uuid;
SQL
}
kopia "$DB" "${DB}_ensam"
r=$(ensam_prov "${DB}_ensam")
test "$(printf '%s\n' "$r" | grep '^ett|')" = 'ett|pending|false|0|0' || fel "utan annan familj tog 364 över 042:s omförsök: $(printf '%s\n' "$r" | grep '^ett|')"
test "$(printf '%s\n' "$r" | grep '^tva|')" = 'tva|failed|true|claude/oppen' || fel "utan annan familj i felkön: $(printf '%s\n' "$r" | grep '^tva|')"
slang "${DB}_ensam"
kopia "$DB" "${DB}_ensam_mut"
$Q -d "${DB}_ensam_mut" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_uppdrag_familj_364()'::regprocedure), 'elsif new.status = ''pending'' then', 'elsif false then'); end \$m\$" >/dev/null
r=$(ensam_prov "${DB}_ensam_mut")
test "$(printf '%s\n' "$r" | grep '^ett|')" = 'ett|failed|true|1|0' || fel "mutationen som tvingar felkön vid 042:s omförsök fångades inte: $(printf '%s\n' "$r" | grep '^ett|')"
slang "${DB}_ensam_mut"
echo "364 OK: utan annan familj lämnas 042:s omförsök åt 042 och felkön blir ett ärende hos claude; mutationen som tvingar felkön fångas"
# Ägarens uppdrag från godkännandet (mandatet och uppdraget i samma transaktion, båda gamla) och ett uppdrag som en
# riktad körning väntar på (V5-pilot) avbryts inte; dispatchens uppdrag gör det. 073:s zeus_ide_guard stängs av i den
# kastbara kopian för att åldra mandatet; piloten läggs utan FK-triggrar (session_replication_role, bara i kopian).
agare_prov() { $Q -At -d "$1" <<'SQL'
update agent_workers set enabled = false where name <> 'zeus-cloud';
update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select set_config('prov.svar', zeus_ide_skapa('Prov 364 ägaren', jsonb_build_object(
  'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
  'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
  'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
  'stoppvillkor', 'Ingen försäljning efter 300 kr'), null)::text, false);
select set_config('request.jwt.claims', '', false);
update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (current_setting('prov.svar')::jsonb ->> 'rad_id')::uuid;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select set_config('prov.pid', (zeus_ide_godkann((current_setting('prov.svar')::jsonb ->> 'ide_id')::uuid,
  (select x.sha from zeus_ide_bedomningar x where x.ide_id = (current_setting('prov.svar')::jsonb ->> 'ide_id')::uuid order by x.version desc limit 1),
  60, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id'), false);
select set_config('request.jwt.claims', '', false);
select 'samma|' || (select count(*) from agent_tasks t join zeus_projektmandat m on m.project_id = t.projekt_id and m.godkand_at = t.created_at
                      where t.projekt_id = current_setting('prov.pid')::uuid and t.goal like '[TEXTLÄGE] [PROJEKT]%');
select set_config('prov.t', (now() - interval '1 day')::text, false);
alter table zeus_projektmandat disable trigger zeus_ide_guard;
update zeus_projektmandat set godkand_at = current_setting('prov.t')::timestamptz where project_id = current_setting('prov.pid')::uuid;
alter table zeus_projektmandat enable trigger zeus_ide_guard;
update agent_tasks set created_at = current_setting('prov.t')::timestamptz where projekt_id = current_setting('prov.pid')::uuid and goal like '[TEXTLÄGE] [PROJEKT]%';
select set_config('prov.agare', (select id from agent_tasks where projekt_id = current_setting('prov.pid')::uuid and status = 'pending' and goal like '[TEXTLÄGE] [PROJEKT]%')::text, false);
-- Ett andra projekt med ett uppdrag från dispatchen (inget mandat i samma transaktion) och en V5-pilot som väntar på det.
insert into board_projects (name, thesis, status) values ('Prov 364 V5', 'Prov 364.', 'aktiv');
select set_config('zeus.projekt_fn', '1', false);
insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
select '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet prov-364-v5', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, b.id, 'bygg',
       now() - interval '1 day' from board_projects b where b.name = 'Prov 364 V5';
insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
select '[TEXTLÄGE] [PROJEKT] Organisk marknadsföring för prov-364-v5', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, b.id, 'marknad',
       now() - interval '1 day' from board_projects b where b.name = 'Prov 364 V5';
select set_config('zeus.projekt_fn', '', false);
set session_replication_role = replica;
insert into zeus_v5_piloter (markor, titel, fraga_sha256, skill, bestallning_id, rad_id, bygg_task_id, lage)
select 'ZEUS_CLOUD_AUTH_V5_20261126', 'Prov 364 pilot', repeat('a', 64), 'prov', gen_random_uuid(), gen_random_uuid(), t.id, 'bygge'
  from agent_tasks t where t.goal = '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet prov-364-v5';
set session_replication_role = origin;
select zeus_fordelare_projekt_364();
select 'agare|' || (select status from agent_tasks where id = current_setting('prov.agare')::uuid)
  || '|' || (select status from agent_tasks where goal = '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet prov-364-v5')
  || '|' || (select status from agent_tasks where goal = '[TEXTLÄGE] [PROJEKT] Organisk marknadsföring för prov-364-v5');
SQL
}
kopia "$DB" "${DB}_agare"
r=$(agare_prov "${DB}_agare")
test "$(printf '%s\n' "$r" | grep '^samma|')" = 'samma|1' || fel "godkännandet lade inte uppdraget i samma transaktion som mandatet: $(printf '%s\n' "$r" | grep '^samma|')"
test "$(printf '%s\n' "$r" | grep '^agare|')" = 'agare|pending|pending|cancelled' || fel "ägarens uppdrag, V5-piloten och dispatchens uppdrag: $(printf '%s\n' "$r" | grep '^agare|')"
slang "${DB}_agare"
# N-L2: utan V5-pilotvillkoret avbryts uppdraget som en riktad körning väntar på.
kopia "$DB" "${DB}_agare_mut"
$Q -d "${DB}_agare_mut" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_fordelare_avbrytbart_364(uuid)'::regprocedure), 'where vp.bygg_task_id = p_task', 'where false and vp.bygg_task_id = p_task'); end \$m\$" >/dev/null
r=$(agare_prov "${DB}_agare_mut")
test "$(printf '%s\n' "$r" | grep '^agare|')" = 'agare|pending|cancelled|cancelled' || fel "mutationen utan V5-pilotvillkoret fångades inte: $(printf '%s\n' "$r" | grep '^agare|')"
slang "${DB}_agare_mut"
echo "364 OK: mutationen 'utan V5-pilotvillkoret' fångas (uppdraget med V5-pilot avbryts)"
# Köärendet för ett projektuppdrag (som en byggorder som väntar på en plats) är hos claude, och när en utredning har
# stängt det medan uppdraget ligger kvar i kö öppnar fyllningens svep inget nytt (inget nytt ärende, ingen ny utredning).
kopia "$DB" "${DB}_ko"
r=$($Q -At -d "${DB}_ko" <<'SQL'
insert into board_projects (name, thesis, status) values ('Prov 364 kö', 'Prov 364.', 'aktiv');
select set_config('zeus.projekt_fn', '1', false);
insert into agent_tasks (goal, workspace_id, budget_sek, projekt_id, projekt_typ, created_at)
select '[TEXTLÄGE] Prov 364 kö i projekt', (select id from zeus_workspaces where slug = 'zeus'), 1, b.id, 'bygg', now() - interval '1 day'
  from board_projects b where b.name = 'Prov 364 kö';
select set_config('zeus.projekt_fn', '', false);
select zeus_parallelbygge_fyll();
select set_config('prov.task', (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 kö i projekt')::text, false);
select 'ett|' || string_agg(a.ansvarig || '/' || a.status, ',') from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || current_setting('prov.task');
select zeus_arende_uppdatera(a.id, 'stangd', 'Prov 364: utredningen stängde.') from zeus_arende a
 where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || current_setting('prov.task') and a.status = 'oppen';
update zeus_fordelare_logg set at = at - interval '10 minutes';
select zeus_parallelbygge_fyll();
update zeus_fordelare_logg set at = at - interval '10 minutes';
select zeus_parallelbygge_fyll();
select 'tva|' || count(*) || '|' || string_agg(a.status, ',') || '|' || (select count(*) from zeus_fordelare_logg)
  from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || current_setting('prov.task');
SQL
)
test "$(printf '%s\n' "$r" | grep '^ett|')" = 'ett|claude/oppen' || fel "köärendet för projektuppdraget: $(printf '%s\n' "$r" | grep '^ett|')"
test "$(printf '%s\n' "$r" | grep '^tva|')" = 'tva|1|stangd|3' || fel "ett stängt köärende öppnades igen: $(printf '%s\n' "$r" | grep '^tva|')"
slang "${DB}_ko"
# N-M1: kö -> ärende -> taget och i felkön (364 löser ärendet) -> ägarens "kör igen" (042:281, nasta_forsok_at null) ->
# inget nytt ärende förrän fordelare.ko_max_min efter 364:s stängning, sedan ett nytt.
kopia "$DB" "${DB}_koigen"
r=$($Q -At -d "${DB}_koigen" <<'SQL'
insert into agent_workers (name, enabled) values ('prov-364-ko', false);
insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] Prov 364 kö igen', (select id from zeus_workspaces where slug = 'zeus'), now() - interval '2 hours');
select set_config('prov.task', (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 kö igen')::text, false);
select zeus_parallelbygge_fyll();
select 'ett|' || string_agg(a.status, ',' order by a.skapad_at) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || current_setting('prov.task');
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364-ko'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'ValueError: prov 364' where id = current_setting('prov.task')::uuid;
update zeus_fordelare_logg set at = at - interval '10 minutes';
select zeus_parallelbygge_fyll();
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select zeus_felko_atgard(current_setting('prov.task')::uuid, 'kor_igen');
select set_config('request.jwt.claims', '', false);
update zeus_fordelare_logg set at = at - interval '10 minutes';
select zeus_parallelbygge_fyll();
select 'tva|' || t.status || '|' || coalesce(t.nasta_forsok_at::text, 'null') || '|' || (select string_agg(a.status, ',' order by a.skapad_at) from zeus_arende a
       where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || t.id) from agent_tasks t where t.id = current_setting('prov.task')::uuid;
update zeus_arende set stangd_at = stangd_at - interval '31 minutes' where kalla = 'fordelare' and signatur = 'fordelare364:ko:' || current_setting('prov.task');
update zeus_fordelare_logg set at = at - interval '10 minutes';
select zeus_parallelbygge_fyll();
select 'tre|' || string_agg(a.ansvarig || '/' || a.status, ',' order by a.skapad_at) from zeus_arende a where a.kalla = 'fordelare' and a.signatur = 'fordelare364:ko:' || current_setting('prov.task');
SQL
)
test "$(printf '%s\n' "$r" | grep '^ett|')" = 'ett|oppen' || fel "köärendet i kedjan: $(printf '%s\n' "$r" | grep '^ett|')"
test "$(printf '%s\n' "$r" | grep '^tva|')" = 'tva|pending|null|lost' || fel "kör igen före fordelare.ko_max_min: $(printf '%s\n' "$r" | grep '^tva|')"
test "$(printf '%s\n' "$r" | grep '^tre|')" = 'tre|claude/lost,claude/oppen' || fel "kör igen gav inget nytt köärende efter fordelare.ko_max_min: $(printf '%s\n' "$r" | grep '^tre|')"
slang "${DB}_koigen"
echo "364 OK: ett uppdrag som togs, föll i felkön och kördes igen av ägaren får ett nytt köärende 30 minuter efter 364:s stängning, inte förr"
echo '364 OK: det driftlika provet: första svepet avbryter [PROJEKT]-uppdraget och öppnar ärendet hos zeus, fyllningen sveper var tionde minut, dispatchen skapar inget nytt; modellfelet byter familj (anthropic -> stubfamilj) och det andra misslyckandet blir ett ärende hos claude i felkön, en omstart efter bytet lämnas åt 042; ägarens uppdrag från godkännandet och ett uppdrag med V5-pilot avbryts inte, dispatchens gör det; köärendet för ett projektuppdrag är hos claude och öppnas inte igen efter att det stängts medan uppdraget ligger i kö'

# ---------------------------------------------------------------- 6b. vyn mot den gamla formen (13b2dc25)
kopia "$DB" "${DB}_vy"
$Q -d "${DB}_vy" >/dev/null <<'SQL'
create view public.zeus_sjalvstandighet_gammal_364 with (security_invoker = true) as
with tak as (
  select coalesce((select (x.varde #>> '{}')::int from public.zeus_installningar x where x.nyckel = 'bygge.max_parallel_globalt'), 4) as platser
), dagar as (
  select d::date as dag, (d::date::timestamp at time zone 'Europe/Stockholm') as fran,
         ((d::date + 1)::timestamp at time zone 'Europe/Stockholm') as till
    from generate_series((now() at time zone 'Europe/Stockholm')::date - 13, (now() at time zone 'Europe/Stockholm')::date, interval '1 day') d
), tal as (
  select g.dag, g.fran, g.till,
    (select count(*) from public.agent_tasks t where t.created_at >= g.fran and t.created_at < g.till)::integer as skapade,
    (select count(*) from public.agent_tasks t where t.status = 'completed' and t.completed_at >= g.fran and t.completed_at < g.till)::integer as klara,
    (select count(*) from public.agent_tasks t where t.felko_at >= g.fran and t.felko_at < g.till)::integer as fallerade,
    (select count(*) from public.zeus_agarbeslut b where b.besvarad_at >= g.fran and b.besvarad_at < g.till)::integer as agarbeslut,
    (select count(*) from public.zeus_sjalvandring s where s.skapad_at >= g.fran and s.skapad_at < g.till)::integer as zeus_beslut,
    round(greatest(0, (select platser from tak) * extract(epoch from (least(g.till, now()) - g.fran)) / 60
      - coalesce((select sum(extract(epoch from (least(coalesce(k.klar_at, now()), g.till) - greatest(coalesce(k.startad_at, k.begard_at), g.fran))) / 60)
                    from public.zeus_moln_korningar k
                   where k.byggorder_id is not null and coalesce(k.startad_at, k.begard_at) < g.till
                     and coalesce(k.klar_at, now()) > g.fran), 0)))::integer as tomma_platsminuter,
    coalesce((select sum(v.kostnad_sek) from public.zeus_vaxel_log v where v.created_at >= g.fran and v.created_at < g.till), 0)::numeric(12, 2) as kostnad_modeller_sek,
    coalesce((select sum(k.kostnad_sek) from public.zeus_moln_korningar k where k.klar_at >= g.fran and k.klar_at < g.till), 0)::numeric(12, 2) as kostnad_moln_sek
  from dagar g
)
select dag, skapade, klara, fallerade,
       case when klara + fallerade > 0 then round(fallerade::numeric / (klara + fallerade), 3) end as andel_fel,
       tomma_platsminuter, (select platser from tak) as platser,
       agarbeslut, zeus_beslut,
       case when agarbeslut + zeus_beslut > 0 then round(zeus_beslut::numeric / (agarbeslut + zeus_beslut), 3) end as andel_zeus_beslut,
       kostnad_modeller_sek, kostnad_moln_sek, (kostnad_modeller_sek + kostnad_moln_sek)::numeric(12, 2) as kostnad_sek
  from tal;
;
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 364 mall', (select id from zeus_workspaces where slug = 'zeus'));
set session_replication_role = replica;
insert into agent_tasks (goal, workspace_id, styrkontrakt_version, styrkontrakt_sha256, status, created_at, completed_at, felko_at, i_felko, felko_orsak)
select '[TEXTLÄGE] Prov 364 data ' || g, m.workspace_id, m.styrkontrakt_version, m.styrkontrakt_sha256,
       case g % 4 when 0 then 'completed' when 1 then 'failed' when 2 then 'cancelled' else 'pending' end,
       now() - (g % 20) * interval '1 day' - (g % 24) * interval '1 hour',
       case when g % 4 in (0, 2) then now() - (g % 20) * interval '1 day' + interval '1 hour' end,
       case when g % 4 = 1 then now() - (g % 20) * interval '1 day' end, g % 4 = 1,
       case when g % 8 = 2 then 'Avbrutet av arbetsfördelaren (364): prov.' end
  from generate_series(1, 20000) g, (select * from agent_tasks where goal = '[TEXTLÄGE] Prov 364 mall') m;
insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, created_at)
select (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'anthropic', 'prov', 0.25, now() - (g % 20) * interval '1 day' - (g % 24) * interval '1 hour'
  from generate_series(1, 20000) g;
insert into zeus_moln_korningar (task_id, forsok, status, begard_at, startad_at, klar_at, kostnad_sek, byggorder_id)
select (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 mall'), g, 'klar', now() - (g % 20) * interval '1 day',
       now() - (g % 20) * interval '1 day', now() - (g % 20) * interval '1 day' + interval '30 minutes', 1,
       case when g % 2 = 0 then gen_random_uuid() end
  from generate_series(1, 2000) g;
insert into zeus_sjalvandring (vad, nyckel, motivering, skapad_at)
select case when g % 2 = 0 then 'arende' else 'autonomi' end, 'prov364-' || g, 'Prov 364: motivering för vyprovet.', now() - (g % 20) * interval '1 day'
  from generate_series(1, 4000) g;
set session_replication_role = origin;
analyze;
SQL
# Samma tal i de kolumner som inte har ändrat betydelse (zeus_beslut räknar nu inte ärenden, andel_fel räknar avbrutna).
d=$($Q -At -d "${DB}_vy" -c "select count(*) from ((select dag, skapade, klara, fallerade, tomma_platsminuter, platser, agarbeslut, kostnad_modeller_sek, kostnad_moln_sek, kostnad_sek from zeus_sjalvstandighet_dygn
  except all select dag, skapade, klara, fallerade, tomma_platsminuter, platser, agarbeslut, kostnad_modeller_sek, kostnad_moln_sek, kostnad_sek from zeus_sjalvstandighet_gammal_364)
  union all (select dag, skapade, klara, fallerade, tomma_platsminuter, platser, agarbeslut, kostnad_modeller_sek, kostnad_moln_sek, kostnad_sek from zeus_sjalvstandighet_gammal_364
  except all select dag, skapade, klara, fallerade, tomma_platsminuter, platser, agarbeslut, kostnad_modeller_sek, kostnad_moln_sek, kostnad_sek from zeus_sjalvstandighet_dygn)) x")
test "$d" = 0 || fel "vyn och den gamla formen skiljer sig på $d rader"
test "$($Q -At -d "${DB}_vy" -c "select sum(zeus_beslut) || '|' || sum(avbrutna) from zeus_sjalvstandighet_dygn")" \
  = "$($Q -At -d "${DB}_vy" -c "select (select count(*) from zeus_sjalvandring where vad <> 'arende' and skapad_at >= ((now() at time zone 'Europe/Stockholm')::date - 13)::timestamp at time zone 'Europe/Stockholm') || '|' || (select count(*) from agent_tasks where status = 'cancelled' and felko_orsak like 'Avbrutet av arbetsfördelaren (364)%' and completed_at >= ((now() at time zone 'Europe/Stockholm')::date - 13)::timestamp at time zone 'Europe/Stockholm')")" \
  || fel 'zeus_beslut räknar ärenden eller avbrutna stämmer inte'
plan() { $Q -At -d "${DB}_vy" -c "explain (format json) select * from $1"; }
lasningar() { plan "$1" | grep -o '"Relation Name": "[a-z_]*"' | sort | uniq -c | awk '{print $NF "=" $1}' | tr -d '"' | paste -sd, -; }
kostnad() { plan "$1" | grep -o '"Total Cost": [0-9.]*' | head -1 | awk '{print $NF}'; }
NY_L=$(lasningar zeus_sjalvstandighet_dygn); GA_L=$(lasningar zeus_sjalvstandighet_gammal_364)
NY_K=$(kostnad zeus_sjalvstandighet_dygn); GA_K=$(kostnad zeus_sjalvstandighet_gammal_364)
for t in agent_tasks zeus_agarbeslut zeus_sjalvandring zeus_vaxel_log zeus_moln_korningar; do
  printf '%s\n' "$NY_L" | tr ',' '\n' | grep -qx "$t=1" || fel "vyn läser $t inte exakt en gång: $NY_L"
done
awk -v n="$NY_K" -v g="$GA_K" 'BEGIN { exit !(n * 4 < g) }' || fel "vyns beräknade kostnad $NY_K är inte under en fjärdedel av den gamla formens $GA_K"
slang "${DB}_vy"
echo "364 OK: vyn ger samma tal som den gamla formen i de oförändrade kolumnerna, zeus_beslut utan ärenden och avbrutna som räknat direkt; läsningar ny: $NY_L, gammal: $GA_L; beräknad kostnad ny $NY_K, gammal $GA_K"

# ---------------------------------------------------------------- 7. mutationer
mutera() {  # $1 namn, $2 SQL i en transaktion, $3 del som ska bli röd (1-8)
  m=$( { printf 'begin;\n%s\n' "$2"
         printf "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from public.$ST) x;\nrollback;\n"; } \
       | $Q -At -d "${MDB:-$DB}" 2>&1 | grep -E '^[01]{8}$' || true)
  case "$m" in
    ????????) [ "$(printf '%s' "$m" | cut -c"$3")" = 0 ] || fel "mutationen '$1' fångades inte i del $3 ($m)" ;;
    *) fel "mutationen '$1' gav inget mönster" ;;
  esac
  echo "364 OK: mutationen '$1' fångas ($m)"
}
ers() { printf "do \$m\$ begin execute replace(pg_get_functiondef('%s'::regprocedure), %s, %s); end \$m\$;" "$1" "$2" "$3"; }
vyers() { printf "do \$m\$ begin execute 'create or replace view zeus_sjalvstandighet_dygn with (security_invoker = true) as ' || replace(pg_get_viewdef('zeus_sjalvstandighet_dygn'::regclass), %s, %s); end \$m\$;" "$1" "$2"; }
mutera 'dispatchens cron-jobb utan villkor' "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true)")" 1
mutera 'komponentjobbet utan villkor' "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()', 'postgres', true), ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', 'postgres', true)")" 1
mutera 'dispatchens cron-jobb utan villkor (dispatchen)' "$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true)")" 3
mutera 'exekveraren finns alltid' "$(ers zeus_projekt_exekverare_finns_364\(\) "'w.enabled and'" "'true or w.enabled and'")" 3
mutera 'exekveraren finns aldrig' "$(ers zeus_projekt_exekverare_finns_364\(\) "'select exists'" "'select false and exists'")" 2
mutera 'exekveraren utan förmågan projekt' "$(ers zeus_projekt_exekverare_finns_364\(\) "' and ''projekt'' = any(coalesce(w.capabilities, ''{}''))'" "''")" 2
mutera 'projektuppdrag utan åldersgräns' "$(ers zeus_fordelare_projekt_364\(\) "'and a.created_at < now() - make_interval(mins => v_min)'" "''")" 2
mutera 'projektärendet hos claude' "$(ers zeus_fordelare_projekt_364\(\) "'''ansvarig'', ''zeus'''" "'''ansvarig'', ''claude'''")" 2
mutera 'ägarens uppdrag avbryts' "$(ers zeus_fordelare_avbrytbart_364\(uuid\) "'pm.godkand_at = a.created_at'" "'false'")" 3
mutera 'projektuppdrag utan avbrytbart-villkor' "$(ers zeus_fordelare_projekt_364\(\) "'and zeus_fordelare_avbrytbart_364(a.id)'" "''")" 2
mutera 'ärendena stängs aldrig' "$(ers zeus_fordelare_stang_364\(\) "'perform zeus_arende_uppdatera(a.id, ''lost'', a.utfall);'" "'null;'")" 2
mutera 'familjeärendet stängs i felkön' "$(ers zeus_fordelare_stang_364\(\) "'and x.status = ''failed'' and coalesce(x.i_felko, false)'" "'and false'")" 5
mutera 'fyllningen utan svep' "$(ers zeus_parallelbygge_fyll\(\) "'perform zeus_fordelare_svep_364();'" "'null;'")" 1
mutera 'planeringen utan platstak' "$(ers zeus_fordelare_lediga_364\(\) "'greatest(0, '" "'1 + greatest(0, '")" 4
mutera 'modellfel aldrig' "$(ers zeus_fordelare_modellfel_364\(text\) "'return p_fel ~*'" "'return false and p_fel ~*'")" 5
mutera 'familjebytet utan andra ärendet' "$(ers zeus_uppdrag_familj_364\(\) "'''Andra misslyckandet efter familjebytet (364): '''" "'''Andra försöket (364): '''")" 5
mutera 'omstart efter bytet blir ärende' "$(ers zeus_uppdrag_familj_364\(\) "'v_byten > 0 and new.status is distinct from'" "'false and new.status is distinct from'")" 5
mutera 'triggern av' 'alter table agent_tasks disable trigger zeus_uppdrag_zz_familj_364;' 1
mutera 'kön utan ärende' "$(ers zeus_fordelare_ko_364\(\) "'perform zeus_arende_oppna('" "'perform jsonb_typeof('")" 6
mutera 'köärendet hos zeus' "$(ers zeus_fordelare_ko_364\(\) "'''ansvarig'', ''claude'', ''signatur'', ''fordelare364:ko:'''" "'''ansvarig'', ''zeus'', ''signatur'', ''fordelare364:ko:'''")" 6
mutera 'stängt köärende öppnas igen' "$(ers zeus_fordelare_ko_364\(\) "'and z.stangd_at >= s.sedan)'" "'and false)'")" 6
mutera '364:s egen stängning undertrycker' "$(ers zeus_fordelare_ko_364\(\) "'and coalesce(z.utfall, '''') not in (v_auto, v_ater)'" "''")" 6
mutera 'i kö igen utan väntetid' "$(ers zeus_fordelare_ko_364\(\) "'and z.status = ''lost'' and z.utfall = v_auto)) as sedan'" "'and false)) as sedan'")" 6
mutera 'ingen bortre gräns' "$(ers zeus_fordelare_ko_364\(\) "'or (coalesce(x.nasta_forsok_at, x.created_at) < now() - interval ''24 hours'''" "'or (false'")" 6
mutera 'bortre gränsen mer än en gång per dygn' "$(ers zeus_fordelare_ko_364\(\) "'and z.skapad_at > now() - interval ''24 hours'''" "'and false'")" 6
mutera 'utan annan familj tvingas felkön' "$(ers zeus_uppdrag_familj_364\(\) "'elsif new.status = ''pending'' then'" "'elsif false then'")" 5
mutera 'köärendet löses aldrig' "$(ers zeus_fordelare_ko_364\(\) "'perform zeus_arende_uppdatera(a.id, ''lost'''" "'perform zeus_arende_uppdatera(a.id, ''oppen'''")" 6
mutera 'svepet under nödstopp' "$(ers zeus_fordelare_svep_364\(\) "'''nodstopp'') #>> ''{}'')::boolean, false)'" "'''nodstopp'') #>> ''{}'')::boolean, false) and false'")" 7
mutera 'vyn med 7 dygn' "$(vyers "'generate_series(0, 13)'" "'generate_series(0, 6)'")" 7
mutera 'ärenden räknas som egna beslut' "$(vyers "'(s.vad <> ''arende''::text)'" "'true'")" 7
mutera '364:s avbrutna räknas inte' "$(vyers "'%Avbrutet av arbetsfördelaren (364)%'" "'%Inte avbrutet%'")" 7

# ---------------------------------------------------------------- 7b. driftens läge före installationen
# Läget som det lästes i drift 2026-11-26 (bara antal, namn och statusar; inga riktiga data). Allt läggs före 364.
fixtur_drift() { $Q -At -d "$1" <<'SQL'
update agent_workers set enabled = false where name <> 'zeus-cloud';
-- Ägarens projekt: godkännandet lägger mandatet och det första [PROJEKT]-uppdraget i samma transaktion (081).
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select set_config('prov.svar', zeus_ide_skapa('Driftprov 364 firecrawl', jsonb_build_object(
  'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
  'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
  'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
  'stoppvillkor', 'Ingen försäljning efter 300 kr'), null)::text, false);
select set_config('request.jwt.claims', '', false);
update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (current_setting('prov.svar')::jsonb ->> 'rad_id')::uuid;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select set_config('prov.pid', (zeus_ide_godkann((current_setting('prov.svar')::jsonb ->> 'ide_id')::uuid,
  (select x.sha from zeus_ide_bedomningar x where x.ide_id = (current_setting('prov.svar')::jsonb ->> 'ide_id')::uuid order by x.version desc limit 1),
  60, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id'), false);
select set_config('request.jwt.claims', '', false);
-- Två dygn gammalt, som i drift (073:s zeus_ide_guard stängs av i den kastbara kopian för att åldra mandatet).
select set_config('prov.t', (now() - interval '2 days')::text, false);
alter table zeus_projektmandat disable trigger zeus_ide_guard;
update zeus_projektmandat set godkand_at = current_setting('prov.t')::timestamptz where project_id = current_setting('prov.pid')::uuid;
alter table zeus_projektmandat enable trigger zeus_ide_guard;
update agent_tasks set created_at = current_setting('prov.t')::timestamptz
 where projekt_id = current_setting('prov.pid')::uuid and status = 'pending' and goal like '[TEXTLÄGE] [PROJEKT]%';
update board_projects set phase = 'Validering' where id = current_setting('prov.pid')::uuid;
-- Fler aktiva projekt (planeringen hindras), med avslutade projektuppdrag och planeringsuppdrag.
insert into board_projects (name, thesis, status, phase, next_action, slug)
select 'Driftprov 364 projekt ' || g, 'Prov 364: aktivt projekt som i drift.', 'aktiv', 'Validering', 'Prov 364.', 'driftprov-364-' || g
  from generate_series(1, 4) g;
select set_config('zeus.projekt_fn', '1', false);
insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
select '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet ' || b.slug, (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, b.id, 'bygg',
       now() - interval '5 days' from board_projects b where b.slug ~ '^driftprov-364-[0-9]$';
select set_config('zeus.projekt_fn', '', false);
insert into agent_tasks (goal, workspace_id, created_at)
select '[TEXTLÄGE] [BYGGPLAN ' || b.id || '] Driftprov 364', (select id from zeus_workspaces where slug = 'zeus'), now() - interval '3 days'
  from board_projects b where b.slug in ('driftprov-364-1', 'driftprov-364-2');
-- Bara ägarens uppdrag ligger kvar i kö.
select set_config('zeus.uppdrag_fn', '1', false);
update agent_tasks set status = 'cancelled', completed_at = now()
 where status = 'pending' and id not in (select t.id from agent_tasks t where t.projekt_id = current_setting('prov.pid')::uuid and t.goal like '[TEXTLÄGE] [PROJEKT]%');
select set_config('zeus.uppdrag_fn', '', false);
-- Öppna ärenden från andra vakter.
select count(zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', k, 'signatur', 'driftprov364:' || k || ':' || g, 'ansvarig', a,
         'rubrik', 'Driftprov 364', 'beskrivning', 'Driftprov 364: ett öppet ärende som i drift.')))
  from (values ('halsa', 'claude'), ('merge_vakt', 'claude'), ('stoppvakt', 'zeus'), ('cockpit_arbetslage', 'zeus')) v(k, a), generate_series(1, 3) g;
-- Tre valbara modellfamiljer med färska skriva-kvitton i arbetsytan zeus (353:s mönster).
update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
       tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer || array['mistral', 'deepseek', 'anthropic']) x)
 where slug = 'zeus';
select set_config('zeus.secret_fn', '1', false);
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
select gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), p, 'driftprov 364', gen_random_uuid(), 'xxxx', 'fungerar'
  from unnest(array['anthropic', 'mistral', 'deepseek']) p;
select set_config('zeus.secret_fn', '', false);
select set_config('zeus.modellbudget_prov', '1', false);
do $f$
declare
  r record;
  l uuid;
  gv record;
  wz uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  for r in select * from (values ('anthropic', 'claude-sonnet-5-5'), ('mistral', 'mistral-small-2603'), ('deepseek', 'deepseek-flash')) f(p, m) loop
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                styrkontrakt_version, styrkontrakt_sha256)
    values (wz, 'skriva', r.p, r.m, 'reserverad', 0.0001, gen_random_uuid()::text, 'driftprov364', gv.version, gv.sha256)
    returning id into l;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.0001, tokens_in = 40, tokens_out = 12 where id = l;
  end loop;
end $f$;
select set_config('zeus.modellbudget_prov', '', false);
-- Molnet på som i drift: exekverare.molnet och exekverare.via_vaxel, zeus-cloud påslagen, ingen annan arbetare påslagen,
-- ingen med förmågan projekt, och den senaste molnkörningen är klar och ingen byggkörning.
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');
update agent_workers set enabled = true, capabilities = array['board', 'nudge', 'cloud', 'github_context', 'modellanslutning_aterprov', 'ide_underlag']
 where name = 'zeus-cloud';
insert into agent_workers (name, enabled, capabilities) values ('driftprov-364-dator', false, array['board', 'nudge', 'ide_underlag', 'bygge', 'auto_update']);
set session_replication_role = replica;
insert into zeus_moln_korningar (task_id, forsok, status, begard_at, startad_at, klar_at, kostnad_sek)
select t.id, 1, 'klar', now() - interval '3 hours', now() - interval '3 hours', now() - interval '170 minutes', 1
  from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN %] Driftprov 364' order by t.id limit 1;
set session_replication_role = origin;
update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel', 'bygge.planera_auto', 'bygge.molnet');
update zeus_installningar set varde = '1' where nyckel = 'projekt.uppdrag_per_dygn';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
select 'lage|' || coalesce(zeus_moln_hinder(), 'null')
       || '|' || (select string_agg(w.slug || ':' || x.n, ',' order by w.slug) from (select workspace_id, count(*) n from agent_tasks where status = 'pending' group by 1) x
                    join zeus_workspaces w on w.id = x.workspace_id)
       || '|' || (select count(*) from agent_tasks t join zeus_projektmandat m on m.project_id = t.projekt_id and m.godkand_at = t.created_at
                   where t.status = 'pending' and t.created_at < now() - interval '47 hours')
       || '|' || (select count(*) from board_projects b where b.name like 'Driftprov 364%' and b.status = 'aktiv' and zeus_nasta_plan_hinder(b.id) is not null)
       || '|' || (select count(*) from board_projects b where b.name like 'Driftprov 364%' and b.status = 'aktiv' and zeus_nasta_plan_hinder(b.id) is null)
       || '|' || (select count(*) from agent_workers w where w.enabled and (w.name <> 'zeus-cloud' or 'projekt' = any(coalesce(w.capabilities, '{}'))))
       || '|' || (select count(*) from zeus_arende where status = 'oppen' and signatur like 'driftprov364:%')
       || '|' || (select count(*) from zeus_moln_korningar where status in ('begard', 'startad'))
       || '|' || (select string_agg(nyckel || '=' || (varde #>> '{}'), ',' order by nyckel) from zeus_installningar
                   where nyckel in ('bygge.planera_auto', 'exekverare.molnet', 'exekverare.via_vaxel', 'projekt.uppdrag_per_dygn'));
-- En annan familj än självtestets fixturfamilj är valbar (det som i drift tog självtestet in i grenen med "= any").
select 'familj|' || coalesce(zeus_utredning_valj_modell('{"leverantorer": ["sjalvtest364a"], "modeller": ["sjalvtest364a/modell-a"]}'::jsonb) ->> 'leverantor', 'ingen');
SQL
}
LAGE="${DB}_lage"
$Q -d "$LAGE" >/dev/null <<SQL
$(cronstubbe "('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', 'postgres', true), ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', 'postgres', true), ('zeus-parallelbygge-fyll', '* * * * *', 'select zeus_parallelbygge_fyll()', 'postgres', true)")
SQL
test "$($Q -At -d "$LAGE" -c "select to_regprocedure('$ST') is null")" = t || fel 'driftens läge: 364 är redan installerad i kopian'
r=$(fixtur_drift "$LAGE")
test "$(printf '%s\n' "$r" | grep '^lage|')" = 'lage|null|projekt:1|1|4|1|0|12|0|bygge.planera_auto=true,exekverare.molnet=true,exekverare.via_vaxel=true,projekt.uppdrag_per_dygn=1' \
  || fel "driftens läge byggdes inte: $(printf '%s\n' "$r" | grep '^lage|')"
case "$(printf '%s\n' "$r" | grep '^familj|')" in 'familj|anthropic'|'familj|mistral'|'familj|deepseek') ;; *) fel "driftens läge: ingen annan modellfamilj är valbar: $(printf '%s\n' "$r" | grep '^familj|')" ;; esac
# Installationen i en transaktion: efterkontrollen kör självtestet mot läget och stoppar allt om det inte är 8/8.
inst "$LAGE" "$M364" '364 gick inte att installera i driftens läge (självtestet ska vara 8/8 också med driftens data)'
r=$(monster "$LAGE"); test "$r" = 11111111 || fel "självtestet i driftens läge: $r $($Q -At -d "$LAGE" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
test "$($Q -At -d "$LAGE" -c "select count(*) from zeus_moln_korningar where status in ('begard', 'startad')")" = 0 || fel 'självtestet lämnade en begärd molnkörning'
test "$(jobb "$LAGE")" = '3=zeus-parallelbygge-fyll=* * * * *=select zeus_parallelbygge_fyll()=postgres=true | 1=zeus-projekt-dispatch=15 7 * * *=select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()=postgres=true | 2=zeus-projekt-komponenter=15 12 * * 3=select zeus_projekt_komponent_dispatch() where zeus_projekt_exekverare_finns_364()=postgres=true' \
  || fel "dispatcharnas cron-jobb i driftens läge: $(jobb "$LAGE")"
echo "364 OK: driftens läge före installationen (molnet på, valbara modellfamiljer, ägarens uppdrag i kö, aktiva projekt med planhinder, öppna ärenden, cron-jobben): 364 installeras och självtestet är 8/8"
# Grenarna som bara körs med driftens data: felen från torrkörningen 2026-11-26 och driftfunktionernas motsvarigheter.
MDB="$LAGE"
mutera 'driftens läge: självtestets gamla = any ((select ...))' "$(ers "$ST" "'not exists (select 1 from zeus_utredning u where u.id = uid and ''sjalvtest364a'' = any (u.uteslutna))'" "'not (''sjalvtest364a'' = any ((select uteslutna from zeus_utredning where id = uid)))'")" 5
mutera 'driftens läge: köfixturen med molnet på' "$(ers "$ST" "'update zeus_installningar set varde = ''false'' where nyckel = ''exekverare.molnet'';'" "'null;'")" 6
mutera 'driftens läge: kön utan molnvillkoret' "$(ers zeus_fordelare_ko_364\(\) "'and not exists (select 1 from zeus_moln_korningar m where m.task_id = x.id and m.status in (''begard'', ''startad''))'" "''")" 6
mutera 'driftens läge: familjebytet utan uteslutna' "$(ers zeus_uppdrag_familj_364\(\) "'uteslutna || array[u.leverantor]'" "'uteslutna'")" 5
mutera 'driftens läge: familjebytet skriver inte modellen' "$(ers zeus_uppdrag_familj_364\(\) "'modell = v_val ->> ''modell'','" "''")" 5
mutera 'driftens läge: familjebytet byter varje gång' "$(ers zeus_uppdrag_familj_364\(\) "'    if v_byten = 0 then'" "'    if true then'")" 5
MDB=""
# Ett riktigt svep i läget: ägarens uppdrag avbryts inte och blir ett köärende hos claude, det planeringsbara projektet får
# ett planeringsuppdrag (som molnet begär en körning för), och ett riktigt familjeärende vars uppdrag har lämnat felkön
# stängs. Självtestet räknar bara sina egna rader och är 8/8 både före och efter.
r=$($Q -At -d "$LAGE" <<'SQL'
select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'fordelare', 'ansvarig', 'claude',
  'signatur', 'fordelare364:familj:' || t.id, 'task_id', t.id, 'rubrik', 'Driftprov 364', 'beskrivning', 'Driftprov 364: ett familjeärende vars uppdrag har lämnat felkön.'))
  from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN %] Driftprov 364' order by t.id limit 1;
select 'fore|' || string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_arbetsfordelare_364()) x;
select zeus_parallelbygge_fyll();
select 'svep|' || (select resultat::text from zeus_fordelare_logg order by id desc limit 1)
       || '|' || (select t.status from agent_tasks t join zeus_projektmandat m on m.project_id = t.projekt_id and m.godkand_at = t.created_at where t.goal like '[TEXTLÄGE] [PROJEKT]%')
       || '|' || (select string_agg(a.ansvarig || '/' || a.status || '/' || (a.beskrivning like '%Orsak: ingen exekverare kan ta arbetsytan projekt%'), ',') from zeus_arende a
                   where a.kalla = 'fordelare' and a.signatur like 'fordelare364:ko:%')
       || '|' || (select string_agg(a.status, ',') from zeus_arende a where a.kalla = 'fordelare' and a.signatur like 'fordelare364:familj:%')
       || '|' || (select count(*) from zeus_arende a where a.kalla = 'fordelare' and a.signatur like 'fordelare364:projekt:%')
       || '|' || (select count(*) from zeus_moln_korningar where status in ('begard', 'startad'));
select 'efter|' || string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_arbetsfordelare_364()) x;
SQL
)
test "$(printf '%s\n' "$r" | grep '^fore|')" = 'fore|11111111' || fel "självtestet med ett riktigt familjeärende att stänga: $(printf '%s\n' "$r" | grep '^fore|')"
test "$(printf '%s\n' "$r" | grep '^svep|')" = 'svep|{"ko": {"nya": 1, "losta": 0, "vantar": 0, "uppdaterade": 0}, "stangda": 1, "planerade": 1, "projekt_avbrutna": 0}|pending|claude/oppen/true|lost|0|1' \
  || fel "svepet i driftens läge: $(printf '%s\n' "$r" | grep '^svep|')"
test "$(printf '%s\n' "$r" | grep '^efter|')" = 'efter|11111111' || fel "självtestet efter ett riktigt svep (öppet köärende, en begärd molnkörning): $(printf '%s\n' "$r" | grep '^efter|') $($Q -At -d "$LAGE" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
slang "$LAGE"
echo '364 OK: i driftens läge fångas självtestets gamla "= any ((select ...))", köfixturen med molnet på, kön utan molnvillkoret och familjebytet utan uteslutna, utan modell och med byte varje gång; ett riktigt svep avbryter inte ägarens uppdrag (köärende hos claude), planerar ett projekt och stänger ett familjeärende vars orsak är borta, och självtestet är 8/8 före och efter'

# ---------------------------------------------------------------- 8. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_arbetsfordelare_364' and r.status = 'passed' and r.ok = 8 and r.totalt = 8")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 364:s svit är inte med och grön ($n)"
  echo '364 OK: nattpasset har sviten med och grön (8/8)'
fi

# ---------------------------------------------------------------- 9. återställningen
if ut=$( { printf 'begin;\n'; printf "do \$m\$ begin execute replace(pg_get_functiondef('zeus_fordelare_ko_364()'::regprocedure), 'v_max int', 'v_max bigint'); end \$m\$;\n"
           cat "$A364"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
  fel 'återställningen gick igenom med en okänd källa'
fi
case "$ut" in *'återställning 364: public.zeus_fordelare_ko_364() har en okänd källa'*) ;; *) fel "återställningen stoppade av annat skäl: $ut" ;; esac
test "$(avtryck "$DB")" = "$EFTER" || fel 'den stoppade återställningen ändrade något'
inst "$DB" "$A364" 'återställningen gick inte att köra'
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-lägets källor: $(avtryck "$DB")"
test "$(triggrar "$DB")" = "$FORE_T" || fel 'återställningen gav inte före-lägets triggrar'
test "$(installningar "$DB")" = "$FORE_I" || fel 'återställningen gav inte före-lägets inställningar'
schema "$DB" >"$TMP/efter.sql"
diff "$TMP/fore.sql" "$TMP/efter.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A364" 'återställningen gick inte att köra en andra gång'
schema "$DB" | cmp -s - "$TMP/efter.sql" || fel 'den andra återställningen ändrade schemat'
test "$(avtryck "$DB")" = "$FORE" || fel 'den andra återställningen ändrade källorna'
inst "$DB" "$M364" '364 gick inte att installera efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '364 igen gav inte samma avtryck'
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 364 igen: $r"
echo '364 OK: återställningen stoppar vid okänd källa, ger exakt före-lägets schema, källor, triggrar och inställningar, ändrar ingenting en andra gång, och 364 igen ger 8/8'
echo '364 OK: alla prov gröna'
