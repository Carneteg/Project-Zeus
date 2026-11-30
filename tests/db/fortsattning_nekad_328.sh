#!/bin/sh
# 328: nästa omgång får alltid förra nekandet, också utan sparade avsnitt (Qodo M3 på #864). Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall, utan 319), $2 319:s migration (kedjan har 319 bara i kastbara kopior; drift har den).
# Kedjan: 319 som i drift; driftens två källor (md5(pg_get_functiondef) b5810381 och a27fc7c8) står före 328. Utan 319,
# med en okänd källa och med en ändrad ACL stoppar 328 innan något ändras. Samma fixtur före och efter 328 i samma
# transaktion: med sparade avsnitt (med och utan nekande) och utan både avsnitt och nekande är svaret och målet exakt
# 319:s; utan sparade avsnitt men med nekande ger 319 inget och 328 raden med felkoden och den fasta orsaken, utan
# manifest; sparade avsnitt som inte ryms (budget 300) och ett nekande ger med 319 inget och med 328 raden ensam, utan
# manifest (avsteget). 328 två gånger: självtestet 3/3, 319:s självtest 11/11 och inga nya röda bland de självtest i
# kedjan som enligt mätningen före 328 anropar begar eller fortsättningen. Mutationer:
# 319:s fortsättning eller 319:s begar tillsammans med 328 gör del 1 röd. Återställningen ger driftens två källor
# ordagrant och tar bort självtestet; en andra gång ändrar ingenting; en okänd källa stoppar den. 328 igen ger 3/3.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
M319=${2:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '328 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_nekad328_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M328="$REPO/supabase/migrations/328_fortsattning_nekad.sql"
A328="$REPO/supabase/rollback/328_fortsattning_nekad.sql"
F319=b581038185f971e8f2b1cefd0ab2e9cd
B319=a27fc7c8f39554426497a26d16b40de8
F328=5fccaf352d51fe2b5f1e362c65d161b8
B328=21ccfd5339357469f2c2943e44116151
S328=84f544d992aa650c8c3764b7e9337cfa
TMP=$(mktemp -d)
MATNING=''
cleanup() { if [ -n "$MATNING" ]; then kill "$MATNING" 2>/dev/null || true; fi
  dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; dropdb --if-exists --force -- "${DB}_m" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "328 FEL: $1" >&2; exit 1; }
[ -n "$M319" ] || fel '319 saknas'
createdb --template="$BASE" -- "${DB}_x"   # kedjan utan 319, för stoppet nedan
createdb --template="$BASE" -- "$DB"
$Q -d "$DB" -f "$M319" >/dev/null 2>&1 || fel '319 gick inte att köra i kopian'

# Läget: båda funktionernas md5(pg_get_functiondef) och ACL, och om självtestet finns.
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('zeus_projektanalys_fortsattning_319(uuid,integer,integer)'::regprocedure)) || ' '
  || md5(pg_get_functiondef('zeus_projektanalys_begar(uuid,text)'::regprocedure)) || ' '
  || (select string_agg(coalesce(p.proacl::text, '-') || ':' || pg_get_userbyid(p.proowner) || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || p.proconfig::text, ' ' order by p.proname)
        from pg_proc p where p.oid in ('zeus_projektanalys_fortsattning_319(uuid,integer,integer)'::regprocedure, 'zeus_projektanalys_begar(uuid,text)'::regprocedure)) || ' '
  || coalesce(md5(pg_get_functiondef(to_regprocedure('zeus_selftest_fortsattning_nekad_328()'))), 'inget')"; }
ATTR='{postgres=X/postgres}:postgres:true:v:{search_path=public} {postgres=X/postgres}:postgres:true:s:{search_path=public}'
# Självtesten som når de två funktionerna 328 ersätter (CI-tid, #870: tre körningar av alla självtest i kedjan tog för
# lång tid; hela kedjan prövas med 319 i 319:s block). Granskningen av 328, L4: urvalet är inte statiskt. Alla självtest
# i kedjan (nollställiga zeus_selftest_*, utom 328:s eget) körs en gång före 328 med track_functions = all, i en egen
# kopia medan steg 2 och 3 körs; de som faktiskt anropar någon av de två funktionerna (pg_stat_xact_user_functions,
# räknas också i återrullade deltransaktioner, alltså också via en trigger eller en delegat som självtestet inte själv
# nämner) körs igen efter 328 och efter återställningen. Ett självtest som inte anropar dem kan inte få ett annat utfall
# av 328. Mätningen kostar ungefär en körning av alla självtest (cirka 100 s på PG16 lokalt), delvis samtidigt med steg
# 2 och 3.
# Granskningen av 328, L5: katalogsviterna (till exempel zeus_selftest_rattigheter och
# zeus_selftest_search_path_konstanter) anropar inte begar eller fortsättningen och körs därför inte om här efter 328.
# De täcks med 328 installerad av det isolerade provet (scripts/isolerat_prov.py kör alla zeus_selftest_* före och
# efter migrationen) och av nattkörningen i drift (322:s pass, zeus_natt.command, som kör hela självtestkatalogen).
SVITER_SQL="select string_agg(p.proname, ' ' order by p.proname) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'public' and p.pronargs = 0 and p.proname like 'zeus\_selftest\_%'
     and p.proname <> 'zeus_selftest_fortsattning_nekad_328'"
