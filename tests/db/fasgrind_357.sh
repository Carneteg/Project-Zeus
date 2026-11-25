#!/bin/sh
# 357: fasgrinden utan standardkraven efterfragebevis och milstolpe_satt (Tobias 2026-11-24: ägaren avgör, inte Zeus), Zeus höjer
# själv bara Idé -> Validering (zeus_steg_auto_max = 1) och stoppförslagen frågar inte om efterfrågebevis (Tobias 2026-11-25);
# köpspärren är kvar och rökprovets sandlåda höjs inte av svepet. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar,
# inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning före 357, alltså med 352 och 355).
# 1. Basen har de åtta källorna från före 357 (md5 av vyerna, självtesterna, zeus_steg_auto_max och zeus_stoppforslag i en
#    PG16-kedja) och de sex standardraderna.
# 2. Driftens läge: ett projekt på steg 1 utan efterfrågebevis nekas steg 2 ("Efterfrågebevis med källa ... saknas"), ett
#    projekt på steg 0 utan milstolpe nekas steg 1, cellens grind är röd, och det nya självtestet är rött mot det läget.
# 3. Stopp innan något ändras: okänd källa i vyerna, självtesterna, zeus_steg_auto_max och zeus_stoppforslag, en ändrad
#    köpspärr, ändrad ACL, en okänd check på board_requests, en okänd standardrad och en annan källa för det nya självtestet.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 11/11 två gånger, ingenting kvar.
# 5. 357 två gånger: samma avtryck; bara de väntade objekten, checkarna och raderna ändras; självtestet 11/11, 195:s 4/4,
#    262:s 19/19, 230:s 9/9 och 045:s 10/10, och inga röda bland de berörda sviterna. Första svepet efter 357 höjer inte
#    sandlådan och frågar inte om den.
# 6. Det driftlika provet: grön grind utan bevis, begäran ger en fråga i beslutskön och höjer inget, svepet höjer Idé ->
#    Validering men inte Validering -> Bygge (en fråga), stoppförslagen frågar inte om efterfrågebevis och köpspärren nekar.
# 6b. Väntande stoppförslag: driftens räkne-SELECT före, 357 gör förslagen om efterfrågebevis inaktuella (inte raderade, inte
#    förslaget om intäkt, inte ett besvarat), en andra körning ändrar inget, återställningen gör dem väntande igen.
# 7. Mutationer: varje borttagen del (raderna tillbaka, checken borta, vyernas kill-lista som förut, zeus_steg_auto_max 2,
#    045:s stoppförslag, köpspärren av, sandlådans krav bort, board_requests utan inaktuell) fångas av självtestet.
# Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt före-lägets avtryck, schema och källor (och driftens läge igen), en andra gång ändrar
#    ingenting, och 357 igen ger 11/11.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*|zeus_b357) ;; *) echo '357 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_gr357_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M357="$REPO/supabase/migrations/357_fasgrind_agaren_avgor.sql"
A357="$REPO/supabase/rollback/357_fasgrind_agaren_avgor.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "357 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_fasgrind_357()'
SAND='c0a80343-7f3b-4d2e-9b1a-343000000001'
FORE_K='e177e3159f23614e24cf1bc708a9552f 44ffb74ac3b4e5711c8d8127bfbf32d7 b3dfc70500cb662bff97b41dafee673f 657b09c0b9a99e7e0ae87fb9a79d59b4 010fe7f3975f5f43f09e575ac225093c 6c9a851bc693b6fdc494933ea6d889d6 bfa617f4aceb110867f35d0da4a006af ad6a337ddf1c97350cbd023868237d2c'
EFTER_K='d27b57e2af15aea6b970d3b7c5633022 700843e1d327d25255a9e951d1a3dd7c 9c0d0c0e46799688ad5107cfcb1d82bf f44eb6953c4858d2bdacae8fbfa0bdcc 32dad9c8ffaf806369716ffc40b6d884 370349089002467e10d1dfcd27a189c3 737a4ad902770fac17e17b5e0f4c4577 0d254af18085a835844fff4c98cfceff'
# md5 av de åtta ersatta objekten: vy, vy, självtest, självtest, steghöjningen, stoppförslagen, självtest, självtest (samma
# ordning som i migrationen).
kallor() { $Q -At -d "$1" -c "select md5(pg_get_viewdef('zeus_fasgrind_status'::regclass)) || ' ' || md5(pg_get_viewdef('zeus_cell_styrning'::regclass))
  || ' ' || md5(pg_get_functiondef('zeus_selftest_beteende_262()'::regprocedure)) || ' ' || md5(pg_get_functiondef('zeus_selftest_fasgrind()'::regprocedure))
  || ' ' || md5(pg_get_functiondef('zeus_steg_auto_max()'::regprocedure)) || ' ' || md5(pg_get_functiondef('zeus_stoppforslag()'::regprocedure))
  || ' ' || md5(pg_get_functiondef('zeus_selftest_moduler()'::regprocedure)) || ' ' || md5(pg_get_functiondef('zeus_selftest_nasta_steg_230()'::regprocedure))"; }
# Alla funktioner och vyer i public (källa och rättigheter), checkarna på zeus_fasgrind och standardraderna per typ.
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce(p.proacl::text, '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
    union all select 'c ' || conname || ' ' || pg_get_constraintdef(oid) from pg_constraint where conrelid = 'public.zeus_fasgrind'::regclass
    union all select 'r ' || typ || ' ' || coalesce(till_steg::text, '-') || ' ' || count(*) from zeus_fasgrind where project_id is null group by typ, till_steg
    union all select 'k ' || conname || ' ' || pg_get_constraintdef(oid) from pg_constraint where conrelid = 'public.board_requests'::regclass and contype = 'c'
    union all select 's ' || till_steg || ' ' || typ || ' ' || obligatorisk || ' ' || rubrik from zeus_fasgrind where project_id = '$SAND') t"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
# De berörda sviterna: de som läser grinden, cellen eller milstolparna.
SVITER='fasgrind beteende_262 nasta_steg_230 arbetsrum bygg moduler projekt_lage_308 stanna_efter_del beslutsrouting_253 rokprov_343 platstak_355 rokprov_baslinje_350'
roda() {
  for s in $SVITER; do
    fn="zeus_selftest_$s"
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = '$fn'" | grep -q 1 || { printf '%s(saknas) ' "$s"; continue; }
    r=$(svit "$1" "$fn")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Ett projekt på steg 1 respektive 0 utan bevis och milstolpe: hur grinden ser ut för ägaren. Rullas tillbaka.
grind() { $Q -At -d "$1" <<'SQL' 2>&1 | grep '^grind ' || true
\set ON_ERROR_STOP 0
begin;
select set_config('zeus.moln_dispatch_av', '1', true);
create temp table res (t text);
insert into board_projects (name, thesis, status, phase) values ('Grind 357 steg 1', 'Prov.', 'aktiv', 'Validering');
insert into board_projects (name, thesis, status, phase) values ('Grind 357 steg 0', 'Prov.', 'aktiv', 'Idé');
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
insert into res select 'grind steg' || x.s || ' gron=' || (select grind_gron::text from zeus_cell_styrning where projekt = 'Grind 357 steg ' || x.s)
    || ' krav=' || (select krav_antal || '/' || krav_uppfyllda from zeus_cell_styrning where projekt = 'Grind 357 steg ' || x.s)
    || ' typer=' || (select string_agg(typ, ',' order by typ) from zeus_fasgrind_status f join board_projects b on b.id = f.project_id
                      where b.name = 'Grind 357 steg ' || x.s and f.nasta)
  from (values (1), (0)) x(s);
do $d$ begin
  begin perform zeus_steg_begar((select id from board_projects where name = 'Grind 357 steg 1'));
    insert into res values ('grind begar1 godtogs');
  exception when others then insert into res values ('grind begar1 nekad: ' || sqlerrm); end;
  begin perform zeus_steg_begar((select id from board_projects where name = 'Grind 357 steg 0'));
    insert into res values ('grind begar0 godtogs');
  exception when others then insert into res values ('grind begar0 nekad: ' || sqlerrm); end;
end $d$;
select t from res;
rollback;
SQL
}

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 357): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/262_beteende.sql$' "$TMP/ordning" || fel 'basen saknar 262'
grep -q '^supabase/migrations/325_robusta_sjalvtester.sql$' "$TMP/ordning" || fel 'basen saknar 325'
grep -q '^supabase/migrations/355_sjalvtest_platstak.sql$' "$TMP/ordning" || fel 'basen saknar 355'
! grep -q '357_' "$TMP/ordning" || fel 'basen har redan 357'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte före-lägets: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select string_agg(typ || ':' || coalesce(till_steg::text, '-'), ',' order by typ) from zeus_fasgrind where project_id is null")" \
     = 'byggplan_klar:3,efterfragebevis:2,inga_kill:-,intakt_verifierad:4,mal_natt:5,milstolpe_satt:1' || fel 'standardraderna är inte 195:s sex'
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null")" = t || fel 'det nya självtestet finns redan'
test "$($Q -At -d "$DB" -c "select phase || '/' || status from board_projects where id = '$SAND'")" = Validering/aktiv || fel 'rökprovets sandlåda står inte aktiv i Validering'
test "$($Q -At -d "$DB" -c "select zeus_steg_auto_max()")" = 2 || fel 'zeus_steg_auto_max är inte 230:s 2 i basen'
echo "357 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 357 ($FORE_K) och de sex standardraderna"

# ---------------------------------------------------------------- 2. driftens läge
g=$(grind "$DB")
case "$g" in *'grind steg1 gron=false'*'typer=efterfragebevis,inga_kill'*) ;; *) fel "steg 1: grinden är inte driftens: $g" ;; esac
case "$g" in *'grind steg0 gron=false'*'typer=inga_kill,milstolpe_satt'*) ;; *) fel "steg 0: grinden är inte driftens: $g" ;; esac
case "$g" in *'grind begar1 nekad: zeus_spärr: grinden är inte grön, bevis saknas: Efterfrågebevis med källa enligt projektreglerna'*) ;; *) fel "steg 1: begäran nekas inte som i drift: $g" ;; esac
case "$g" in *'grind begar0 nekad: zeus_spärr: grinden är inte grön, bevis saknas: Ett aktivt initiativ med en milstolpe'*) ;; *) fel "steg 0: begäran nekas inte som i drift: $g" ;; esac
# Det nya självtestet är rött mot driftens läge: funktionen ur 357 läggs i en kopia.
kopia "$DB" "${DB}_fore"
awk '/^-- =+ 5\. 357:s eget självtest/{f=1;next} f&&/^revoke all on function public.zeus_selftest_fasgrind_357/{exit} f' "$M357" >"$TMP/sjalvtest.sql"
test -s "$TMP/sjalvtest.sql" || fel 'självtestet gick inte att läsa ur 357'
$Q -d "${DB}_fore" -f "$TMP/sjalvtest.sql" >/dev/null || fel 'självtestet gick inte att lägga i före-läget'
r=$(monster "${DB}_fore"); test "$r" != 11111111111 || fel "självtestet är grönt mot driftens läge: $r"
[ "$(printf '%s' "$r" | cut -c1,2,3,6,8,9,11)" = 0000000 ] || fel "del 1, 2, 3, 6, 8, 9 och 11 ska vara röda mot driftens läge: $r"
[ "$(printf '%s' "$r" | cut -c10)" = 1 ] || fel "del 10 (köpspärren) ska vara grön redan före 357: $r"
FORE_R=$r
slang "${DB}_fore"
# Fixturen för väntande stoppförslag (6b) läggs i en kopia av före-läget.
kopia "$DB" "${DB}_inakt"
$Q -d "${DB}_inakt" >/dev/null <<'SQL'
insert into board_projects (id, name, thesis, status, phase) values ('35700000-0000-4000-8000-000000000001', 'Fixtur 357', 'Prov.', 'aktiv', 'Validering');
insert into board_requests (id, project_id, kind, title, recommendation, status) values
  ('35700000-0000-4000-8000-0000000000a1', '35700000-0000-4000-8000-000000000001', 'beslut', 'Efterfrågebevis saknas: Fixtur 357', 'Lägg in efterfrågebevis med källa, eller pausa projektet.', 'öppen'),
  ('35700000-0000-4000-8000-0000000000a2', '35700000-0000-4000-8000-000000000001', 'beslut', 'Stoppkriterium: ingen efterfrågan i Fixtur 357', 'Pausa eller avveckla projektet, eller skriv varför det ska fortsätta.', 'öppen'),
  ('35700000-0000-4000-8000-0000000000a3', '35700000-0000-4000-8000-000000000001', 'beslut', 'Stoppkriterium: ingen intäkt i Fixtur 357', 'Pausa eller avveckla projektet, eller skriv varför det ska fortsätta.', 'öppen'),
  ('35700000-0000-4000-8000-0000000000a4', '35700000-0000-4000-8000-000000000001', 'beslut', 'Efterfrågebevis saknas: Fixtur 357 (besvarad)', 'Lägg in efterfrågebevis med källa, eller pausa projektet.', 'avslagen');
