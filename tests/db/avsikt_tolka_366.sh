#!/bin/sh
# 366: ägarens svar om avsikten läses också med punkt eller blanksteg efter frågans nummer, ett oläst svar blir ett ärende
# i stället för en ny fråga, och ägarens redan givna svar för Elpriskollen förs in (Tobias 2026-11-26: "Denna har jag
# svarat på flera gånger Elpriskollens nio frågor i Beslutskön (en rad per fråga)."). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning före 366).
# 1. Basen har 265:s källor för zeus_avsikt_tolka, zeus_avsikt_svar och zeus_avsikt_fraga (md5 i en PG16-kedja).
# 2. Driftens läge: Elpriskollen med fråga 94915ccc…, som ägaren (session_user authenticator) besvarar med sitt svar från
#    2026-11-25 ordagrant. Före 366 blir resultatet "Inget svar kunde läsas …", ingenting sparas och frågan ställs igen.
# 3. Stopp innan något ändras: okänd källa för var och en av de tre funktionerna och 265:s självtest, ändrad ACL, avstängd
#    trigger och en främmande funktion med ett av 366:s namn. Datastegets grenar: utan ägarens rad en notis; raden i ett
#    annat läge, eller ett svar som inte ger alla nycklar utan ärende, stoppar; ett delvis läst svar med ärende går igenom.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 10/10 två gånger, ingenting kvar.
# 5. 366 två gånger: första gången förs ägarens nio svar in (värdena prövas ordagrant, källa agaren, frågans id och raden i
#    citatet), den väntande frågan blir inaktuell med förklaringen och ingen ny fråga ställs; andra gången ändras inget.
#    Bara 366:s funktioner och 265:s självtest ändras. Självtestet 10/10 och 265:s självtest 13/13, båda i direkt SQL och i
#    ägarens session.
# 6. Mutationer: varje borttagen del av rättningen fångas av självtestet (i direkt SQL eller i ägarens session).
# 7. Nattpasset (322) med ALLA sviter, i en kopia före 366 och en efter (samtidigt): ingen svit som var grön före 366 är
#    röd efter (utan omkörning och utan undantag), och 366:s svit är med och grön. Granskningen av 366 (B1): självtestets
#    källa fällde zeus_selftest_elpris_bort.
# 8. Återställningen ger 265:s funktioner (före-lägets avtryck), de införda avsikterna ligger kvar, en andra gång ändrar
#    ingenting och 366 igen ger 10/10 utan att föra in något nytt.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '366 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_av366_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M366="$REPO/supabase/migrations/366_avsikt_tolka_punkt.sql"
A366="$REPO/supabase/rollback/366_avsikt_tolka_punkt.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "366 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_avsikt_tolka_366()'
FORE='3adaf5592eefba457702a3ce7ac02377 94241275eff241f73be7c07d20210167 0dd87fa43d614a8c2b9dbe2ffa0a7c49'
FORE_265='186d7759e21f38cc9e4db3ffe04ad900'
EFTER_265='9660b83b5e46d2f5212c95283dc35b87'
EFTER='b5768a79d044911c29937a4ef163e208 5085e4566b87739d8dde10a5da1e9231 990f2d56b4b510ae3b6fe37ee3ab153d'
P='34892b56-244f-4bb0-b2f0-b39827af8644'
SVAR='94915ccc-8f85-475f-9d6c-4a6c026c0eda'
AGARE='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('public.zeus_avsikt_tolka(text[],text)'::regprocedure)) || ' '
  || md5(pg_get_functiondef('public.zeus_avsikt_svar()'::regprocedure)) || ' '
  || md5(pg_get_functiondef('public.zeus_avsikt_fraga(uuid,text[])'::regprocedure))"; }
# Alla funktioner och vyer i public (källa, ägare och rättigheter) och triggrarna på zeus_agarbeslut.
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
    union all select 't ' || t.tgname || ' ' || t.tgenabled::text || ' ' || md5(pg_get_triggerdef(t.oid))
      from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and not t.tgisinternal) t"; }
# Raderna som 366 får röra: avsikterna, frågorna, ärendena om olästa svar och kanvasens kort (antal och innehåll). DDL-vaktens
# ärenden om provets egna installationer räknas inte.
rader() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(a::text, chr(10) order by a.id) from zeus_projekt_avsikt a), '')
    || coalesce((select string_agg(b::text, chr(10) order by b.id) from zeus_agarbeslut b), '')
    || coalesce((select string_agg(r::text, chr(10) order by r.id) from zeus_arende r where r.kalla = 'avsikt'), '')
    || coalesce((select string_agg(k::text, chr(10) order by k.id) from zeus_kanvas_kort k), ''))"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
