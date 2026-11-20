#!/bin/sh
# 341: hälsa utan modell. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall, utan 341): selftest.sh-kedjan eller en driftlik bas (scripts/isolerat_prov.bas_ordning).
# $2-$5 (frivilliga) 299, 319, 320 och 322: selftest.sh-kedjan har 322 bara i kastbara kopior, så när mallen saknar
# zeus_natt läggs de fyra på en egen kopia först, som i drift (tests/db/natt_isolering_322.sh gör likadant).
# ZEUS_341_M339 och ZEUS_341_M340 pekar på 339:s och 340:s migrationer om de inte ligger i repot.
# 1. 341 två gånger: samma avtryck, självtestet 15/15, och ingen befintlig funktion ändras.
# 2. Reproduktionen (driftens läge 2026-11-20) i en kopia med riktiga cron-tabeller:
#    a. 152 moln_begaran_fel med deadlock på sex timmar ger exakt ett ärende (incident, claude); ett andra svep samma
#       ärende; när händelserna har upphört stängs det;
#    b. ett jobb som slutat köra (zeus-sjalvtester, senast lyckat för 50 timmar sedan) ger rött och ett ärende, och
#       ärendet stängs när jobbet lyckas igen; ett friskt minutjobb är grönt;
#    c. Cockpits fråga för #888 (bunden till en äldre head än den mergade, ärendet löst) blir inaktuell i svepet;
#    d. inga ägarfrågor;
#    e. 261:s utredningssvep (269:s version, och 340:s när den finns) startar inget för hälsans ärenden (arbete hos
#       claude), men tar en incident hos zeus.
# 3. Mutationer: varje försvagad variant (utan efterkontrollen) fångas av självtestet eller av reproduktionen.
# 4. 339 och 340 före och efter 341, när de finns och deras spärrar godtar mallen.
# Nattpasset (322, om det finns): sviten är med och grön.
# 5. Återställningen ger exakt före-läget, en andra gång ändrar ingenting, 341 igen ger efter-läget och 15/15.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '341 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_halsa341_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M341="$REPO/supabase/migrations/341_halsa_utan_modell.sql"
A341="$REPO/supabase/rollback/341_halsa_utan_modell.sql"
M339=${ZEUS_341_M339:-$REPO/supabase/migrations/339_stopp_aldrig_tyst.sql}
M340=${ZEUS_341_M340:-$REPO/supabase/migrations/340_utredning_markering.sql}
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR "${DB}_bas"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "341 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Alla funktioner, vyer, tabeller och 341:s inställningar i public (och zeus_natt), som ett avtryck.
avtryck() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid))
      || '|' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text)
    from pg_proc p where p.pronamespace in ('public'::regnamespace, coalesce(to_regnamespace('zeus_natt'), 'public'::regnamespace)) and p.prokind = 'f'), '')
  || coalesce((select string_agg(c.relname || ':' || c.relkind::text || ':' || coalesce(c.relacl::text, ''), ',' order by c.relname)
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')), '')
  || coalesce((select string_agg(nyckel || '=' || varde::text, ',' order by nyckel) from zeus_installningar where nyckel like 'halsa.%'), ''))"; }
# Befintliga funktioner (allt utom 341:s egna).
befintliga() { $Q -At -d "$1" -c "select md5(string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid::regprocedure::text))
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not like 'zeus\_halsa\_%' and p.proname not like 'zeus\_fraga\_giltig%' and p.proname <> 'zeus_fraga_efter_nyckel_341'
    and p.proname not in ('zeus_halsa_kor', 'zeus_fraga_stada', 'zeus_selftest_halsa_341')"; }
sjalvtest() { $Q -At -d "$1" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_halsa_341()" 2>/dev/null || echo fel; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }

for f in "$M341" "$A341"; do [ -f "$f" ] || fel "saknas: $f"; done
# Mallen utan 322: 299, 319, 320 och 322 på en egen kopia, som blir mallen för resten av provet.
if [ "$($Q -At -d "$BASE" -c "select to_regnamespace('zeus_natt') is null")" = t ]; then
  [ "$#" -ge 5 ] || fel "mallen saknar 322 (zeus_natt); ange 299, 319, 320 och 322"
  kopia "$BASE" "${DB}_bas"
  for f in "$2" "$3" "$4" "$5"; do
    mig "${DB}_bas" "$f" || fel "$(basename "$f") på mallen: $(tail -3 "$TMP/mig.err")"
  done
  BASE="${DB}_bas"
  echo "341: mallen saknade 322; 299, 319, 320 och 322 lagda på en kopia"
fi
kopia "$BASE" "$DB"
fore=$(avtryck "$DB")
fore_bef=$(befintliga "$DB")

# ---------------------------------------------------------------- 1. 341 två gånger
mig "$DB" "$M341" || fel "341 gick inte att installera: $(tail -3 "$TMP/mig.err")"
efter=$(avtryck "$DB")
mig "$DB" "$M341" || fel "341 en andra gång: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$efter" ] || fel "en andra körning av 341 ändrade avtrycket"
[ "$(befintliga "$DB")" = "$fore_bef" ] || fel "341 ändrade en befintlig funktion"
[ "$(sjalvtest "$DB")" = "15/15" ] || fel "självtestet efter 341: $(sjalvtest "$DB")"
echo "341: installerad två gånger, samma avtryck, inga befintliga funktioner ändrade, självtestet 15/15"

# ---------------------------------------------------------------- 2. reproduktionen
# Kör i databasen $1. Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>".
repro() {
  $Q -At -d "$1" <<'SQL'
do $c$ begin
  if to_regclass('cron.job') is null then
    create table cron.job (jobid bigint primary key, jobname text, schedule text, active boolean not null default true, command text);
    create table cron.job_run_details (runid bigint generated always as identity, jobid bigint, status text, start_time timestamptz,
                                       end_time timestamptz, return_message text);
  end if;
end $c$;
delete from cron.job_run_details; delete from cron.job;
insert into cron.job values (15, 'zeus-moln-svep', '* * * * *', true, 'select 1'), (3, 'zeus-sjalvtester', '15 2 * * *', true, 'select 1'),
                            (99, 'zeus-halsa-svep', '53 * * * *', true, 'select 1');
insert into cron.job_run_details (jobid, status, start_time, end_time) values
  (15, 'succeeded', now() - interval '1 minute', now() - interval '59 seconds'),
  (3, 'succeeded', now() - interval '50 hours', now() - interval '49.9 hours'),
  (3, 'failed', now() - interval '4 hours', now() - interval '3.9 hours');
create temp table s0 as select set_config('request.jwt.claims', '', false);
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '50' where nyckel = 'halsa.max_nya_per_svep';
-- Driftens #888: frågan för head 3edc…, Cockpits senaste verifierade läsning mergad på head 45bd… (ärendet löst).
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
values ('ovrigt', 'Skyddad merge: #888 335', 'Exakt kodversion: 3edc332caad2c8880e779b1cb95125350aae2815', 'Ditt ja sparas för denna head.',
        'Ingen merge beställs.', 'cockpit_atgard', 'vantar', 'cockpit272:888:3edc332caad2c8880e779b1cb95125350aae2815', 888, 'mandat');
create temp table u888 as select zeus_arende_uppdatera(zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:888',
  'rubrik', 'Merge #888: 335', 'pr_nummer', 888, 'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
  'merge_sha', '3201005fc6d4ccf027a28b9ea018abb53e9013b3', 'merge_ci', 'gron', 'head_sha', '45bd550ea6303d3a96bd601a7083d512a0e49c9b',
  'kontrollerad_at', '2026-11-19T22:41:59.595310+00:00'))), 'lost', 'Merge verifierad.');