# Kör $2 (självtest) i $1: utfallet (ok/antal eller fel) och hur många anrop av begar och fortsättningen det gjorde.
kor() {
  $Q -At -d "$1" -c "begin" -c "set local track_functions = 'all'" \
     -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" \
     -c "select 'anrop:' || coalesce(sum(calls), 0) from pg_stat_xact_user_functions
          where funcname in ('zeus_projektanalys_begar', 'zeus_projektanalys_fortsattning_319') and schemaname = 'public'" \
     -c "rollback" 2>/dev/null | grep -v -e '^BEGIN$' -e '^SET$' -e '^ROLLBACK$' | tr '\n' ' ' || true
}
rod() { case "$1" in */*\ anrop:*) r=${1%% *}; [ "${r%/*}" = "${r#*/}" ] && [ "$r" != 0/0 ] && return 1 ;; esac; return 0; }
# Röda bland $2 (lista) i $1.
roda() {
  for s in $2; do
    if rod "$(kor "$1" "$s")"; then printf '%s ' "$s"; fi
  done
}
st() { $Q -At -d "$1" -c "select string_agg(case when ok then 't' else 'f' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_fortsattning_nekad_328()) x"; }

# 1. Före-läget: driftens två källor och attribut, inget 328-självtest, och vilka självtest som redan är röda. Alla
# självtest mäts i kopian ${DB}_m (samma läge som $DB) medan steg 2 och 3 körs; utfallet läses före steg 4.
K0=$(kallor "$DB")
test "$K0" = "$F319 $B319 $ATTR inget" || fel "driftens källor saknas före 328: $K0"
test "$($Q -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rapport_uppfoljning_319()")" = 11/11 \
  || fel '319:s självtest är inte grönt före 328'
SVITER=$($Q -At -d "$DB" -c "$SVITER_SQL")
createdb --template="$DB" -- "${DB}_m"
( for s in $SVITER; do printf '%s %s\n' "$s" "$(kor "${DB}_m" "$s")"; done >"$TMP/matning"; echo klar >"$TMP/matning_klar" ) &
MATNING=$!
matning() {  # Väntar in mätningen (steg 1) och sätter R0 (röda), T (anropar) och RT (röda bland T).
  wait "$MATNING" || true
  test -f "$TMP/matning_klar" || fel 'mätningen av självtesten avbröts'
  dropdb -- "${DB}_m"
  R0=''; RT=''; T=''
  while read -r s u; do
    if rod "$u"; then R0="$R0$s "; fi
    case "$u" in *anrop:0\ *|*anrop:0) ;; *anrop:*) T="$T$s "; if rod "$u"; then RT="$RT$s "; fi ;; esac
  done <"$TMP/matning"
  test "$(wc -l <"$TMP/matning")" -eq "$(echo $SVITER | wc -w)" || fel 'mätningen gav inte en rad per självtest'
  for s in zeus_selftest_rapport_uppfoljning_319 zeus_selftest_rapport_loppande_318 zeus_selftest_baslinje_263; do
    case " $T " in *" $s "*) ;; *) fel "$s anropar inte begar eller fortsättningen enligt mätningen: ${T:-inga}" ;; esac
  done
  echo "328 OK: före-läget: driftens källor ($F319, $B319) och attribut; av alla $(echo $SVITER | wc -w) självtest anropar $(echo $T | wc -w) begar eller fortsättningen ($T); röda före 328: ${R0:-inga}"
}