insert into zeus_stoppforslag_logg (project_id, kriterium, request_id) values
  ('35700000-0000-4000-8000-000000000001', 'bevis_saknas', '35700000-0000-4000-8000-0000000000a1'),
  ('35700000-0000-4000-8000-000000000001', 'ingen_efterfragan', '35700000-0000-4000-8000-0000000000a2'),
  ('35700000-0000-4000-8000-000000000001', 'ingen_intakt', '35700000-0000-4000-8000-0000000000a3');
insert into zeus_agarbeslut (id, typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status)
values ('35700000-0000-4000-8000-0000000000b1', 'ovrigt', 'Efterfrågebevis saknas: Fixtur 357', 'En väntande fråga om efterfrågebevis som fixturen lägger.',
        'Claude undersöker.', 'Inget görs.', 'start_reserv',
        '35700000-0000-4000-8000-000000000001', 'normal', 'inaktuell');
update zeus_agarbeslut set status = 'vantar' where id = '35700000-0000-4000-8000-0000000000b1';
SQL
FORE=$(avtryck "$DB")
printf '%s\n' "$FORE" >"$TMP/fore.avtryck"
schema "$DB" >"$TMP/fore.sql"
R0=$(roda "$DB")
echo "357 OK: driftens läge återskapat (steg 1 nekas på efterfrågebevis, steg 0 på milstolpe, grinden röd; det nya självtestet rött $FORE_R mot det); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 357, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M357"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "357 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "357 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "create or replace view zeus_fasgrind_status with (security_invoker = true) as select * from zeus_fasgrind_status where true;" \
  'zeus_spärr: 357: okänd källa för vyn public.zeus_fasgrind_status'
