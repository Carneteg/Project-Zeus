#!/bin/sh
# 349: molnets dispatch skickar körningens tidsgräns (timeout_min) till zeus-project-build.yml. Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt: pg_net finns inte i kedjan, och provets egen stubb av
# net.http_post skriver bara till en tabell i provets kopia.
# $1 kedjans databas (mall, utan 349).
# 1. Kopian har 188:s dispatch (md5(pg_get_functiondef) i en PG16-kedja), utan hjälpfunktionen och självtestet.
# 2. Stopp innan något ändras: okänd källa i dispatch, ändrad ACL på dispatch, okänd källa i hjälpfunktionen.
# 3. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 5/5 två gånger, ingenting kvar.
# 4. 349 två gånger: samma avtryck, bara dispatch ändrad bland de befintliga funktionerna, samma ACL, ägare, security,
#    volatilitet och search_path, självtestet 5/5.
# 5. Hela vägen med en stubb av net.http_post och en påhittad token (bara i provets kopia, i en transaktion som rullas
#    tillbaka): projektbygget får inputs {korning_id, timeout_min} med körningens tidsgräns, zeus-cloud-run.yml bara
#    korning_id. Före 349 fick projektbygget bara korning_id.
# 6. Mutationer: dispatch med 188:s inputs, hjälpfunktionen utan timeout_min, med timeout_min för molnkörningen och med
#    timeout_min som tal ger rött i självtestet.
# 7. Återställningen ger exakt före-lägets schema och källor, en andra gång ändrar ingenting, och 349 igen ger
#    efter-läget och 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '349 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_dispatch349_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M349="$REPO/supabase/migrations/349_moln_dispatch_timeout.sql"
A349="$REPO/supabase/rollback/349_moln_dispatch_timeout.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "349 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
ST='zeus_selftest_moln_dispatch_timeout_349()'
MD5_188='f973ad441b380ff2f0cc3e457a1ec0c7'
MD5_349='623e293888efc99593bd14cf1681fdd0'
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['zeus_moln_dispatch(uuid)', 'zeus_moln_dispatch_inputs(uuid,text)', '$ST', 'zeus_moln_workflow(uuid)',
                    'zeus_moln_korning_timeout_min(uuid)', 'zeus_moln_order_timeout_min(uuid)', 'zeus_moln_begar_intern()',
                    'zeus_moln_begar_bygge_intern()', 'zeus_moln_svep()']) with ordinality u(s, o)"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
md5av() { $Q -At -d "$1" -c "select coalesce(md5(pg_get_functiondef(to_regprocedure('zeus_moln_dispatch(uuid)'))), 'saknas')"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }

# 1. Före-läget.
kopia "$BASE" "$DB"
test "$(md5av "$DB")" = "$MD5_188" || fel "dispatch är inte 188:s: $(md5av "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_moln_dispatch_inputs(uuid,text)') is null and to_regprocedure('$ST') is null")" = t \
  || fel 'hjälpfunktionen eller självtestet finns redan'
schema "$DB" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")
echo "349 OK: kopian har 188:s dispatch ($MD5_188)"

