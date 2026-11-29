#!/bin/sh
# 373: granskarprov i återprovskedjan (zeus_modell_godkannande fylls av ett klarat granskarprov, kandidatgrinden för
# granska kräver provets aktuella version och pris, zeus_granskarprov_bestall köar ett prov). Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning före 373).
# 1. Basen har 273:s källor för zeus_modellanslutning_slutfor och zeus_modellanslutning_kandidat (md5 i en PG16-kedja).
#    Driftens form läggs i basen före allt annat: i arbetsytan zeus har klassa-modellen hos granskarens leverantör (den
#    modell som 368:s del 6 valde som m2; i drift openai/gpt-6-luna) en anslutning med tre prov. Där stoppade 368 med 7/9.
# 2. Stopp innan något ändras: okänd källa för var och en av de två, ändrad ACL och en främmande funktion med ett av
#    373:s namn.
# 3. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 9/9 två gånger, ingenting kvar.
# 4. 373 två gånger: bara 373:s fem funktioner ändras; självtestet 9/9 i direkt SQL. Med 368:s gamla del 6 (urvalet av
#    m2 utan rättningen) ger självtestet exakt 7/9 i driftens form (del 6 och 9 röda), som driftens torrkörning av 368.
# 5. Ägarens väg (session_user authenticator, rollen authenticated, ägarens claims): beställningen går igenom för en
#    granskarmodell och nekas för en modell utan routing; samma beställning igen ändrar inget. En inloggad som inte är
#    ägaren nekas. Allt rullas tillbaka.
# 6. Mutationer: varje borttagen del av rättningen fångas av självtestet.
# 7. Nattpasset (322) med ALLA sviter, i en kopia före 373 och en efter (samtidigt): ingen svit som var grön före 373 är
#    röd efter, och 373:s svit är med och grön.
# 8. Återställningen ger 273:s funktioner (före-lägets avtryck), en andra gång ändrar ingenting och 373 igen ger 9/9.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '373 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_gp373_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M373="$REPO/supabase/migrations/373_granskarprov.sql"
A373="$REPO/supabase/rollback/373_granskarprov.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "373 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_granskarprov_368()'
FORE='918de89c4bc3ea5635dc53da4cb6249f 7709f06b2742c69a8803afca9792adbc'
EFTER='a6e715dcecf86d8e011b9e34770890cb 31099423ff07119f5320d3477c9a141e'
AGARE='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
ANNAN='{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}'
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)'::regprocedure)) || ' '
  || md5(pg_get_functiondef('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure))"; }
# Alla funktioner och vyer i public (källa, ägare och rättigheter).
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v') t"; }
rader() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(g::text, chr(10) order by g.klass, g.provider, g.model) from zeus_modell_godkannande g), '')
    || coalesce((select string_agg(c::text, chr(10) order by c.id) from zeus_modellanslutningar c), '')
    || coalesce((select string_agg(p::text, chr(10) order by p.id) from zeus_modellanslutning_prov p), ''))"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
