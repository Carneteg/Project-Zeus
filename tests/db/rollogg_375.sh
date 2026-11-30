#!/bin/sh
# 375: roll-loggen (zeus_rollhandelse, zeus_rollhandelse_skriv och triggrarna på byggorder, granskningar och rökprov).
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning före 375).
# 1. Basen har inget av 375. Driftens form läggs i basen före 375: Elpriskollen (slug elpriskollen) med en godkänd plan,
#    stängda ordrar (godkänd, underkänd, stoppad), en planerad order, en granskning och två avslutade rökprov, och alla
#    öppna platser upptagna av aktiva projekt (självtestets fixturer går då bara igenom med 355:s undantag).
#    Samma prov körs också i en tom bas (utan driftens form), så att självtestet inte beror på vad som redan finns.
# 2. Stopp innan något ändras: en främmande funktion med ett av 375:s namn, en främmande trigger med 375:s prefix, en
#    befintlig zeus_rollhandelse i en annan form och en kolumn som triggrarna läser som saknas.
# 3. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 7/7 två gånger, ingenting kvar.
# 4. 375 två gånger: bara 375:s objekt är nya (åtta funktioner, en tabell, sex triggrar, en policy, ett index); inga
#    befintliga funktioner, vyer, triggrar eller rader ändras, roll-loggen är tom (ingen efterfyllnad); självtestet 7/7.
# 5. Klart när (byggplanen C11): Elpriskollens planerade order går planerad -> byggs -> granskas -> godkänd med en
#    granskning, och ett nytt rökprov går start -> pr -> mergad (klar). Det ger raderna i roll-loggen för Elpriskollen, i
#    ordning och med texten ordagrant, utan modellanrop (zeus_vaxel_log, agent_tasks och net.http_request_queue
#    oförändrade). Ägaren läser dem i sin session (authenticator, authenticated); en annan inloggad ser inga, anon nekas;
#    skriv går för service_role och nekas för authenticated.
# 6. Ett fel i loggskrivningen fäller aldrig ändringen: med en zeus_rollhandelse_lagg som alltid fallerar går en ny order,
#    varje statusbyte, en granskning och ett rökprov igenom, med en varning och utan rad. Utan triggerns felfångst fäller
#    samma fel byggordern (provet prövar sig självt).
# 6b. Projektets lås: när en annan session håller projektraden FOR UPDATE går ett statusbyte på zeus_byggorder igenom
#    utan att vänta (varning, ingen rad), och inget dödläge uppstår när den sessionen sedan vill ändra samma order. Utan
#    nowait väntar statusbytet och samma fall ger ett dödläge (provet prövar sig självt).
# 7. Mutationer: varje borttagen del av spärrarna och triggrarna fångas av självtestet.
# 8. Nattpasset (322) med ALLA sviter, i en kopia före 375 och en efter (samtidigt): ingen svit som var grön före 375 är
#    röd efter, och 375:s svit är med och grön.
# 9. Återställningen ger före-lägets schemaavtryck (funktioner, vyer, tabeller, kolumner, triggrar, policyer, index,
#    villkor och rättigheter), en andra gång ändrar ingenting och 375 igen ger 7/7 och efter-lägets avtryck.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '375 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_rl375_$$"
TOM="${BASE}_rl375t_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M375="$REPO/supabase/migrations/375_rollhandelse.sql"
A375="$REPO/supabase/rollback/375_rollhandelse.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" "$TOM" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "375 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_rollhandelse_375()'
AGARE='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
ANNAN='{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}'
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Schemat i public: funktioner (källa, ägare, rättigheter, security, config), vyer, tabeller med kolumner, rättigheter och
# RLS, triggrar, policyer, index och villkor.
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || pg_get_userbyid(p.proowner) || ' '
           || coalesce(p.proacl::text, '') || ' ' || p.prosecdef::text || ' ' || coalesce(array_to_string(p.proconfig, ','), '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
    union all select 'r ' || c.oid::regclass::text || ' ' || coalesce(c.relacl::text, '') || ' ' || c.relrowsecurity::text || ' '
           || (select string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod) || ':' || a.attnotnull::text
                                 || ':' || coalesce(pg_get_expr(d.adbin, d.adrelid), '') || ':' || a.attidentity::text, ',' order by a.attnum)
                 from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
                where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped)
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'S')
    union all select 't ' || t.tgrelid::regclass::text || ' ' || t.tgname || ' ' || t.tgenabled::text || ' ' || md5(pg_get_triggerdef(t.oid))
      from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal
    union all select 'p ' || tablename || ' ' || policyname || ' ' || cmd || ' ' || array_to_string(roles, ',') || ' '
           || coalesce(qual, '') || ' ' || coalesce(with_check, '') from pg_policies where schemaname = 'public'
    union all select 'i ' || indexrelid::regclass::text || ' ' || md5(pg_get_indexdef(indexrelid))
      from pg_index i join pg_class c on c.oid = i.indrelid where c.relnamespace = 'public'::regnamespace
    union all select 'c ' || conrelid::regclass::text || ' ' || conname || ' ' || md5(pg_get_constraintdef(oid))
      from pg_constraint where connamespace = 'public'::regnamespace) t"; }
# Raderna som 375 läser från eller som självtestet rör.
rader() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(b::text, chr(10) order by b.id) from zeus_byggorder b), '')
    || coalesce((select string_agg(g::text, chr(10) order by g.id) from zeus_granskningar g), '')
    || coalesce((select string_agg(r::text, chr(10) order by r.natt, r.project_id) from zeus_rokprov r), '')
    || coalesce((select string_agg(p::text, chr(10) order by p.id) from board_projects p), '')
    || coalesce((select string_agg(t.id::text || t.status, chr(10) order by t.id) from agent_tasks t), '')
    || (select count(*)::text from zeus_vaxel_log))"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 375): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/343_rokprov_natt.sql$' "$TMP/ordning" || fel 'basen saknar 343'