# 2. Stopp innan något ändras: utan 319, med en okänd källa och med en ändrad ACL.
stopp() {  # $1 databas, $2 fil, $3 väntad text
  k=$($Q -At -d "$1" -c "select coalesce(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '-'), ' ' order by 1), '-')
                          from pg_proc p where proname in ('zeus_projektanalys_fortsattning_319', 'zeus_projektanalys_begar', 'zeus_selftest_fortsattning_nekad_328')")
  if $Q -d "$1" -f "$2" >"$TMP/stopp" 2>&1; then fel "$(basename "$2") stoppade inte ($3)"; fi
  grep -q "$3" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1)"
  test "$($Q -At -d "$1" -c "select coalesce(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '-'), ' ' order by 1), '-')
                          from pg_proc p where proname in ('zeus_projektanalys_fortsattning_319', 'zeus_projektanalys_begar', 'zeus_selftest_fortsattning_nekad_328')")" = "$k" \
    || fel "en källa ändrades före stoppet ($3)"
}
stopp "${DB}_x" "$M328" '328 kräver 318 och 319; ingenting ändrat'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_fortsattning_319(uuid,integer,integer)'::regprocedure), 'v_nekad text;', 'v_nekad text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$M328" 'okänd källa för public.zeus_projektanalys_fortsattning_319(uuid,integer,integer)'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "grant all on function zeus_projektanalys_begar(uuid,text) to service_role" >/dev/null
stopp "${DB}_x" "$M328" 'oväntad ägare, ACL, security eller search_path för public.zeus_projektanalys_begar(uuid,text)'
dropdb -- "${DB}_x"
echo '328 OK: utan 319, med en okänd källa och med en ändrad ACL stoppar 328 innan något ändras (3/3)'

# 3. Samma fixtur före och efter 328, i samma transaktion: A har ett nekande utan sparade avsnitt, B sparade avsnitt
# och ett nekande, C sparade avsnitt utan nekande, D varken eller. För varje: fortsättningen och nästa omgångs mål
# (utan uppdragets id) och manifest.
cat > "$TMP/fixtur.sql" <<'SQL'
create temp table prov328 (namn text primary key, p uuid);
do $f$
declare ws uuid; t uuid; x record;
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet');
  update zeus_installningar set varde = '1' where nyckel = 'exekverare.omforsok';
  update zeus_installningar set varde = to_jsonb('timeout|tillfällig|\m503\M'::text) where nyckel = 'exekverare.tillfalliga_fel';
  for x in select * from unnest(array['A', 'B', 'C', 'D']) n loop
    insert into board_projects (name, thesis, status) values ('Prov 328 ' || x.n, 'Prov för 328.', 'aktiv') returning id into t;
    insert into prov328 values (x.n, t);
  end loop;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) select p, 'svep' from prov328 on conflict (project_id) do nothing;
  insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) select p, false, 1, now() + interval '1 day' from prov328
    on conflict (project_id) do update set behovs = false, omgang = 1, retry_at = now() + interval '1 day';
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last)
  select p, 1, 'repo', 'README.md', repeat('a', 40), E'# Prov 328\nPiloten körs med tio testare i Göteborg.', true from prov328;
  perform set_config('zeus.forstaelse_fn', '', true);
  -- A: ett tomt {} nekas; inga avsnitt.
  t := zeus_projektanalys_begar((select p from prov328 where namn = 'A'), null);
  update agent_tasks set status = 'completed', result = E'```json\n{}\n```' where id = t;
  -- B och C: ett avbrutet försök sparar risker; B nekas sedan med ogiltig JSON.
  for x in select * from prov328 where namn in ('B', 'C') loop
    t := zeus_projektanalys_begar(x.p, null);
    update agent_tasks set status = 'running', started_at = now() where id = t;
    update agent_tasks set status = 'failed', error = 'Modellsvaret nådde max_tokens.',
           result = 'Kort. ```json {"rapport": {"risker": [{"text": "Inga kunder.", "kallor": [{"sokvag": "README.md", "citat": "Piloten körs med tio testare i Göteborg"}]}], "nul'
     where id = t;
  end loop;
  t := zeus_projektanalys_begar((select p from prov328 where namn = 'B'), null);
  update agent_tasks set status = 'completed', result = E'```json\n{"rapport": inte json}\n```' where id = t;
  perform set_config('request.jwt.claims', '', true);
