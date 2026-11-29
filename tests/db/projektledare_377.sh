#!/bin/sh
# 377: projektledaren i skuggläge. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas, med 377 installerad i nummerloopen (tests/db/selftest.sh). Allt görs i egna kopior av den.
# $2 (valfri) schemaavtrycket före 377, som kedjan skrev i nummerloopen just före 377.
# 1. Självtestet 10/10 i kedjan.
# 2. Driftlikt: Elpriskollens form (aktivt projekt, publicera i ett tillägg, en stoppad order med PR 2, ett öppet ärende).
#    Underlaget bär ordern, ärendet och leveranskvittot; facitsvaret P8 och en beställd byggorder godkänns, och inget
#    verkställs (tests/db/projektledare_377_driftlik.sql).
# 3. Facit: var och en av punkterna i docs/zeus/skugglage/facit-elpriskollen.json, med bara de fält modellen får se
#    (id, tidpunkt, fraga, underlag), godtas av väckningen som skuggprov, målet bär frågan, och inget av punktens andra
#    fält (id, tidpunkt, ratt, godtagbara, fel, motivering och de andra) står som fält i målet.
# 4. Torrkörningens mönster i en kopia före 377 (begin, filen, självtestet, rollback): 10/10 och ingenting kvar.
# 5. Mutationer: utan rollmandatets delmängdsregel, utvecklarspärr och migrationskrav, utan rollmandatet i kontrollen,
#    utan mandatkontrollen för publicera och bygga, utan taket för kostnaden och uppföljningen, utan spärren
#    för öppna uppdrag, dygnstaket, nödstoppet, rollen och facitfälten, utan bundet i taket, med ett handlagt uppdrag
#    som ger beslut, med facitpunktens dolda fält i målet och med ett beslut som går att ändra är självtestet inte 10/10.
# 6. Återställningen är en exakt invers: schemaavtrycket efter återställningen är lika med avtrycket före 377 (i
#    kedjan, $2), en andra återställning ändrar ingenting, och 377 igen ger samma avtryck och självtestet 10/10.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
FORE=${2:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '377 kräver en kastbar testdatabas' >&2; exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M377="$REPO/supabase/migrations/377_projektledare.sql"
A377="$REPO/supabase/rollback/377_projektledare.sql"
FACIT="$REPO/docs/zeus/skugglage/facit-elpriskollen.json"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "377 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
ST='zeus_selftest_projektledare_377()'
mig() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >/dev/null 2>"$TMP/mig.err"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
avtryck() { pg_dump --schema-only -d "$1" | grep -v -e '^--' -e '^\\restrict' -e '^\\unrestrict' -e '^$' > "$2"; }
ID=$$

# 1
m=$(monster "$BASE")
[ "$m" = 1111111111 ] || fel "självtestet i kedjan är $m"
echo "377 ok: självtestet 10/10 i kedjan"
# 1b: självtestet står kvar 10/10 när en annan roll har en rad (som QA:s i 378), i en transaktion som rullas tillbaka.
m=$($Q -At -d "$BASE" <<'SQL' | tail -1
begin;
select set_config('zeus.rollmandat_fn', '1', true);
insert into zeus_rollmandat (roll, handling) select 'qa', 'bedom_leverans'
 where not exists (select 1 from zeus_rollmandat where roll = 'qa' and handling = 'bedom_leverans');
select set_config('zeus.rollmandat_fn', '', true);
select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_projektledare_377()) x;
rollback;
SQL
)
[ "$m" = 1111111111 ] || fel "självtestet med QA:s rad i zeus_rollmandat är $m"
echo "377 ok: självtestet 10/10 också med en rad för en annan roll (qa, bedom_leverans)"

# 2
kopia "$BASE" "${BASE}_pl377d_$ID"
ut=$(PGOPTIONS="-c client_min_messages=notice" $Q -d "${BASE}_pl377d_$ID" -f "$DIR/projektledare_377_driftlik.sql" 2>&1) \
  || { printf '%s\n' "$ut" >&2; fel "det driftlika provet föll"; }
printf '%s\n' "$ut" | sed -n 's/^.*NOTICE:  //p'
printf '%s\n' "$ut" | grep -q 'driftlik 377: P8 kalla_in_specialist: kontroll godkand lage skugga verkstalld f' \
  || fel "det driftlika provet godkände inte facitsvaret P8 i skuggläge"
printf '%s\n' "$ut" | grep -q 'driftlik 377: bestall_byggorder: kontroll godkand och 1 byggorder (oförändrat)' \
  || fel "det driftlika provet lade en byggorder eller nekade den"
echo "377 ok: driftlikt prov (underlaget bär ordern och kvittot, inget verkställs)"

# 3: facitpunkterna, med bara de fält modellen får se
python3 -I - "$FACIT" > "$TMP/punkter" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
for p in d["punkter"]:
    print(json.dumps({k: p[k] for k in ("id", "tidpunkt", "fraga", "underlag")}, ensure_ascii=False))