grep -q '^supabase/migrations/373_granskarprov.sql$' "$TMP/ordning" || fel 'basen saknar 373'
! grep -q '/37[5-9]_' "$TMP/ordning" || fel 'basen har redan 375 eller senare'
while read -r f; do
  # 372 är beroende av 376 och hör inte till provbasen före 375.
  if [ "$f" = supabase/migrations/372_tva_statusar_per_steg.sql ]; then continue; fi
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$($Q -At -d "$DB" -c "select to_regclass('public.zeus_rollhandelse') is null and to_regprocedure('$ST') is null
  and not exists (select 1 from pg_proc where proname like 'zeus_rollhandelse%')
  and not exists (select 1 from pg_trigger where tgname like 'zeus_rollhandelse%')")" = t || fel 'basen har redan något av 375'
# En tom kopia av basen, utan driftens form.
kopia "$DB" "$TOM"
KOPIOR=$(printf '%s' "$KOPIOR" | sed "s/ $TOM//")
# Driftens form: Elpriskollen med historik, och alla öppna platser upptagna.
$Q -d "$DB" >/dev/null 2>"$TMP/form.err" <<SQL || { cat "$TMP/form.err" >&2; fel 'driftens form gick inte att lägga i basen'; }
do \$f\$
declare
  pid uuid; plan uuid; o uuid; tk uuid; i int;
begin
  perform set_config('request.jwt.claims', '$AGARE', true);
  insert into board_projects (name, slug, thesis, status, phase, next_action)
  values ('Elpriskollen', 'elpriskollen', 'Elpriset per timme för hushåll.', 'aktiv', 'Validering', 'Bygg nästa del.')
  returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, '[{"nr": 1, "titel": "Timpris", "mal": "Visa elpriset per timme.", "klart_nar": ["Sidan visar timpris"], "sokvagar": ["src/a"], "budget_sek": 10}]'::jsonb,
          40, repeat('e', 64), 'godkand', 'Elpriskollens plan.', now() - interval '10 days')
  returning id into plan;
  for i in 1 .. 3 loop
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall, klass,
                                created_at, uppdaterad_at)
    values (plan, pid, i, 0, 'Del ' || i, 'Elpriskollens del ' || i || '.', array['Klar'], array['src/d' || i], 10,
            (array['godkand', 'underkand', 'stoppad'])[i], 'Historik ' || i || '.', 'koda-liten',
            now() - make_interval(days => 10 - i), now() - make_interval(days => 10 - i));
  end loop;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, klass)
  values (plan, pid, 4, 0, 'Prisgraf', 'Visa en graf över dygnets elpris.', array['Grafen syns'], array['src/graf'], 10, 'planerad', 'koda-liten');
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
  values ('[TEXTLÄGE] Elpriskollen del 1.', (select id from zeus_workspaces where slug = 'zeus'), pid, 'bygg', 'completed')
  returning id into tk;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                 granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion)
  values (tk, 'bygge', repeat('1', 40), 'godkann', '[]', '[]', '[]', 'Historik.', 'openai', 'gpt-x', array['anthropic'], true, true, 1);
  perform set_config('zeus.granskning_fn', '', true);
  insert into zeus_rokprov (natt, project_id, plan_id, steg, avslut, avslutad_at)
  values (current_date - 2, pid, plan, 'pr', 'sluttid', now() - interval '2 days'),
         (current_date - 1, pid, plan, 'pr', 'hinder', now() - interval '1 day');
  -- Alla öppna platser upptagna.
  i := 0;
  while (select count(*) from board_projects where status = 'aktiv') < public.board_slot_cap() and i < 50 loop
    i := i + 1;
    perform set_config('request.jwt.claims', '$AGARE', true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Driftform 375 ' || i, 'Upptar en plats.', 'aktiv', 'Validering', 'Inget.');
    perform set_config('request.jwt.claims', '', true);
  end loop;
end \$f\$;
SQL
FORM=$($Q -At -d "$DB" -c "select (select count(*) from zeus_byggorder b join board_projects p on p.id = b.project_id where p.slug = 'elpriskollen')
  || ' ordrar, ' || (select count(*) from zeus_rokprov) || ' rökprov, ' || (select count(*) from board_projects where status = 'aktiv')
  || ' av ' || public.board_slot_cap() || ' platser'")
case "$FORM" in "4 ordrar, 2 rökprov, "*) ;; *) fel "driftens form: $FORM" ;; esac
test "$($Q -At -d "$DB" -c "select count(*) >= public.board_slot_cap() from board_projects where status = 'aktiv'")" = t || fel 'platserna är inte upptagna'
FORE_AVTRYCK=$(avtryck "$DB")
printf '%s\n' "$FORE_AVTRYCK" >"$TMP/fore.avtryck"
FORE_RADER=$(rader "$DB")
echo "375 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) utan 375, med driftens form (Elpriskollen: $FORM)"