insert into agent_events (event_type, data, created_at)
select 'moln_begaran_fel', jsonb_build_object('fel', 'deadlock detected', 'sqlstate', '40P01'), now() - (g || ' minutes')::interval
  from generate_series(1, 152) g;
create temp table fragor_fore as select count(*) as n from zeus_agarbeslut where status = 'vantar';
create temp table r1 as select zeus_halsa_kor(now()) as r;
create temp table r2 as select zeus_halsa_kor(now()) as r;
select 'repro deadlock_ett_arende ' || case when (select count(*) from zeus_arende where kalla = 'halsa' and signatur = 'halsa:fel:moln_begaran_fel') = 1
  and exists (select 1 from zeus_arende where kalla = 'halsa' and signatur = 'halsa:fel:moln_begaran_fel' and status = 'oppen' and antal = 2
              and klass = 'arbete' and ansvarig = 'claude' and beskrivning like 'Vad: 152 händelser moln_begaran_fel%')
  then 'ok' else 'FEL ' || coalesce((select string_agg(status || ' ' || antal || ' ' || left(beskrivning, 60), '; ') from zeus_arende where kalla = 'halsa' and signatur = 'halsa:fel:moln_begaran_fel'), 'inget ärende') end;
select 'repro jobb_slutat ' || case when exists (select 1 from zeus_arende where kalla = 'halsa' and signatur = 'halsa:hjarta:zeus-sjalvtester' and status = 'oppen')
  and not exists (select 1 from zeus_arende where kalla = 'halsa' and signatur in ('halsa:hjarta:zeus-moln-svep', 'halsa:hjarta:zeus-halsa-svep'))
  and not exists (select 1 from zeus_arende where kalla = 'halsa' and signatur = 'halsa:hjarta:kunde_inte_koras')
  then 'ok' else 'FEL ' || coalesce((select string_agg(signatur, ',') from zeus_arende where kalla = 'halsa' and signatur like 'halsa:hjarta%'), 'inga') end;
