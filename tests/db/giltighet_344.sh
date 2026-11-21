#!/bin/sh
# 344: registret zeus_fraga_giltighet med text i stället för regprocedure. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall, utan 341 och 344). $2-$5 (frivilliga) 299, 319, 320 och 322, som för tests/db/halsa_341.sh:
# när mallen saknar zeus_natt läggs de fyra på en egen kopia först.
# 1. 341 och sedan 344: självtesterna 5/5 och 15/15, kolumnerna text, inga reg*-kolumner i appens scheman (före 344
#    två: advisors unsupported_reg_types), bara kontrolltriggerns funktion och zeus_fraga_stada ändrade, och två nya
#    funktioner (upplösningen och självtestet). 344 två gånger ger samma avtryck.
# 2. Svepet efter 344: Cockpits fråga för en mergad PR blir inaktuell som i 341 (driftens #888).
# 3. Torrkörningens mönster: 344 och självtestet två gånger i en transaktion som rullas tillbaka (5/5 och 5/5).
# 4. Mutationer: varje försvagad variant (utan efterkontrollen) fångas av självtestet eller av kolumnkontrollen.
# 4b. Källkontrollen: en handändrad kontrolltrigger, städning eller upplösning (före eller efter 344), eller kolumner
#    som redan är text med 341:s funktioner, stoppar 344 med "okänd källa" utan att något ändras. Varje variant utan
#    källkontrollen eller utan en av dess delar fångas: den installeras i något av fallen.
# 5. Nattpasset (322, om det finns): sviten är med och grön.
# 6. Återställningen ger exakt 341:s läge (md5 av funktionsdefinitionerna och kolumntyperna), en andra gång ändrar
#    ingenting, och 344 igen ger efter-läget.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '344 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_giltighet344_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M341="$REPO/supabase/migrations/341_halsa_utan_modell.sql"
M344="$REPO/supabase/migrations/344_giltighet_text.sql"
A344="$REPO/supabase/rollback/344_giltighet_text.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR "${DB}_bas"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "344 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Alla funktioner i public (md5 av definitionen och rättigheterna), registrets kolumntyper och rader, och tabellernas
# rättigheter.
avtryck() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid))
      || '|' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text)
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'), '')
  || coalesce((select string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod) || ':' || a.attnotnull, ',' order by a.attnum)
    from pg_attribute a where a.attrelid = 'zeus_fraga_giltighet'::regclass and a.attnum > 0 and not a.attisdropped), '')
  || coalesce((select string_agg(producent || '=' || ordning || '=' || funktion::text || '=' || coalesce(efter::text, '-') || '=' || aktiv, ',' order by producent)
    from zeus_fraga_giltighet), '')
  || coalesce((select string_agg(c.relname || ':' || c.relkind::text || ':' || coalesce(c.relacl::text, ''), ',' order by c.relname)
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')), ''))"; }
# Funktionerna som 344 ersätter, och kolumntyperna: md5 per rad.
delar() { $Q -At -d "$1" -c "select p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.proname in ('zeus_fraga_stada', 'zeus_fraga_giltighet_kontroll_341',
      'zeus_fraga_giltighet_upplos_344', 'zeus_selftest_giltighet_text_344', 'zeus_selftest_halsa_341')
  union all select 'kolumner ' || string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' order by a.attnum)
    from pg_attribute a where a.attrelid = 'zeus_fraga_giltighet'::regclass and a.attname in ('funktion', 'efter') and not a.attisdropped
  order by 1"; }
# Kolumner av de typer som Supabase-lintern unsupported_reg_types varnar för, i appens scheman.
regkolumner() { $Q -At -d "$1" -c "select count(*) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
  where a.attnum > 0 and not a.attisdropped and c.relkind in ('r', 'p', 'm')
    and n.nspname not in ('pg_catalog', 'information_schema') and n.nspname !~ '^pg_toast'
    and a.atttypid in ('regcollation'::regtype, 'regconfig'::regtype, 'regdictionary'::regtype, 'regnamespace'::regtype,
                       'regoper'::regtype, 'regoperator'::regtype, 'regproc'::regtype, 'regprocedure'::regtype)"; }
st344() { $Q -At -d "$1" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_giltighet_text_344()" 2>/dev/null || echo fel; }
st341() { $Q -At -d "$1" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_halsa_341()" 2>/dev/null || echo fel; }

for f in "$M341" "$M344" "$A344"; do [ -f "$f" ] || fel "saknas: $f"; done
if [ "$($Q -At -d "$BASE" -c "select to_regnamespace('zeus_natt') is null")" = t ]; then
  [ "$#" -ge 5 ] || fel "mallen saknar 322 (zeus_natt); ange 299, 319, 320 och 322"
  kopia "$BASE" "${DB}_bas"
  for f in "$2" "$3" "$4" "$5"; do
    mig "${DB}_bas" "$f" || fel "$(basename "$f") på mallen: $(tail -3 "$TMP/mig.err")"
  done
  BASE="${DB}_bas"
  echo "344: mallen saknade 322; 299, 319, 320 och 322 lagda på en kopia"
fi
[ "$($Q -At -d "$BASE" -c "select to_regclass('zeus_fraga_giltighet') is null")" = t ] || fel "mallen har redan 341"
# 344 utan 341 stoppar innan något ändras.
kopia "$BASE" "${DB}_utan"
if mig "${DB}_utan" "$M344"; then fel "344 installerades utan 341"; fi
grep -q '344 kräver 341' "$TMP/mig.err" || fel "344 utan 341 föll av annat skäl: $(tail -1 "$TMP/mig.err")"
slang "${DB}_utan"

# ---------------------------------------------------------------- 1. 341 och sedan 344
kopia "$BASE" "$DB"
mig "$DB" "$M341" || fel "341: $(tail -3 "$TMP/mig.err")"
[ "$(st341 "$DB")" = "15/15" ] || fel "341:s självtest före 344: $(st341 "$DB")"
fore=$(avtryck "$DB"); fore_delar=$(delar "$DB")
[ "$(regkolumner "$DB")" = 2 ] || fel "före 344 väntas två reg*-kolumner, fanns $(regkolumner "$DB")"
echo "344: 341:s läge"; printf '%s\n' "$fore_delar" | sed 's/^/  före: /'
mig "$DB" "$M344" || fel "344: $(tail -3 "$TMP/mig.err")"
efter=$(avtryck "$DB"); efter_delar=$(delar "$DB")
printf '%s\n' "$efter_delar" | sed 's/^/  efter: /'
[ "$(st344 "$DB")" = "5/5" ] || fel "självtestet efter 344: $(st344 "$DB")"
[ "$(st341 "$DB")" = "15/15" ] || fel "341:s självtest efter 344: $(st341 "$DB")"
[ "$(regkolumner "$DB")" = 0 ] || fel "efter 344 finns $(regkolumner "$DB") reg*-kolumner"
[ "$(printf '%s\n' "$efter_delar" | grep -c '^kolumner funktion:text,efter:text$')" = 1 ] || fel "kolumnerna är inte text"
# Bara kontrolltriggerns funktion och städningen ändras; upplösningen och självtestet är nya; inget annat rörs.
mig "$DB" "$M344" || fel "344 en andra gång: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$efter" ] || fel "en andra körning av 344 ändrade avtrycket"
[ "$(st344 "$DB")" = "5/5" ] || fel "självtestet efter 344 två gånger"
kopia "$BASE" "${DB}_j"
mig "${DB}_j" "$M341" || fel "341 på jämförelsekopian"
ej=$($Q -At -d "${DB}_j" -c "select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, ''), ',' order by 1)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
   and p.proname not in ('zeus_fraga_stada', 'zeus_fraga_giltighet_kontroll_341')")
slang "${DB}_j"
ed=$($Q -At -d "$DB" -c "select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, ''), ',' order by 1)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
   and p.proname not in ('zeus_fraga_stada', 'zeus_fraga_giltighet_kontroll_341', 'zeus_fraga_giltighet_upplos_344', 'zeus_selftest_giltighet_text_344')")
[ "$ej" = "$ed" ] || fel "344 ändrade en annan funktion än kontrolltriggerns och städningen"
[ "$($Q -At -d "$DB" -c "select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('zeus_fraga_giltighet_upplos_344', 'zeus_selftest_giltighet_text_344')
   and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute'))")" = 0 ] \
  || fel "en ny funktion kan köras av en API-roll"
[ "$($Q -At -d "$DB" -c "select has_function_privilege('service_role', 'zeus_fraga_stada(integer)', 'execute') and not has_function_privilege('authenticated', 'zeus_fraga_stada(integer)', 'execute')
   and not has_table_privilege('service_role', 'zeus_fraga_giltighet', 'select')")" = t ] || fel "rättigheterna ändrades"
echo "344: installerad två gånger med samma avtryck, självtesten 5/5 och 15/15, kolumnerna text, inga reg*-kolumner (före: 2), bara städningen och triggern ändrade"

# ---------------------------------------------------------------- 2. svepet efter 344 (driftens #888)
kopia "$DB" "${DB}_r"
r=$($Q -At -d "${DB}_r" <<'SQL'
select set_config('request.jwt.claims', '', false) \g /dev/null
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
values ('ovrigt', 'Skyddad merge: #888 335', 'Exakt kodversion: 3edc332caad2c8880e779b1cb95125350aae2815', 'Ditt ja sparas för denna head.',
        'Ingen merge beställs.', 'cockpit_atgard', 'vantar', 'cockpit272:888:3edc332caad2c8880e779b1cb95125350aae2815', 888, 'mandat');
select zeus_arende_uppdatera(zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:888',
  'rubrik', 'Merge #888: 335', 'pr_nummer', 888, 'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
  'merge_sha', '3201005fc6d4ccf027a28b9ea018abb53e9013b3', 'merge_ci', 'gron', 'head_sha', '45bd550ea6303d3a96bd601a7083d512a0e49c9b',
  'kontrollerad_at', '2026-11-19T22:41:59.595310+00:00'))), 'lost', 'Merge verifierad.') \g /dev/null
select zeus_halsa_kor(now()) \g /dev/null
select status || ' ' || resultat from zeus_agarbeslut where pr_nummer = 888;
select count(*) from agent_events where event_type = 'halsa_fel' and data ->> 'del' in ('stadning', 'efter');
SQL
) || fel "svepet efter 344 föll"
slang "${DB}_r"
case "$(printf '%s\n' "$r" | head -1)" in "inaktuell Inaktuell (341, cockpit272): PR #888 är mergad (merge-commit 3201005f"*) ;; *) fel "svepet: $r";; esac
[ "$(printf '%s\n' "$r" | tail -1)" = 0 ] || fel "svepet loggade fel i producenterna: $r"
echo "344: svepet gör Cockpits fråga för #888 inaktuell som i 341, utan fel i producenterna"

# ---------------------------------------------------------------- 3. torrkörningens mönster
kopia "$BASE" "${DB}_torr"
mig "${DB}_torr" "$M341" || fel "341 på torrkörningens kopia"
t=$( { echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M344";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_giltighet_text_344();";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_giltighet_text_344();";
       echo 'rollback;'; } | $Q -At -d "${DB}_torr" -f - 2>&1 | grep '^torr:' | tr '\n' ' ')
[ "$t" = "torr:5/5 torr:5/5 " ] || fel "torrkörningens mönster: självtestet två gånger i samma transaktion gav $t"
[ "$(delar "${DB}_torr")" = "$fore_delar" ] || fel "torrkörningen lämnade spår"
slang "${DB}_torr"
echo "344: torrkörningens mönster (344 och självtestet två gånger i en transaktion som rullas tillbaka) ger 5/5 och 5/5, och inget står kvar"

# ---------------------------------------------------------------- 4. mutationer
cat > "$TMP/mut.py" <<'PY'
import sys
src, dst, namn = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src, encoding="utf-8").read()
s = s[:s.index("-- ================================================================ efterkontroll")]
s = s[:s.index("-- ================================================================ registrets rader")] + s[s.index("-- ================================================================ självtestet"):]
M = {
 "utan_validering": ("  f := zeus_fraga_giltighet_upplos_344(new.funktion);\n  if f is null then", "  return new;\n  f := zeus_fraga_giltighet_upplos_344(new.funktion);\n  if f is null then"),
 "utan_efterkontroll_i_triggern": ("  if new.efter is not null then\n    f := zeus_fraga_giltighet_upplos_344(new.efter);", "  if false then\n    f := zeus_fraga_giltighet_upplos_344(new.efter);"),
 "utan_signatur": ("  if f is null or not exists (select 1 from pg_proc p where p.oid = f::oid\n", "  if f is null or not exists (select 1 from pg_proc p where p.oid = f::oid or true\n"),
 "svepet_utan_upplosning": ("        f := zeus_fraga_giltighet_upplos_344(g.funktion);", "        f := to_regprocedure(g.funktion);"),
 "utan_normalform": ("  new.funktion := f::text;\n", ""),
 "kvar_regprocedure": ("  alter column funktion type text using funktion::regprocedure::text,\n  alter column efter type text using efter::regprocedure::text;",
                       "  alter column ordning type int;"),
 "efter_kvar_regprocedure": ("  alter column funktion type text using funktion::regprocedure::text,\n  alter column efter type text using efter::regprocedure::text;",
                             "  alter column funktion type text using funktion::regprocedure::text;"),
}
gammal, ny = M[namn]
assert s.count(gammal) == 1, (namn, s.count(gammal))
s = s.replace(gammal, ny)
open(dst, "w", encoding="utf-8").write(s)
PY
MUTATIONER="utan_validering utan_efterkontroll_i_triggern utan_signatur svepet_utan_upplosning utan_normalform kvar_regprocedure efter_kvar_regprocedure"
fangade=0; alla=0
for m in $MUTATIONER; do
  alla=$((alla + 1))
  python3 "$TMP/mut.py" "$M344" "$TMP/mut.sql" "$m" || fel "mutationen $m kunde inte göras"
  kopia "$BASE" "${DB}_m"
  mig "${DB}_m" "$M341" || fel "341 för mutationen $m"
  if ! mig "${DB}_m" "$TMP/mut.sql"; then
    slang "${DB}_m"; fel "mutationen $m ska gå att installera: $(tail -1 "$TMP/mig.err")"
  fi
  st=$(st344 "${DB}_m"); rk=$(regkolumner "${DB}_m")
  slang "${DB}_m"
  if [ "$st" != "5/5" ] || [ "$rk" != 0 ]; then
    fangade=$((fangade + 1)); echo "mutation $m: fångas (självtestet $st, reg*-kolumner $rk)"
  else
    echo "mutation $m: FÅNGAS INTE (självtestet $st, reg*-kolumner $rk)"
  fi
done
echo "344: mutationer $fangade/$alla"
[ "$fangade" = "$alla" ] || fel "alla mutationer fångades inte"

# ---------------------------------------------------------------- 4b. källkontrollen
# Fallen: en kopia av mallen med 341 (eller 341 och 344) och en handändring. Varje fall ska stoppa på okänd källa
# utan att något ändras.
fall() {
  case "$1" in
    trigger341) echo "341|select pg_get_functiondef('zeus_fraga_giltighet_kontroll_341()'::regprocedure)|return new;|return new; -- handändrad" ;;
    stada341) echo "341|select pg_get_functiondef('zeus_fraga_stada(integer)'::regprocedure)|v_max int :=|v_max int := /* handändrad */" ;;
    stada344) echo "344|select pg_get_functiondef('zeus_fraga_stada(integer)'::regprocedure)|v_max int :=|v_max int := /* handändrad */" ;;
    trigger344) echo "344|select pg_get_functiondef('zeus_fraga_giltighet_kontroll_341()'::regprocedure)|return new;|return new; -- handändrad" ;;
    upplos344) echo "344|select pg_get_functiondef('zeus_fraga_giltighet_upplos_344(text)'::regprocedure)|return f;|return f; -- handändrad" ;;
    text341) echo "341|alter table zeus_fraga_giltighet alter column funktion type text using funktion::text, alter column efter type text using efter::text||" ;;
  esac
}
FALL="trigger341 stada341 stada344 trigger344 upplos344 text341"
kopia "$BASE" "${DB}_k341"
mig "${DB}_k341" "$M341" || fel "341 för källkontrollen"
kopia "${DB}_k341" "${DB}_k344"
mig "${DB}_k344" "$M344" || fel "344 för källkontrollen"
# Gör handändringen i fallet $1 på databasen $2.
handandra() {
  f=$(fall "$1"); f=${f#*|}; sats=${f%%|*}; f=${f#*|}; gammal=${f%%|*}; ny=${f#*|}
  if [ -z "$gammal" ]; then
    $Q -d "$2" -c "$sats" >/dev/null
  else
    $Q -At -d "$2" -c "$sats" > "$TMP/def.sql" || return 1
    python3 - "$TMP/def.sql" "$gammal" "$ny" <<'PY' || return 1
import sys
p, gammal, ny = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
assert s.count(gammal) == 1, (gammal, s.count(gammal))
open(p, "w", encoding="utf-8").write(s.replace(gammal, ny) + ";\n")
PY
    $Q -d "$2" -f "$TMP/def.sql" >/dev/null
  fi
}
# $1 fall, $2 migrationen: "stopp" om den stoppar på okänd källa utan att något ändras, annars vad som hände.
kalla_prov() {
  case "$(fall "$1")" in 341*) mall="${DB}_k341";; *) mall="${DB}_k344";; esac
  kopia "$mall" "${DB}_kf"
  if ! handandra "$1" "${DB}_kf"; then slang "${DB}_kf"; echo "handändringen $1 gick inte"; return; fi
  a=$(avtryck "${DB}_kf"); da=$(delar "${DB}_kf")
  if mig "${DB}_kf" "$2"; then
    slang "${DB}_kf"; echo "installerades"; return
  fi
  if ! grep -q 'zeus_spärr: 344: okänd källa' "$TMP/mig.err"; then
    slang "${DB}_kf"; echo "föll av annat skäl: $(tail -1 "$TMP/mig.err")"; return
  fi
  b=$(avtryck "${DB}_kf"); db=$(delar "${DB}_kf"); slang "${DB}_kf"
  if [ "$a" = "$b" ] && [ "$da" = "$db" ]; then echo stopp; else echo "stoppade men ändrade avtrycket"; fi
}
for c in $FALL; do
  u=$(kalla_prov "$c" "$M344")
  [ "$u" = stopp ] || fel "källkontrollen, fallet $c: $u"
