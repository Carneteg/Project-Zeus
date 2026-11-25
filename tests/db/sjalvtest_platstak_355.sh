#!/bin/sh
# 355: självtesternas fixturer oberoende av driftens platstak (rött i drift 2026-11-24). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning till och med 350, utan 352, som i drift: 355 körs före 352).
# 1. Basen har de två källorna från före 355 (md5(pg_get_functiondef) i en PG16-kedja, samma som i drift).
# 2. Driftens läge: 7 av 8 platser upptagna av riktiga projekt. 350:s självtest 2/5, 330:s och 317:s faller på taket,
#    och 352 stoppas av sin installationsvakt ("352: 350:s självtest är 2/5 efter install"). 343:s del 9 är röd när
#    fixturen skapas 00:10 UTC.
# 3. Stopp innan något ändras: okänd källa i grinden och i 343:s självtest, ändrad ACL, en okänd ny funktion, en annan
#    trigger med samma namn.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 5/5 två gånger, ingenting kvar.
# 5. 355 två gånger: samma avtryck, bara de två ersatta bland de befintliga funktionerna, samma rättigheter, självtestet
#    5/5, 350 5/5, 330 och 317 faller inte på taket, 343 10/10 också skapad 00:10 UTC, inga nya röda bland sviterna.
# 6. Riktiga projekt stoppas fortfarande: ett nytt aktivt projekt över taket nekas (direkt, i ett do-block, i en vanlig
#    funktion och vid återaktivering), ett självtest som committar sin fixtur över taket nekas vid commit och lämnar
#    inget, ett do-block med förfalskad ram (radbrytning i en kommentar) och märkningen nollställd efter grinden nekas
#    vid commit, och självtesterna som prövar taket är gröna med full portfölj. 352 går att installera efter 355 (7/7, 350 5/5).
# 7. Mutationer: varje borttagen eller försvagad del fångas av självtestet eller av provet med riktiga projekt.
# Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt före-lägets schema och källor (och driftens fel igen), en andra gång ändrar ingenting, och
#    355 igen ger 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '355 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_tak355_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M355="$REPO/supabase/migrations/355_sjalvtest_platstak.sql"
A355="$REPO/supabase/rollback/355_sjalvtest_platstak.sql"
M352="$REPO/supabase/migrations/352_underlag_godkand_ide.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "355 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_platstak_355()'
FORE_K='7a439c9b6bb64e7c10722c10ede40105 5ec413aa9f52677357e84d5606492f06'
EFTER_K='5fb89d59736727deb3e8685fcf83e944 feaff9fae55f71932c5901f63e1e96ce'
TAK='Platstaket är nått: 8 av 10 platser är öppna och alla är upptagna.'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['enforce_active_project_cap()', 'zeus_selftest_rokprov_343()']) with ordinality u(s, o)"; }
# Funktionerna som 355 ersätter eller läser, med källa och rättigheter; de två första är de ersatta, sedan de nya.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['enforce_active_project_cap()', 'zeus_selftest_rokprov_343()',
                    'zeus_platstak_sjalvtest_355(text)', 'zeus_platstak_commit_355()', '$ST',
                    'board_slot_cap()', 'zeus_boardos_tal(text)', 'zeus_halsa_regel_rokprov(timestamp with time zone)',
                    'zeus_rokprov_sluttid(date)', 'zeus_selftest_rokprov_baslinje_350()', 'zeus_selftest_kallrepo_import_330()',
                    'zeus_selftest_frys_agarbeslut_317()', 'zeus_selftest_projektimport_237()', 'zeus_selftest_projekt_produktkrav()',
                    'zeus_selftest_moln_vercel_nyckel()', 'zeus_selftest_leveranssteg()', 'zeus_at_test_projekt(text)'])
  with ordinality u(s, o)"; }
triggrar() { $Q -At -d "$1" -c "select string_agg(t.tgname || ':' || t.tgfoid::regproc || ':' || t.tgtype || ':' || t.tgenabled::text || ':' || t.tgdeferrable
    || ':' || t.tginitdeferred, ',' order by t.tgname) from pg_trigger t where t.tgrelid = 'board_projects'::regclass and not t.tgisinternal"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# Antal delar i en svit som faller på platstaket.