# 370–372 var ännu inte i drift vid installationen av 373.
for f in ip.bas_ordning('.', 370): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/273_modellanslutning_aterprov.sql$' "$TMP/ordning" || fel 'basen saknar 273'
grep -q '^supabase/migrations/367_stoppad_omplanering.sql$' "$TMP/ordning" || fel 'basen saknar 367'
! grep -q 'granskarprov\|/37[0-9]_' "$TMP/ordning" || fel 'basen har migrationer som inte föregick 373'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE" || fel "källorna före 373 är inte 273:s: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null")" = t || fel 'det nya självtestet finns redan'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_modell_godkannande")" = 0 || fel 'godkännandetabellen är inte tom i basen'
# Driftens form: klassa-modellen hos granskarens leverantör har en anslutning med prov i arbetsytan zeus (granskaren och
# modellen väljs som i självtestet och i 368:s del 6). 368:s fixtur tog inte bort en sådan rad, och inserten krockade.
DRIFTFORM=$($Q -At -d "$DB" 2>"$TMP/form.err" <<'SQL'
do $f$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  gl text; gm text; m2 text; c uuid;
begin
  select q.provider, q.model into gl, gm from zeus_routing q
    join zeus_providers pr on pr.id = q.provider and pr.aktiv
    join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
      and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
    join zeus_workspaces w on w.id = ws and w.status = 'aktiv' and w.vaxel_pa and q.provider = any (w.tillatna_leverantorer)
   where q.klass = 'granska' and q.provider = any (zeus_vaxel_implementerade())
     and zeus_modellanslutning_familj(q.provider) <> 'anthropic'
   order by q.ordning, q.provider, q.model limit 1;
  select q.model into m2 from zeus_routing q join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
   where q.klass = 'klassa' and q.provider = gl order by q.ordning limit 1;
  if gl is null or m2 is null then raise exception 'ingen klassa-modell hos granskarens leverantör (%)', gl; end if;
  insert into zeus_modellanslutningar (workspace_id, provider, model, klass, status, reason, last_success_at)
  values (ws, gl, m2, 'klassa', 'available', 'unknown', now() - interval '1 day') returning id into c;
  insert into zeus_modellanslutning_prov (connection_id, status, automatic, claimed_at, lease_until, finished_at, capability_ok,
                                          connection_version)
  select c, 'success', true, now() - make_interval(days => i), now() - make_interval(days => i) + interval '5 minutes',
         now() - make_interval(days => i) + interval '1 minute', true, 1
    from generate_series(1, 3) i;
  perform set_config('zeus.driftform', gl || '/' || gm || ' och ' || gl || '/' || m2, false);
end $f$;
select current_setting('zeus.driftform');
SQL
) || { cat "$TMP/form.err" >&2; fel 'driftens form gick inte att lägga i basen'; }
test "$($Q -At -d "$DB" -c "select count(*) from zeus_modellanslutningar c join zeus_modellanslutning_prov p on p.connection_id = c.id
  where c.workspace_id = (select id from zeus_workspaces where slug = 'zeus') and c.klass = 'klassa'")" = 3 || fel 'driftens form saknas i basen'
FORE_AVTRYCK=$(avtryck "$DB")
printf '%s\n' "$FORE_AVTRYCK" >"$TMP/fore.avtryck"
FORE_RADER=$(rader "$DB")
echo "373 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med 273:s källor, en tom godkännandetabell och driftens form ($DRIFTFORM: klassa-modellen har en anslutning med 3 prov)"

# ---------------------------------------------------------------- 2. stopp innan något ändras
stopp() {
  # $1 ändring före 373, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M373"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "373 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "373 stoppade av annat skäl än '$2': $ut" ;; esac
}
annan() { printf "do \$x\$ begin execute replace(pg_get_functiondef('public.%s'::regprocedure), 'end \$function\$', '-- ändrad\nend \$function\$'); end \$x\$;" "$1"; }
for f in 'zeus_modellanslutning_slutfor(uuid,uuid,boolean)' 'zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'; do
  stopp "$(annan "$f")" "zeus_spärr: 373: okänd källa för public.$f"
done
stopp "grant execute on function zeus_modellanslutning_kandidat(uuid,text,text,text,uuid) to authenticated;" \
  'zeus_spärr: 373: oväntad ägare, ACL, security eller search_path för public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'
stopp "create function zeus_granskarprov_bestall(text, text) returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  'zeus_spärr: 373: public.zeus_granskarprov_bestall(text,text) finns redan med en annan källa'
stopp "alter table zeus_modell_godkannande rename column promptversion to pv;" \
  'zeus_spärr: 373: zeus_modell_godkannande (038) eller zeus_vaxel_log.prompt_version (036) har inte väntad form'
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'något ändrades trots stoppen'
echo '373 OK: stopp vid okänd källa (slutfor, kandidatgrinden), ändrad ACL, en främmande zeus_granskarprov_bestall och ändrad godkännandetabell, innan något ändras'

# ---------------------------------------------------------------- 3. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M373"
       printf "\nselect ' ' || count(*) filter (where ok) || '/' || count(*) from %s;\n" "$ST"
       printf "select ' ' || count(*) filter (where ok) || '/' || count(*) from %s;\nrollback;\n" "$ST"; } \
     | $Q -At -d "$DB" 2>"$TMP/torr.err" | tr -d '\n') || { cat "$TMP/torr.err" >&2; fel 'torrkörningen gick inte'; }
test "$t" = " 9/9 9/9" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'torrkörningen lämnade något kvar'
test "$(rader "$DB")" = "$FORE_RADER" || fel 'torrkörningen lämnade rader kvar'
echo '373 OK: torrkörningens mönster ger 9/9 två gånger och lämnar ingenting kvar'