done
echo "344: källkontrollen stoppar på okänd källa utan ändring i alla fall ($FALL)"
cat > "$TMP/kmut.py" <<'PY'
import sys
src, dst, namn = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src, encoding="utf-8").read()
blocket = s[s.index("-- ================================================================ källkontroll"):s.index("end $kalla344$;\n") + len("end $kalla344$;\n")]
K = {
 "utan_kallkontroll": (blocket, ""),
 "kallkontroll_utan_stada": ("k = 'da8dc7a09f10830470aa6969fb18bcae' and s = 'cc9ed2e3251b12b12058861f5b5953d9'", "k = 'da8dc7a09f10830470aa6969fb18bcae'"),
 "kallkontroll_utan_trigger": ("k = 'da8dc7a09f10830470aa6969fb18bcae' and s = 'cc9ed2e3251b12b12058861f5b5953d9'", "s = 'cc9ed2e3251b12b12058861f5b5953d9'"),
 "kallkontroll_utan_typer": ("\n           and typer = 'efter:regprocedure,funktion:regprocedure')", ")"),
 "kallkontroll_utan_egen_stada": ("k = 'd71187f705bf961f4a7060a57273e268' and s = 'fa233d5073d59558788b97729f469d6f'", "k = 'd71187f705bf961f4a7060a57273e268'"),
 "kallkontroll_utan_egen_trigger": ("k = 'd71187f705bf961f4a7060a57273e268' and s = 'fa233d5073d59558788b97729f469d6f'", "s = 'fa233d5073d59558788b97729f469d6f'"),
 "kallkontroll_utan_upplosning": ("if to_regprocedure('public.zeus_fraga_giltighet_upplos_344(text)') is not null", "if false"),
}
gammal, ny = K[namn]
assert gammal and s.count(gammal) == 1, (namn, s.count(gammal))
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
KMUTATIONER="utan_kallkontroll kallkontroll_utan_stada kallkontroll_utan_trigger kallkontroll_utan_typer kallkontroll_utan_egen_stada kallkontroll_utan_egen_trigger kallkontroll_utan_upplosning"
kf=0; ka=0
for m in $KMUTATIONER; do
  ka=$((ka + 1))
  python3 "$TMP/kmut.py" "$M344" "$TMP/kmut.sql" "$m" || fel "källmutationen $m kunde inte göras"
  # Utan handändring ska varianten gå att installera på 341:s läge (en kopia), annars prövar den ingenting.
  kopia "${DB}_k341" "${DB}_kn"
  if ! mig "${DB}_kn" "$TMP/kmut.sql"; then slang "${DB}_kn"; fel "källmutationen $m ska gå att installera: $(tail -1 "$TMP/mig.err")"; fi
  slang "${DB}_kn"
  vad=""
  for c in $FALL; do
    u=$(kalla_prov "$c" "$TMP/kmut.sql")
    [ "$u" = stopp ] || vad="$vad $c: $u;"
  done
  if [ -n "$vad" ]; then kf=$((kf + 1)); echo "källmutation $m: fångas ($vad)"; else echo "källmutation $m: FÅNGAS INTE"; fi