# ---------------------------------------------------------------- 2. stopp innan något ändras
stopp() {
  # $1 ändring före 375, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M375"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "375 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "375 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "create function zeus_rollhandelse_skriv(uuid, text, text, text, text, text, text) returns bigint language sql as \$f\$ select 1::bigint \$f\$;" \
  'zeus_spärr: 375: public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text) finns redan med en annan källa'
stopp "create function zeus_selftest_rollhandelse_375() returns table (test text, ok boolean, detalj text) language sql as \$f\$ select 'x', true, 'ok' \$f\$;" \
  'zeus_spärr: 375: public.zeus_selftest_rollhandelse_375() finns redan med en annan källa'
stopp "create function pg_temp.x() returns trigger language plpgsql as \$f\$ begin return null; end \$f\$;
  create trigger zeus_rollhandelse_annan after insert on zeus_byggorder for each row execute function pg_temp.x();" \
  'zeus_spärr: 375: en okänd trigger zeus_rollhandelse_annan på zeus_byggorder finns redan'
stopp "create table zeus_rollhandelse (id bigint primary key, projekt_id uuid);" \
  'zeus_spärr: 375: zeus_rollhandelse finns redan med en annan form'
stopp "alter table zeus_rokprov rename column hinder to hindret;" \
  'zeus_spärr: 375: zeus_byggorder, zeus_granskningar, zeus_rokprov eller agent_tasks har inte väntad form'
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'något ändrades trots stoppen'
echo '375 OK: stopp vid en främmande skrivfunktion och ett främmande självtest, en främmande trigger, en roll-logg i annan form och en saknad kolumn, innan något ändras'

# ---------------------------------------------------------------- 3. torrkörningens mönster
for d in "$DB" "$TOM"; do
  t=$( { printf 'begin;\n'; cat "$M375"
         printf "\nselect ' ' || count(*) filter (where ok) || '/' || count(*) from %s;\n" "$ST"
         printf "select ' ' || count(*) filter (where ok) || '/' || count(*) from %s;\nrollback;\n" "$ST"; } \
       | $Q -At -d "$d" 2>"$TMP/torr.err" | tr -d '\n') || { cat "$TMP/torr.err" >&2; fel "torrkörningen gick inte ($d)"; }
  test "$t" = " 7/7 7/7" || fel "torrkörningen ($d): '$t' ($(cat "$TMP/torr.err"))"
done
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'torrkörningen lämnade något kvar'
test "$(rader "$DB")" = "$FORE_RADER" || fel 'torrkörningen lämnade rader kvar'
echo '375 OK: torrkörningens mönster ger 7/7 två gånger, i driftens form (platserna upptagna) och i en tom bas, och lämnar ingenting kvar'

# ---------------------------------------------------------------- 4. 375 två gånger
kopia "$DB" "${DB}_nf"
$Q -1 -d "$DB" -f "$M375" >/dev/null 2>"$TMP/i1" || { cat "$TMP/i1" >&2; fel '375 gick inte att installera'; }
EFTER_AVTRYCK=$(avtryck "$DB")
printf '%s\n' "$EFTER_AVTRYCK" >"$TMP/efter.avtryck"
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | grep '^<' >"$TMP/borta" || true
[ ! -s "$TMP/borta" ] || fel "375 ändrade eller tog bort befintliga objekt: $(head -5 "$TMP/borta")"
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | sed -n 's/^> //p' >"$TMP/nya"
awk '{print $1, $2, ($1 == "t" || $1 == "p" || $1 == "c") ? $3 : ""}' "$TMP/nya" | sed 's/ *$//' | sort >"$TMP/nya.namn"
sort >"$TMP/nya.vant" <<'EOF'
c zeus_rollhandelse zeus_rollhandelse_belagg_check
c zeus_rollhandelse zeus_rollhandelse_kalla_check
c zeus_rollhandelse zeus_rollhandelse_nasta_steg_check
c zeus_rollhandelse zeus_rollhandelse_pkey
c zeus_rollhandelse zeus_rollhandelse_projekt_id_fkey
c zeus_rollhandelse zeus_rollhandelse_roll_check
c zeus_rollhandelse zeus_rollhandelse_status_check
c zeus_rollhandelse zeus_rollhandelse_vad_check
c zeus_rollhandelse zeus_rollhandelse_varfor_check
f zeus_rollhandelse_fran_byggorder()
f zeus_rollhandelse_fran_granskning()
f zeus_rollhandelse_fran_rokprov()
f zeus_rollhandelse_guard()
f zeus_rollhandelse_kort(text)
f zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)
f zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)
f zeus_selftest_rollhandelse_375()
i zeus_rollhandelse_pkey
i zeus_rollhandelse_projekt_tid
p zeus_rollhandelse zeus_rollhandelse_agare
r zeus_rollhandelse
r zeus_rollhandelse_id_seq
t zeus_byggorder zeus_rollhandelse_byggorder_ny
t zeus_byggorder zeus_rollhandelse_byggorder_status
t zeus_granskningar zeus_rollhandelse_granskning
t zeus_rokprov zeus_rollhandelse_rokprov
t zeus_rollhandelse zeus_rollhandelse_guard
t zeus_rollhandelse zeus_rollhandelse_guard_truncate
EOF
diff "$TMP/nya.vant" "$TMP/nya.namn" >"$TMP/nya.diff" || { cat "$TMP/nya.diff" >&2; fel '375 lade till andra objekt än väntat'; }
test "$(rader "$DB")" = "$FORE_RADER" || fel '375 ändrade rader vid installationen'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_rollhandelse")" = 0 || fel 'roll-loggen är inte tom efter installationen (efterfyllnad)'
$Q -1 -d "$DB" -f "$M375" >/dev/null 2>"$TMP/i2" || { cat "$TMP/i2" >&2; fel '375 en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel '375 en andra gång ändrade något'
r=$(monster "$DB"); test "$r" = 1111111 || fel "självtestet efter 375: $r ($($Q -At -d "$DB" -c "select string_agg(detalj, '; ') from $ST where not ok"))"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_rollhandelse")" = 0 || fel 'självtestet lämnade rader kvar'
$Q -1 -d "$TOM" -f "$M375" >/dev/null 2>"$TMP/i3" || { cat "$TMP/i3" >&2; fel '375 i den tomma basen'; }
r=$(monster "$TOM"); test "$r" = 1111111 || fel "självtestet i den tomma basen: $r"
slang "$TOM"
echo "375 OK: 375 två gånger: bara 375:s $(wc -l <"$TMP/nya.vant" | tr -d ' ') objekt är nya, inga befintliga ändras, inga rader, tom logg; självtestet 7/7 (också i en tom bas)"

# ---------------------------------------------------------------- 5. klart när: en byggorder för Elpriskollen
NET=$($Q -At -d "$DB" -c "select case when to_regclass('net.http_request_queue') is null then 'saknas' else 'finns' end")
r=$($Q -At -d "$DB" 2>"$TMP/klart.err" <<'SQL'
begin;
create temp table fore as select (select count(*) from zeus_vaxel_log) vaxel, (select count(*) from agent_tasks) uppdrag;
do $k$
declare
  pid uuid := (select id from board_projects where slug = 'elpriskollen');
  o uuid := (select id from zeus_byggorder b where b.project_id = pid and b.status = 'planerad');
  tk uuid;
  plan uuid := (select plan_id from zeus_byggorder where id = o);
  q bigint := 0; q2 bigint := 0;
begin
  if to_regclass('net.http_request_queue') is not null then execute 'select count(*) from net.http_request_queue' into q; end if;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
  values ('[TEXTLÄGE] Elpriskollen del 4.', (select id from zeus_workspaces where slug = 'zeus'), pid, 'bygg') returning id into tk;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'byggs', task_id = tk where id = o;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas', pr_nummer = 41, head_sha = repeat('f', 40) where id = o;
  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                 granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion)
  values (tk, 'bygge', repeat('f', 40), 'godkann', '[]', '[]', '[]', 'Grafen visar dygnets elpris och CI är grön.',
          'openai', 'gpt-x', array['anthropic'], true, true, 1);
  perform set_config('zeus.granskning_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'godkand', verifierad_sha = repeat('f', 40) where id = o;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_rokprov (natt, project_id, plan_id, order_id, steg) values (current_date, pid, plan, o, 'start');
  update zeus_rokprov set steg = 'pr' where natt = current_date and project_id = pid;
  update zeus_rokprov set steg = 'mergad', avslut = 'klar', avslutad_at = now() where natt = current_date and project_id = pid;
  if to_regclass('net.http_request_queue') is not null then execute 'select count(*) from net.http_request_queue' into q2; end if;
  if q2 <> q then raise exception 'ett anrop köades i net.http_request_queue'; end if;
end $k$;
select 'R ' || r.roll || '|' || r.status || '|' || r.vad || '|' || r.varfor || '|' || coalesce(r.belagg, '-') || '|' || coalesce(r.nasta_steg, '-')
  from zeus_rollhandelse r join board_projects p on p.id = r.projekt_id where p.slug = 'elpriskollen' order by r.id;
select 'X ' || count(*) from zeus_rollhandelse r join board_projects p on p.id = r.projekt_id where p.slug <> 'elpriskollen';
select 'V ' || ((select count(*) from zeus_vaxel_log) - vaxel) || ' ' || ((select count(*) from agent_tasks) - uppdrag - 1) from fore;
-- Ägarens session (som PostgREST), en annan inloggad och anon.
set local session authorization authenticator;
set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
select 'A ' || count(*) from zeus_rollhandelse r where r.projekt_id = (select id from board_projects where slug = 'elpriskollen');
select set_config('request.jwt.claims', '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}', true);
select 'B ' || count(*) from zeus_rollhandelse;
reset role;
reset session authorization;
rollback;
SQL
) || { cat "$TMP/klart.err" >&2; fel "klart när-provet gick inte: $r"; }
F=$(printf 'f%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40)
OID=$($Q -At -d "$DB" -c "select id from zeus_byggorder b where b.project_id = (select id from board_projects where slug = 'elpriskollen') and b.status = 'planerad'")
NATT=$($Q -At -d "$DB" -c "select current_date")
printf '%s\n' "$r" | grep '^R ' >"$TMP/klart.rader" || true
cat >"$TMP/klart.vant" <<EOF
R utvecklare|pagar|Bygger del 4: Prisgraf|Ordern är nästa del i projektets byggplan.|byggorder $OID|Lämna en PR för granskning.
R utvecklare|klar|Lämnade del 4 till granskning: Prisgraf|Ändringen ska bedömas innan den mergas.|PR #41, commit $F, byggorder $OID|Granskaren bedömer ändringen.
R granskare|klar|Granskade bygget vid commit ffffffffffff: godkänd.|Grafen visar dygnets elpris och CI är grön.|PR #41, commit $F, granskning GRANSKNING|Ändringen kan mergas när kontrollerna är gröna.
R em|klar|Del 4 är godkänd: Prisgraf|Granskningen godkände ändringen.|PR #41, commit $F, byggorder $OID|Nästa del i byggplanen.
R qa|pagar|Rökprovet för natten $NATT startade i steget start.|Nattens rökprov prövar kedjan från plan till mergad PR utan ägaren.|rökprov $NATT, byggorder $OID|Rökprovet går vidare till nästa steg.
R qa|pagar|Rökprovet för natten $NATT nådde steget pr.|Nattens rökprov prövar kedjan från plan till mergad PR utan ägaren.|rökprov $NATT, byggorder $OID|Rökprovet går vidare till nästa steg.
R qa|klar|Rökprovet för natten $NATT avslutades i steget mergad (klar).|Kedjan gick hela vägen till en mergad PR.|rökprov $NATT, byggorder $OID|Nästa natts rökprov.
EOF
sed 's/granskning [0-9a-f-]\{36\}|/granskning GRANSKNING|/' "$TMP/klart.rader" | diff "$TMP/klart.vant" - >"$TMP/klart.diff" \
  || { cat "$TMP/klart.diff" >&2; fel 'raderna för Elpriskollen är inte de väntade'; }
printf '%s\n' "$r" | grep -qx 'X 0' || fel "andra projekt fick rader: $r"
printf '%s\n' "$r" | grep -qx 'V 0 0' || fel "modellanrop eller nya uppdrag under klart när-provet: $r"
printf '%s\n' "$r" | grep -qx 'A 7' || fel "ägaren ser inte Elpriskollens rader i sin session: $r"
printf '%s\n' "$r" | grep -qx 'B 0' || fel "en annan inloggad ser rader: $r"
# Skrivvägen: service_role får, authenticated och anon får inte; anon läser inte.
r=$($Q -At -d "$DB" 2>&1 <<SQL
begin;
set local session authorization authenticator;
set local role service_role;
select 'S ' || (zeus_rollhandelse_skriv((select id from board_projects where slug = 'elpriskollen'), 'pm', 'Väljer timpris som nästa problem.',
  'Kunderna frågar efter timpris.', 'planerad') > 0)::text;
rollback;
SQL
) || fel "service_role fick inte skriva: $r"
printf '%s\n' "$r" | grep -qx 'S true' || fel "service_role skrev inte: $r"
for roll in authenticated anon; do
  if r=$($Q -At -d "$DB" 2>&1 <<SQL
begin;
set local session authorization authenticator;
set local role $roll;
select set_config('request.jwt.claims', '$AGARE', true);
select zeus_rollhandelse_skriv(gen_random_uuid(), 'pm', 'Vad.', 'Varför.', 'klar');
rollback;
SQL
  ); then fel "$roll fick köra skriv"; fi
  case "$r" in *'permission denied'*) ;; *) fel "$roll nekades av annat skäl: $r" ;; esac