end $f$;
SQL
cat > "$TMP/las.sql" <<'SQL'
do $l$
declare x record; t uuid; g text; mf text;
begin
  for x in select * from prov328 order by namn loop
    t := zeus_projektanalys_begar(x.p, null);
    -- Uppdragens och avsnittens id skiljer mellan körningarna (sekvenserna rullas inte tillbaka): de blir N.
    -- Avsnittens tid ("sparat YYYY-MM-DD HH24:MI UTC", 319) skiljer när de två körningarna hamnar på var sin sida om en
    -- minutgräns (CI-körningen 46273105033 på #1167): den blir T.
    g := regexp_replace(regexp_replace(replace((select goal from agent_tasks where id = t), x.p::text, 'P'), '#[0-9]+', '#N', 'g'),
                        'sparat [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC', 'sparat T UTC', 'g');
    mf := regexp_replace((select avsnitt from zeus_projektanalys_fortsattning where task_id = t)::text, '"id": [0-9]+', '"id": N', 'g');
    raise notice 'las:%:%:%:%:%', x.namn,
      md5(regexp_replace(regexp_replace(regexp_replace(coalesce(zeus_projektanalys_fortsattning_319(x.p, (zeus_promptmall('projekt_baseline')).version, 16000)::text, 'null'),
                                        '#[0-9]+', '#N', 'g'), '"id": [0-9]+', '"id": N', 'g'),
                         'sparat [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} UTC', 'sparat T UTC', 'g')),
      md5(g), coalesce(mf, 'inget'), coalesce(substring(g from 'Förra försöket nekades av databasen[^\n]*'), 'ingen rad');
    update agent_tasks set status = 'cancelled' where id = t;
  end loop;
end $l$;
SQL
# Avsteget (granskningen av 328, L1): B har sparade avsnitt och ett nekande, men bara cirka 300 tecken kvar åt blocket.
# Utdragen fylls med paddfiler så att begar räknar fram exakt 300 (taket 90 000 minus målet utan block); längden på
# målet bekräftar att budgeten blev 300. Avsnitten ryms då inte ens som referenser: 319 ger inget block, 328 bara raden
# om nekandet ({"text"}, inget manifest) och begar sparar inget manifest.
cat > "$TMP/avsteg.sql" <<'SQL'
do $a$
declare
  v_p uuid := (select x.p from prov328 x where x.namn = 'B');
  v_mall int := (zeus_promptmall('projekt_baseline')).version;
  v_tak int := 90000;  -- standarddjup (319)
  v_budget int := 300;
  r16 jsonb; r jsonb; t uuid; g text; e agent_events; v_vantad text;
  v_huvud int := length(E'\n=== REPO: pad01.md (dddddddddddd) ===\n\n');  -- avskiljare, rubrik och radslut per fil
  kvar int; m int;
begin
  r16 := zeus_projektanalys_fortsattning_319(v_p, v_mall, 16000);
  t := zeus_projektanalys_begar(v_p, null);
  g := (select goal from agent_tasks where id = t);
  update agent_tasks set status = 'cancelled' where id = t;
  kvar := v_tak - v_budget - (length(g) - coalesce(length(r16 ->> 'text'), 0));
  m := ceil(kvar::numeric / (12000 + v_huvud));
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last)
  select v_p, 1, 'repo', 'pad' || lpad(gs.k::text, 2, '0') || '.md', repeat('d', 40),
         repeat('x', (kvar - m * v_huvud) / m + case when gs.k = 1 then (kvar - m * v_huvud) % m else 0 end), true
    from generate_series(1, m) gs(k) order by gs.k;
  perform set_config('zeus.forstaelse_fn', '', true);
  t := zeus_projektanalys_begar(v_p, null);
  g := (select goal from agent_tasks where id = t);
  select ev.* into e from agent_events ev join agent_tasks x on x.id = ev.task_id
   where ev.event_type = 'projektanalys_nekad' and ev.data ? 'kod' and x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || v_p || ']%'
   order by ev.created_at desc, ev.id desc limit 1;
  v_vantad := E'\n\nFörra försöket nekades av databasen (felkod ' || (e.data ->> 'kod') || '): ' || left(e.data ->> 'orsak', 300)
              || E'\nInga sparade avsnitt står i det här uppdraget: skriv hela rapporten och rätta det som nekades.';
  r := zeus_projektanalys_fortsattning_319(v_p, v_mall, v_budget);
  raise notice 'avsteg:%:%:%:%:%:%:%',
    case when jsonb_typeof(r16 -> 'avsnitt') = 'array' and e.id is not null then 'avsnitt' else 'fixturfel' end,
    case when r is null then 'null' when r = jsonb_build_object('text', v_vantad) then 'rad' else 'annat' end,
    length(g) - (v_tak - v_budget),
    case when position(v_vantad in g) > 0 then 'rad' when position('Förra försöket' in g) > 0 or position('SPARADE AVSNITT' in g) > 0
         then 'annat' else 'ingen' end,
    case when exists (select 1 from zeus_projektanalys_fortsattning where task_id = t) then 'manifest' else 'inget' end,
    (select data ->> 'sparade_avsnitt' from agent_events where task_id = t and event_type = 'projektanalys_begard'),
    length(v_vantad);
  update agent_tasks set status = 'cancelled' where id = t;