stopp "create or replace view zeus_cell_styrning with (security_invoker = true) as select * from zeus_cell_styrning where true;" \
  'zeus_spärr: 357: okänd källa för vyn public.zeus_cell_styrning'
stopp "revoke select on zeus_fasgrind_status from authenticated;" \
  'zeus_spärr: 357: oväntad ägare, ACL eller security_invoker för vyn public.zeus_fasgrind_status'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_fasgrind()'::regprocedure), 'Självtest 195 grind', 'Självtest 195 gränd'); end \$m\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_selftest_fasgrind()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_beteende_262()'::regprocedure), 'Självtest 262 schema', 'Självtest 262 skema'); end \$m\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_selftest_beteende_262()'
stopp "revoke execute on function zeus_selftest_fasgrind() from service_role;" \
  'zeus_spärr: 357: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_selftest_fasgrind()'
stopp "alter table zeus_fasgrind drop constraint zeus_fasgrind_typ_check;" \
  'zeus_spärr: 357: checken zeus_fasgrind_typ_check saknas på zeus_fasgrind'
stopp "update zeus_fasgrind set rubrik = 'Efterfrågebevis med en annan källa' where project_id is null and typ = 'efterfragebevis';" \
  'zeus_spärr: 357: okänd standardrad för efterfragebevis eller milstolpe_satt'