# Självtestet i ägarens session (session_user authenticator, som PostgREST); allt rullas tillbaka.
monster_agare() { $Q -At -d "$1" <<SQL
begin;
grant execute on function $ST to authenticator;
set local session authorization authenticator;
create temp table a366 on commit drop as select row_number() over () n, ok from $ST;
reset session authorization;
select string_agg(case when ok then '1' else '0' end, '' order by n) from a366;
rollback;
SQL
}
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Ägarens svar 2026-11-25, ordagrant (dollarcitat i SQL).
cat >"$TMP/svar25" <<'TXT'
1. Att pröva ända till ända, det vill säga från ide till produktion och sedan försäljning
2. Privatkunder
3. D
4. A
5. B
6. A
7. Att jag tjänar minst 1 krona på det
8. Ja  - C
9. Ja Admin A
TXT
cat >"$TMP/vantat" <<'TXT'
syfte=Att pröva ända till ända, det vill säga från ide till produktion och sedan försäljning
malgrupp=Privatkunder
intaktsmodell=Annonser
tillvaxtmal=Många användare först
exit_agande=Sälja till ett bolag när det har vuxit
marknadsposition=Utmana de etablerades modell
framgang=Att jag tjänar minst 1 krona på det
hemsida=Ja, för information
adminsida=Ja, för att styra och följa projektet
TXT
avsikter() { $Q -At -d "$1" -c "select a.nyckel || '=' || a.varde from zeus_projekt_avsikt a join zeus_avsikt_nycklar() z on z.nyckel = a.nyckel
  where a.project_id = '$P' and a.status = 'gallande' order by z.ordning"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 366): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/253_beslutsrouting.sql$' "$TMP/ordning" || fel 'basen saknar 253'
grep -q '^supabase/migrations/265_agarens_avsikt.sql$' "$TMP/ordning" || fel 'basen saknar 265'
! grep -q '36[6-9]_' "$TMP/ordning" || fel 'basen har redan 366 eller senare'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE" || fel "källorna före 366 är inte 265:s: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('public.zeus_selftest_avsikt_265()'::regprocedure))")" = "$FORE_265" || fel '265:s självtest är inte 332:s före 366'
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null")" = t || fel 'det nya självtestet finns redan'
# Datasteget utan ägarens rad (CI, lokala kedjor): en notis, och installationen går igenom.
ut=$( { printf 'begin;\n'; cat "$M366"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1) || fel "366 gick inte att installera utan ägarens rad: $ut"
case "$ut" in *"NOTICE:  366: ägarens svar fördes inte in: frågan $SVAR finns inte i den här databasen"*) ;; *) fel "366 utan ägarens rad: $ut" ;; esac
echo "366 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med 265:s källor"

# ---------------------------------------------------------------- 2. driftens läge: ägarens svar läses inte
# Projektet och frågan med driftens id. Frågan läggs som zeus_avsikt_fraga lägger den (samma fält), men med sitt id.
$Q -d "$DB" >/dev/null <<SQL
insert into board_projects (id, name, thesis, status) values ('$P', 'Elpriskollen', 'Prov för 366: driftens läge.', 'aktiv');
insert into zeus_agarbeslut (id, typ, rubrik, forklaring, detaljer, vid_ja, vid_nej, fragat_av, project_id, prioritet, bunt, kategori)
select '$SVAR', 'ovrigt', 'Elpriskollen: ägarens avsikt (9 frågor)', 'Zeus gissar aldrig affärsavsikten.',
       zeus_avsikt_fragetext(array(select nyckel from zeus_avsikt_nycklar() order by ordning), '{}'::jsonb),
       'Varje rad sparas som ägarens avsikt.', 'Inget sparas.', 'zeus', '$P', 'normal', 'agarens_avsikt', 'riktning';
select set_config('zeus.avsikt_fn', '1', false);
insert into zeus_avsikt_fraga_rad (agarbeslut_id, project_id, nycklar)
select '$SVAR', '$P', array(select nyckel from zeus_avsikt_nycklar() order by ordning);
SQL
test "$($Q -At -d "$DB" -c "select status || ' ' || bunt from zeus_agarbeslut where id = '$SVAR'")" = 'vantar agarens_avsikt' \
  || fel 'frågan med driftens id ligger inte i beslutskön'
# Ägaren svarar i sin session (PostgREST: session_user authenticator, rollen authenticated, ägarens claims).
agarsvar() { # $1 databas, $2 frågans id, $3 fil med svaret
  { printf "set session authorization authenticator;\nset role authenticated;\nselect set_config('request.jwt.claims', '%s', false);\n" "$AGARE"
    printf 'select zeus_agarbeslut_svara(%s, %s, $svar$' "'$2'" "'ja'"; cat "$3"; printf '$svar$);\n'; } | $Q -d "$1" >/dev/null 2>"$TMP/svar.err"
}
agarsvar "$DB" "$SVAR" "$TMP/svar25" || { cat "$TMP/svar.err" >&2; fel 'ägarens svar gick inte att lämna i basen'; }
r=$($Q -At -d "$DB" -c "select status || '|' || svar || '|' || resultat from zeus_agarbeslut where id = '$SVAR'")
test "$r" = 'verkstalld|ja|Inget svar kunde läsas (skriv en rad per fråga, till exempel "3: a"). Frågan ställs igen när något beror på den.' \
  || fel "före 366 blev ägarens svar inte oläst: $r"