PY
kopia "$BASE" "${BASE}_pl377f_$ID"
F="${BASE}_pl377f_$ID"
np=0
while IFS= read -r punkt; do
  np=$((np + 1))
  ut=$($Q -At -d "$F" -v fall="$punkt" <<'SQL'
begin;
select set_config('request.jwt.claims', '', true);
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
insert into board_projects (name, thesis, status, phase, next_action, slug)
values ('Elpriskollen (prov 377)', 'Facitpunkt.', 'aktiv', 'Validering', 'Prov.', 'facit377') returning id \gset
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select (zeus_projektledare_vack(:'id', 'skuggprov', :'fall'::jsonb)) ->> 'task_id' as t \gset
select set_config('request.jwt.claims', '', true);
select case when g like '%' || (:'fall'::jsonb ->> 'fraga') || '%'
             and g !~ '"id": "P[0-9]' and g !~ '"(tidpunkt|ratt|godtagbara|fel|motivering|skal_som_ska_namnas|kostnad|belagg|efterhand|konstruerad|for_agaren|villkor|osakerhet|rubrik)":'
            then 'ok' else 'fel: ' || left(g, 300) end
  from (select goal g from agent_tasks where id = :'t') x;
rollback;
SQL
) || fel "facitpunkt $np godtogs inte av väckningen"
  [ "$(printf '%s\n' "$ut" | tail -1)" = ok ] || fel "facitpunkt $np: $ut"
done < "$TMP/punkter"
[ "$np" -ge 6 ] || fel "facit har bara $np punkter"
echo "377 ok: alla $np facitpunkter godtas som skuggprov utan dolda fält i målet"

# 6 (först: kopian efter återställningen är basen för 4)
EFTER="$TMP/efter.sql"; avtryck "$BASE" "$EFTER"
kopia "$BASE" "${BASE}_pl377a_$ID"
A="${BASE}_pl377a_$ID"
# Står en senare roll (378:s QA) i zeus_rollmandat i kedjan tas de raderna bort i kopian först: 377:s återställning
# stoppar annars, med rätta, tills den senare migrationen är återställd.
$Q -d "$A" -c "begin; select set_config('zeus.rollmandat_fn', '1', true); delete from zeus_rollmandat where roll <> 'projektledare'; commit;" >/dev/null
mig "$A" "$A377" || { cat "$TMP/mig.err" >&2; fel "återställningen föll"; }
avtryck "$A" "$TMP/ater1.sql"
if [ -n "$FORE" ]; then
  [ -s "$FORE" ] || fel "avtrycket före 377 ($FORE) saknas"
  diff -u "$FORE" "$TMP/ater1.sql" >"$TMP/diff1" || { head -40 "$TMP/diff1" >&2; fel "avtrycket efter återställningen skiljer sig från avtrycket före 377"; }
  echo "377 ok: avtrycket efter återställningen är lika med avtrycket före 377 ($(wc -l < "$FORE") rader)"
fi
cmp -s "$EFTER" "$TMP/ater1.sql" && fel "återställningen ändrade ingenting"
mig "$A" "$A377" || { cat "$TMP/mig.err" >&2; fel "en andra återställning föll"; }
avtryck "$A" "$TMP/ater2.sql"
cmp -s "$TMP/ater1.sql" "$TMP/ater2.sql" || fel "en andra återställning ändrade schemat"
[ "$($Q -At -d "$A" -c "select to_regclass('public.zeus_projektledare_beslut') is null and to_regclass('public.zeus_projektledare_atgarder') is null
    and not exists (select 1 from zeus_installningar where nyckel = 'projektledare.kr_per_dygn')
    and not exists (select 1 from pg_trigger where tgname = 'zeus_projektledare_ur_uppdrag')
    and to_regclass('public.zeus_rollmandat') is null
    and not exists (select 1 from pg_proc where proname like 'zeus_projektledare%' or proname like 'zeus_rollmandat%'
                      or proname = 'zeus_selftest_projektledare_377')")" = t ] \
  || fel "något av 377 finns kvar efter återställningen"
echo "377 ok: återställningen tar bort 377:s objekt och inställningen, och en andra gång ändrar ingenting"

# 4: torrkörningens mönster i en kopia före 377
kopia "$A" "${BASE}_pl377t_$ID"
T="${BASE}_pl377t_$ID"
avtryck "$T" "$TMP/torr_fore.sql"
{ echo 'begin;'; cat "$M377"; echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; \
  echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; echo 'rollback;'; } > "$TMP/torr.sql"
torr=$(PGOPTIONS="-c client_min_messages=warning" $Q -At -d "$T" -f "$TMP/torr.sql" 2>"$TMP/torr.err") || { cat "$TMP/torr.err" >&2; fel "torrkörningen föll"; }
[ "$(printf '%s\n' "$torr" | grep -c '^1111111111$')" = 2 ] || fel "torrkörningen gav $torr"
avtryck "$T" "$TMP/torr_efter.sql"
cmp -s "$TMP/torr_fore.sql" "$TMP/torr_efter.sql" || fel "torrkörningen lämnade något kvar"
[ "$($Q -At -d "$T" -c "select count(*) from zeus_installningar where nyckel = 'projektledare.kr_per_dygn'")" = 0 ] \
  || fel "torrkörningen lämnade inställningen kvar"