stopp "create function zeus_selftest_fasgrind_357() returns table(test text, ok boolean, detalj text) language sql as \$f\$ select 'x'::text, true, 'x'::text \$f\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_selftest_fasgrind_357()'
stopp "create or replace function zeus_steg_auto_max() returns int language sql immutable set search_path = '' as \$\$ select 3 \$\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_steg_auto_max()'
stopp "grant execute on function zeus_steg_auto_max() to anon;" \
  'zeus_spärr: 357: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_steg_auto_max()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_stoppforslag()'::regprocedure), 'ingen intäkt i', 'ingen intäkt för'); end \$m\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_stoppforslag()'
stopp "grant execute on function zeus_stoppforslag() to authenticated;" \
  'zeus_spärr: 357: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_stoppforslag()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_moduler()'::regprocedure), 'selftest-gammal', 'selftest-gamla'); end \$m\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_selftest_moduler()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_nasta_steg_230()'::regprocedure), 'Självtest 230 fas', 'Självtest 230 fasen'); end \$m\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_selftest_nasta_steg_230()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_kop_bevis_guard()'::regprocedure), 'Lägg in bevis med källa först.', 'Lägg in bevis först.'); end \$m\$;" \
  'zeus_spärr: 357: okänd källa för public.zeus_kop_bevis_guard()'
stopp "alter table board_ledger disable trigger zeus_kop_bevis_guard;" \
  'zeus_spärr: 357: köpspärren zeus_kop_bevis_guard på board_ledger saknas eller är avslagen'
stopp "alter table board_requests drop constraint board_requests_status_check; alter table board_requests add constraint board_requests_status_check check (status in ('öppen', 'godkänd', 'avslagen', 'frågad', 'stängd'));" \
  'zeus_spärr: 357: okänd check board_requests_status_check'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '357 OK: stopp vid okänd källa i båda vyerna, de fyra självtesterna, zeus_steg_auto_max, zeus_stoppforslag och köpspärren, ändrad ACL, en avslagen köpspärr, en saknad eller okänd check, en okänd standardrad och ett okänt nytt självtest, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M357"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR357:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR357:\(.*\)/\1/p' || true)
test "$t" = " 11/11 11/11" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "357 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 357 två gånger
$Q -1 -d "$DB" -f "$M357" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '357 gick inte att installera'; }
EFTER=$(avtryck "$DB")
printf '%s\n' "$EFTER" >"$TMP/efter.avtryck"
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 357: $(kallor "$DB")"
$Q -1 -d "$DB" -f "$M357" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '357 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
# Bara de väntade objekten är ändrade: alla rader i diffen hör till de fem objekten, checken eller de två raderna.
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | sed -n 's/^[<>] \([fvcrks]\) \(.*\)$/\1 \2/p' | awk '{print $1 " " $2}' | sort -u >"$TMP/andrat"
cat >"$TMP/vantat" <<'LST'
c zeus_fasgrind_typ_check
f zeus_selftest_beteende_262()
f zeus_selftest_fasgrind()
f zeus_selftest_fasgrind_357()
f zeus_selftest_moduler()
f zeus_selftest_nasta_steg_230()
f zeus_steg_auto_max()
f zeus_stoppforslag()
k board_requests_status_check
r efterfragebevis
r milstolpe_satt
s 1
s 2
s 3
s 4
s 5
v zeus_cell_styrning
v zeus_fasgrind_status
LST
sort -u "$TMP/vantat" | diff - "$TMP/andrat" >"$TMP/diff" || { cat "$TMP/diff" >&2; fel 'fler eller färre objekt ändrades än de väntade'; }
test "$($Q -At -d "$DB" -c "select string_agg(typ || ':' || coalesce(till_steg::text, '-'), ',' order by typ) from zeus_fasgrind where project_id is null")" \
     = 'byggplan_klar:3,inga_kill:-,intakt_verifierad:4,mal_natt:5' || fel 'standardraderna efter 357 är inte de fyra kvarvarande'
test "$($Q -At -d "$DB" -c "select proacl::text || '|' || prosecdef || '|' || provolatile::text from pg_proc where proname = 'zeus_selftest_fasgrind_357'")" = '{postgres=X/postgres}|false|v' \
  || fel 'det nya självtestets rättigheter'