test "$(avsikter "$DB" | wc -l)" = 0 || fel 'före 366 sparades något ur ägarens svar'
# Frågan ställs igen (i drift en femte gång).
VANTAR=$($Q -At -d "$DB" -c "select zeus_avsikt_fraga('$P')")
test -n "$VANTAR" && [ "$VANTAR" != "$SVAR" ] || fel 'före 366 ställdes frågan inte igen'
# Driftens tid för svaret (fixtur som superuser med triggrarna av: 317 fryser besvarad_at).
$Q -d "$DB" -c "set session_replication_role = replica" -c "update zeus_agarbeslut set besvarad_at = '2026-11-25 08:03:00+01' where id = '$SVAR'" >/dev/null
N_FRAGOR=$($Q -At -d "$DB" -c "select count(*) from zeus_agarbeslut where project_id = '$P'")
FORE_AVTRYCK=$(avtryck "$DB")
printf '%s\n' "$FORE_AVTRYCK" >"$TMP/fore.avtryck"
FORE_RADER=$(rader "$DB")
echo '366 OK: driftens läge: ägarens svar 2026-11-25 (ägarens session) ger "Inget svar kunde läsas", ingenting sparas och frågan ställs igen'

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 366, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M366"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "366 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "366 stoppade av annat skäl än '$2': $ut" ;; esac
}
# En kommentar sist i kroppen ger en annan källa utan att ändra beteendet.
annan() { printf "do \$x\$ begin execute replace(pg_get_functiondef('public.%s'::regprocedure), 'end \$function\$', '-- ändrad\nend \$function\$'); end \$x\$;" "$1"; }
for f in 'zeus_avsikt_tolka(text[],text)' 'zeus_avsikt_svar()' 'zeus_avsikt_fraga(uuid,text[])' 'zeus_selftest_avsikt_265()'; do
  stopp "$(annan "$f")" "zeus_spärr: 366: okänd källa för public.$f"
done
stopp "grant execute on function zeus_avsikt_fraga(uuid,text[]) to service_role;" \
  'zeus_spärr: 366: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_avsikt_fraga(uuid,text[])'
stopp "alter table zeus_agarbeslut disable trigger zeus_avsikt_svar;" \
  'zeus_spärr: 366: 265:s trigger zeus_avsikt_svar på zeus_agarbeslut saknas eller är avstängd'
stopp "create function zeus_avsikt_infor_366(uuid) returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  'zeus_spärr: 366: okänd källa för public.zeus_avsikt_infor_366(uuid)'
stopp "drop function zeus_arende_oppna(jsonb) cascade;" 'zeus_spärr: 366 kräver 253, 265 och 332'
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'något ändrades trots stoppen'
test "$(rader "$DB")" = "$FORE_RADER" || fel 'rader ändrades trots stoppen'
echo '366 OK: stopp vid okänd källa (tolka, svar, fraga, 265:s självtest), ändrad ACL, avstängd trigger, en främmande zeus_avsikt_infor_366 och saknade ärenden, innan något ändras'

# Datasteget: en grön installation betyder att svaret är infört (granskningen av 366, runda tre, M2).
stopp "update zeus_agarbeslut set resultat = 'Något annat hände med raden.' where id = '$SVAR';" \
  "zeus_spärr: 366: ägarens svar ($SVAR) kan inte föras in: raden är inte ägarens olästa ja med text på en avsiktsfråga"
stopp "update zeus_agarbeslut set kommentar = null where id = '$SVAR';" \
  "zeus_spärr: 366: ägarens svar ($SVAR) kan inte föras in:"