select 'repro cockpit888 ' || case when (select status from zeus_agarbeslut where pr_nummer = 888) = 'inaktuell'
  and (select resultat from zeus_agarbeslut where pr_nummer = 888) like 'Inaktuell (341, cockpit272): PR #888 är mergad (merge-commit 3201005f%'
  then 'ok' else 'FEL ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where pr_nummer = 888), 'saknas') end;
select 'repro inga_agarfragor ' || case when (select count(*) from zeus_agarbeslut where status = 'vantar') <= (select n from fragor_fore)
  and not exists (select 1 from zeus_agarbeslut where skapad_at >= (select min(kord_at) from zeus_halsa_logg) and status = 'vantar')
  then 'ok' else 'FEL nya frågor' end;
-- Granskningen B2: 261:s utredningssvep (driftens 269-version eller 340:s) startar inget för hälsans ärenden. En
-- incident hos zeus är kontroll: den ska svepet ta (en utredning, eller ägaren när ingen modell finns).
create temp table kontroll as select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'prov_kontroll',
  'signatur', 'prov341:kontroll', 'rubrik', 'Kontroll 341: incident hos zeus', 'ansvarig', 'zeus')) as id;
create temp table svepfel (fel text);
-- Äldst i kön, så att svepets tio platser (ordnade efter skapad_at) säkert når både kontrollen och hälsans ärenden.
update zeus_arende set skapad_at = timestamptz '2000-01-01 00:00:00+00' where kalla in ('halsa', 'prov_kontroll') and status = 'oppen';
do $s$ begin perform zeus_utredning_svep(); exception when others then insert into svepfel values (sqlerrm); end $s$;
select 'repro utredning_tar_inte_halsan ' || case
  when exists (select 1 from svepfel) then 'FEL svepet föll: ' || (select fel from svepfel limit 1)
  when not (exists (select 1 from zeus_utredning u where u.arende_id = (select id from kontroll))
            or (select ansvarig from zeus_arende where id = (select id from kontroll)) <> 'zeus') then 'FEL svepet tog inte kontrollen'
  when exists (select 1 from zeus_utredning u join zeus_arende a on a.id = u.arende_id where a.kalla = 'halsa')
    or exists (select 1 from zeus_arende a where a.kalla = 'halsa' and a.status in ('oppen', 'pagar') and (a.ansvarig <> 'claude' or a.klass <> 'arbete'))
    or exists (select 1 from zeus_agarbeslut b join zeus_arende a on b.bunt = 'utredning269:' || a.id where a.kalla = 'halsa')
    then 'FEL utredningen tog ett hälsoärende'
  else 'ok' end;
-- Händelserna upphör (de flyttas bakåt), jobbet lyckas igen.
update agent_events set created_at = created_at - interval '7 hours' where event_type = 'moln_begaran_fel';
insert into cron.job_run_details (jobid, status, start_time, end_time) values (3, 'succeeded', now(), now());
create temp table r3 as select zeus_halsa_kor(now()) as r;
select 'repro deadlock_stangs ' || case when (select status from zeus_arende where kalla = 'halsa' and signatur = 'halsa:fel:moln_begaran_fel') = 'lost'
  then 'ok' else 'FEL ' || (select r::text from r3) end;
select 'repro jobb_gront_stangs ' || case when (select status from zeus_arende where kalla = 'halsa' and signatur = 'halsa:hjarta:zeus-sjalvtester') = 'lost'
  then 'ok' else 'FEL ' || (select r::text from r3) end;