done
if r=$($Q -At -d "$DB" -c "begin; set local session authorization authenticator; set local role anon; select count(*) from zeus_rollhandelse; rollback;" 2>&1); then
  fel 'anon fick läsa roll-loggen'
fi
case "$r" in *'permission denied'*) ;; *) fel "anon nekades av annat skäl: $r" ;; esac
test "$(rader "$DB")" = "$FORE_RADER" || fel 'klart när-provet lämnade rader kvar'
echo "375 OK: klart när: Elpriskollens order (byggs, granskas, granskning, godkänd) och ett rökprov (start, pr, mergad) ger 7 rader ordagrant, inga för andra projekt, 0 modellanrop, 0 nya uppdrag, net-kön oförändrad ($NET); ägaren ser 7, en annan inloggad 0; skriv går för service_role, nekas för authenticated och anon; anon läser inte"

# ---------------------------------------------------------------- 6. ett fel i loggen fäller aldrig ändringen
cat >"$TMP/trasig.sql" <<'SQL'
create or replace function public.zeus_rollhandelse_lagg(p_projekt_id uuid, p_roll text, p_vad text, p_varfor text,
  p_status text, p_belagg text, p_nasta_steg text, p_kalla text) returns bigint language plpgsql security definer
  set search_path = public as $t$ begin raise exception 'prov 375: loggen fallerar'; end $t$;
