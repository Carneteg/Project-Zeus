#!/bin/sh
# 335: kontrollprov för skriva i arbetsytan zeus (startvägen) och ingen ägarfråga om nyckel när en nyckel fungerar.
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas (mall, utan 335,
# med 279, 287 och 295 installerade).
# 1. Före 335: de berörda sviterna är gröna; definitionerna läses av.
# 2. Stopp innan något ändras (i en transaktion, som i drift): okänd källa i zeus_utredning_starta, i 284:s självtest och
#    i valet, och en ändrad ACL på zeus_utredning_starta.
# 3. 335: självtestet 18/18 och de berörda sviterna gröna; 335 en gång till ändrar ingenting.
# 4. Driftlikt läge (molnet på, nycklar med status fungerar i zeus, inga skriva-kvitton): sviterna gröna; 284:s
#    självtest före 335 är rött där (ett vanligt ärende går till Claude), vilket är skälet till att 335 ersätter det.
# 5. Mutationer gör självtestet rött: urvalet utan villkoret "nyckeln fungerar", hjälpfunktionen utan villkoret
#    "inte inblandad", startvägen utan dygnstaket, zeus_utredning_starta utan grenen 335, urvalet där en överhoppad rad
#    (status hoppad) räknas som trafik, urvalet utan 273:s omförsök som väntande (B1), urvalet där trafik i alla klasser
#    räknas, hjälpfunktionen utan kravet att startvägen är påslagen, zeus_utredning_starta utan tidsgränsen, utan
#    konto-vägen när ingen modell kan vänta (hinder), med klockan från första loggraden någonsin, och utan skyddet när
#    ägarfrågan inte kan läggas; hinderlistan med en modell som aldrig kan väljas (inga verktyg), kvot med känd tid som
#    inte väntar, "Nyckeln behöver inte bytas" också vid en nyckelbrist, och startvägen som inte tar bort köade orörda
#    kort när taket är 0.
# 6. Nattpasset (322), om det finns i kedjan: ett ordinarie pass i en kopia tar med 335:s svit, och den är grön.
# 7. Återställningen ger exakt före-läget (definitioner, ACL, ägare, search_path); en andra gång ändrar ingenting;
#    335 igen ger exakt efter-läget och 18/18.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '335 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_kontrollprov335_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M335="$REPO/supabase/migrations/335_kontrollprov_skriva.sql"
A335="$REPO/supabase/rollback/335_kontrollprov_skriva.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_natt" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "335 FEL: $1" >&2; exit 1; }
createdb --template="$BASE" -- "$DB"

SVITER='utredning_till_beslut_269:5 incidenter_261:16 larm_utreds_inte_284:6 underlagshinder_306:10 gamla_larm_309:6 kvitto_startvag_287:7 startvag_las_295:4 modellanslutning_273:12'
berorda() {
  # Skriver de sviter som inte har väntat antal gröna (tom rad = alla gröna).
  for s in $SVITER; do
    r=$($Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_${s%%:*}()" 2>/dev/null) || r=fel
    [ "$r" = "${s##*:}/${s##*:}" ] || printf '%s=%s ' "${s%%:*}" "$r"
  done
}
sjalvtest() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_kontrollprov_335()) x"; }
# Definition (md5 av pg_get_functiondef), ACL, ägare och search_path för de ersatta och de nya funktionerna, och
# inställningen.
avtryck() { $Q -At -d "$1" -c "select coalesce(string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|'
    || coalesce(p.proacl::text, '') || '|' || p.proowner::regrole::text || '|' || coalesce(array_to_string(p.proconfig, ','), ''), ' ' order by p.oid::regprocedure::text), '')
    || ' inst:' || (select count(*) from zeus_installningar where nyckel in ('kvitto.startvag_335_per_dygn', 'utredning.kontrollprov_timmar'))
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and (p.proname like '%\_335' or p.proname in ('zeus_utredning_starta', 'zeus_selftest_larm_utreds_inte_284'))"; }
stopp() {
  # $1 = ändring i en transaktion före 335, $2 = text som felet ska innehålla. Allt rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M335"; printf '\nrollback;\n'; } | psql -X -v ON_ERROR_STOP=1 -q -d "$DB" 2>&1); then
    fel "335 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "335 stoppade av annat skäl än '$2': $ut";; esac
}
funktion() {
  # Funktionsblocket i migrationen, från create till revoke.
  awk -v start="create or replace function public.$1(" -v slut="revoke all on function public.$1(" \
    'index($0, start) == 1 { p = 1 } p { print } p && index($0, slut) == 1 { exit }' "$M335"
}
mutant() {
  # $1 = SQL som ersätter en funktion (i en transaktion), $2 = förväntat självtest. Allt rullas tillbaka.
  printf '%s\n' "$1" > "$TMP/mutant.sql"
  r=$( { printf 'begin;\n'; cat "$TMP/mutant.sql"; printf "\nselect string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_kontrollprov_335()) x;\nrollback;\n"; } \
       | psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" | grep -E '^[01]{18}$')
  [ "$r" = "$2" ] || fel "mutanten gav $r, väntat $2: $(head -c 160 "$TMP/mutant.sql")"
}

# 1.
R=$(berorda "$DB"); [ -z "$R" ] || fel "berörda sviter röda före 335: $R"
FORE=$(avtryck "$DB")
case "$FORE" in *"zeus_utredning_starta(uuid,text)=e10e2b7752cbddf84d3b710592005303|{postgres=X/postgres,service_role=X/postgres}|postgres|search_path=public"*) ;;
  *) fel "zeus_utredning_starta är inte driftens före 335: $FORE";; esac