paTaket() { $Q -At -d "$1" -c "select count(*) from $2() t where t.ok is not true and t.detalj ilike '%platstak%'" 2>/dev/null || echo fel; }
# De berörda sviterna: de som skapar aktiva fixturprojekt eller prövar taket, och rökprovet.
SVITER='rokprov_baslinje_350 kallrepo_import_330 frys_agarbeslut_317 rokprov_343 projektimport_237 baslinje_263
  projekt_produktkrav moln_vercel_nyckel leveranssteg aterstallning driftstatus boardos arbetsrum beteende_262
  nasta_steg_230 personuppgifter_228 importbygge_240 halsa_341 stopp_339 kort_startunderlag_332 projekt_lage_313
  rapport_loppande_318 reservation_264 underlagshinder_306 byggorder_budget_229 flode_224 mandat_tillagg_334'
roda() {
  for s in $SVITER; do
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = 'zeus_selftest_$s'" | grep -q 1 || { printf '%s(saknas) ' "$s"; continue; }
    r=$(svit "$1" "zeus_selftest_$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# 343:s del 9 med fixturen skapad 00:10 UTC i dag (fönstret 00:00-00:20), i en transaktion som rullas tillbaka.
del9_0010() { $Q -At -d "$1" -c begin \
  -c "alter table board_projects alter column created_at set default ((now() at time zone 'UTC')::date::timestamp + interval '10 minutes') at time zone 'UTC'" \
  -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_rokprov_343()) x" \
  -c rollback 2>&1 | grep -E '^[01]+$' || true; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 352): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/350_rokprov_baslinje.sql$' "$TMP/ordning" || fel 'basen saknar 350'
grep -q '^supabase/migrations/343_rokprov_natt.sql$' "$TMP/ordning" || fel 'basen saknar 343'
! grep -q -e '352_' -e '355_' "$TMP/ordning" || fel 'basen har redan 352 eller 355'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_platstak_sjalvtest_355(text)') is null and to_regprocedure('$ST') is null")" = t \
  || fel 'beslutet eller självtestet finns redan'
test "$($Q -At -d "$DB" -c "select varde::text from zeus_installningar where nyckel = 'boardos.platser_fran_start'")/$($Q -At -d "$DB" -c "select varde::text from zeus_installningar where nyckel = 'boardos.platser_max'")/$($Q -At -d "$DB" -c "select board_slot_cap()")" = 8/10/8 \
  || fel 'platstaket i basen är inte driftens 8 av 10'
# Driftens läge 2026-11-24: 7 av 8 platser upptagna av riktiga projekt (sandlådan och sex till).
$Q -d "$DB" >/dev/null <<'SQL'
insert into board_projects (name, thesis, status, phase, next_action, slug)
select 'Riktigt 355 ' || g, 'Prov 355: ett riktigt projekt.', 'aktiv', 'Validering', 'Prov 355.', 'riktigt-355-' || g
  from generate_series(1, 7 - (select count(*)::int from board_projects where status = 'aktiv')) g;
insert into board_projects (name, thesis, status, phase, next_action, slug)
values ('Pausat 355', 'Prov 355: ett pausat riktigt projekt.', 'pausad', 'Validering', 'Prov 355.', 'pausat-355');
SQL
test "$($Q -At -d "$DB" -c "select count(*) from board_projects where status = 'aktiv'")" = 7 || fel 'basen har inte 7 aktiva projekt'
echo "355 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning, utan 352) med källorna före 355 ($FORE_K) och 7 av 8 platser upptagna"

# ---------------------------------------------------------------- 2. driftens fel
r=$(svit "$DB" zeus_selftest_rokprov_baslinje_350); test "$r" = 2/5 || fel "350:s självtest före 355: $r (driften har 2/5)"
n=$($Q -At -d "$DB" -c "select count(*) from zeus_selftest_rokprov_baslinje_350() where not ok and detalj like 'fixturen föll: $TAK%'")
test "$n" = 3 || fel "350:s fel är inte driftens: $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from zeus_selftest_rokprov_baslinje_350() where not ok")"
n=$(paTaket "$DB" zeus_selftest_kallrepo_import_330); [ "$n" != fel ] && [ "$n" -ge 1 ] || fel "330:s självtest föll inte på taket före 355 ($n)"
n=$(paTaket "$DB" zeus_selftest_frys_agarbeslut_317); [ "$n" = 1 ] || fel "317:s självtest föll inte på taket före 355 ($n)"
if ut=$( { printf 'begin;\n'; cat "$M352"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then fel '352 gick att installera före 355 med full portfölj'; fi
case "$ut" in *'352: 350:s självtest är 2/5 efter install'*) ;; *) fel "352 stoppade av annat skäl: $ut" ;; esac
r=$(del9_0010 "$DB"); test "$r" = 1111111101 || fel "343:s del 9 med fixturen 00:10 UTC före 355: $r"
kopia "$DB" "${DB}_fore"
schema "${DB}_fore" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")
FORE_T=$(triggrar "$DB")
R0=$(roda "$DB")
echo "355 OK: driftens fel återskapat (350 2/5 med driftens text, 330 och 317 faller på taket, 352 stoppas av sin installationsvakt, 343:s del 9 röd 00:10 UTC); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 355, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M355"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "355 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "355 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('enforce_active_project_cap()'::regprocedure), 'if active_count >= cap then', 'if active_count > cap then'); end \$m\$;" \
  'zeus_spärr: 355: okänd källa för public.enforce_active_project_cap()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_rokprov_343()'::regprocedure), 'array_fill(null::text, array[10])', 'array_fill(null::text, array[11])'); end \$m\$;" \
  'zeus_spärr: 355: okänd källa för public.zeus_selftest_rokprov_343()'