end $a$;
SQL
u1=$({ echo 'begin;'; cat "$TMP/fixtur.sql" "$TMP/las.sql" "$TMP/avsteg.sql"; echo 'rollback;'; } | $Q -At -d "$DB" 2>&1) || true
# Samma fixtur med 328 installerad före läsningen, i samma transaktion (återställd efteråt).
u2=$({ echo 'begin;'; cat "$TMP/fixtur.sql" "$M328"; echo; cat "$TMP/las.sql" "$TMP/avsteg.sql"; echo 'rollback;'; } | $Q -At -d "$DB" 2>&1) || true
j=$(printf '%s\n' "$u1" | grep -o 'las:.*' || true)
j2=$(printf '%s\n' "$u2" | grep -o 'las:.*' || true)
test "$(printf '%s\n' "$j" | grep -c '^las:')" = 4 && test "$(printf '%s\n' "$j2" | grep -c '^las:')" = 4 \
  || fel "fixturen gav inte fyra rader: $(printf '%s\n' "$u1" "$u2" | grep -E 'ERROR|las:' | head -5)"
for n in B C D; do
  a=$(printf '%s\n' "$j" | grep "^las:$n:"); b=$(printf '%s\n' "$j2" | grep "^las:$n:")
  test "$a" = "$b" || fel "projekt $n fick ett annat svar med 328: $a / $b"
done
case "$(printf '%s\n' "$j" | grep '^las:B:')" in *':ingen rad') fel 'B fick ingen rad om nekandet med 319 (fixturen är fel byggd)' ;; *'"risker"'*) ;; *) fel 'B saknar manifestet' ;; esac
case "$(printf '%s\n' "$j" | grep '^las:C:')" in *'"risker"'*':ingen rad') ;; *) fel 'C fick en rad om nekande eller saknar manifestet' ;; esac
case "$(printf '%s\n' "$j" | grep '^las:D:')" in *':inget:ingen rad') ;; *) fel 'D fick ett manifest eller en rad' ;; esac
case "$(printf '%s\n' "$j" | grep '^las:A:')" in "las:A:$($Q -At -d "$DB" -c "select md5('null')"):"*':inget:ingen rad') ;; *) fel "A fick något med 319: $(printf '%s\n' "$j" | grep '^las:A:')" ;; esac
case "$(printf '%s\n' "$j2" | grep '^las:A:')" in *':inget:Förra försöket nekades av databasen (felkod '?????'): zeus_spärr: '*) ;; *) fel "A fick inte nekandet med 328: $(printf '%s\n' "$j2" | grep '^las:A:')" ;; esac
echo "328 OK: samma fixtur: B (avsnitt och nekande), C (avsnitt) och D (inget) exakt som 319; A (nekande utan avsnitt) får med 328 $(printf '%s\n' "$j2" | grep '^las:A:' | sed 's/.*:inget://')"
a1=$(printf '%s\n' "$u1" | grep -o 'avsteg:.*' || true)
a2=$(printf '%s\n' "$u2" | grep -o 'avsteg:.*' || true)
case "$a1" in 'avsteg:avsnitt:null:0:ingen:inget:0:'[0-9]*) ;; *) fel "avsteget med 319 (väntat inget block vid budget 300): ${a1:-$(printf '%s\n' "$u1" | grep ERROR | head -1)}" ;; esac
n=${a1##*:}
test "$n" -le 300 || fel "raden om nekandet är $n tecken, fler än budgeten 300 (fixturen är fel byggd)"
test "$a2" = "avsteg:avsnitt:rad:$n:rad:inget:0:$n" || fel "avsteget med 328 (väntat bara raden, inget manifest): ${a2:-$(printf '%s\n' "$u2" | grep ERROR | head -1)}"
echo "328 OK: avsteget: sparade avsnitt som inte ryms (budget 300) och ett nekande ger med 319 inget block och med 328 bara raden om nekandet ($n tecken, {\"text\"}); begar sparar inget manifest"

matning

# 4. 328 två gånger: källorna, självtestet 3/3, 319:s självtest 11/11, inga nya röda.
$Q -d "$DB" -f "$M328" >/dev/null
$Q -d "$DB" -f "$M328" >/dev/null
K1=$(kallor "$DB")
test "$K1" = "$F328 $B328 $ATTR $S328" || fel "fel källor efter 328: $K1"
test "$(st "$DB")" = ttt || fel "328:s självtest: $($Q -At -d "$DB" -c "select test || ': ' || detalj from zeus_selftest_fortsattning_nekad_328() where not ok")"
test "$($Q -At -d "$DB" -c "select proacl::text from pg_proc where oid = 'zeus_selftest_fortsattning_nekad_328()'::regprocedure")" = '{postgres=X/postgres}' \
  || fel '328:s självtest är öppet för en API-roll'
test "$($Q -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rapport_uppfoljning_319()")" = 11/11 \
  || fel "319:s självtest med 328: $($Q -At -d "$DB" -c "select test || ': ' || detalj from zeus_selftest_rapport_uppfoljning_319() where not ok")"