SQL
}
kopia "$DB" "${DB}_r"
repro "${DB}_r" > "$TMP/repro.txt" 2>&1 || true
slang "${DB}_r"
cat "$TMP/repro.txt"
[ "$(grep -c '^repro .* ok$' "$TMP/repro.txt")" = 7 ] || fel "reproduktionen är inte grön"
# Före 341 (samma fixtur utan svepet): frågan för #888 står kvar som i drift.
kopia "$BASE" "${DB}_f"
$Q -At -d "${DB}_f" -c "select set_config('request.jwt.claims', '', false)" \
  -c "insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
      values ('ovrigt', 'Skyddad merge: #888 335', 'Exakt kodversion: 3edc332caad2c8880e779b1cb95125350aae2815', 'Ditt ja sparas för denna head.',
              'Ingen merge beställs.', 'cockpit_atgard', 'vantar', 'cockpit272:888:3edc332caad2c8880e779b1cb95125350aae2815', 888, 'mandat')" >/dev/null
[ "$($Q -At -d "${DB}_f" -c "select status from zeus_agarbeslut where pr_nummer = 888")" = vantar ] || fel "fixturen före 341"
[ "$($Q -At -d "${DB}_f" -c "select count(*) from pg_proc where proname like 'zeus\_halsa\_%' or proname = 'zeus_fraga_stada'")" = 0 ] || fel "mallen har redan 341"
slang "${DB}_f"
echo "341: reproduktionen 7/7 (före 341 finns inget svep eller städning, och frågan för #888 står kvar)"