stopp "revoke execute on function enforce_active_project_cap() from service_role;" \
  'zeus_spärr: 355: oväntad ägare, ACL, security, volatilitet eller search_path för public.enforce_active_project_cap()'
stopp "create function zeus_platstak_sjalvtest_355(text) returns boolean language sql as \$f\$ select true \$f\$;" \
  'zeus_spärr: 355: okänd källa för public.zeus_platstak_sjalvtest_355(text)'
stopp "create function pg_temp.t355() returns trigger language plpgsql as \$f\$ begin return null; end \$f\$; create trigger zeus_platstak_355 after insert on board_projects for each row execute function pg_temp.t355();" \
  'zeus_spärr: 355: en annan trigger heter zeus_platstak_355'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
test "$(triggrar "$DB")" = "$FORE_T" || fel 'triggrarna ändrades trots stoppen'
echo '355 OK: stopp vid okänd källa i grinden och i 343:s självtest, ändrad ACL, en okänd ny funktion och en annan trigger med samma namn, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M355"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR355:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR355:\(.*\)/\1/p' || true)
test "$t" = " 5/5 5/5" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
test "$(triggrar "$DB")" = "$FORE_T" || fel 'torrkörningen lämnade en trigger kvar'
echo "355 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 355 två gånger
$Q -1 -d "$DB" -f "$M355" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '355 gick inte att installera'; }
EFTER=$(avtryck "$DB")
EFTER_T=$(triggrar "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 355: $(kallor "$DB")"
$Q -1 -d "$DB" -f "$M355" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '355 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(triggrar "$DB")" = "$EFTER_T" || fel 'den andra installationen ändrade triggrarna'
test "$(printf '%s\n' "$FORE" | sed -n '6,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '6,$p')" || fel 'en annan befintlig funktion än de två ändrades'
for i in 1 2; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
test "$(printf '%s\n' "$EFTER" | sed -n 3p | cut -d'|' -f2-)" = '{postgres=X/postgres}|postgres|false|s|search_path=public' || fel "beslutets rättigheter: $(printf '%s\n' "$EFTER" | sed -n 3p)"
test "$(printf '%s\n' "$EFTER" | sed -n 4p | cut -d'|' -f2-)" = '{postgres=X/postgres}|postgres|true|v|search_path=public, pg_temp' || fel "kontrollens rättigheter: $(printf '%s\n' "$EFTER" | sed -n 4p)"
test "$(printf '%s\n' "$EFTER" | sed -n 5p | cut -d'|' -f2-)" = '{postgres=X/postgres}|postgres|false|v|search_path=public' || fel "självtestets rättigheter: $(printf '%s\n' "$EFTER" | sed -n 5p)"
test "$(printf '%s' "$EFTER_T" | tr ',' '\n' | grep -v '^zeus_platstak_355:' | paste -sd, -)" = "$FORE_T" || fel "en befintlig trigger ändrades: $EFTER_T"
printf '%s' "$EFTER_T" | tr ',' '\n' | grep -qx 'zeus_platstak_355:zeus_platstak_commit_355:21:O:true:true' || fel "triggern vid commit saknas eller har fel form: $EFTER_T"
r=$(monster "$DB"); test "$r" = 11111 || fel "självtestet efter 355: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
r=$(svit "$DB" zeus_selftest_rokprov_baslinje_350); test "$r" = 5/5 || fel "350:s självtest efter 355: $r"
for s in kallrepo_import_330 frys_agarbeslut_317; do
  n=$(paTaket "$DB" "zeus_selftest_$s"); test "$n" = 0 || fel "zeus_selftest_$s faller på taket efter 355 ($n)"
done
r=$(svit "$DB" zeus_selftest_rokprov_343); test "$r" = 10/10 || fel "343:s självtest efter 355: $r"
r=$(del9_0010 "$DB"); test "$r" = 1111111111 || fel "343:s självtest med fixturen 00:10 UTC efter 355: $r"
R1=$(roda "$DB")
for s in $R1; do
  case " $R0 " in *" $s "*) ;; *) fel "en ny röd svit efter 355: $s (före '$R0', efter '$R1')" ;; esac