# Svaret saknar rader för två frågor, och inget är oläst: inget ärende, så frågorna skulle ställas igen.
stopp "update zeus_agarbeslut set kommentar = split_part(kommentar, E'\\n8.', 1) where id = '$SVAR';" \
  "zeus_spärr: 366: ägarens svar ($SVAR) gav inte alla frågans nycklar: hemsida, adminsida saknar gällande avsikt och inget ärende om olästa rader är öppet"
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'något ändrades trots datastegets stopp'
test "$(rader "$DB")" = "$FORE_RADER" || fel 'rader ändrades trots datastegets stopp'
# Ett delvis läst svar (en rad med gemen början): giltigt. Åtta nycklar förs in, raden ligger i ett ärende, notisen säger
# det, och den väntande frågan görs inaktuell (frågan vilar ändå), så att ägaren inte ser de nio frågorna igen.
ut=$( { printf "begin;\nupdate zeus_agarbeslut set kommentar = replace(kommentar, '2. Privatkunder', '2. privatkunder') where id = '%s';\n" "$SVAR"; cat "$M366"
        printf "\nselect 'LAGE ' || (select count(*) from zeus_projekt_avsikt where project_id = '%s' and status = 'gallande') || ' ' || (select status from zeus_agarbeslut where id = '%s') || ' ' || (select a.underlag ->> 'olasta' from zeus_arende a where a.project_id = '%s' and a.kalla = 'avsikt' and a.status = 'oppen') || ' ' || coalesce(zeus_avsikt_fraga('%s')::text, 'ingen');\nrollback;\n" "$P" "$VANTAR" "$P" "$P"; } | $Q -At -d "$DB" 2>&1) \
  || fel "366 med ett delvis läst svar gick inte att installera: $ut"
case "$ut" in *'NOTICE:  366: ägarens svar 2026-11-25 DELVIS infört: 8 nycklar införda nu ('*'saknas: malgrupp. Resten av svaret ligger i ärende '*' hos claude; frågan vilar.'*) ;;
  *) fel "notisen för ett delvis läst svar: $ut" ;; esac
case "$ut" in *'LAGE 8 inaktuell ["2. privatkunder"] ingen'*) ;; *) fel "läget efter ett delvis läst svar: $(printf '%s\n' "$ut" | grep LAGE || echo saknas)" ;; esac
test "$(rader "$DB")" = "$FORE_RADER" || fel 'provet med ett delvis läst svar lämnade rader kvar'
echo '366 OK: datasteget stoppar när raden är i ett annat läge än väntat eller när svaret inte ger alla frågans nycklar utan ärende; ett delvis läst svar med ärende går igenom med notis (8 nycklar, ärendets id) och den väntande frågan inaktuell; utan raden bara en notis'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M366"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR366:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR366:\(.*\)/\1/p' || true)
test "$t" = " 10/10 10/10" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'torrkörningen lämnade något kvar'
test "$(rader "$DB")" = "$FORE_RADER" || fel 'torrkörningen lämnade rader kvar'
echo "366 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# Nattpassets före-läge (del 7): en kopia innan 366 installeras.
kopia "$DB" "${DB}_nf"

# ---------------------------------------------------------------- 5. 366 två gånger
$Q -1 -d "$DB" -f "$M366" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '366 gick inte att installera'; }
grep -q 'NOTICE:  366: ägarens svar 2026-11-25 infört som ägarens avsikt (9): syfte = Att pröva ända till ända' "$TMP/i1" \
  || fel "366 redovisade inte de införda nycklarna: $(cat "$TMP/i1")"
grep -q "adminsida = Ja, för att styra och följa projektet. Väntande fråga gjord inaktuell: $VANTAR." "$TMP/i1" \
  || fel "366 redovisade inte den väntande frågan: $(cat "$TMP/i1")"
test "$(kallor "$DB")" = "$EFTER" || fel "källorna efter 366: $(kallor "$DB")"
avsikter "$DB" | diff "$TMP/vantat" - >"$TMP/diff" || { cat "$TMP/diff" >&2; fel 'ägarens svar fördes inte in med rätt värden'; }
r=$($Q -At -d "$DB" -c "select count(*) || ' ' || count(*) filter (where a.kalla = 'agaren' and a.version = 1 and a.agarbeslut_id = '$SVAR'
    and a.citat like 'Tobias i beslutskön 2026-11-25: _%[Svaret gavs i beslutskön 2026-11-25 men lästes inte då. Infört av migration 366 efter rättad tolkning, med ägarens drift-ja.]')
  from zeus_projekt_avsikt a where a.project_id = '$P'")
test "$r" = '9 9' || fel "avsikterna saknar källa agaren, frågans id eller citatet: $r"
test "$($Q -At -d "$DB" -c "select citat from zeus_projekt_avsikt where project_id = '$P' and nyckel = 'hemsida'")" = \
  'Tobias i beslutskön 2026-11-25: 8. Ja  - C [Svaret gavs i beslutskön 2026-11-25 men lästes inte då. Infört av migration 366 efter rättad tolkning, med ägarens drift-ja.]' \
  || fel 'citatet bär inte ägarens rad ordagrant'
r=$($Q -At -d "$DB" -c "select status || '|' || coalesce(svar, '-') || '|' || resultat from zeus_agarbeslut where id = '$VANTAR'")
test "$r" = 'inaktuell|-|Inaktuell (366): du hade redan svarat på de här frågorna i beslutskön 2026-11-25. Svaret kunde inte läsas då, eftersom tolkningen krävde kolon efter frågans nummer. Felet är rättat och ditt svar är infört som ägarens avsikt. Du behöver inte svara igen.' \
  || fel "den väntande frågan: $r"