test "$($Q -At -d "$DB" -c "select zeus_steg_auto_max()")" = 1 || fel 'zeus_steg_auto_max är inte 1 efter 357'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_fasgrind where project_id = '$SAND' and typ = 'manuellt' and obligatorisk and uppfylld_at is null")" = 5 \
  || fel 'sandlådan har inte fem egna krav utan bevis'
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('zeus_kop_bevis_guard()'::regprocedure))")" = ef60120b19b81830d294e43943eeeb11 || fel 'köpspärren ändrades'
r=$(monster "$DB"); test "$r" = 11111111111 || fel "självtestet efter 357: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
r=$(svit "$DB" zeus_selftest_fasgrind); test "$r" = 4/4 || fel "195:s självtest efter 357: $r"
r=$(svit "$DB" zeus_selftest_beteende_262); test "$r" = 19/19 || fel "262:s självtest efter 357: $r"
r=$(svit "$DB" zeus_selftest_nasta_steg_230); test "$r" = 9/9 || fel "230:s självtest efter 357: $r"
r=$(svit "$DB" zeus_selftest_moduler); test "$r" = 10/10 || fel "045:s självtest efter 357: $r"
R1=$(roda "$DB")
[ -z "$R1" ] || fel "röda sviter efter 357: $R1 (före '$R0')"
g=$(grind "$DB")
case "$g" in *'grind steg1 gron=true krav=1/1 typer=inga_kill'*) ;; *) fel "steg 1 efter 357: $g" ;; esac
case "$g" in *'grind steg0 gron=true krav=1/1 typer=inga_kill'*) ;; *) fel "steg 0 efter 357: $g" ;; esac
case "$g" in *'grind begar1 godtogs'*'grind begar0 godtogs'*) ;; *) fel "begäran efter 357: $g" ;; esac
# Första svepet efter 357 (som timjobbet, tom jwt): sandlådan höjs inte och får ingen fråga (granskningen M2). I en kopia.
kopia "$DB" "${DB}_svep"
sv=$($Q -At -d "${DB}_svep" -c "select set_config('request.jwt.claims', '', false)" -c "select 'svep=' || zeus_fasgrind_svep()" \
  -c "select 'sand=' || phase || '/' || (select count(*) from zeus_sjalvandring where project_id = '$SAND') || '/' || (select count(*) from zeus_steg_begaran where project_id = '$SAND') from board_projects where id = '$SAND'" | grep '=' | tr '\n' ' ')
slang "${DB}_svep"
case "$sv" in *'svep=0 '*'sand=Validering/0/0'*) ;; *) fel "första svepet efter 357 rörde sandlådan: $sv" ;; esac
echo "357 OK: 357 två gånger (samma avtryck, bara de väntade objekten, checkarna och raderna ändrade, steg 1 och 0 gröna med bara inga_kill, begäran godtas), självtestet 11/11, 195:s 4/4, 262:s 19/19, 230:s 9/9, 045:s 10/10, inga röda berörda sviter; första svepet: $sv(0 höjningar och 0 frågor för sandlådan)"

# ---------------------------------------------------------------- 6. det driftlika provet
# Efter 357: ett projekt på steg 1 utan bevis får en fråga i beslutskön och steget höjs inte; ett bevis kan läggas in; ägarens
# eget krav och ett utlöst kill-kriterium stänger grinden. Skrivs som rader "drift <namn> ok" eller "drift <namn> FEL <detalj>".
ut=$($Q -At -d "$DB" <<'SQL' 2>&1 | grep '^drift ' || true
\set ON_ERROR_STOP 0
begin;
select set_config('zeus.moln_dispatch_av', '1', true);
create temp table utfall (namn text, ok boolean, detalj text);
insert into board_projects (name, thesis, status, phase) values ('Drift 357', 'Prov.', 'aktiv', 'Validering');
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
do $d$ declare p uuid := (select id from board_projects where name = 'Drift 357'); r jsonb; b uuid;
begin
  r := zeus_steg_begar(p);
  b := (r ->> 'beslut_id')::uuid;
  insert into utfall values ('begar', (r ->> 'status') = 'vantar' and (r ->> 'till_steg') = '2'
    and exists (select 1 from zeus_beslutsko k where k.kalla = 'agarbeslut' and k.id = b)
    and (select phase from board_projects where id = p) = 'Validering', r::text);
  insert into utfall values ('utan_bevis', not exists (select 1 from zeus_efterfragebevis where project_id = p)
    and not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ in ('efterfragebevis', 'milstolpe_satt')), 'bevis eller krav finns');
  begin perform zeus_steg_verkstall((r ->> 'begaran_id')::uuid);
    insert into utfall values ('inget_ja_inget_steg', false, 'steget höjdes före ägarens ja');
  exception when others then insert into utfall values ('inget_ja_inget_steg', sqlerrm like '%bara efter ditt ja%', sqlerrm); end;
  perform zeus_agarbeslut_svara(b, 'ja', null);
  r := zeus_steg_verkstall((r ->> 'begaran_id')::uuid);
  insert into utfall values ('ja_hojer', r ->> 'status' = 'verkstalld' and (select phase from board_projects where id = p) = 'Bygge', r::text);
  perform zeus_efterfragebevis_lagg_till(p, 'svar', 5, 'https://example.com/svar');
  insert into utfall values ('frivilligt_bevis', (select count(*) from zeus_efterfragebevis where project_id = p) = 1, 'beviset lades inte in');