R1=$(roda "$DB" "$T")
test "$R1" = "$RT" || fel "röda efter 328: ${R1:-inga} (före: ${RT:-inga})"
echo "328 OK: 328 två gånger: källorna $F328 och $B328 med driftens attribut, självtestet 3/3 utan API-roll, 319:s självtest 11/11, inga nya röda bland de $(echo $T | wc -w) som anropar dem"

# 5. Mutationer: 319:s fortsättning eller 319:s begar tillsammans med 328 gör del 1 röd (del 2 och 3 gröna).
$Q -d "$DB" -c "create table prov328_def as select 'f' k, pg_get_functiondef('zeus_projektanalys_fortsattning_319(uuid,integer,integer)'::regprocedure) d
                union all select 'b', pg_get_functiondef('zeus_projektanalys_begar(uuid,text)'::regprocedure)" >/dev/null
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -f "$A328" >/dev/null
$Q -d "${DB}_x" -c "create table prov328_319 as select 'f' k, pg_get_functiondef('zeus_projektanalys_fortsattning_319(uuid,integer,integer)'::regprocedure) d
                    union all select 'b', pg_get_functiondef('zeus_projektanalys_begar(uuid,text)'::regprocedure)" >/dev/null
$Q -d "${DB}_x" -f "$M328" >/dev/null
for k in f b; do
  m=$($Q -At -d "${DB}_x" -c "begin" -c "do \$m\$ begin execute (select d from prov328_319 where k = '$k'); end \$m\$" -c "select string_agg(case when ok then 't' else 'f' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_fortsattning_nekad_328()) x" -c "rollback" 2>/dev/null)
  test "$m" = ftt || fel "mutationen $k (319:s källa) fångades inte av del 1 ($m)"
done
dropdb -- "${DB}_x"
echo "328 OK: mutationer: 319:s fortsättning och 319:s begar med 328 gör del 1 röd (2/2)"

# 6. Återställningen: en okänd källa stoppar; sedan driftens två källor ordagrant och självtestet bort; en andra gång
# ändrar ingenting.
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_begar(uuid,text)'::regprocedure), 'v_fort jsonb;', 'v_fort jsonb; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A328" 'okänd källa för public.zeus_projektanalys_begar(uuid,text)'
dropdb -- "${DB}_x"
$Q -d "$DB" -f "$A328" >/dev/null
test "$(kallor "$DB")" = "$K0" || fel "återställningen gav inte driftens källor: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rapport_uppfoljning_319()")" = 11/11 || fel '319:s självtest efter återställningen'
R2=$(roda "$DB" "$T")
test "$R2" = "$RT" || fel "röda efter återställningen: ${R2:-inga} (före: ${RT:-inga})"
$Q -d "$DB" -f "$A328" >/dev/null
test "$(kallor "$DB")" = "$K0" || fel 'en andra återställning ändrade källorna'
echo "328 OK: återställningen ger driftens källor ($F319, $B319) med attributen och tar bort självtestet; en andra gång ingenting; en okänd källa stoppar den"

# 7. 328 igen efter återställningen.
$Q -d "$DB" -f "$M328" >/dev/null
test "$(kallor "$DB")" = "$K1" || fel '328 efter återställningen gav andra källor'
test "$(st "$DB")" = ttt || fel '328:s självtest efter ominstallationen'
echo '328 OK: 328 efter återställningen ger samma källor, självtestet 3/3'
echo 'antal 7'