# ---------------------------------------------------------------- 3. mutationer
# Varje rad: namn|python-ersättning (gammal text -> ny text). Efterkontrollen tas bort, så att varianten installeras.
cat > "$TMP/mut.py" <<'PY'
import sys
src, dst, namn = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src, encoding="utf-8").read()
s = s[:s.index("-- ================================================================ efterkontroll")]
M = {
 "utan_felregeln": ("when 'fel' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_fel(p_nu) r)", "when 'fel' then '[]'::jsonb"),
 "utan_hjartslaget": ("when 'hjarta' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_hjarta(p_nu) r)", "when 'hjarta' then '[]'::jsonb"),
 "utan_stadningen_i_svepet": ("    v_stad := zeus_fraga_stada(null);", "    v_stad := '{}'::jsonb;"),
 "utan_cockpit272": ("  ('cockpit272', 10, 'zeus_fraga_giltig_cockpit272_341(uuid)',", "  ('cockpit272', 10, 'zeus_fraga_giltig_utredning269_341(uuid)',"),
 "stanger_aldrig": ("      perform zeus_arende_uppdatera(a.id, 'lost', 'Hälsan (341): regeln ' || a.regel || ' är grön igen.');", "      null;"),
 "utan_tak": ("    if v_ny and nya >= v_max then", "    if false then"),
 "fel_troskel": ("  having count(*) > g.n", "  having count(*) >= g.n"),
 "ett_intervall": ("or j.senast_ok < p_nu - make_interval(mins => greatest(2 * zeus_halsa_cron_minuter(j.schedule), 5)))", "or j.senast_ok < p_nu - make_interval(mins => greatest(1 * zeus_halsa_cron_minuter(j.schedule), 5)))"),
 "okant_schema_gront": ("     and (zeus_halsa_cron_minuter(j.schedule) is null or j.senast_ok is null", "     and (j.senast_ok is null"),
 "egna_arenden_raknas": ("and a.ansvarig in ('claude', 'codex', 'cursor') and a.kalla <> 'halsa'", "and a.ansvarig in ('claude', 'codex', 'cursor')"),
 "nasta_steg_utan_uppdrag": ("   where t.status in ('pending', 'claimed', 'running', 'waiting_approval')\n     and (t.projekt_id", "   where false and t.status in ('pending', 'claimed', 'running', 'waiting_approval')\n     and (t.projekt_id"),
 "felande_regel_stanger": ("    if coalesce(a.regel, '') = any (v_felande) or a.regel is null then", "    if a.regel is null then"),
 "utan_nyckelproducent": ("  ('nyckel_utredning', 25, 'zeus_fraga_giltig_nyckel_341(uuid)',", "  ('nyckel_utredning', 25, 'zeus_fraga_giltig_utredning269_341(uuid)',"),
 "halsan_som_incident": ("        'klass', 'arbete', 'kalla', 'halsa', 'signatur', f.signatur, 'ansvarig', 'claude',", "        'klass', 'incident', 'kalla', 'halsa', 'signatur', f.signatur, 'ansvarig', 'claude',"),
 "utredning269_utan_fall_b": ("         and not (m.v_max > 0 and (select count(*) from zeus_utredning u where u.arende_id = a.id and u.status = 'misslyckad') >= m.v_max)\n", ""),
 "cockpit272_utan_kallor_ok": ("                          and a.underlag ->> 'kallor_ok' = 'true' and a.underlag ->> 'pr_lage' = 'mergad'", "                          and a.underlag ->> 'pr_lage' = 'mergad'"),
 "nyckel_bara_nyckel": [("       where r.eligible and zeus_utredning_anropbar(r.provider, r.model)) x", "       where (r.eligible or r.reason = 'fresh_role_receipt_missing') and zeus_utredning_anropbar(r.provider, r.model)) x"),
                        ("        join lateral (select v.id from zeus_vaxel_log v join zeus_workspaces w on w.id = v.workspace_id\n                       where w.slug = 'zeus' and v.provider = r.provider", "        left join lateral (select v.id from zeus_vaxel_log v join zeus_workspaces w on w.id = v.workspace_id\n                       where w.slug = 'zeus' and v.provider = r.provider")],
 "nyckel_utan_efter": ("  ('nyckel_utredning', 25, 'zeus_fraga_giltig_nyckel_341(uuid)', 'zeus_fraga_efter_nyckel_341(uuid)',", "  ('nyckel_utredning', 25, 'zeus_fraga_giltig_nyckel_341(uuid)', null,"),
 "bygg_samma_timme": ("   where f.senast < p_nu - make_interval(hours => g.h)", "   where f.senast < p_nu + make_interval(hours => g.h)"),
 "familj_lika_rott": ("   where cardinality(f.familjer) < g.n", "   where cardinality(f.familjer) <= g.n"),
 "ja_verkstallt_raknas": ("    join zeus_agarbeslut b on b.status = 'ja' and", "    join zeus_agarbeslut b on b.status in ('ja', 'verkstalld') and"),
 "natt_utan_deadline": ("      or (p.status = 'running' and p.deadline < p_nu)\n", ""),
 "svepet_undantar_sig": ("     and not (j.jobname = 'zeus-halsa-svep' and j.senast_ok is null and j.senast >= p_nu - interval '2 hours')", "     and j.jobname is distinct from 'zeus-halsa-svep'"),
 "ny_arende_per_svep": ("        'klass', 'arbete', 'kalla', 'halsa', 'signatur', f.signatur, 'ansvarig', 'claude',", "        'klass', 'arbete', 'kalla', 'halsa', 'signatur', f.signatur || ':' || to_char(clock_timestamp(), 'US'), 'ansvarig', 'claude',"),
}
par = M[namn] if isinstance(M[namn], list) else [M[namn]]
for gammal, ny in par:
    assert s.count(gammal) == 1, (namn, s.count(gammal))
    s = s.replace(gammal, ny)
open(dst, "w", encoding="utf-8").write(s)
PY
MUTATIONER="utan_felregeln utan_hjartslaget utan_stadningen_i_svepet utan_cockpit272 stanger_aldrig utan_tak fel_troskel ett_intervall okant_schema_gront egna_arenden_raknas nasta_steg_utan_uppdrag felande_regel_stanger ny_arende_per_svep utan_nyckelproducent halsan_som_incident utredning269_utan_fall_b cockpit272_utan_kallor_ok nyckel_bara_nyckel nyckel_utan_efter bygg_samma_timme familj_lika_rott ja_verkstallt_raknas natt_utan_deadline svepet_undantar_sig"
fangade=0; alla=0
for m in $MUTATIONER; do
  alla=$((alla + 1))
  python3 "$TMP/mut.py" "$M341" "$TMP/mut.sql" "$m" || fel "mutationen $m kunde inte göras"
  kopia "$BASE" "${DB}_m"
  if ! mig "${DB}_m" "$TMP/mut.sql"; then
    echo "mutation $m: installerades inte ($(tail -1 "$TMP/mig.err"))"; slang "${DB}_m"; fel "mutationen $m ska gå att installera"
  fi
  st=$(sjalvtest "${DB}_m")
  rp=$(repro "${DB}_m" 2>&1 | grep -c '^repro .* ok$' || true)
  slang "${DB}_m"
  if [ "$st" != "15/15" ] || [ "$rp" != 7 ]; then
    fangade=$((fangade + 1)); echo "mutation $m: fångas (självtestet $st, reproduktionen $rp/7)"
  else
    echo "mutation $m: FÅNGAS INTE (självtestet $st, reproduktionen $rp/7)"
  fi