r=$($Q -At -d "$DB" -c "select status || '|' || svar || '|' || (besvarad_at = '2026-11-25 08:03:00+01') || '|' || (resultat like 'Inget svar kunde läsas (skriv en rad per fråga%Rättat % (366): svaret lästes med rättad tolkning och sparades som ägarens avsikt: syfte, malgrupp, intaktsmodell, tillvaxtmal, exit_agande, marknadsposition, framgang, hemsida, adminsida.') from zeus_agarbeslut where id = '$SVAR'")
test "$r" = 'verkstalld|ja|true|true' || fel "den besvarade frågan ändrades fel: $r"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_agarbeslut where project_id = '$P'")" = "$N_FRAGOR" || fel '366 ställde en ny fråga'
test "$($Q -At -d "$DB" -c "select coalesce(zeus_avsikt_fraga('$P')::text, 'ingen') || ' ' || (select count(*) from zeus_agarbeslut where project_id = '$P' and status = 'vantar')")" = 'ingen 0' \
  || fel 'efter 366 ställs frågan fortfarande'
test "$($Q -At -d "$DB" -c "select string_agg(vad, '|' order by vad) from zeus_kanvas_kort where project_id = '$P'")" = \
  'Adminsida (privat, bakom inloggning) enligt ägarens avsikt|Hemsida enligt ägarens avsikt' || fel 'ja till hemsida och adminsida gav inte 265:s kort'
EFTER_AVTRYCK=$(avtryck "$DB")
printf '%s\n' "$EFTER_AVTRYCK" >"$TMP/efter.avtryck"
EFTER_RADER=$(rader "$DB")
$Q -1 -d "$DB" -f "$M366" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '366 gick inte att installera en andra gång'; }
grep -q 'NOTICE:  366: ägarens svar fördes inte in (inget_nytt)' "$TMP/i2" || fel "den andra installationen: $(cat "$TMP/i2")"
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel 'den andra installationen ändrade avtrycket'
test "$(rader "$DB")" = "$EFTER_RADER" || fel 'den andra installationen ändrade rader'
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | sed -n 's/^[<>] \([fvt]\) \([^ ]*\) .*$/\1 \2/p' | sort -u >"$TMP/andrat"
printf 'f zeus_avsikt_fraga(uuid,text[])\nf zeus_avsikt_infor_366(uuid)\nf zeus_avsikt_olast_366(uuid,text[])\nf zeus_avsikt_rader_366(text)\nf zeus_avsikt_svar()\nf zeus_avsikt_tolka(text[],text)\nf zeus_avsikt_vilar_366(uuid)\nf zeus_selftest_avsikt_265()\nf zeus_selftest_avsikt_tolka_366()\n' \
  | diff - "$TMP/andrat" >"$TMP/diff" || { cat "$TMP/diff" >&2; fel 'fler eller färre objekt ändrades än 366:s åtta funktioner och 265:s självtest'; }
r=$(monster "$DB"); test "$r" = 1111111111 || fel "självtestet efter 366: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
r=$(monster_agare "$DB"); test "$r" = 1111111111 || fel "självtestet i ägarens session: $r"
test "$(rader "$DB")" = "$EFTER_RADER" || fel 'självtestet lämnade rader kvar'
# 265:s självtest (ersatt av 366 så att del 12 följer det nya beteendet): 13/13 i direkt SQL och i ägarens session.
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('public.zeus_selftest_avsikt_265()'::regprocedure))")" = "$EFTER_265" \
  || fel '265:s självtest har inte 366:s källa'
test "$($Q -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_avsikt_265()")" = 13/13 \
  || fel "265:s självtest i direkt SQL är rött efter 366: $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from zeus_selftest_avsikt_265() where not ok")"
$Q -d "$DB" -f "$DIR/avsikt_agare_265.sql" >"$TMP/a265" 2>&1 || { tail -5 "$TMP/a265" >&2; fel '265:s självtest i ägarens session är rött efter 366'; }
grep -q 'ägarens väg 265: 13/13' "$TMP/a265" || fel "265:s självtest i ägarens session: $(tail -2 "$TMP/a265")"
echo '366 OK: 366 två gånger: ägarens nio svar införda ordagrant (källa agaren, frågans id, raden i citatet), den väntande frågan inaktuell, ingen ny fråga; andra gången inget nytt; bara 366:s åtta funktioner och 265:s självtest ändrade'
echo '366 OK: självtestet 10/10 och 265:s självtest 13/13, båda i direkt SQL och i ägarens session'