# ---------------------------------------------------------------- 4. 373 två gånger
kopia "$DB" "${DB}_nf"
$Q -1 -d "$DB" -f "$M373" >/dev/null 2>"$TMP/i1" || { cat "$TMP/i1" >&2; fel '373 gick inte att installera'; }
test "$(kallor "$DB")" = "$EFTER" || fel "källorna efter 373: $(kallor "$DB")"
EFTER_AVTRYCK=$(avtryck "$DB")
printf '%s\n' "$EFTER_AVTRYCK" >"$TMP/efter.avtryck"
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | sed -n 's/^[<>] f \([a-z0-9_]*\)(.*$/\1/p' | sort -u >"$TMP/andrade"
printf '%s\n' zeus_granskarprov_bestall zeus_granskarprov_version zeus_modellanslutning_kandidat zeus_modellanslutning_slutfor \
  zeus_selftest_granskarprov_368 | diff - "$TMP/andrade" >/dev/null || fel "373 ändrade andra funktioner: $(tr '\n' ' ' <"$TMP/andrade")"
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | grep -q '^[<>] v ' && fel '373 ändrade en vy'
test "$(rader "$DB")" = "$FORE_RADER" || fel '373 ändrade rader vid installationen'
$Q -1 -d "$DB" -f "$M373" >/dev/null 2>"$TMP/i2" || { cat "$TMP/i2" >&2; fel '373 en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel '373 en andra gång ändrade något'
r=$(monster "$DB"); test "$r" = 111111111 || fel "självtestet efter 373: $r ($($Q -At -d "$DB" -c "select string_agg(detalj, '; ') from $ST where not ok"))"
echo '373 OK: 373 två gånger: bara 373:s fem funktioner ändras, inga rader, självtestet 9/9'
# 368:s gamla del 6: urvalet av m2 utan rättningen (båda villkoren bort). I driftens form ska självtestet då ge exakt 7/9
# med del 6 och 9 röda, som driftens torrkörning av 368; det visar att formen ovan är den som stoppade 368.
GAMMAL6=$(python3 - <<'PY'
v1 = ("\n         and not exists (select 1 from zeus_modellanslutningar x join zeus_modellanslutning_prov y on y.connection_id = x.id"
      "\n                          where x.workspace_id = ws and x.provider = gl and x.model = q.model)\n       ")
v2 = ("\n           and not exists (select 1 from zeus_modellanslutningar x join zeus_modellanslutning_prov y on y.connection_id = x.id"
      "\n                            where x.workspace_id = ws and x.provider = gl and x.model = q.model)\n         ")
def q(s): return "$g368$" + s + "$g368$"
steg = "".join("if position(%s in d) = 0 then raise exception 'villkoret saknas'; end if; d := replace(d, %s, ' '); "
               % (q(v), q(v)) for v in (v1, v2))
print("do $x$ declare d text := pg_get_functiondef('public.zeus_selftest_granskarprov_368()'::regprocedure); begin "
      + steg + "execute d; end $x$;")
PY
)
r=$($Q -At -d "$DB" 2>"$TMP/g6.err" <<SQL
begin;
$GAMMAL6
select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x;
select string_agg(detalj, '; ') from $ST where not ok;
rollback;
SQL
) || { cat "$TMP/g6.err" >&2; fel "368:s gamla del 6 gick inte att köra"; }
printf '%s\n' "$r" | head -1 | grep -qx 111110110 || fel "368:s gamla del 6 i driftens form gav inte 7/9 med del 6 och 9 röda: $r"
printf '%s\n' "$r" | grep -q 'duplicate key value violates unique constraint' || fel "368:s gamla del 6 föll av annat skäl än den unika nyckeln: $r"
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel '368:s gamla del 6 lämnade något kvar'
echo '373 OK: med 368:s gamla del 6 ger självtestet 7/9 i driftens form (del 6 den unika nyckeln, del 9 som följd); med 373:s 9/9'

# ---------------------------------------------------------------- 5. ägarens väg
agare() { # $1 claims, $2 SQL; i ägarens session (som PostgREST), rullas tillbaka
  $Q -At -d "$DB" 2>"$TMP/agare.err" <<SQL
begin;
set local session authorization authenticator;
set local role authenticated;
select set_config('request.jwt.claims', '$1', true);
$2
rollback;
SQL
}
# Arbetsytan zeus behöver en aktiv nyckel hos leverantören (som zeus_testhjalp_projekt_nycklar, rullas tillbaka).
NYCKEL="select set_config('zeus.secret_fn', '1', true); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
  select gen_random_uuid(), id, 'openai', 'prov 373', gen_random_uuid(), 'xxxx', 'fungerar' from zeus_workspaces where slug = 'zeus';
  insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['modellanslutning_aterprov'])
  on conflict (name) do update set enabled = true, capabilities = array['modellanslutning_aterprov'];"