SQL
cat >"$TMP/fall.sql" <<'SQL'
do $k$
declare
  pid uuid := (select id from board_projects where slug = 'elpriskollen');
  o uuid := (select id from zeus_byggorder b where b.project_id = pid and b.status = 'planerad');
  plan uuid := (select plan_id from zeus_byggorder where id = o);
  tk uuid; o2 uuid;
begin
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
  values ('[TEXTLÄGE] Elpriskollen fel.', (select id from zeus_workspaces where slug = 'zeus'), pid, 'bygg') returning id into tk;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'byggs', task_id = tk where id = o;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'underkand', utfall = 'Underkänd i provet.' where id = o;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass)
  values (plan, pid, 4, 1, o, 'Prisgraf igen', 'Visa en graf över dygnets elpris.', array['Grafen syns'], array['src/graf'], 10,
          'planerad', 'koda-liten')
  returning id into o2;
  if o2 is null then raise exception 'den nya ordern skrevs inte'; end if;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                 granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion)
  values (tk, 'bygge', repeat('9', 40), 'avsla', '[]', '[{"text": "fel"}]', '[]', 'Fel.', 'openai', 'gpt-x', array['anthropic'],
          true, false, 1);
  perform set_config('zeus.granskning_fn', '', true);
  insert into zeus_rokprov (natt, project_id, plan_id, steg) values (current_date, pid, plan, 'start');
  update zeus_rokprov set steg = 'pr', avslut = 'hinder', hinder = 'Provets hinder.' where natt = current_date and project_id = pid;
end $k$;
SQL
TRASIG=$(cat "$TMP/trasig.sql")
FALL=$(cat "$TMP/fall.sql")
r=$( { printf 'begin;\n%s\n%s\n' "$TRASIG" "$FALL"
       printf "select 'N ' || count(*) from zeus_rollhandelse;\n"
       printf "select 'O ' || string_agg(status, ',' order by forsok) from zeus_byggorder where project_id = (select id from board_projects where slug = 'elpriskollen') and del_nr = 4;\n"
       printf "select 'G ' || count(*) from zeus_granskningar where commit_sha = repeat('9', 40);\n"
       printf "select 'K ' || avslut from zeus_rokprov where natt = current_date;\nrollback;\n"; } | $Q -At -d "$DB" 2>"$TMP/sakert.err") \
  || { cat "$TMP/sakert.err" >&2; fel 'en ändring föll när loggen fallerade'; }
printf '%s\n' "$r" | grep -qx 'N 0' || fel "loggen skrev trots felet: $r"
printf '%s\n' "$r" | grep -qx 'O underkand,planerad' || fel "byggordrarna efter felet: $r"
printf '%s\n' "$r" | grep -qx 'G 1' || fel "granskningen efter felet: $r"
printf '%s\n' "$r" | grep -qx 'K hinder' || fel "rökprovet efter felet: $r"
VARN=$(grep -c 'WARNING:  zeus_rollhandelse (375): ingen rad för' "$TMP/sakert.err" || true)
[ "$VARN" = 6 ] || fel "väntade 6 varningar (byggs, underkänd, ny order, granskning, rökprov start och avslut), fick $VARN: $(cat "$TMP/sakert.err")"
# Provet prövar sig självt: utan triggerns felfångst fäller samma fel byggordern.
UTAN=$(python3 - <<'PY'
print("do $x$ declare d text := pg_get_functiondef('public.zeus_rollhandelse_fran_byggorder()'::regprocedure); begin "
      "if position('exception when others then' in d) = 0 then raise exception 'felfångsten saknas'; end if; "
      "d := replace(d, $m$  exception when others then\n    raise warning 'zeus_rollhandelse (375): ingen rad för byggorder %: %', new.id, sqlerrm;\n$m$, ''); "
      "if position('exception when others then' in d) > 0 then raise exception 'felfångsten finns kvar'; end if; "
      "execute d; end $x$;")
PY
)
if r=$( { printf 'begin;\n%s\n%s\n%s\nrollback;\n' "$TRASIG" "$UTAN" "$FALL"; } | $Q -At -d "$DB" 2>&1); then
  fel 'utan felfångsten gick byggordern ändå igenom (provet prövar inget)'