# ---------------------------------------------------------------- 6. mutationer
# Varje mutation görs i en transaktion som rullas tillbaka: funktionens källa ändras (exakt en förekomst), självtestet körs
# i direkt SQL och i ägarens session, och de angivna delarna ska vara röda i minst en av dem.
MUT=0
mut() {
  # $1 namn, $2 funktion, $3 text som byts, $4 ny text, $5 delar som ska bli röda. Tom $2: $3 är SQL som körs som den är.
  MUT=$((MUT + 1))
  if [ -n "$2" ]; then
    andring=$(python3 - "$2" "$3" "$4" <<'PY'
import sys
fn, fore, efter = sys.argv[1:4]
def q(s): return "$m366$" + s + "$m366$"
print("do $x$ declare d text := pg_get_functiondef('public.%s'::regprocedure); n int; begin "
      "n := (length(d) - length(replace(d, %s, ''))) / length(%s); "
      "if n <> 1 then raise exception 'mutationen träffar %% ställen', n; end if; "
      "execute replace(d, %s, %s); end $x$;" % (fn, q(fore), q(fore), q(fore), q(efter)))
PY
)
  else
    andring=$3
  fi
  r=$($Q -At -d "$DB" 2>"$TMP/mut.err" <<SQL
begin;
$andring
select 'D ' || string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x;
grant execute on function $ST to authenticator;
set local session authorization authenticator;
create temp table a366 on commit drop as select row_number() over () n, ok from $ST;
reset session authorization;
select 'A ' || string_agg(case when ok then '1' else '0' end, '' order by n) from a366;
rollback;
SQL
) || { cat "$TMP/mut.err" >&2; fel "mutationen $1 gick inte att köra"; }
  d=$(printf '%s\n' "$r" | sed -n 's/^D //p'); a=$(printf '%s\n' "$r" | sed -n 's/^A //p')
  [ "${#d}" = 10 ] && [ "${#a}" = 10 ] || fel "mutationen $1: självtestet svarade inte ($r)"
  for del in $5; do
    [ "$(printf '%s' "$d" | cut -c"$del")" = 0 ] || [ "$(printf '%s' "$a" | cut -c"$del")" = 0 ] || fel "mutationen $1: del $del är inte röd (direkt $d, ägaren $a)"
  done
  echo "366 OK: mutationen $1 fångas (direkt $d, ägaren $a)"
}
T='zeus_avsikt_tolka(text[],text)'
I='zeus_avsikt_infor_366(uuid)'
O='zeus_avsikt_olast_366(uuid,text[])'
mut 'numret kräver kolon, likhetstecken eller parentes (som 265)' "$T" '[:=).–—-]+\s*(\S.*)$' '[:=)]\s*(\S.*)$' '2 3 4'
mut 'numret utan gräns på tre siffror' "$T" '^([0-9]{1,3})\s*[:=).' '^([0-9]+)\s*[:=).' '6'
mut 'blanksteg efter numret läses för en fritextfråga' "$T" 'continue when v_bart and v_antal = 0;' '' '6'
mut 'blanksteg efter numret läses fast svaret inte blev ett alternativ (4 A la carte)' "$T" "continue when v_bart and not v_traff and v !~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])';" '' '5'
mut 'en svartlista i stället för vitlistan (2. (kvartalet nästa år) läses)' "$T" "and v !~ '^[A-ZÅÄÖ]'" "and v ~ '^[0-9a-zåäö]'" '6'
mut 'vitlistan utan Å, Ä och Ö' "$T" "and v !~ '^[A-ZÅÄÖ]'" "and v !~ '^[A-Z]'" '6'
mut 'vitlistan borta (alla numrerade rader läses)' "$T" "continue when v_nr and not v_traff and v !~ '^[A-ZÅÄÖ]'" "continue when false and v_nr and not v_traff and v !~ '^[A-ZÅÄÖ]'" '6'
mut 'ja och nej läses på en fritextfråga (2. ja tack)' "$T" "and not (v_antal > 0 and v ~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])')" "and v !~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])'" '6'
mut 'bekräfta med fler ord läses (2. bekräfta senare)' "$T" "and v !~* '^bekräfta\s*[.!]?\$';" "and v !~* '^bekräfta';" '6'
mut 'bekräfta läses inte efter numret' "$T" "and v !~* '^bekräfta\s*[.!]?\$';" ';' '5'
mut 'å, ä och ö saknas i teckenklassen efter bokstäverna (3. a och där)' "$T" '+)(?![a-zåäöA-ZÅÄÖ0-9_-])' '+)(?![a-zA-Z0-9_-])' '6'
mut 'radslut från Windows tas inte bort ur raden' 'zeus_avsikt_rader_366(text)' "select btrim(x, E' \\t\\r') from" 'select btrim(x) from' '9'
mut 'hårda blanksteg blir inte vanliga' 'zeus_avsikt_rader_366(text)' "replace(coalesce(p_text, ''), chr(160), ' ')" "coalesce(p_text, '')" '2'
mut 'en bokstav utanför alternativen sparas som fritext (9. D)' "$T" 'elsif m is not null then' 'elsif false then' '5'
mut 'bokstäver utanför alternativen sparas som fritext (4. A och D)' "$T" 'else
          continue;  -- bokstäver som inte alla' 'else
          null;  -- bokstäver som inte alla' '5'
