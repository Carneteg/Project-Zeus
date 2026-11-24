#!/bin/sh
# 357: fasgrinden utan standardkraven efterfragebevis och milstolpe_satt (Tobias 2026-11-24: ägaren avgör, inte Zeus). Bara
# kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning före 357, alltså med 352 och 355).
# 1. Basen har de fyra källorna från före 357 (md5 av vyerna och självtesterna i en PG16-kedja) och de sex standardraderna.
# 2. Driftens läge: ett projekt på steg 1 utan efterfrågebevis nekas steg 2 ("Efterfrågebevis med källa ... saknas"), ett
#    projekt på steg 0 utan milstolpe nekas steg 1, cellens grind är röd, och det nya självtestet är rött mot det läget.
# 3. Stopp innan något ändras: okänd källa i vyerna och i de två självtesterna, ändrad ACL, en okänd standardrad och en
#    annan källa för det nya självtestet.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 7/7 två gånger, ingenting kvar.
# 5. 357 två gånger: samma avtryck; bara de fem objekten, checken och de två raderna ändras; självtestet 7/7, 195:s 4/4 och
#    262:s 19/19, och inga röda bland de berörda sviterna.
# 6. Det driftlika provet: grön grind utan bevis, begäran ger en fråga i beslutskön och höjer inget, ägarens egna krav och
#    kill-kriterier gäller, och efterfrågebevis kan fortfarande läggas in.
# 7. Mutationer: varje borttagen del (raderna tillbaka, checken borta, vyernas kill-lista som förut) fångas av självtestet.
# Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt före-lägets avtryck, schema och källor (och driftens läge igen), en andra gång ändrar
#    ingenting, och 357 igen ger 7/7.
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
FORE_K='e177e3159f23614e24cf1bc708a9552f 44ffb74ac3b4e5711c8d8127bfbf32d7 b3dfc70500cb662bff97b41dafee673f 657b09c0b9a99e7e0ae87fb9a79d59b4'
EFTER_K='d27b57e2af15aea6b970d3b7c5633022 700843e1d327d25255a9e951d1a3dd7c ae1604f61985fc297fe363e2efcee79d 73f97af7a9c13d7040141c95ca60c9c7'
# md5 av de fyra ersatta objekten: vy, vy, självtest, självtest (samma ordning som i migrationen).
kallor() { $Q -At -d "$1" -c "select md5(pg_get_viewdef('zeus_fasgrind_status'::regclass)) || ' ' || md5(pg_get_viewdef('zeus_cell_styrning'::regclass))
  || ' ' || md5(pg_get_functiondef('zeus_selftest_beteende_262()'::regprocedure)) || ' ' || md5(pg_get_functiondef('zeus_selftest_fasgrind()'::regprocedure))"; }
# Alla funktioner och vyer i public (källa och rättigheter), checkarna på zeus_fasgrind och standardraderna per typ.
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce(p.proacl::text, '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
    union all select 'c ' || conname || ' ' || pg_get_constraintdef(oid) from pg_constraint where conrelid = 'public.zeus_fasgrind'::regclass
    union all select 'r ' || typ || ' ' || coalesce(till_steg::text, '-') || ' ' || count(*) from zeus_fasgrind where project_id is null group by typ, till_steg) t"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
# De berörda sviterna: de som läser grinden, cellen eller milstolparna.
SVITER='fasgrind beteende_262 nasta_steg_230 arbetsrum bygg moduler projekt_lage_308 stanna_efter_del beslutsrouting_253'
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
r=$(monster "${DB}_fore"); test "$r" != 1111111 || fel "självtestet är grönt mot driftens läge: $r"
[ "$(printf '%s' "$r" | cut -c1,2,3,6)" = 0000 ] || fel "del 1, 2, 3 och 6 ska vara röda mot driftens läge: $r"
FORE_R=$r
slang "${DB}_fore"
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
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '357 OK: stopp vid okänd källa i båda vyerna och båda självtesterna, ändrad ACL, en saknad check, en okänd standardrad och ett okänt nytt självtest, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M357"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR357:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR357:\(.*\)/\1/p' || true)
test "$t" = " 7/7 7/7" || fel "torrkörningen: '$t'"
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
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | sed -n 's/^[<>] \([fvcr]\) \(.*\)$/\1 \2/p' | awk '{print $1 " " $2}' | sort -u >"$TMP/andrat"
cat >"$TMP/vantat" <<'LST'
c zeus_fasgrind_typ_check
f zeus_selftest_beteende_262()
f zeus_selftest_fasgrind()
f zeus_selftest_fasgrind_357()
r efterfragebevis
r milstolpe_satt
v zeus_cell_styrning
v zeus_fasgrind_status
LST
sort -u "$TMP/vantat" | diff - "$TMP/andrat" >"$TMP/diff" || { cat "$TMP/diff" >&2; fel 'fler eller färre objekt ändrades än de väntade'; }
test "$($Q -At -d "$DB" -c "select string_agg(typ || ':' || coalesce(till_steg::text, '-'), ',' order by typ) from zeus_fasgrind where project_id is null")" \
     = 'byggplan_klar:3,inga_kill:-,intakt_verifierad:4,mal_natt:5' || fel 'standardraderna efter 357 är inte de fyra kvarvarande'