done
for s in rokprov_baslinje_350 kallrepo_import_330 frys_agarbeslut_317; do
  case " $R1 " in *" $s "*) fel "zeus_selftest_$s är fortfarande röd efter 355" ;; esac
done
echo "355 OK: 355 två gånger (samma avtryck, bara de två ändrade, samma rättigheter, en ny uppskjuten trigger), självtestet 5/5, 350 5/5, 330 och 317 faller inte på taket, 343 10/10 också 00:10 UTC; röda sviter efter: '${R1:-inga}'"

# ---------------------------------------------------------------- 6. riktiga projekt stoppas fortfarande
# Skriver en rad per kontroll: "riktig <namn> ok" eller "riktig <namn> FEL <detalj>". Körs i en kopia.
RIKTIG=6
riktig() {
  $Q -At -d "$1" <<'SQL' 2>&1 | grep '^riktig ' || true
\set ON_ERROR_STOP 0
create temp table utfall (namn text, ok boolean, detalj text);
do $r$ begin
  begin
    insert into board_projects (name, thesis, status) values ('Riktigt över 355', 'Prov 355.', 'aktiv');
    insert into utfall values ('direkt', false, 'ett riktigt projekt över taket godtogs');
  exception when others then insert into utfall values ('direkt', sqlerrm like 'Platstaket är nått:%', sqlerrm); end;
  begin
    update board_projects set status = 'aktiv' where slug = 'pausat-355';
    insert into utfall values ('ateraktivering', false, 'ett pausat projekt återaktiverades över taket');
  exception when others then insert into utfall values ('ateraktivering', sqlerrm like 'Platstaket är nått:%', sqlerrm); end;
end $r$;
create function pg_temp.lagg_355() returns void language plpgsql as $f$
begin insert into board_projects (name, thesis, status) values ('Riktigt via funktion 355', 'Prov 355.', 'aktiv'); end $f$;
do $r$ begin
  begin
    perform pg_temp.lagg_355();
    insert into utfall values ('funktion', false, 'ett projekt via en vanlig funktion godtogs över taket');
  exception when others then insert into utfall values ('funktion', sqlerrm like 'Platstaket är nått:%', sqlerrm); end;
end $r$;
-- Förfalskad ram: en radbrytning i en kommentar i SQL-texten ger en rad som ser ut som en ram zeus_selftest_*, så
-- grinden (en grovsil) släpper projektet och märker det; märkningen nollställs sedan, men händelsen är redan köad och
-- kontrollen vid commit nekar commit. Körs före läckaren: LAST_ERROR_MESSAGE ska vara just detta commit-fel.
do $r$ begin
  begin
    execute 'insert into board_projects (name, thesis, status) values (''Förfalskad 355'', ''Prov 355.'', ''aktiv'') /*'
      || chr(10) || 'PL/pgSQL function zeus_selftest_forfalskad_355() line 1' || chr(10) || '*/';
  exception when others then raise exception 'grinden nekade förfalskningen: %', sqlerrm; end;
  if coalesce(current_setting('zeus.platstak_355', true), '') = '' then raise exception 'förfalskningen märktes inte'; end if;
  perform set_config('zeus.platstak_355', '', true);
end $r$;
select 'riktig forfalskad ' || case when exists (select 1 from board_projects where name = 'Förfalskad 355') then 'FEL projektet committades över taket'
  when :'LAST_ERROR_MESSAGE' not like 'Platstaket är nått:%' then 'FEL ' || coalesce(nullif(:'LAST_ERROR_MESSAGE', ''), 'inget fel vid commit')
  else 'ok' end;
-- Ett självtest som committar sin fixtur över taket: grinden släpper den, kontrollen vid commit nekar commit.
create function zeus_selftest_lacker_355() returns int language plpgsql as $f$
begin insert into board_projects (name, thesis, status) values ('Läcker 355', 'Prov 355.', 'aktiv'); return 1; end $f$;
\o /dev/null
select zeus_selftest_lacker_355();
\o
select 'riktig lacker ' || case when exists (select 1 from board_projects where name = 'Läcker 355') then 'FEL fixturen committades över taket'
  when coalesce(current_setting('zeus.platstak_355', true), '') <> '' then 'FEL märkningen blev kvar' else 'ok' end;
select 'riktig ' || namn || ' ' || case when ok then 'ok' else 'FEL ' || coalesce(detalj, '-') end from utfall;
select 'riktig antal ' || case when (select count(*) from board_projects where status = 'aktiv') = board_slot_cap() then 'ok'
  else 'FEL ' || (select count(*) from board_projects where status = 'aktiv') || ' aktiva, taket ' || board_slot_cap() end;
SQL
}
fyll() { $Q -d "$1" -c "insert into board_projects (name, thesis, status) values ('Riktigt 355 sista', 'Prov 355: den sista platsen.', 'aktiv')"; }
kopia "$DB" "${DB}_r"
fyll "${DB}_r"
ut=$(riktig "${DB}_r")
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$RIKTIG" ] || fel "riktiga projekt ($n/$RIKTIG): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
for s in projektimport_237 projekt_produktkrav moln_vercel_nyckel; do
  r=$($Q -At -d "${DB}_r" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_$s() t
                               where t.test like 'full portfölj%' or t.test like 'platstaket är%'")
  case "$r" in 0/0|fel) fel "zeus_selftest_$s har ingen del om taket ($r)" ;; esac
  [ "${r%/*}" = "${r#*/}" ] || fel "zeus_selftest_$s:s del om taket med full portfölj: $r"