r=$($Q -At -d "$DB" 2>&1 <<SQL
begin;
$NYCKEL
set local session authorization authenticator;
set local role authenticated;
select set_config('request.jwt.claims', '$AGARE', true);
select 'A ' || (zeus_granskarprov_bestall('openai', 'gpt-6.1-sol') ->> 'reason');
select 'B ' || (zeus_granskarprov_bestall('openai', 'gpt-6.1-sol') ->> 'reason');
select 'C ' || (zeus_granskarprov_bestall('openai', 'finns-inte') ->> 'reason');
reset role;
reset session authorization;
select 'D ' || status || ' ' || klass || ' ' || manual_probe from zeus_modellanslutningar where provider = 'openai' and model = 'gpt-6.1-sol';
rollback;
SQL
) || fel "ägarens väg gick inte: $r"
printf '%s\n' "$r" | grep -q '^A ny$' || fel "ägarens beställning: $r"
printf '%s\n' "$r" | grep -q '^B redan_bestalld$' || fel "ägarens andra beställning: $r"
printf '%s\n' "$r" | grep -q '^C saknar_routing$' || fel "ägarens beställning utan routing: $r"
printf '%s\n' "$r" | grep -q '^D ready_to_probe granska true$' || fel "anslutningen efter ägarens beställning: $r"
if agare "$ANNAN" "select zeus_granskarprov_bestall('openai', 'gpt-6.1-sol');" >/dev/null; then fel 'en inloggad som inte är ägaren fick beställa'; fi
grep -q 'zeus_spärr' "$TMP/agare.err" || fel "en inloggad som inte är ägaren nekades av annat skäl: $(cat "$TMP/agare.err")"
if agare '{"role":"anon"}' "set local role anon; select zeus_granskarprov_bestall('openai', 'gpt-6.1-sol');" >/dev/null; then fel 'anon fick beställa'; fi
grep -q 'permission denied' "$TMP/agare.err" || fel "anon nekades av annat skäl: $(cat "$TMP/agare.err")"
test "$(rader "$DB")" = "$FORE_RADER" || fel 'ägarens väg lämnade rader kvar'
echo '373 OK: ägarens väg (session_user authenticator): beställning ny, igen redan_bestalld, utan routing saknar_routing; en annan inloggad och anon nekas'