test "$($Q -At -d "$DB" -c "select proacl::text || '|' || prosecdef || '|' || provolatile::text from pg_proc where proname = 'zeus_selftest_fasgrind_357'")" = '{postgres=X/postgres}|false|v' \
  || fel 'det nya självtestets rättigheter'
test "$($Q -At -d "$DB" -c "select zeus_steg_auto_max()")" = 2 || fel 'zeus_steg_auto_max ändrades'
r=$(monster "$DB"); test "$r" = 1111111 || fel "självtestet efter 357: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
r=$(svit "$DB" zeus_selftest_fasgrind); test "$r" = 4/4 || fel "195:s självtest efter 357: $r"
r=$(svit "$DB" zeus_selftest_beteende_262); test "$r" = 19/19 || fel "262:s självtest efter 357: $r"
R1=$(roda "$DB")
[ -z "$R1" ] || fel "röda sviter efter 357: $R1 (före '$R0')"
g=$(grind "$DB")
case "$g" in *'grind steg1 gron=true krav=1/1 typer=inga_kill'*) ;; *) fel "steg 1 efter 357: $g" ;; esac
case "$g" in *'grind steg0 gron=true krav=1/1 typer=inga_kill'*) ;; *) fel "steg 0 efter 357: $g" ;; esac
case "$g" in *'grind begar1 godtogs'*'grind begar0 godtogs'*) ;; *) fel "begäran efter 357: $g" ;; esac
echo "357 OK: 357 två gånger (samma avtryck, bara de fem objekten, checken och de två raderna ändrade, steg 1 och 0 gröna med bara inga_kill, begäran godtas), självtestet 7/7, 195:s 4/4, 262:s 19/19, inga röda berörda sviter"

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
select 'drift ' || namn || ' ' || case when ok then 'ok' else 'FEL ' || coalesce(detalj, '-') end from utfall;
rollback;
SQL
)
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = 5 ] || fel "det driftlika provet ($n/5): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "357 OK: det driftlika provet $n/5 (begäran utan bevis ger en fråga i beslutskön och höjer inget, höjs först efter ägarens ja, ett frivilligt bevis kan läggas in)"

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
  [ "$r" != 1111111 ] || fel "mutationen $1 fångades inte av självtestet"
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
slang "${DB}_m"
echo "357 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_fasgrind_357' and r.status = 'passed' and r.ok = 7 and r.totalt = 7")
  n2=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion in ('zeus_selftest_fasgrind', 'zeus_selftest_beteende_262') and r.status = 'passed' and r.ok = r.totalt")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 357:s svit är inte med och grön ($n)"
  [ "$n2" = 2 ] || fel "nattpasset: 195:s och 262:s sviter är inte gröna ($n2)"
  echo '357 OK: nattpasset har sviten med och grön (7/7), och 195:s och 262:s sviter är gröna'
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
$Q -1 -d "$DB" -f "$A357" >/dev/null 2>&1 || fel 'återställningen en andra gång'
avtryck "$DB" | diff "$TMP/fore.avtryck" - >/dev/null || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M357" >/dev/null 2>&1 || fel '357 efter återställningen'
avtryck "$DB" | diff "$TMP/efter.avtryck" - >/dev/null || fel '357 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 1111111 || fel "357 efter återställningen: $r"
echo '357 OK: återställningen ger före-lägets avtryck, schema och källor (och driftens grind igen), en andra gång ändrar ingenting, 357 igen ger 7/7'
echo 'prov 357: ok'