fi
case "$r" in *'prov 375: loggen fallerar'*) ;; *) fel "utan felfångsten föll byggordern av annat skäl: $r" ;; esac
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel 'felprovet lämnade något kvar'
test "$(rader "$DB")" = "$FORE_RADER" || fel 'felprovet lämnade rader kvar'
echo '375 OK: när loggskrivningen fallerar går två statusbyten, en ny order, en granskning och ett rökprov igenom med 6 varningar och ingen rad; utan felfångsten fäller samma fel byggordern'

# ---------------------------------------------------------------- 6b. projektets lås: triggern väntar aldrig, inget dödläge
# Inserten i roll-loggen tar FOR KEY SHARE på projektraden (främmande nyckel). En annan session som håller
# board_projects ... FOR UPDATE (som zeus_sjalvandring_angra) får aldrig bromsa ett statusbyte på zeus_byggorder: triggern
# tar låset med nowait, och ett upptaget lås ger en varning och ingen rad. Två fall i en kopia, med två riktiga sessioner:
#   V: A håller projektet FOR UPDATE i 4 s; B (lock_timeout 1500ms) byter orderns status och mäter tiden.
#   D: A håller projektet FOR UPDATE och vill efter 2 s ändra samma order; B byter status och håller ordern i 3 s.
# Provet prövar sig självt: utan nowait väntar B i V tills lock_timeout, och D ger ett dödläge.
L="${DB}_las"
kopia "$DB" "$L"
LAS_PID=$($Q -At -d "$L" -c "select id from board_projects where slug = 'elpriskollen'")
LAS_ORDER=$($Q -At -d "$L" -c "select id from zeus_byggorder where project_id = '$LAS_PID' and status = 'planerad'")
vanta_pa() { # $1 databas, $2 application_name: tills sessionen står i pg_sleep (högst 10 s)
  i=0
  until [ "$($Q -At -d "$1" -c "select count(*) from pg_stat_activity where datname = '$1' and application_name = '$2' and state = 'active' and query like '%pg_sleep%'")" = 1 ]; do
    i=$((i + 1)); [ "$i" -le 100 ] || fel "sessionen $2 kom aldrig fram till låset"; sleep 0.1
  done
}
las_prov() { # $1 databas, $2 märke (med eller utan); skriver $TMP/las.$2.*
  # V
  $Q -At -d "$1" >"$TMP/las.$2.va" 2>&1 <<SQL &
set application_name = 'rl375_va';
begin;
select 1 from board_projects where id = '$LAS_PID' for update;
select pg_sleep(4);
rollback;
SQL
  pa=$!
  vanta_pa "$1" rl375_va
  $Q -At -d "$1" >"$TMP/las.$2.vb" 2>"$TMP/las.$2.vb.err" <<SQL || { wait "$pa" || true; cat "$TMP/las.$2.vb.err" >&2; fel "låsprovet V ($2): statusbytet föll"; }
set lock_timeout = '1500ms';
begin;
create temp table t0 as select clock_timestamp() t;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggorder set status = 'byggs' where id = '$LAS_ORDER';
select 'T ' || (extract(epoch from clock_timestamp() - t) * 1000)::int from t0;
select 'S ' || status from zeus_byggorder where id = '$LAS_ORDER';
select 'N ' || count(*) from zeus_rollhandelse where projekt_id = '$LAS_PID';
rollback;
SQL
  wait "$pa" || { cat "$TMP/las.$2.va" >&2; fel "låsprovet V ($2): sessionen med FOR UPDATE föll"; }
  # D
  $Q -At -d "$1" >"$TMP/las.$2.da" 2>&1 <<SQL &
set application_name = 'rl375_da';
set statement_timeout = '20s';
begin;
select 1 from board_projects where id = '$LAS_PID' for update;
select pg_sleep(2);
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggorder set utfall = 'A ändrar samma order.' where id = '$LAS_ORDER';
select 'A klar';
rollback;
SQL
  pa=$!
  vanta_pa "$1" rl375_da
  db_ut=0
  $Q -At -d "$1" >"$TMP/las.$2.db" 2>&1 <<SQL || db_ut=$?
set statement_timeout = '20s';
begin;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggorder set status = 'byggs' where id = '$LAS_ORDER';
select 'B klar';
select pg_sleep(3);
rollback;
SQL
  da_ut=0; wait "$pa" || da_ut=$?
  echo "$da_ut $db_ut" >"$TMP/las.$2.dut"
}
las_prov "$L" med
VT=$(sed -n 's/^T //p' "$TMP/las.med.vb")
[ -n "$VT" ] && [ "$VT" -lt 1000 ] || fel "statusbytet väntade på projektets lås (${VT:-?} ms)"
grep -qx 'S byggs' "$TMP/las.med.vb" || fel "statusbytet gick inte igenom: $(cat "$TMP/las.med.vb")"
grep -qx 'N 0' "$TMP/las.med.vb" || fel "en rad skrevs trots upptaget lås: $(cat "$TMP/las.med.vb")"
grep -q 'zeus_rollhandelse (375): ingen rad för byggorder .*could not obtain lock' "$TMP/las.med.vb.err" \
  || fel "varningen för upptaget lås saknas: $(cat "$TMP/las.med.vb.err")"