done
slang "${DB}_k341"; slang "${DB}_k344"
echo "344: källmutationer $kf/$ka"
[ "$kf" = "$ka" ] || fel "alla källmutationer fångades inte"

# ---------------------------------------------------------------- 5. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where (r.funktion = 'zeus_selftest_giltighet_text_344' and r.ok = 5 and r.totalt = 5
        or r.funktion = 'zeus_selftest_halsa_341' and r.ok = 15 and r.totalt = 15) and r.status = 'passed'")
  slang "${DB}_natt"
  [ "$n" = 2 ] || fel "nattpasset: 344:s och 341:s sviter är inte med och gröna ($n)"
  echo "344: nattpasset har 344:s svit (5/5) och 341:s (15/15) med och gröna"
fi

# ---------------------------------------------------------------- 6. återställningen
mig "$DB" "$A344" || fel "återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(delar "$DB")" = "$fore_delar" ] || fel "återställningen gav inte 341:s funktioner och kolumntyper: $(delar "$DB")"
[ "$(avtryck "$DB")" = "$fore" ] || fel "återställningen gav inte 341:s läge"
[ "$(regkolumner "$DB")" = 2 ] || fel "återställningen: reg*-kolumnerna"
[ "$(st341 "$DB")" = "15/15" ] || fel "341:s självtest efter återställningen: $(st341 "$DB")"
mig "$DB" "$A344" || fel "återställningen en andra gång"
[ "$(avtryck "$DB")" = "$fore" ] || fel "en andra återställning ändrade läget"
mig "$DB" "$M344" || fel "344 efter återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$efter" ] || fel "344 efter återställningen gav inte efter-läget"
[ "$(st344 "$DB")" = "5/5" ] || fel "självtestet efter återställningen och 344 igen"
echo "344: återställningen ger exakt 341:s läge (md5 av funktionerna och kolumntyperna), en andra gång ingen ändring, 344 igen ger efter-läget och 5/5"
echo "prov 344: ok"