end $d$;
-- Svepet som timjobbet (tom jwt): Idé -> Validering av sig själv, Validering -> Bygge en fråga.
select set_config('request.jwt.claims', '', true);
insert into board_projects (name, thesis, status, phase) values ('Drift 357 idé', 'Prov.', 'aktiv', 'Idé');
insert into board_projects (name, thesis, status, phase) values ('Drift 357 validering', 'Prov.', 'aktiv', 'Validering');
do $d$ declare i uuid := (select id from board_projects where name = 'Drift 357 idé');
                 v uuid := (select id from board_projects where name = 'Drift 357 validering');
begin
  perform zeus_fasgrind_svep();
  insert into utfall values ('svep_ide_validering', (select phase from board_projects where id = i) = 'Validering'
    and exists (select 1 from zeus_sjalvandring where project_id = i and fran = 'Idé' and till = 'Validering'),
    (select phase from board_projects where id = i));
  insert into utfall values ('svep_bygge_fraga', (select phase from board_projects where id = v) = 'Validering'
    and exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                 where s.project_id = v and s.till_steg = 2 and a.status = 'vantar'),
    (select phase from board_projects where id = v));
end $d$;
-- Stoppförslagen: ett gammalt projekt utan bevis och intäkt får förslaget om intäkt, inget om efterfrågebevis.
insert into board_projects (name, thesis, status, phase, created_at)
values ('Drift 357 gammal', 'Prov.', 'aktiv', 'Validering', now() - make_interval(months => zeus_boardos_tal('projekt.stopp_intakt_manader')::int + 1));
do $d$ declare g uuid := (select id from board_projects where name = 'Drift 357 gammal');
begin
  perform zeus_stoppforslag();
  insert into utfall values ('stopp_utan_efterfragebevis',
    not exists (select 1 from board_requests where project_id = g and (title ilike '%efterfrågan%' or title ilike '%efterfrågebevis%'))
    and exists (select 1 from board_requests where project_id = g and title = 'Stoppkriterium: ingen intäkt i Drift 357 gammal'),
    (select string_agg(title, '; ') from board_requests where project_id = g));
end $d$;
-- Köpspärren: över gränsen utan efterfrågebevis nekas.
insert into board_projects (name, thesis, status, phase) values ('Drift 357 köp', 'Prov.', 'pausad', 'Validering');
do $d$ declare k uuid := (select id from board_projects where name = 'Drift 357 köp'); g numeric := zeus_boardos_tal('projekt.bevis_grans_sek');
begin
  insert into board_ledger (project_id, kind, amount_sek, purpose) values (k, 'köp', round(g / 2), 'Drift 357');
  insert into board_ledger (project_id, kind, amount_sek, purpose) values (k, 'köp', g - round(g / 2), 'Drift 357');
  begin
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (k, 'köp', 1, 'Drift 357');
    insert into utfall values ('kopsparr', false, 'köpet över gränsen godtogs');
  exception when others then insert into utfall values ('kopsparr', sqlerrm like '%saknar efterfrågebevis%', sqlerrm); end;
end $d$;
select 'drift ' || namn || ' ' || case when ok then 'ok' else 'FEL ' || coalesce(detalj, '-') end from utfall;
rollback;
SQL
)
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = 9 ] || fel "det driftlika provet ($n/9): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "357 OK: det driftlika provet $n/9 (begäran utan bevis ger en fråga i beslutskön och höjer inget, höjs först efter ägarens ja, ett frivilligt bevis kan läggas in, svepet höjer Idé -> Validering men frågar om Bygge, stoppförslagen utan efterfrågebevis, köpspärren nekar)"

# ---------------------------------------------------------------- 6b. väntande stoppförslag blir inaktuella, inte raderade
I=${DB}_inakt
RAKNA="select r.status, count(*) from public.board_requests r
 where r.id in (select l.request_id from public.zeus_stoppforslag_logg l where l.kriterium in ('bevis_saknas', 'ingen_efterfragan'))
    or r.title like 'Efterfrågebevis saknas: %' or r.title like 'Stoppkriterium: ingen efterfrågan i %'
 group by r.status order by r.status"
rader() { $Q -At -d "$I" -c "select string_agg(x, chr(10) order by x) from (
    select 'b ' || id || ' ' || status || ' ' || coalesce(answer, '-') || ' ' || coalesce(answered_at::text, '-') || ' ' || title as x from board_requests where project_id = '35700000-0000-4000-8000-000000000001'
    union all select 'a ' || id || ' ' || status || ' ' || coalesce(resultat, '-') || ' ' || (verkstalld_at is null)::text from zeus_agarbeslut where project_id = '35700000-0000-4000-8000-000000000001'
    union all select 'l ' || kriterium || ' ' || coalesce(request_id::text, '-') from zeus_stoppforslag_logg where project_id = '35700000-0000-4000-8000-000000000001') t"; }