test "$(cat "$TMP/las.med.dut")" = "0 0" || fel "låsprovet D: en session föll ($(cat "$TMP/las.med.dut")): $(cat "$TMP/las.med.da" "$TMP/las.med.db")"
grep -qx 'A klar' "$TMP/las.med.da" && grep -qx 'B klar' "$TMP/las.med.db" || fel "låsprovet D: $(cat "$TMP/las.med.da" "$TMP/las.med.db")"
! grep -qi deadlock "$TMP/las.med.da" "$TMP/las.med.db" || fel "låsprovet D gav ett dödläge: $(cat "$TMP/las.med.da" "$TMP/las.med.db")"
# Utan nowait (före rättningen): samma två fall i samma kopia.
UTAN_NOWAIT=$(python3 - <<'PY'
print("do $x$ declare d text := pg_get_functiondef('public.zeus_rollhandelse_fran_byggorder()'::regprocedure); m text := "
      "$m$    perform 1 from board_projects where id = new.project_id for key share nowait;\n$m$; begin "
      "if position(m in d) = 0 then raise exception 'låset saknas'; end if; execute replace(d, m, ''); end $x$;")
PY
)
$Q -d "$L" -c "$UTAN_NOWAIT" >/dev/null
las_prov "$L" utan
UT=$(sed -n 's/^T //p' "$TMP/las.utan.vb")
[ -n "$UT" ] && [ "$UT" -ge 1400 ] || fel "utan nowait väntade statusbytet inte (${UT:-?} ms; provet prövar inget)"
grep -q 'lock timeout' "$TMP/las.utan.vb.err" || fel "utan nowait: väntade lock timeout: $(cat "$TMP/las.utan.vb.err")"
grep -qi 'deadlock detected' "$TMP/las.utan.da" "$TMP/las.utan.db" || fel "utan nowait gav D inget dödläge (provet prövar inget): $(cat "$TMP/las.utan.da" "$TMP/las.utan.db")"
slang "$L"
echo "375 OK: projektets lås: med en annan session som håller projektet FOR UPDATE går statusbytet igenom på $VT ms (varning, ingen rad) och utan dödläge; utan nowait väntade det $UT ms och gav ett dödläge"

# ---------------------------------------------------------------- 7. mutationer
MUT=0
mut() {
  # $1 namn, $2 funktion, $3 text som byts, $4 ny text. Självtestet ska bli rött.
  MUT=$((MUT + 1))
  andring=$(python3 - "$2" "$3" "$4" <<'PY'
import sys
fn, fore, efter = sys.argv[1:4]
def q(s): return "$m375$" + s + "$m375$"
print("do $x$ declare d text := pg_get_functiondef('public.%s'::regprocedure); n int; begin "
      "n := (length(d) - length(replace(d, %s, ''))) / length(%s); "
      "if n <> 1 then raise exception 'mutationen träffar %% ställen', n; end if; "
      "execute replace(d, %s, %s); end $x$;" % (fn, q(fore), q(fore), q(fore), q(efter)))
PY
)
  r=$($Q -At -d "$DB" 2>"$TMP/mut.err" <<SQL
begin;
$andring
select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x;
rollback;
SQL
) || { cat "$TMP/mut.err" >&2; fel "mutationen '$1' gick inte att köra"; }
  [ "$r" != 1111111 ] || fel "mutationen '$1' fångas inte"
}
mutsql() {
  # $1 namn, $2 SQL som ändrar något. Självtestet ska bli rött.
  MUT=$((MUT + 1))
  r=$($Q -At -d "$DB" 2>"$TMP/mut.err" <<SQL
begin;
$2
select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x;
rollback;
SQL
) || { cat "$TMP/mut.err" >&2; fel "mutationen '$1' gick inte att köra"; }
  [ "$r" != 1111111 ] || fel "mutationen '$1' fångas inte"
}
SK='zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)'
G='zeus_rollhandelse_guard()'
B='zeus_rollhandelse_fran_byggorder()'
GR='zeus_rollhandelse_fran_granskning()'
R='zeus_rollhandelse_fran_rokprov()'
mut 'vad krävs inte' "$SK" "if p_vad is null or btrim(p_vad) = '' then" 'if false then'
mut 'varför krävs inte' "$SK" "if p_varfor is null or btrim(p_varfor) = '' then" 'if false then'
mut 'vad får vara längre' "$SK" "if char_length(p_vad) > 200 then" "if char_length(p_vad) > 400 then"
mut 'varför får vara längre' "$SK" "if char_length(p_varfor) > 200 then" "if char_length(p_varfor) > 400 then"
mut 'belägg får vara längre' "$SK" "if char_length(p_belagg) > 200 then" "if char_length(p_belagg) > 199 then"
mut 'nästa steg får vara längre' "$SK" "if char_length(p_nasta_steg) > 200 then" "if false then"
mut 'okänd roll godtas' "$SK" "if p_roll is null or p_roll not in ('pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi') then" "if false then"
mut 'okänt projekt godtas' "$SK" "if p_projekt_id is null or not exists (select 1 from board_projects p where p.id = p_projekt_id) then" "if false then"
mut 'texten sparas inte ordagrant' "$SK" "return zeus_rollhandelse_lagg(p_projekt_id, p_roll, p_vad, p_varfor," "return zeus_rollhandelse_lagg(p_projekt_id, p_roll, btrim(p_vad) || '.', p_varfor,"
mut 'en rad kan ändras' "$G" "raise exception 'zeus_spärr: 375: en rad i roll-loggen ändras eller tas aldrig bort';" "return new;"
mut 'en insert utan skriv godtas' "$G" "if coalesce(current_setting('zeus.rollhandelse_fn', true), '') <> '1' then" "if false then"
mut 'byggorderns status ger ingen rad' "$B" "if tg_op = 'UPDATE' and old.status is not distinct from new.status then" "if tg_op = 'UPDATE' then"
mut 'utvecklaren loggas som em' "$B" "case when s in ('byggs', 'granskas') then 'utvecklare' else 'em' end" "'em'"
mut 'underkänd blir inte hinder' "$B" "when 'underkand' then 'hinder' when 'stoppad'" "when 'underkand' then 'klar' when 'stoppad'"
mut 'utfallet blir inte varför' "$B" "when 'underkand' then coalesce(new.utfall, 'Granskningen underkände ändringen.')" "when 'underkand' then 'Granskningen underkände ändringen.'"
mut 'PR:en blir inte belägg' "$B" "then 'PR #' || new.pr_nummer || coalesce(', commit ' || new.head_sha, '') || ', byggorder ' || new.id" "then 'byggorder ' || new.id"
mut 'granskningen ger ingen rad' "$GR" "perform zeus_rollhandelse_lagg(v_projekt, 'granskare'," "perform zeus_rollhandelse_lagg(null, 'granskare',"
mut 'en underkänd granskning blir inte hinder' "$GR" "case when new.godkand then 'klar' else 'hinder' end" "'klar'"
mut 'en granskning utan projekt ger en rad' "$GR" "    if v_projekt is null then
      return null;
    end if;" "    v_projekt := coalesce(v_projekt, (select id from board_projects order by created_at desc limit 1));"