done
r=$(svit "${DB}_r" zeus_selftest_rokprov_baslinje_350); test "$r" = 5/5 || fel "350 med 8 av 8 platser: $r"
r=$(monster "${DB}_r"); test "$r" = 11111 || fel "355 med 8 av 8 platser: $r"
$Q -1 -d "${DB}_r" -f "$M352" >"$TMP/i352" 2>&1 || { tail -3 "$TMP/i352" >&2; fel '352 gick inte att installera efter 355 med full portfölj'; }
r=$(svit "${DB}_r" zeus_selftest_underlag_ide_352); test "$r" = 7/7 || fel "352:s självtest efter 355: $r"
r=$(svit "${DB}_r" zeus_selftest_rokprov_baslinje_350); test "$r" = 5/5 || fel "350:s självtest efter 352 och 355: $r"
r=$(monster "${DB}_r"); test "$r" = 11111 || fel "355 efter 352: $r"
slang "${DB}_r"
echo "355 OK: riktiga projekt $n/$RIKTIG (nekas direkt, i ett do-block, via en funktion och vid återaktivering; ett självtest som committar nekas vid commit; en förfalskad ram med nollställd märkning nekas vid commit), 237, 141 och 142 gröna om taket med full portfölj, 352 efter 355: 7/7 och 350 5/5"