fore_n=$($Q -At -F' ' -d "$I" -c "$RAKNA" | tr '\n' ',')
[ "$fore_n" = 'avslagen 1,öppen 2,' ] || fel "räkne-SELECT före 357: $fore_n"
R0I=$(rader)
$Q -1 -d "$I" -f "$M357" >/dev/null 2>"$TMP/i.err" || { cat "$TMP/i.err" >&2; fel '357 i fixturen'; }
efter_n=$($Q -At -F' ' -d "$I" -c "$RAKNA" | tr '\n' ',')
[ "$efter_n" = 'avslagen 1,inaktuell 2,' ] || fel "räkne-SELECT efter 357: $efter_n"
R1I=$(rader)
ORSAK='Inaktuell (357): Tobias 2026-11-25 "Stoppförslagen bort (Rekommenderas)". Zeus föreslår inte längre något om efterfrågebevis; ägaren avgör.'
printf '%s\n' "$R1I" | grep -qF "b 35700000-0000-4000-8000-0000000000a1 inaktuell $ORSAK - " || fel "förslaget bevis_saknas blev inte inaktuellt med orsak: $R1I"
printf '%s\n' "$R1I" | grep -qF "b 35700000-0000-4000-8000-0000000000a2 inaktuell $ORSAK - " || fel "förslaget ingen_efterfragan blev inte inaktuellt med orsak: $R1I"
printf '%s\n' "$R1I" | grep -q '^b 35700000-0000-4000-8000-0000000000a3 öppen - - ' || fel "förslaget om intäkt ändrades: $R1I"
printf '%s\n' "$R1I" | grep -q '^b 35700000-0000-4000-8000-0000000000a4 avslagen - ' || fel "det besvarade förslaget ändrades: $R1I"
printf '%s\n' "$R1I" | grep -qF "a 35700000-0000-4000-8000-0000000000b1 inaktuell $ORSAK false" || fel "ägarfrågan blev inte inaktuell med orsak: $R1I"
[ "$(printf '%s\n' "$R1I" | grep -c '^l ')" = 3 ] || fel 'zeus_stoppforslag_logg ändrades'
[ "$(printf '%s\n' "$R1I" | grep -c '^b ')" = 4 ] || fel 'en rad i board_requests raderades'
$Q -1 -d "$I" -f "$M357" >/dev/null 2>&1 || fel '357 en andra gång i fixturen'
[ "$(rader)" = "$R1I" ] || fel 'den andra körningen ändrade förslagen'
$Q -1 -d "$I" -f "$A357" >/dev/null 2>"$TMP/i.err" || { cat "$TMP/i.err" >&2; fel 'återställningen i fixturen'; }
[ "$(rader)" = "$R0I" ] || fel "återställningen gav inte förslagen som före 357: $(rader)"
slang "$I"
echo "357 OK: väntande stoppförslag (räkne-SELECT före: ${fore_n%,}): de två om efterfrågebevis blir inaktuella med orsak, förslaget om intäkt och det besvarade rörs inte, ägarfrågan med samma rubrik blir inaktuell, inget raderas, en andra körning ändrar inget, återställningen gör dem väntande igen (efter: ${efter_n%,})"

# ---------------------------------------------------------------- 7. mutationer
# Varje mutation görs i en kopia av den installerade basen och ska göra minst en del av självtestet röd (1 = grönt, 0 = rött).
kopia "$DB" "${DB}_m"
MUT=0
mut() {
  # $1 namn, $2 SQL som tar bort rättningen, $3 de delar (tecken i mönstret) som ska bli röda
  MUT=$((MUT + 1))
  kopia "${DB}_m" "${DB}_mut"
  $Q -d "${DB}_mut" -c "$2" >/dev/null 2>"$TMP/mut.err" || { cat "$TMP/mut.err" >&2; fel "mutationen $1 gick inte att köra"; }
  r=$(monster "${DB}_mut")
  slang "${DB}_mut"
  [ "$r" != 11111111111 ] || fel "mutationen $1 fångades inte av självtestet"
  for d in $3; do
    [ "$(printf '%s' "$r" | cut -c"$d")" = 0 ] || fel "mutationen $1: del $d är inte röd ($r)"
  done
  echo "357 OK: mutationen $1 fångas ($r)"
}
RAD_E="insert into zeus_fasgrind (project_id, till_steg, typ, rubrik) values (null, 2, 'efterfragebevis', 'Efterfrågebevis med källa enligt projektreglerna')"
RAD_M="insert into zeus_fasgrind (project_id, till_steg, typ, rubrik) values (null, 1, 'milstolpe_satt', 'Ett aktivt initiativ med en milstolpe: mål och kill-kriterium')"
CHECK_FORE="alter table zeus_fasgrind drop constraint zeus_fasgrind_typ_check; alter table zeus_fasgrind add constraint zeus_fasgrind_typ_check check (typ in ('milstolpe_satt', 'efterfragebevis', 'byggplan_klar', 'intakt_verifierad', 'mal_natt', 'inga_kill', 'manuellt'))"
mut 'standardkravet efterfragebevis tillbaka (utan 357:s radering)' "$CHECK_FORE; $RAD_E" '1 2'
mut 'standardkravet milstolpe_satt tillbaka (utan 357:s radering)' "$CHECK_FORE; $RAD_M" '1 3'
mut 'checken utan 357:s spärr (typerna går att lägga tillbaka)' "$CHECK_FORE" '1'
# Vyernas kill-lista som förut (262:s och 195:s källor): ingen_efterfragan stänger grinden igen.
sed -n '/^create or replace view zeus_fasgrind_status/,/^  from utfall u join p on p.id = u.project_id;/p' "$REPO/supabase/migrations/262_beteende.sql" >"$TMP/vy262.sql"
sed -n '/^create or replace view zeus_cell_styrning/,/^ where bp.status <> .dödad.;/p' "$REPO/supabase/migrations/195_styrning_fasgrind.sql" >"$TMP/vy195.sql"
test -s "$TMP/vy262.sql" -a -s "$TMP/vy195.sql" || fel 'vyernas källor gick inte att läsa'
mut 'grindvyn med kill-listan som förut (ingen_efterfragan stänger inga_kill)' "$(cat "$TMP/vy262.sql")" '6'
mut 'cellens vy med kill-listan som förut (ingen_efterfragan visas som kill-kriterium)' "$(cat "$TMP/vy195.sql")" '6'
# Rättigheterna: vyn utan security_invoker och efterfrågebevisens funktion utan ägarens rätt.
mut 'vyn zeus_fasgrind_status utan security_invoker' "alter view zeus_fasgrind_status set (security_invoker = false)" '7'
mut 'efterfrågebevisen kan inte längre läggas in' "revoke execute on function zeus_efterfragebevis_lagg_till(uuid, text, int, text, text) from authenticated" '7'
# Tobias 2026-11-25: steghöjningen, stoppförslagen, köpspärren och sandlådan (granskningen M2).
mut 'zeus_steg_auto_max som 230 (2: svepet höjer Validering -> Bygge själv)' \
  "create or replace function zeus_steg_auto_max() returns int language sql immutable set search_path = '' as \$\$ select 2 \$\$" '8'
sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_stoppforslag()/,/^end \$function\$;/p' "$A357" >"$TMP/stopp045.sql"
grep -q "when 'bevis_saknas' then 'Efterfrågebevis saknas: '" "$TMP/stopp045.sql" || fel '045:s stoppförslag gick inte att läsa ur återställningen'
mut 'stoppförslagen som 045 (bevis_saknas och ingen_efterfragan)' "$(cat "$TMP/stopp045.sql")" '9'
mut 'köpspärren avslagen' "alter table board_ledger disable trigger zeus_kop_bevis_guard" '10'
mut 'sandlådans egna krav borta (svepet frågar om sandlådan)' "delete from zeus_fasgrind where project_id = '$SAND'" '11'
mut 'board_requests utan statusen inaktuell' \
  "alter table board_requests drop constraint board_requests_status_check; alter table board_requests add constraint board_requests_status_check check (status in ('öppen', 'godkänd', 'avslagen', 'frågad'))" '9'
slang "${DB}_m"
echo "357 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_fasgrind_357' and r.status = 'passed' and r.ok = 11 and r.totalt = 11")
  n2=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion in ('zeus_selftest_fasgrind', 'zeus_selftest_beteende_262', 'zeus_selftest_nasta_steg_230', 'zeus_selftest_moduler') and r.status = 'passed' and r.ok = r.totalt")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 357:s svit är inte med och grön ($n)"
  [ "$n2" = 4 ] || fel "nattpasset: 195:s, 262:s, 230:s och 045:s sviter är inte gröna ($n2)"
  echo '357 OK: nattpasset har sviten med och grön (11/11), och 195:s, 262:s, 230:s och 045:s sviter är gröna'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A357" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(kallor "$DB")" = "$FORE_K" || fel "återställningen gav inte före-lägets källor: $(kallor "$DB")"
avtryck "$DB" | diff "$TMP/fore.avtryck" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets avtryck'; }
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
g=$(grind "$DB")
case "$g" in *'grind steg1 gron=false'*'typer=efterfragebevis,inga_kill'*) ;; *) fel "steg 1 efter återställningen: $g" ;; esac
test "$($Q -At -d "$DB" -c "select zeus_steg_auto_max()")" = 2 || fel 'återställningen gav inte zeus_steg_auto_max 2'
$Q -1 -d "$DB" -f "$A357" >/dev/null 2>&1 || fel 'återställningen en andra gång'
avtryck "$DB" | diff "$TMP/fore.avtryck" - >/dev/null || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M357" >/dev/null 2>&1 || fel '357 efter återställningen'
avtryck "$DB" | diff "$TMP/efter.avtryck" - >/dev/null || fel '357 efter återställningen gav inte efter-läget'
test "$($Q -At -d "$DB" -c "select zeus_steg_auto_max()")" = 1 || fel '357 efter återställningen: zeus_steg_auto_max'
r=$(monster "$DB"); test "$r" = 11111111111 || fel "357 efter återställningen: $r"
echo '357 OK: återställningen ger före-lägets avtryck, schema och källor (zeus_steg_auto_max 2, 045:s stoppförslag, driftens grind igen), en andra gång ändrar ingenting, 357 igen ger 11/11'
echo 'prov 357: ok'