# ---------------------------------------------------------------- 6. mutationer
MUT=0
mut() {
  # $1 namn, $2 funktion, $3 text som byts, $4 ny text. Självtestet ska bli rött.
  MUT=$((MUT + 1))
  andring=$(python3 - "$2" "$3" "$4" <<'PY'
import sys
fn, fore, efter = sys.argv[1:4]
def q(s): return "$m373$" + s + "$m373$"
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
  [ "$r" != 111111111 ] || fel "mutationen '$1' fångas inte"
}
S='zeus_modellanslutning_slutfor(uuid,uuid,boolean)'
K='zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'
B='zeus_granskarprov_bestall(text,text)'
mut 'inget godkännande skrivs' "$S" 'if granskarprov and good then' 'if false then'
mut 'godkännandet skrivs för alla klasser' "$S" "granskarprov:=c.klass='granska' and l.prompt_version is not distinct from 'granskarprov-v1';" "granskarprov:=l.prompt_version is not distinct from 'granskarprov-v1';"
mut 'nonce-ekot räknas som granskarprov' "$S" "granskarprov:=c.klass='granska' and l.prompt_version is not distinct from 'granskarprov-v1';" "granskarprov:=c.klass='granska';"
mut 'ett underkänt granskarprov stänger anslutningen' "$S" 'if granskarprov then good:=coalesce(transport_ok,false) and not coalesce(uncertain,false);end if;' ''
mut 'godkänt oavsett utfall' "$S" "values('granska',c.provider,c.model,p_capability_ok is true," "values('granska',c.provider,c.model,true,"
mut 'räkningen börjar inte om' "$S" 'then g.totalt+1 else 1 end' 'then g.totalt+1 else g.totalt+1 end'
mut 'grinden prövar inte versionen' "$K" "and (p_klass<>'granska' or g.promptversion is null or g.promptversion=zeus_granskarprov_version(g.provider,g.model))" ''
mut 'grinden godtar inte en rad utan version' "$K" "or g.promptversion is null or" 'or'
mut 'grinden prövar inte familjen' "$K" 'and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider)' ''
mut 'beställningen kräver ingen routing' "$B" "or not exists (select 1 from zeus_routing where klass = 'granska' and provider = p_provider and model = p_model)" ''
mut 'beställningen är inte idempotent' "$B" "if c.status = 'ready_to_probe' and c.manual_probe and c.klass = 'granska' and c.secret_id = k.id then" 'if false then'
mut 'beställningen under ett pågående prov' "$B" "if c.status = 'probing' or exists" 'if false and exists'
mut 'en rad i en annan klass byter klass' "$B" "if c.klass <> 'granska' then" 'if false then'
mut 'avstängda återprov nekas inte' "$B" "if not coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false) then" 'if false then'
mut 'nödstoppet nekas inte' "$B" "if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then" 'if false then'
mut 'molnets förmåga prövas inte' "$B" "if not exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled and 'modellanslutning_aterprov' = any (capabilities)) then" 'if false then'
mut 'krediter i raden nekas inte' "$B" "if c.status <> 'available' and c.reason = 'credits' then" 'if false then'
mut 'en blockerad nyckelgrupp nekas inte' "$B" "x.status in ('paused', 'reconcile') or x.status <> 'available' and x.reason = 'credits')) then" "false)) then"
mut 'granskarprovet kräver inte ett genomfört anrop' "$S" 'if granskarprov then good:=coalesce(transport_ok,false) and not coalesce(uncertain,false);end if;' 'if granskarprov then good:=not coalesce(uncertain,false);end if;'
mut 'versionen följer inte priset' 'zeus_granskarprov_version(text,text)' "coalesce(mp.sek_per_mtok_in::text, '-') || '/' || coalesce(mp.sek_per_mtok_out::text, '-')" "'x'"
test "$(avtryck "$DB")" = "$EFTER_AVTRYCK" || fel 'mutationerna lämnade något kvar'
echo "373 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- 7. nattpasset (322) med alla sviter, före och efter 373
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
wait "$p1" || fel 'nattpasset före 373 gick inte att köra'
wait "$p2" || fel 'nattpasset efter 373 gick inte att köra'
NF=$(wc -l <"$TMP/natt.fore"); NE=$(wc -l <"$TMP/natt.efter")
[ "$NF" -ge 200 ] && [ "$NE" = "$((NF + 1))" ] || fel "nattpasset körde inte alla sviter (före $NF, efter $NE)"
grep -q '^zeus_selftest_granskarprov_368|passed|9|9$' "$TMP/natt.efter" || fel "nattpasset: 373:s svit är inte med och grön: $(grep granskarprov_368 "$TMP/natt.efter" || echo saknas)"
RODA=""
for s in $(sed -n 's/^\([a-z0-9_]*\)|passed|.*$/\1/p' "$TMP/natt.fore"); do
  grep -q "^$s|passed|" "$TMP/natt.efter" || RODA="$RODA $(grep "^$s|" "$TMP/natt.efter" || echo "$s|saknas")"
done
slang "${DB}_nf"; slang "${DB}_ne"
[ -z "$RODA" ] || fel "sviter som var gröna före 373 är röda efter:$RODA"
echo "373 OK: nattpasset med alla sviter före ($NF) och efter ($NE) 373: ingen svit som var grön före är röd efter, 373:s svit grön (9/9)"

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A373" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(kallor "$DB")" = "$FORE" || fel "återställningen gav inte 273:s källor: $(kallor "$DB")"
avtryck "$DB" | diff "$TMP/fore.avtryck" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets avtryck'; }
$Q -1 -d "$DB" -f "$A373" >/dev/null 2>&1 || fel 'återställningen en andra gång'
avtryck "$DB" | diff "$TMP/fore.avtryck" - >/dev/null || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M373" >/dev/null 2>"$TMP/i3" || { cat "$TMP/i3" >&2; fel '373 efter återställningen'; }
avtryck "$DB" | diff "$TMP/efter.avtryck" - >/dev/null || fel '373 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 111111111 || fel "373 efter återställningen: $r"
echo '373 OK: återställningen ger 273:s funktioner (före-lägets avtryck), en andra gång ändrar ingenting, 373 igen ger 9/9'
echo 'prov 373: ok'
