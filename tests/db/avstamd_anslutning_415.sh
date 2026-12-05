#!/bin/sh
# 415: en avstämd modellanslutning går vidare till kontrollprov (eget pg_cron-jobb efter pulsen). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger
# en egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 415, med 382, 384, 385, 386, 388,
# 395, 399, 400, 401, 403, 404 och 405 sist som i drift, och därefter 408, 409 och 410; 383, 391, 392, 393 och 411 är
# inte i drift och ingår inte).
# 1. 415 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet, i en transaktion som rullas tillbaka (raderna läggs in med triggrarna av, svepet körs med dem på): driftens fall
#    (osäkert anrop 0,18 kr under tröskeln, kort i reconcile med orsaken temporary) stäms av och kortet blir
#    unavailable med nästa prov enligt 273:s takt i samma svep; credits (kortets eller ägarens), ett kvarvarande osäkert
#    anrop, ett pågående kontrollprov, en bytt nyckel och ett kort utan tid i takten lämnas i reconcile; ett andra svep
#    och nödstopp rör inget; en webbroll stoppas.
# 3. Inga självtester som var gröna före 415 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 415 igen ger 5/5.
# 5. Mutationsprov: basen utan 415 fäller beteendet: kortet står kvar i reconcile, som i drift 2026-12-05.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '415 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_an415_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M415="$REPO/supabase/migrations/415_avstamd_anslutning_provas.sql"
A415="$REPO/supabase/rollback/415_avstamd_anslutning_provas.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "${DB}_mut" >/dev/null 2>&1 || true
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "415 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_vaxel_log) || ':' || (select count(*) from zeus_arende)"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_avstamd_anslutning_415' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
# Beteendet: skriver "415 OK: ..." per prov; allt rullas tillbaka.
beteende() {
  PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" >"$2" 2>&1 <<'SQL'
begin;
set local session_replication_role = replica;
update zeus_installningar set varde = '5' where nyckel = 'projektpuls.avst_agartroskel_sek';
do $p$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  g uuid := gen_random_uuid();
  k uuid := gen_random_uuid();
  c record;
  v jsonb;
  a uuid;
  n int;
begin
  insert into zeus_secrets (id, grupp_id, workspace_id, kind, label, vault_secret_id, last4, nyckel_satt_den)
  values (k, g, ws, 'xiaomi_mimo', 'prov 415', gen_random_uuid(), 'x415', now() - interval '1 day');
  -- Driftens fall: osäkert anrop under tröskeln, kortet i reconcile (temporary) och bundet till den gällande nyckeln.
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, created_at)
  values (ws, 'skriva', 'xiaomi_mimo', 'm415-drift', 'osaker', 0.1806, 'HTTP 500', now() - interval '2 hours')
  returning id into a;
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, last_anrop_id, secret_id,
                                       secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-drift', 'skriva', 'reconcile', 'temporary', a, k, g, now() - interval '1 day');
  -- Credits (kortets eller ägarens): rörs inte.
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, secret_id, secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-credits', 'skriva', 'reconcile', 'credits', k, g, now() - interval '1 day');
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, owner_reason, secret_id,
                                       secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-agarkredit', 'skriva', 'reconcile', 'temporary', 'credits', k, g, now() - interval '1 day');
  -- Ett osäkert anrop över tröskeln står kvar: rörs inte.
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, created_at)
  values (ws, 'skriva', 'xiaomi_mimo', 'm415-osaker', 'osaker', 9, now() - interval '2 hours');
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, secret_id, secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-osaker', 'skriva', 'reconcile', 'temporary', k, g, now() - interval '1 day');
  -- Ett pågående kontrollprov: rörs inte.
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, secret_id, secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-prov', 'skriva', 'reconcile', 'temporary', k, g, now() - interval '1 day') returning id into a;
  insert into zeus_modellanslutning_prov (connection_id, status, automatic, connection_version)
  values (a, 'claimed', true, 1);
  -- Bytt nyckel (kortet bundet till en äldre nyckel): rörs inte, nyckeln binds bara av ägaren.
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, secret_id, secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-nyckel', 'skriva', 'reconcile', 'temporary', gen_random_uuid(), g, now() - interval '9 days');
  -- Ingen tid i 273:s takt (unknown, och temporary efter tre försök): står kvar hos ägaren.
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, secret_id, secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-okand', 'skriva', 'reconcile', 'unknown', k, g, now() - interval '1 day');
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, temporary_attempts, secret_id,
                                       secret_group, secret_set_at)
  values (ws, 'xiaomi_mimo', 'm415-tre', 'skriva', 'reconcile', 'temporary', 3, k, g, now() - interval '1 day');

  -- Svepet körs med triggrarna på, som i drift (Växelns avstämning bygger på dem).
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_tekniska_kort_403();
  -- 415:s cron-jobb (minut 17) efter pulsen (minut 13). Utan 415 (mutationsprovet) finns ingen funktion att köra.
  n := 0;
  if to_regprocedure('public.zeus_avstamda_anslutningar_415()') is not null then
    execute 'select public.zeus_avstamda_anslutningar_415()' into n;
  end if;
  select * into c from zeus_modellanslutningar where model = 'm415-drift';
  if c.status <> 'unavailable' then
    raise exception '415 prov 1: driftens kort står som % efter svepet (%)', c.status, v;
  end if;
  if c.next_probe_at is null or c.next_probe_at < now() + interval '4 minutes' or c.next_probe_at > now() + interval '6 minutes'
     or c.manual_probe or c.secret_id <> k or c.version <> 2 then
    raise exception '415 prov 1: övergången följer inte 273:s automatiska takt (%)', row_to_json(c);
  end if;
  if (select status from zeus_vaxel_log where model = 'm415-drift') = 'osaker' then
    raise exception '415 prov 1: anropet stämdes inte av';
  end if;
  if n <> 1 or (v ->> 'avstamda')::int < 1 then
    raise exception '415 prov 1: pulsen avstämde % och 415 flyttade %', v, n;
  end if;
  if not exists (select 1 from agent_events where event_type = 'anslutning_avstamd_415' and data ->> 'model' = 'm415-drift') then
    raise exception '415 prov 1: övergången loggades inte';
  end if;
  raise notice '415 OK: avstämt i pulsen och kortet går till kontrollprov i samma svep';
  if exists (select 1 from zeus_modellanslutningar where model in ('m415-credits', 'm415-agarkredit', 'm415-osaker',
               'm415-prov', 'm415-nyckel', 'm415-okand', 'm415-tre') and (status <> 'reconcile' or version <> 1)) then
    raise exception '415 prov 2: ett kort som ska stå kvar flyttades';
  end if;
  -- Ett andra varv rör inget mer (driftens kort är inte längre i reconcile).
  if zeus_avstamda_anslutningar_415() <> 0 or (select version from zeus_modellanslutningar where model = 'm415-drift') <> 2 then
    raise exception '415 prov 2: ett andra varv flyttade igen';
  end if;
  -- Vid nödstopp gör 415 ingenting.
  update zeus_modellanslutningar set status = 'reconcile', version = 1 where model = 'm415-drift';
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_avstamda_anslutningar_415() <> 0 or (select status from zeus_modellanslutningar where model = 'm415-drift') <> 'reconcile' then
    raise exception '415 prov 2: 415 flyttade ett kort vid nödstopp';
  end if;
  raise notice '415 OK: credits, ägarens credits, osäkert anrop, pågående prov, bytt nyckel och kort utan tid i takten står kvar; ett andra varv och nödstopp rör inget';
  perform set_config('request.jwt.claims', '{"role": "authenticated"}', true);
  begin
    perform zeus_avstamda_anslutningar_415();
    raise exception '415 prov 3: en webbroll körde funktionen';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: avstämda anslutningar flyttas bara av pg_cron (415)%' then raise; end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  raise notice '415 OK: bara pg_cron kör';