done
echo "341: mutationer $fangade/$alla"
[ "$fangade" = "$alla" ] || fel "alla mutationer fångades inte"

# ---------------------------------------------------------------- 4. 339 och 340 före och efter 341
for f in "$M339" "$M340"; do
  [ -f "$f" ] || { echo "341: $(basename "$f") finns inte; provet med den hoppas över"; continue; }
  nr=$(basename "$f" | cut -c1-3)
  st=$(sed -n "s/^create or replace function \(public\.\)\{0,1\}\(zeus_selftest_[a-z_]*_$nr\)().*/\2/p" "$f" | head -1)
  kopia "$BASE" "${DB}_x"
  if ! mig "${DB}_x" "$f"; then
    echo "341: $nr godtar inte mallen ($(grep -m1 -o 'ERROR: .*' "$TMP/mig.err" | cut -c1-160)); provet med $nr hoppas över"
    slang "${DB}_x"; continue
  fi
  mig "${DB}_x" "$M341" || fel "341 efter $nr: $(tail -3 "$TMP/mig.err")"
  a=$(sjalvtest "${DB}_x"); b=$(svit "${DB}_x" "$st")
  slang "${DB}_x"
  [ "$a" = "15/15" ] && [ "${b%/*}" = "${b#*/}" ] && [ "$b" != fel ] || fel "$nr före 341: 341 $a, $st $b"
  kopia "$BASE" "${DB}_x"
  mig "${DB}_x" "$M341" || fel "341 före $nr"
  mig "${DB}_x" "$f" || fel "$nr efter 341: $(tail -3 "$TMP/mig.err")"
  a=$(sjalvtest "${DB}_x"); b=$(svit "${DB}_x" "$st"); rp=$(repro "${DB}_x" 2>&1 | grep -c '^repro .* ok$' || true)
  slang "${DB}_x"
  [ "$a" = "15/15" ] && [ "${b%/*}" = "${b#*/}" ] && [ "$b" != fel ] && [ "$rp" = 7 ] || fel "$nr efter 341: 341 $a, $st $b, reproduktionen $rp/7"
  echo "341: med $nr före och efter, 341 15/15, $st $b och reproduktionen 7/7 (också utredningssvepet i $nr:s version)"
done
if [ -f "$M339" ] && [ -f "$M340" ]; then
  kopia "$BASE" "${DB}_x"
  if mig "${DB}_x" "$M339" && mig "${DB}_x" "$M340"; then
    mig "${DB}_x" "$M341" || fel "341 efter 339 och 340: $(tail -3 "$TMP/mig.err")"
    a=$(sjalvtest "${DB}_x"); repro "${DB}_x" > "$TMP/repro2.txt" 2>&1 || true
    [ "$a" = "15/15" ] && [ "$(grep -c '^repro .* ok$' "$TMP/repro2.txt")" = 7 ] || fel "341 efter 339 och 340: $a, $(cat "$TMP/repro2.txt")"
    echo "341: efter 339 och 340, självtestet 15/15 och reproduktionen 7/7"
  else
    echo "341: 339 och 340 tillsammans godtar inte mallen; hoppas över"
  fi
  slang "${DB}_x"
fi

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_halsa_341' and r.status = 'passed' and r.ok = 15 and r.totalt = 15")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 341:s svit är inte med och grön ($n)"
  echo "341: nattpasset har sviten med och grön (15/15)"
fi

# ---------------------------------------------------------------- 6. torrkörningens mönster och en låst fråga
# a. Som zeus-drift-godkand:s torrkörning (run 44722846748): 341 och självtestet två gånger i samma transaktion, som
#    rullas tillbaka. Båda anropen ska ge 15/15 (före rättningen gav det andra 14/15, fall 15).
# b. En annan session håller en väntande fråga låst som en producent vill göra inaktuell. Städningen och självtestet
#    ska gå igenom med lock_timeout 1s utan att vänta, och nästa svep tar frågan.
kopia "$BASE" "${DB}_torr"
t=$( { echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M341";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_halsa_341();";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_halsa_341();";
       echo 'rollback;'; } | $Q -At -d "${DB}_torr" -f - 2>&1 | grep '^torr:' | tr '\n' ' ')