mut 'en bokstav följd av blanksteg och fler ord blir alternativet' "$T" '(?:[),.:]\s*|\s+[–—-]\s+|$)(.*)$' '(?:[),.:]\s*|\s+[–—-]\s+|\s+|$)(.*)$' '6'
mut 'flera bokstäver läses inte' "$T" 'if m is not null then
        -- Flera bokstäver' 'if false then
        -- Flera bokstäver' '4 5'
mut 'flera bokstäver utan kontroll mot frågans alternativ' "$T" 'if (select bool_and(ascii(x) - 96 <= v_antal) and count(distinct x) = count(*) from unnest(b) x) then' 'if true then' '5'
mut 'bindestreck efter den sista bokstaven godtas' "$T" '+)(?![a-zåäöA-ZÅÄÖ0-9_-])' '+)(?![a-zåäöA-ZÅÄÖ0-9_])' '6'
mut 'Ja med bokstav utan att alternativet börjar med Ja' "$T" "and n.alternativ[ascii(lower(m[3])) - 96] ~* ('^' || m[1] || '(?![a-zåäöA-ZÅÄÖ0-9_])')" '' '5'
mut 'Ja med bokstav och vilket ord som helst emellan' "$T" "and (m[2] is null or lower(n.nyckel) like lower(m[2]) || '%' or lower(n.etikett) like lower(m[2]) || '%')" '' '5'
mut 'Ja med bokstav läses inte' "$T" 'if m is not null and ascii(lower(m[3])) - 96 <= v_antal' 'if false and ascii(lower(m[3])) - 96 <= v_antal' '3 5'
mut 'ett oläst svar ger inget ärende' 'zeus_avsikt_svar()' 'v_arende := zeus_avsikt_olast_366(new.id, v_lasta);' 'v_arende := null;' '8'
mut 'ett delvis läst svar ger inget ärende (raden tappas tyst)' 'zeus_avsikt_svar()' 'v_arende := zeus_avsikt_olast_366(new.id, v_lasta);' 'if cardinality(v_sparade) = 0 then v_arende := zeus_avsikt_olast_366(new.id, v_lasta); end if;' '8'
mut 'svaret utan ägarens session' 'zeus_avsikt_svar()' 'if not zeus_agarens_session() then' 'if false then' '8'
mut 'frågan vilar inte medan ärendet är öppet' 'zeus_avsikt_fraga(uuid,text[])' 'if zeus_avsikt_vilar_366(p) then' 'if false then' '7'
mut 'ärendet räknas bara när det pågår' 'zeus_avsikt_vilar_366(uuid)' "a.status in ('oppen', 'pagar')" "a.status in ('pagar')" '7'
mut 'ett ärende som pågår räknas inte som öppet' 'zeus_avsikt_vilar_366(uuid)' "a.status in ('oppen', 'pagar')" "a.status in ('oppen')" '7'
mut 'ärendet hos zeus i stället för claude' "$O" "'ansvarig', 'claude'," "'ansvarig', 'zeus'," '7'
mut 'ett svar utan olästa rader ger ett ärende' "$O" 'if cardinality(v_olasta) = 0 then' 'if false then' '7 8'
mut 'ett andra oläst svar skriver över det första i ärendet' "$O" 'if a.id is not null then' 'if false then' '7'
mut 'samma olästa svar läggs till en gång till' "$O" "if exists (select 1 from jsonb_array_elements(a.underlag -> 'svar') s where s - 'tid' = v_svar) then" 'if false then' '7'
mut 'lästa rader står som olästa i ärendet' "$O" "where not (x = any(coalesce(p_lasta, '{}'))) order by o" 'order by o' '7'
mut 'en rad utan ägarens svar förs in' "$I" "or b.svar is distinct from 'ja' or b.besvarad_at is null" '' '10'
mut 'en annan bunt förs in' "$I" "b.bunt is distinct from 'agarens_avsikt' or " '' '10'
mut 'en fråga för ett annat projekt förs in' "$I" 'or b.project_id is distinct from fr.project_id' '' '10'
mut 'ett redan läst svar förs in' "$I" "or (coalesce(b.resultat, '') not like 'Inget svar kunde läsas%'" 'or (true' '10'
mut 'bekräfta förs in som ett värde' "$I" "continue when t.varde ~* '^\s*bekräfta';" '' '10'
mut 'den väntande frågan står kvar när resten ligger i ärendet' "$I" "where q.id = v_oppen and q.svar is null and q.status = 'vantar' and v_arende is not null;" "where false and q.id = v_oppen;" '10'
mut 'en känd nyckel skrivs över' "$I" 'continue when not (t.nyckel = any(v_okanda));' '' '9'
mut 'den väntande frågan får ingen förklaring' "$I" "where q.id = v_oppen and q.svar is null and q.status in ('vantar', 'inaktuell')" 'where false and q.id = v_oppen' '9'
mut 'ärendet löses inte när svaret är infört' "$I" 'if v_arende is not null then' 'if false then' '9'
mut 'ärendet löses fast rader är olästa' "$I" 'if not v_olost then' 'if true then' '10'
mut 'olästa rader i ett infört svar ger inget ärende' "$I" 'if v_olost and not zeus_avsikt_vilar_366(fr.project_id) then' 'if false then' '10'
mut 'service_role kör införandet' '' 'grant execute on function zeus_avsikt_infor_366(uuid) to service_role;' '' '1'
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel 'mutationerna lämnade något kvar'
echo "366 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- 7. nattpasset (322) med alla sviter, före och efter 366
# Två kopior, samtidigt: före-läget (innan 366) och efter-läget (366 installerad). Ingen svit som var grön före får vara
# röd efter. 364:s lärdom och granskningen av 366 (B1): en ny svit kan fälla en annan (zeus_selftest_elpris_bort läser
# alla funktioners källa), och det syns bara när alla sviter körs med migrationen installerad.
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
wait "$p1" || fel 'nattpasset före 366 gick inte att köra'
wait "$p2" || fel 'nattpasset efter 366 gick inte att köra'
NF=$(wc -l <"$TMP/natt.fore"); NE=$(wc -l <"$TMP/natt.efter")
[ "$NF" -ge 200 ] && [ "$NE" = "$((NF + 1))" ] || fel "nattpasset körde inte alla sviter (före $NF, efter $NE)"
grep -q '^zeus_selftest_avsikt_tolka_366|passed|10|10$' "$TMP/natt.efter" || fel "nattpasset: 366:s svit är inte med och grön: $(grep avsikt_tolka_366 "$TMP/natt.efter" || echo saknas)"
grep -q '^zeus_selftest_elpris_bort|passed|' "$TMP/natt.efter" || fel "nattpasset efter 366: $(grep elpris_bort "$TMP/natt.efter" || echo 'zeus_selftest_elpris_bort saknas')"
# Ingen omkörning och inget undantag: en svit som var grön före och är röd efter räknas som röd (granskningen av 366, L3).
# De två passen går samtidigt och i samma ordning, så en svit som beror på klockan möter samma klockslag i båda.
RODA=""
for s in $(sed -n 's/^\([a-z0-9_]*\)|passed|.*$/\1/p' "$TMP/natt.fore"); do
  grep -q "^$s|passed|" "$TMP/natt.efter" || RODA="$RODA $(grep "^$s|" "$TMP/natt.efter" || echo "$s|saknas")"