# 2. Stopp innan något ändras.
stopp() {
  # $1 ändring före 349, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M349"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "349 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "349 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_moln_dispatch(uuid)'::regprocedure), 'zeus-moln-188', 'zeus-moln-x'); end \$m\$;" \
  'zeus_spärr: 349: okänd källa för zeus_moln_dispatch(uuid)'
stopp "grant execute on function zeus_moln_dispatch(uuid) to service_role;" \
  'zeus_spärr: 349: oväntad ägare, ACL, security, volatilitet eller search_path för zeus_moln_dispatch(uuid)'
stopp "create function zeus_moln_dispatch_inputs(uuid, text) returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  'zeus_spärr: 349: okänd källa för zeus_moln_dispatch_inputs(uuid,text)'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '349 OK: stopp vid okänd källa och ändrad ACL i dispatch och vid en okänd hjälpfunktion, innan något ändras'

# 3. Torrkörningens mönster: begin, filen, självtestet två gånger i samma transaktion, raise, rollback.
t=$( { printf 'begin;\n'; cat "$M349"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR349:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR349:\(.*\)/\1/p' || true)
test "$t" = " 5/5 5/5" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "349 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# 4. 349 två gånger.
$Q -1 -d "$DB" -f "$M349" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '349 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(md5av "$DB")" = "$MD5_349" || fel "dispatch efter 349: $(md5av "$DB")"
$Q -1 -d "$DB" -f "$M349" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '349 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | sed -n '4,9p')" = "$(printf '%s\n' "$EFTER" | sed -n '4,9p')" || fel 'en annan befintlig funktion än dispatch ändrades'
test "$(printf '%s\n' "$FORE" | sed -n '1p' | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n '1p' | cut -d'|' -f2-)" \
  || fel 'dispatchens ACL, ägare, security, volatilitet eller search_path ändrades'
test "$(printf '%s\n' "$EFTER" | sed -n '2p' | cut -d'|' -f2-)" = '{postgres=X/postgres}|postgres|false|s|search_path=public' \
  || fel "hjälpfunktionens rättigheter: $(printf '%s\n' "$EFTER" | sed -n '2p')"
r=$(monster "$DB"); test "$r" = 11111 || fel "självtestet efter 349: $r"
echo '349 OK: 349 två gånger (samma avtryck, bara dispatch ändrad, samma rättigheter), självtestet 5/5'

# 5. Hela vägen genom dispatch med en stubb av net.http_post (bara i provets kopia, rullas tillbaka).
vag() {
  $Q -At -d "$DB" <<'SQL' 2>&1 | sed -n 's/.*VAG349:\(.*\)/\1/p' || true
begin;
create schema if not exists net;
create table net.prov349 (url text, body jsonb);
create function net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer)
returns bigint language sql as $f$ insert into net.prov349 values (url, body); select 349::bigint $f$;
select vault.create_secret(repeat('x', 40), 'zeus_github_dispatch') is not null;  -- påhittad token (kedjans vault-stubb)
do $t$
declare p uuid; pl uuid; o uuid; tk uuid; k uuid; c uuid; r text;
begin
  perform set_config('zeus.moln_dispatch_av', '', true);
  update zeus_installningar set varde = '20' where nyckel = 'bygge.max_parallel_globalt';
  insert into board_projects (name, status, phase) values ('Prov 349', 'pausad', 'Bygge') returning id into p;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (p, 1, '[]'::jsonb, 1, repeat('8', 64), 'godkand', 'Prov 349: hela vägen.') returning id into pl;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, godkand_min)
  values (pl, p, 1, 'Prov 349', 'Prov 349: hela vägen genom dispatch.', array['CI grön'], array['index.html'], 1, 40) returning id into o;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into agent_tasks (goal, workspace_id, status) values ('Prov 349', (select id from zeus_workspaces where slug = 'zeus'), 'cancelled')
  returning id into tk;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov349'
   where status in ('begard', 'startad') and byggorder_id is null;
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o) returning id into k;
  insert into zeus_moln_korningar (task_id, forsok) values (tk, 1) returning id into c;
  perform set_config('zeus.moln_korning_fn', '', true);
  if not zeus_moln_dispatch(k) or not zeus_moln_dispatch(c) then raise exception 'dispatch svarade false'; end if;
  select string_agg(regexp_replace(url, '^.*/workflows/', '') || '=' || (body - 'inputs')::text || '+'
                    || replace(replace((body -> 'inputs')::text, k::text, 'K'), c::text, 'C'), ' ' order by url desc) into r
    from net.prov349;
  r := r || ' tmin=' || zeus_moln_korning_timeout_min(k) || ' dispatch_id=' || (select dispatch_id from zeus_moln_korningar where id = k);
  raise exception 'VAG349:%', r;
end $t$;
rollback;
SQL
}
VAG_349=$(vag)
# godkand_min 40: tid_tak 48 + 15 = 63.
test "$VAG_349" = 'zeus-project-build.yml/dispatches={"ref": "main"}+{"korning_id": "K", "timeout_min": "63"} zeus-cloud-run.yml/dispatches={"ref": "main"}+{"korning_id": "C"} tmin=63 dispatch_id=349' \
  || fel "hela vägen efter 349: $VAG_349"
echo "349 OK: hela vägen genom dispatch (stubb): $VAG_349"
test "$(avtryck "$DB")" = "$EFTER" || fel 'provet med stubben lämnade något kvar'

# 6. Mutationer i efter-läget, var och en i en transaktion som rullas tillbaka. $1 funktionen, $2 gammal text,
#    $3 ny text, $4 del som ska bli röd, $5 namn.
mutera() {
  ut=$($Q -At -d "$DB" -c begin \
    -c "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('$1')); n text;
        begin n := replace(d, \$a\$$2\$a\$, \$b\$$3\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "349 OK: mutationen $5 fångas ($ut)"
}
mutera 'zeus_moln_dispatch(uuid)' "'inputs', zeus_moln_dispatch_inputs(p_korning, v_flode))" \
  "'inputs', jsonb_build_object('korning_id', p_korning::text))" 1 'dispatch med 188:s inputs'
mutera 'zeus_moln_dispatch_inputs(uuid,text)' ",
                                      'timeout_min', zeus_moln_korning_timeout_min(p_korning)::text)" ")" 2 'utan timeout_min'
mutera 'zeus_moln_dispatch_inputs(uuid,text)' "when p_flode = 'zeus-project-build.yml'" "when true" 4 'timeout_min även till zeus-cloud-run.yml'
mutera 'zeus_moln_dispatch_inputs(uuid,text)' "zeus_moln_korning_timeout_min(p_korning)::text" "zeus_moln_korning_timeout_min(p_korning)" 2 'timeout_min som tal'
mutera 'zeus_moln_dispatch_inputs(uuid,text)' "zeus_moln_korning_timeout_min(p_korning)::text" "'215'" 3 'fast 215'

# 7. Återställningen.
$Q -1 -d "$DB" -f "$A349" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget: $(avtryck "$DB")"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
VAG_188=$(vag)
test "$VAG_188" = 'zeus-project-build.yml/dispatches={"ref": "main"}+{"korning_id": "K"} zeus-cloud-run.yml/dispatches={"ref": "main"}+{"korning_id": "C"} tmin=63 dispatch_id=349' \
  || fel "hela vägen efter återställningen: $VAG_188"
$Q -1 -d "$DB" -f "$A349" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M349" >/dev/null 2>&1 || fel '349 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '349 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 11111 || fel "349 efter återställningen: $r"
echo "349 OK: återställningen ger före-lägets schema och källor (188: bara korning_id), en andra gång ändrar ingenting, 349 igen ger 5/5"
echo 'prov 349: ok'