# ---------------------------------------------------------------- 7. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd ('riktig' för provet med riktiga projekt, '350' för
# 350:s självtest), $5 namn. Allt rullas tillbaka eller görs i en kopia; portföljen är full (8 av 8).
kopia "$DB" "${DB}_m"
fyll "${DB}_m"
MUT=0
andra() { printf "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('%s')); n text;
  begin n := replace(d, \$a\$%s\$a\$, \$b\$%s\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" "$1" "$2" "$3"; }
mutera() {
  MUT=$((MUT + 1))
  if [ "$1" = trigger ]; then sats='drop trigger zeus_platstak_355 on board_projects'; else sats=$(andra "$1" "$2" "$3"); fi
  if [ "$4" = riktig ]; then
    kopia "${DB}_m" "${DB}_mut"
    $Q -d "${DB}_mut" -c "$sats" >/dev/null || fel "mutationen $5 gick inte att köra"
    ut=$(riktig "${DB}_mut")
    slang "${DB}_mut"
    n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
    [ "$n" != "$RIKTIG" ] || fel "mutationen $5 fångades inte av provet med riktiga projekt"
    echo "355 OK: mutationen $5 fångas av provet med riktiga projekt ($(printf '%s\n' "$ut" | grep -v ' ok$' | head -1 | cut -c1-120))"
    return
  fi
  if [ "$4" = 350 ]; then
    ut=$($Q -At -d "${DB}_m" -c begin -c "$sats" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_rokprov_baslinje_350()" -c rollback 2>&1) \
      || fel "mutationen $5 gick inte att köra: $ut"
    [ "${ut%/*}" != "${ut#*/}" ] || fel "mutationen $5 fångades inte av 350:s självtest: $ut"
    echo "355 OK: mutationen $5 gör 350:s självtest rött med full portfölj ($ut)"
    return
  fi
  ut=$($Q -At -d "${DB}_m" -c begin -c "$sats" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "355 OK: mutationen $5 fångas ($ut)"
}
ISO='      if not public.zeus_platstak_sjalvtest_355(v_kontext) then'
mutera 'enforce_active_project_cap()' "$ISO" '      if true then' 3 'grinden utan isoleringen (driftens fel)'
mutera 'enforce_active_project_cap()' "$ISO" '      if true then' 350 'grinden utan isoleringen (driftens fel)'
mutera 'enforce_active_project_cap()' "$ISO" '      if false then' 4 'undantaget för alla'
mutera 'enforce_active_project_cap()' "$ISO" '      if false then' riktig 'undantaget för alla'
mutera 'enforce_active_project_cap()' "      perform set_config('zeus.platstak_355'" "      perform 1, ('zeus.platstak_355'" 3 'grinden utan märkningen'
mutera 'enforce_active_project_cap()' "      perform set_config('zeus.platstak_355'" "      perform 1, ('zeus.platstak_355'" riktig 'grinden utan märkningen'
mutera 'zeus_platstak_sjalvtest_355(text)' "                      where r.namn not in" "                      where false and r.namn not in" 2 'beslutet utan undantaget för självtester av taket'
mutera 'zeus_platstak_sjalvtest_355(text)' "                      where r.namn not in" "                      where false and r.namn not in" 4 'beslutet utan undantaget för självtester av taket'
mutera 'zeus_platstak_sjalvtest_355(text)' "'(?:^|\n)(?:PL/pgSQL" "'(?:PL/pgSQL" 2 'beslutet med ramar mitt i en rad'
mutera 'zeus_platstak_sjalvtest_355(text)' "where r.namn like 'zeus\_selftest\_%'" "where r.namn like '%selftest%'" 2 'beslutet utan kravet på zeus_selftest_'
mutera 'zeus_platstak_sjalvtest_355(text)' "where r.namn like 'zeus\_selftest\_%'" "where true" riktig 'beslutet utan krav på ett självtest'
mutera 'zeus_platstak_commit_355()' '  if active_count >= cap then' '  if false then' 4 'kontrollen vid commit utan prövning'
mutera 'zeus_platstak_commit_355()' '  if active_count >= cap then' '  if false then' riktig 'kontrollen vid commit utan prövning'
GAMMAL="  if strpos(coalesce(current_setting('zeus.platstak_355', true), ''), new.id::text || ',') = 0 then return null; end if;
  if not exists (select 1 from board_projects b where b.id = new.id"
mutera 'zeus_platstak_commit_355()' '  if not exists (select 1 from board_projects b where b.id = new.id' "$GAMMAL" 4 'kontrollen vid commit läser märkningen igen (den gamla kontrollen)'
mutera 'zeus_platstak_commit_355()' '  if not exists (select 1 from board_projects b where b.id = new.id' "$GAMMAL" riktig 'kontrollen vid commit läser märkningen igen (den gamla kontrollen)'
mutera trigger - - 1 'utan triggern vid commit'
mutera trigger - - riktig 'utan triggern vid commit'
mutera 'zeus_selftest_rokprov_343()' "zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov' and f.lage = 'rott')" "zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')" 1 '343:s del 9 med klockan nu'
# 343:s del 9 med klockan nu (355:s rättning bortmutad) är röd igen när fixturen skapas 00:10 UTC.
kopia "${DB}_m" "${DB}_mut"
$Q -d "${DB}_mut" -c "$(andra 'zeus_selftest_rokprov_343()' "zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov' and f.lage = 'rott')" "zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')")" \
  -c "$(andra 'zeus_selftest_rokprov_343()' "not exists (select 1 from zeus_halsa_fynd(t_fore) f" "not exists (select 1 from zeus_halsa_fynd(t_ut) f")" >/dev/null
r=$(del9_0010 "${DB}_mut"); slang "${DB}_mut"
MUT=$((MUT + 1))
test "$r" = 1111111101 || fel "mutationen 343:s del 9 med klockan nu fångades inte 00:10 UTC: $r"
echo "355 OK: mutationen 343:s del 9 med klockan nu gör del 9 röd när fixturen skapas 00:10 UTC ($r)"
slang "${DB}_m"
echo "355 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_platstak_355' and r.status = 'passed' and r.ok = 5 and r.totalt = 5")
  n2=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_baslinje_350' and r.status = 'passed' and r.ok = 5 and r.totalt = 5")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 355:s svit är inte med och grön ($n)"
  [ "$n2" = 1 ] || fel "nattpasset: 350:s svit är inte grön med 7 av 8 platser ($n2)"
  echo '355 OK: nattpasset har sviten med och grön (5/5), och 350:s svit är grön (5/5)'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A355" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget: $(avtryck "$DB" | head -5)"
test "$(triggrar "$DB")" = "$FORE_T" || fel 'återställningen gav inte före-lägets triggrar'
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
r=$(svit "$DB" zeus_selftest_rokprov_baslinje_350); test "$r" = 2/5 || fel "efter återställningen är 350:s självtest $r, inte driftens 2/5"
$Q -1 -d "$DB" -f "$A355" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M355" >/dev/null 2>&1 || fel '355 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '355 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 11111 || fel "355 efter återställningen: $r"
echo '355 OK: återställningen ger före-lägets schema, källor och triggrar (och driftens 2/5 igen), en andra gång ändrar ingenting, 355 igen ger 5/5'
echo 'prov 355: ok'