done
slang "${DB}_nf"; slang "${DB}_ne"
[ -z "$RODA" ] || fel "sviter som var gröna före 366 är röda efter:$RODA"
echo "366 OK: nattpasset med alla sviter före ($NF) och efter ($NE) 366: ingen svit som var grön före är röd efter, 366:s svit grön (10/10), zeus_selftest_elpris_bort grön"

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A366" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(kallor "$DB")" = "$FORE" || fel "återställningen gav inte 265:s källor: $(kallor "$DB")"
avtryck "$DB" | diff "$TMP/fore.avtryck" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets avtryck'; }
test "$(rader "$DB")" = "$EFTER_RADER" || fel 'återställningen ändrade rader (de införda avsikterna ska ligga kvar)'
avsikter "$DB" | diff "$TMP/vantat" - >/dev/null || fel 'de införda avsikterna ligger inte kvar efter återställningen'
$Q -1 -d "$DB" -f "$A366" >/dev/null 2>&1 || fel 'återställningen en andra gång'
avtryck "$DB" | diff "$TMP/fore.avtryck" - >/dev/null || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M366" >"$TMP/i3" 2>&1 || { cat "$TMP/i3" >&2; fel '366 efter återställningen'; }
grep -q 'NOTICE:  366: ägarens svar fördes inte in (inget_nytt)' "$TMP/i3" || fel "366 efter återställningen förde in något: $(cat "$TMP/i3")"
avtryck "$DB" | diff "$TMP/efter.avtryck" - >/dev/null || fel '366 efter återställningen gav inte efter-läget'
test "$(rader "$DB")" = "$EFTER_RADER" || fel '366 efter återställningen ändrade rader'
r=$(monster "$DB"); test "$r" = 1111111111 || fel "366 efter återställningen: $r"
echo '366 OK: återställningen ger 265:s funktioner (före-lägets avtryck), de införda avsikterna ligger kvar, en andra gång ändrar ingenting, 366 igen ger 10/10 utan att föra in något nytt'
echo 'prov 366: ok'