case "$FORE" in *"zeus_selftest_larm_utreds_inte_284()=1f218bf221dd035181d749c389d17556|"*" inst:0") ;; *) fel "före-läget: $FORE";; esac
echo "335 före: berörda sviter gröna (269 5/5, 261 16/16, 284 6/6, 306 10/10, 309 6/6, 287 7/7, 295 4/4, 273 12/12)"

# 2.
STARTA=$(sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_utredning_starta(/,/^end \$function\$;/p' "$A335")
stopp "$(printf '%s' "$STARTA" | sed 's/^  v_id uuid;$/  v_id uuid; -- ändrad/')" "zeus_utredning_starta har en okänd källtext"
ST284=$(sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_selftest_larm_utreds_inte_284(/,/^end \$function\$;/p' "$A335")
stopp "$(printf '%s' "$ST284" | sed 's/^  v_kalla text;$/  v_kalla text; -- ändrad/')" "zeus_selftest_larm_utreds_inte_284 har en okänd källtext"
stopp "create or replace function zeus_utredning_valj_modell(p_inblandade jsonb) returns jsonb language sql volatile security definer set search_path = public as \$f\$ select null::jsonb \$f\$;" \
  "zeus_utredning_valj_modell(jsonb) har en okänd källtext"
stopp "grant execute on function zeus_utredning_starta(uuid, text) to authenticated;" "fel ägare, search_path eller ACL"
[ "$(avtryck "$DB")" = "$FORE" ] || fel "ett stopp ändrade något"
echo "335 stopp: 4/4"

# 3.
$Q -d "$DB" -f "$M335" >/dev/null
EFTER=$(avtryck "$DB")
[ "$(sjalvtest "$DB")" = "111111111111111111" ] || fel "självtestet: $(sjalvtest "$DB")"
R=$(berorda "$DB"); [ -z "$R" ] || fel "berörda sviter röda efter 335: $R"
$Q -d "$DB" -f "$M335" >/dev/null
[ "$(avtryck "$DB")" = "$EFTER" ] && [ "$(sjalvtest "$DB")" = "111111111111111111" ] || fel "335 en gång till ändrade något"
echo "335: självtest 18/18, berörda sviter gröna; 335 igen utan ändring"

# 4. Driftlikt läge i en transaktion: molnet och återprovsbrytaren på, inget nödstopp (som i drift 2026-11-17), och
#    fungerande nycklar i zeus för skrivvägarnas leverantörer, satta för ett dygn sedan.
DRIFT="update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'vaxel.connection_recovery.v1');
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
select set_config('zeus.secret_fn', '1', true);
update zeus_workspaces set tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
  || array(select r.provider from zeus_routing r where r.klass = 'skriva')) x) where slug = 'zeus';
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
select gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), r.provider, 'driftlage 335', gen_random_uuid(), 'xxxx', 'fungerar',
       now() - interval '1 day'
  from (select distinct provider from zeus_routing where klass = 'skriva') r;
select set_config('zeus.secret_fn', '', true);"
d=$( { printf 'begin;\n%s\n' "$DRIFT"
       for s in $SVITER kontrollprov_335:18; do
         printf "select '%s:' || count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_%s();\n" "${s%%:*}" "${s%%:*}"
       done
       sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_selftest_larm_utreds_inte_284(/,/^end \$function\$;/p' "$A335"
       printf "select 'gamla284:' || string_agg(case when ok then '1' else '0' end, '') from zeus_selftest_larm_utreds_inte_284();\nrollback;\n"
     } | psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" | grep ':')
for s in $SVITER kontrollprov_335:18; do
  printf '%s\n' "$d" | grep -qx "${s%%:*}:${s##*:}/${s##*:}" || fel "driftlikt läge: ${s%%:*} är inte ${s##*:}/${s##*:}: $d"
done
printf '%s\n' "$d" | grep -qx 'gamla284:111011' || fel "284:s gamla självtest var inte rött i del 4 i driftlikt läge: $d"
echo "335 driftlikt läge: alla gröna; 284:s självtest före 335 är rött i del 4 (111011)"

# 5.
STARTA335=$(sed -n '/^CREATE OR REPLACE FUNCTION public.zeus_utredning_starta(/,/^end \$function\$;/p' "$M335")
mutant "$(funktion zeus_kvitto_startvag_kandidater_335 | sed "s/) k on k.status = 'fungerar'/) k on true/")" "111011101111111111"
mutant "$(funktion zeus_utredning_kontrollprov_behovs_335 | sed "s/= any(array(select jsonb_array_elements_text(coalesce(p_inblandade -> 'modeller', '\[\]'::jsonb))))/= any('{}'::text[])/")" "111111101111111111"
mutant "$(funktion zeus_kvitto_startvag_skriva_335 | sed '/^    exit when v_n >= v_tak;$/d')" "110111111111111111"
mutant "$STARTA" "011111010000000001"
mutant "$(funktion zeus_kvitto_startvag_kandidater_335 | sed "s/ and l.status <> 'hoppad'$//")" "101111111111111111"
mutant "$(funktion zeus_kvitto_startvag_kandidater_335 | sed "s/or r.reason = 'connection_unavailable' and c.status = 'unavailable'/or false and c.status = 'unavailable'/")" "111111111011111111"
mutant "$(funktion zeus_kvitto_startvag_kandidater_335 | sed "s/and (l.klass = 'skriva' and l.created_at/and (l.created_at/")" "101111111111111111"
mutant "$(funktion zeus_utredning_kontrollprov_behovs_335 | sed '/^     and coalesce((zeus_installning(/d; /^     and not coalesce((zeus_installning(/d')" "111111111101111111"
mutant "$(printf '%s' "$STARTA335" | sed 's/      if v_sedan is not null and v_sedan < now()/      if false and v_sedan < now()/')" "111111111110111111"
mutant "$(printf '%s' "$STARTA335" | sed 's/^      if jsonb_array_length(v_hinder) > 0 then$/      if false then/')" "111111111101001001"
mutant "$(printf '%s' "$STARTA335" | sed "s/from zeus_utredning u where u.arende_id = a.id), '-infinity'/from zeus_utredning u where false), '-infinity'/")" "111111111111110111"
mutant "$(printf '%s' "$STARTA335" | sed 's/^      exception when others then$/      exception when division_by_zero then/')" "111111111111111011"
mutant "$(funktion zeus_utredning_kontrollprov_hinder_335 | sed "/^       and r.reason in ('fresh_role_receipt_missing', 'connection_unavailable')$/d")" "111111111111111101"
mutant "$(funktion zeus_kvitto_startvag_kandidater_335 | sed "s/or r.reason = 'connection_unavailable' and c.status in ('unavailable', 'ready_to_probe') and c.reason = 'quota'/or false and c.reason = 'quota'/")" "111111111111101111"
mutant "$(printf '%s' "$STARTA335" | sed "s/case when v_nyckelbrist is null then ' Nyckeln behöver inte bytas.'/case when true then ' Nyckeln behöver inte bytas.'/")" "111111111111111101"
mutant "$(funktion zeus_kvitto_startvag_skriva_335 | sed "s/ or v_tak = 0 then$/ then/")" "111110111111111110"
echo "335 mutationer: 16/16"

# 6.
if [ "$($Q -At -d "$DB" -c "select to_regnamespace('zeus_natt') is not null")" = t ]; then
  createdb --template="$DB" -- "${DB}_natt"
  if [ "$($Q -At -d "${DB}_natt" -c "select coalesce(current_setting('cron.use_background_workers', true), '')")" != "off" ]; then
    $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  fi
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r join zeus_natt.pass p on p.id = r.pass_id
        where r.funktion = 'zeus_selftest_kontrollprov_335'")
  g=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_selftest_logg where funktion = 'zeus_selftest_kontrollprov_335' and ok = 18 and totalt = 18")
  [ "$n" = 1 ] && [ "$g" = 1 ] || fel "nattpasset: 335:s svit $n gånger i passet, $g gröna kvitton"
  [ "$(sjalvtest "${DB}_natt")" = "111111111111111111" ] || fel "nattpasset lämnade något kvar"
  echo "335 nattpass: sviten med i katalogen och grön (18/18)"
else
  echo "335 nattpass: 322 finns inte i kedjans databas; sviten hittas av zeus_natt.catalog() (zeus_selftest_%, inga argument)"
fi

# 7.
$Q -d "$DB" -f "$A335" >/dev/null
[ "$(avtryck "$DB")" = "$FORE" ] || fel "återställningen: $(avtryck "$DB")"
R=$(berorda "$DB"); [ -z "$R" ] || fel "berörda sviter röda efter återställningen: $R"
$Q -d "$DB" -f "$A335" >/dev/null
[ "$(avtryck "$DB")" = "$FORE" ] || fel "återställningen igen ändrade något"
$Q -d "$DB" -f "$M335" >/dev/null
[ "$(avtryck "$DB")" = "$EFTER" ] && [ "$(sjalvtest "$DB")" = "111111111111111111" ] || fel "335 efter återställningen"
echo "335 återställning: före-läget, igen utan ändring, 335 igen 18/18"
echo "prov 335: ok"