mut 'rökprovets avslut blir inte hinder' "$R" "when new.avslut = 'klar' then 'klar' else 'hinder' end," "else 'klar' end,"
mut 'rökprovets steg ger ingen rad' "$R" "if tg_op = 'UPDATE' and not slut and old.steg is not distinct from new.steg then" "if tg_op = 'UPDATE' and not slut then"
for f in "$B|byggorder %: %', new.id" "$GR|granskning %: %', new.id" "$R|rökprovet % %: %', new.natt, new.project_id"; do
  mut "felfångsten borta i ${f%%|*}" "${f%%|*}" "  exception when others then
    raise warning 'zeus_rollhandelse (375): ingen rad för ${f#*|}, sqlerrm;
" ''
  mut "låset väntar i ${f%%|*}" "${f%%|*}" 'for key share nowait;' 'for key share;'
done
mut 'lång text kortas inte' 'zeus_rollhandelse_kort(text)' "else left(t, 199) || '…' end" "else left(t, 200) end"
mutsql 'tabellen utan RLS' 'alter table zeus_rollhandelse disable row level security;'
mutsql 'authenticated får skriva' 'grant insert on zeus_rollhandelse to authenticated;'
mutsql 'skriv för authenticated' 'grant execute on function zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text) to authenticated;'
mutsql 'policyn släpper alla inloggade' 'alter policy zeus_rollhandelse_agare on zeus_rollhandelse using (true);'
mutsql 'byggorderns trigger avstängd' 'alter table zeus_byggorder disable trigger zeus_rollhandelse_byggorder_status;'
mutsql 'rökprovets trigger borta' 'drop trigger zeus_rollhandelse_rokprov on zeus_rokprov;'
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel 'mutationerna lämnade något kvar'
echo "375 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- 8. nattpasset (322) med alla sviter, före och efter 375
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t || fel 'basen saknar 322 (zeus_natt)'
kopia "$DB" "${DB}_ne"
natt() { # $1 databas, $2 fil för resultatet (funktion|status|ok|totalt)
  $Q -d "$1" -c "alter database \"$1\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "$1" -c "select zeus_natt.command()")
  psql -X -q -d "$1" -c "$cmd" >/dev/null 2>&1 || true
  $Q -At -d "$1" -c "select r.funktion || '|' || r.status || '|' || r.ok || '|' || r.totalt from zeus_natt.result r order by r.funktion" >"$2"
}
natt "${DB}_nf" "$TMP/natt.fore" &
p1=$!
natt "${DB}_ne" "$TMP/natt.efter" &
p2=$!
wait "$p1" || fel 'nattpasset före 375 gick inte att köra'
wait "$p2" || fel 'nattpasset efter 375 gick inte att köra'
NF=$(wc -l <"$TMP/natt.fore"); NE=$(wc -l <"$TMP/natt.efter")
[ "$NF" -ge 200 ] && [ "$NE" = "$((NF + 1))" ] || fel "nattpasset körde inte alla sviter (före $NF, efter $NE)"
grep -q '^zeus_selftest_rollhandelse_375|passed|7|7$' "$TMP/natt.efter" || fel "nattpasset: 375:s svit är inte med och grön: $(grep rollhandelse_375 "$TMP/natt.efter" || echo saknas)"
RODA=""
for s in $(sed -n 's/^\([a-z0-9_]*\)|passed|.*$/\1/p' "$TMP/natt.fore"); do
  grep -q "^$s|passed|" "$TMP/natt.efter" || RODA="$RODA $(grep "^$s|" "$TMP/natt.efter" || echo "$s|saknas")"
done
GRONA=$(grep -c '|passed|' "$TMP/natt.fore" || true)
slang "${DB}_nf"; slang "${DB}_ne"
[ -z "$RODA" ] || fel "sviter som var gröna före 375 är röda efter:$RODA"
echo "375 OK: nattpasset med alla sviter före ($NF, $GRONA gröna) och efter ($NE) 375: ingen svit som var grön före är röd efter, 375:s svit grön (7/7)"

# ---------------------------------------------------------------- 9. återställningen
$Q -1 -d "$DB" -f "$A375" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
avtryck "$DB" | diff "$TMP/fore.avtryck" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets avtryck'; }
test "$(rader "$DB")" = "$FORE_RADER" || fel 'återställningen ändrade rader'
$Q -1 -d "$DB" -f "$A375" >/dev/null 2>&1 || fel 'återställningen en andra gång'
avtryck "$DB" | diff "$TMP/fore.avtryck" - >/dev/null || fel 'återställningen en andra gång ändrade något'
# Återställningen stoppar när något utanför 375 beror på tabellen.
$Q -1 -d "$DB" -f "$M375" >/dev/null 2>"$TMP/i4" || { cat "$TMP/i4" >&2; fel '375 efter återställningen'; }
if r=$( { printf 'begin;\ncreate view zeus_rollhandelse_vy as select id from zeus_rollhandelse;\n'; cat "$A375"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
  fel 'återställningen gick igenom trots en främmande vy'
fi
case "$r" in *'zeus_spärr: återställning 375: något utanför 375 beror på zeus_rollhandelse'*) ;; *) fel "återställningen stoppade av annat skäl: $r" ;; esac
avtryck "$DB" | diff "$TMP/efter.avtryck" - >/dev/null || fel '375 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 1111111 || fel "375 efter återställningen: $r"
echo '375 OK: återställningen ger före-lägets schemaavtryck och rader, en andra gång ändrar ingenting, en främmande vy stoppar den, och 375 igen ger efter-lägets avtryck och 7/7'
echo 'prov 375: ok'