slang "${DB}_torr"
[ "$t" = "torr:15/15 torr:15/15 " ] || fel "torrkörningens mönster: självtestet två gånger i samma transaktion gav $t"
echo "341: torrkörningens mönster (341 och självtestet två gånger i en transaktion som rullas tillbaka) ger 15/15 och 15/15"
kopia "$DB" "${DB}_las"
# Frågan är en utredningsfråga för ett öppet ärende hos claude, alltså inaktuell enligt producenten utredning269.
L=$($Q -At -d "${DB}_las" -c "select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:las',
    'rubrik', 'Prov 341: låst fråga', 'ansvarig', 'claude'))" | tail -1)
L=$($Q -At -d "${DB}_las" -c "insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
  values ('ovrigt', 'Utredning behöver ditt beslut: prov 341 låst fråga', 'Ärende $L. Prov för 341: en annan session håller frågan låst.',
          'Ditt beslut sparas.', 'Inget händer.', 'zeus', 'vantar', 'utredning269:$L', 'nyckel') returning id" | tail -1)
PGAPPNAME=prov341las psql -X -q -d "${DB}_las" -c "begin; select 1 from zeus_agarbeslut where id = '$L' for update; select pg_sleep(60); commit;" >/dev/null 2>&1 &
LPID=$!
# Vänta tills låssessionen sover i pg_sleep, alltså efter select ... for update (högst 20 sekunder), inte en fast
# väntetid (Gemini #927). Radlåset syns inte i pg_locks; att sessionen har nått pg_sleep visar att det är taget.
i=0
until [ "$($Q -At -d "${DB}_las" -c "select count(*) from pg_stat_activity where application_name = 'prov341las' and wait_event = 'PgSleep'")" -gt 0 ]; do
  i=$((i + 1)); [ "$i" -le 100 ] || fel "låst fråga: låset togs inte inom 20 sekunder"; sleep 0.2
done
s1=$($Q -At -d "${DB}_las" -c "set lock_timeout = '1s'; select zeus_fraga_stada(500) ->> 'stadade'" 2>&1) || s1="fel: $s1"
s2=$($Q -At -d "${DB}_las" -c "set lock_timeout = '1s'; select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_halsa_341()" 2>&1) || s2="fel: $s2"
# Avsluta låsets session på servern (att döda klienten släpper inte låset under pg_sleep).
$Q -At -d "${DB}_las" -c "select count(pg_terminate_backend(pid)) from pg_stat_activity where application_name = 'prov341las'" >/dev/null
wait "$LPID" 2>/dev/null || true
s3=$($Q -At -d "${DB}_las" -c "select status from zeus_agarbeslut where id = '$L'")
s4=$($Q -At -d "${DB}_las" -c "select zeus_fraga_stada(500) ->> 'stadade'; select status from zeus_agarbeslut where id = '$L'" | tr '\n' ' ')
slang "${DB}_las"
case "$s1" in fel*|"") fel "låst fråga: städningen föll ($s1)";; esac
[ "$s2" = "15/15" ] || fel "låst fråga: självtestet med lock_timeout 1s gav $s2"
[ "$s3" = vantar ] || fel "låst fråga: den låsta frågan ändrades ($s3)"
case "$s4" in *inaktuell*) ;; *) fel "låst fråga: nästa svep tog inte frågan ($s4)";; esac
echo "341: en låst fråga hoppas över (städningen och självtestet 15/15 med lock_timeout 1s), nästa svep tar den"

# ---------------------------------------------------------------- 5. återställningen
mig "$DB" "$A341" || fel "återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$fore" ] || fel "återställningen gav inte före-läget"
mig "$DB" "$A341" || fel "återställningen en andra gång"
[ "$(avtryck "$DB")" = "$fore" ] || fel "en andra återställning ändrade läget"
mig "$DB" "$M341" || fel "341 efter återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$efter" ] || fel "341 efter återställningen gav inte efter-läget"
[ "$(sjalvtest "$DB")" = "15/15" ] || fel "självtestet efter återställningen och 341 igen"
echo "341: återställningen ger före-läget, en andra gång ingen ändring, 341 igen ger efter-läget och 15/15"
echo "prov 341: ok"