end $p$;
rollback;
SQL
}
# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 415): print(f or '-')") >"$TMP/ordning"
for n in 279 382 384 385 386 388 395 399 400 401 403 404 405 408 409 410; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/41[0-9]_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
         410_projektledare_fore_plan; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "415: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
$Q -d postgres -c "create database \"${DB}_mut\" template \"$DB\" strategy file_copy"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M415" '415 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_avstamd_anslutning_415)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_avstamd_anslutning_415()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M415" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '415: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '415 OK: installerad, självtestet 5/5 utan rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -c '415 OK:' "$TMP/prov")" = 3 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 3/3'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '415 OK: beteendet 3/3'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 415 och är $r efter"
done
echo "415 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A415" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A415" 'en andra återställning gick inte'
inst "$DB" "$M415" '415 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_avstamd_anslutning_415); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '415 OK: återställningen ger före-lägets schema, kan köras igen, och 415 igen ger 5/5'

# ---------------------------------------------------------------- 5. mutationsprov
# Utan 415 (kopian av basen före installationen) stäms anropet av i pulsen men kortet står kvar i reconcile.
if beteende "${DB}_mut" "$TMP/mutprov"; then fel 'basen utan 415 fälldes inte av beteendet'; fi
grep -q '415 prov 1: driftens kort står som reconcile' "$TMP/mutprov" || { cat "$TMP/mutprov" >&2; fel 'basen utan 415 föll av fel orsak'; }
echo '415 OK: utan 415 fälls beteendet: kortet står kvar i reconcile efter pulsen'