echo "377 ok: torrkörningen 10/10 två gånger, ingenting kvar"

# 6 (forts.): 377 igen på den återställda kopian
mig "$A" "$M377" || { cat "$TMP/mig.err" >&2; fel "377 igen efter återställningen föll"; }
avtryck "$A" "$TMP/igen.sql"
diff -u "$EFTER" "$TMP/igen.sql" >"$TMP/diff2" || { head -40 "$TMP/diff2" >&2; fel "377 igen gav ett annat avtryck än kedjan efter 377"; }
[ "$(monster "$A")" = 1111111111 ] || fel "självtestet efter 377 igen är $(monster "$A")"
echo "377 ok: 377 igen ger samma avtryck som kedjan och självtestet 10/10"

# 5: mutationer (varje mutation ersätter en funktion med en försvagad källa och provar självtestet)
kopia "$BASE" "${BASE}_pl377m_$ID"
M="${BASE}_pl377m_$ID"
n=0; v=0
mutera() {
  # $1 namn, $2 funktion, $3 text som byts, $4 ersättning
  v=$((v + 1))
  ut=$($Q -At -d "$M" -v fn="$2" -v fran="$3" -v till="$4" <<'SQL'
begin;
select case when replace(d, :'fran', :'till') = d then 'select ''mutationen ändrade ingenting'''
            else replace(d, :'fran', :'till') end
  from (select pg_get_functiondef(:'fn'::regprocedure) d) s \gexec
select string_agg(case when ok then '1' else '0' end, '') from zeus_selftest_projektledare_377();
rollback;
SQL
)
  if [ "$ut" = 1111111111 ] || printf '%s\n' "$ut" | grep -q 'mutationen ändrade ingenting'; then
    echo "  mutationen $1 fångas INTE ($ut)" >&2
  else
    n=$((n + 1)); echo "  mutationen $1 fångas av självtestet ($ut)"
  fi
}
K='public.zeus_projektledare_kontroll(uuid,jsonb,timestamp with time zone)'
V='public.zeus_projektledare_vack(uuid,text,jsonb)'
mutera publicera_utan_mandat "$K" \
  "elsif a.mandat = 'publicera' and not zeus_projekt_mandat_tillater(p_project, 'publicera') then" 'elsif false then'
mutera bygga_utan_mandat "$K" "elsif a.mandat = 'bygga' and not exists" "elsif a.mandat = 'bygga' and false and not exists"
mutera kostnad_utan_tak "$K" 'if v_kost < 0 or v_kost > v_tak then' 'if v_kost < 0 then'
mutera uppfoljning_utan_grans "$K" "or v_upp > p_nu + interval '7 days'" ''
mutera tva_oppna "$V" "and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then 'ett projektledaruppdrag pågår'" \
  "and false) then 'ett projektledaruppdrag pågår'"
mutera utan_dygnstak "$V" "or v_budget > (v_kvar ->> 'kvar')::numeric" ''
mutera utan_nodstopp "$V" "when coalesce((zeus_installning('nodstopp') #>> '{}') = 'true', true) then" 'when false then'
mutera vem_som_helst "$V" "if zeus_request_role() not in ('service_role', '') then" 'if false then'
mutera facit_extra_falt "$V" "if v_nyckel not in ('id', 'tidpunkt', 'fraga', 'underlag') then" 'if false then'
mutera utan_bundet 'public.zeus_projektledare_kvar(uuid)' \
  "where t.goal like v_mal and t.status in ('pending', 'claimed', 'running', 'waiting_approval');" 'where false;'
mutera handlagt_uppdrag 'public.zeus_projektledare_ur_uppdrag()' \
  "if v_pid is null or e.id is null or (e.data ->> 'project_id')::uuid is distinct from v_pid then" 'if v_pid is null then'
mutera facit_dolt_i_malet 'public.zeus_projektledare_mal(uuid,text,jsonb)' "v_underlag := p_fall -> 'underlag';" 'v_underlag := p_fall;'
mutera beslut_kan_andras 'public.zeus_projektledare_beslut_guard()' "if tg_op <> 'INSERT' then" "if tg_op = 'DELETE' then"
G='public.zeus_rollmandat_guard()'
mutera roll_utan_delmangd "$G" "if new.roll <> 'projektledare' and not exists" "if false and not exists"
mutera utvecklaren_bedomer "$G" "if new.roll = 'utvecklare' and new.handling = 'bedom_leverans' then" 'if false then'
mutera rollmandat_utan_migration "$G" "if coalesce(current_setting('zeus.rollmandat_fn', true), '') <> '1' then" 'if false then'
mutera kontroll_utan_rollmandat "$K" "elsif not zeus_rollmandat_tillater('projektledare', a.atgard) then" 'elsif false then'
echo "mutationsprov 377: $n/$v"
[ "$n" = "$v" ] || fel "$n av $v mutationer fångades"
echo "377: alla prov gröna"
