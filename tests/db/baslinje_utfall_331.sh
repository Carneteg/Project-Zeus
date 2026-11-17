#!/bin/sh
# 331: en baslinje som databasgrinden nekar syns som underkänd i 292:s utfallsvy (kalla baslinjegrind). Bara kastbara
# lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas (mall, med 331 installerad).
# 1. 331 i kedjan: vyn är 331:s, självtestet 5/5 och 292:s självtest 7/7.
# 2. 331 en gång till: samma vy och samma självtest (idempotent).
# 3. Stopp innan något ändras (i en transaktion, som i drift): en ändrad klassning, en okänd vy och en ändrad ACL.
# 4. Mutationer: 292:s vy med 331:s självtest, en sparad baslinje som godkänd och ett vanligt uppdrag som läses som
#    baslinje gör självtestet rött.
# 5. Återställningen ger 292:s vy (md5 e90150cc), tar bort självtestet och indexet; en andra gång ändrar ingenting;
#    331 igen ger 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '331 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_utfall331_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M331="$REPO/supabase/migrations/331_baslinje_nekad_utfall.sql"
A331="$REPO/supabase/rollback/331_baslinje_nekad_utfall.sql"
cleanup() { dropdb --if-exists -- "$DB" || true; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "331 FEL: $1" >&2; exit 1; }
MD5_292=e90150cc3bfbec6183349899b25fe80e
createdb --template="$BASE" -- "$DB"

vy() { $Q -At -d "$DB" -c "select md5(pg_get_viewdef('zeus_uppdrag_utfall'::regclass))"; }
sjalvtest() { $Q -At -d "$DB" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_baslinje_utfall_331()) x"; }
st292() { $Q -At -d "$DB" -c "select string_agg(case when ok then '1' else '0' end, '') from zeus_selftest_uppdrag_utfall_292()"; }
objekt() { $Q -At -d "$DB" -c "select (to_regprocedure('zeus_selftest_baslinje_utfall_331()') is not null)::int::text
  || (to_regclass('agent_events_baslinjegrind_331') is not null)::int::text
  || (position('baslinjegrind' in pg_get_viewdef('zeus_uppdrag_utfall'::regclass)) > 0)::int::text"; }
stopp() {
  # $1 = ändring i en transaktion före 331, $2 = text som felet ska innehålla. Allt rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M331"; printf '\nrollback;\n'; } | psql -X -v ON_ERROR_STOP=1 -q -d "$DB" 2>&1); then
    fel "331 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "331 stoppade av annat skäl än '$2': $ut";; esac
}
mutant() {
  # $1 = vyns definition (ersätter 331:s i en transaktion), $2 = förväntat självtest. Allt rullas tillbaka.
  r=$( { printf 'begin;\n%s\n' "$1"; printf "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_baslinje_utfall_331()) x;\nrollback;\n"; } \
       | psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" | grep -E '^[01]{5}$')
  [ "$r" = "$2" ] || fel "mutanten gav $r, väntat $2: $(printf '%s' "$1" | head -c 120)"
}

# 1.
[ "$(objekt)" = "111" ] || fel "331:s objekt saknas: $(objekt)"
V331=$(vy)
[ "$V331" != "$MD5_292" ] || fel "vyn är 292:s"
[ "$(sjalvtest)" = "11111" ] || fel "självtestet: $(sjalvtest)"
[ "$(st292)" = "1111111" ] || fel "292:s självtest: $(st292)"
echo "331 i kedjan: självtest 5/5, 292 7/7"

# 2.
$Q -d "$DB" -f "$M331" >/dev/null
[ "$(vy)" = "$V331" ] && [ "$(sjalvtest)" = "11111" ] || fel "331 en gång till ändrade vyn eller självtestet"
echo "331 igen: idempotent"

# 3.
stopp "create or replace function zeus_uppdrag_utfall_klass(p_order_status text, p_granskning_godkand boolean, p_forsok_resultat text)
returns table (utfall text, kalla text) language sql immutable set search_path = public as \$f\$ select 'godkand'::text, null::text \$f\$;" "zeus_uppdrag_utfall_klass har en okänd källtext"
V292=$(sed -n '/^create or replace view zeus_uppdrag_utfall /,/^grant select on zeus_uppdrag_utfall/p' "$A331")
stopp "$(printf '%s' "$V292" | sed "s/ where t.status = 'completed'$/ where t.status = 'completed' and t.id is not null/")" "zeus_uppdrag_utfall har en okänd definition"
stopp "grant insert on zeus_uppdrag_utfall to authenticated;" "fel ägare, security_invoker eller ACL"
[ "$(vy)" = "$V331" ] && [ "$(sjalvtest)" = "11111" ] || fel "ett stopp ändrade något"
echo "stopp 331: 3/3"

# 4.
mutant "$V292" "00101"
mutant "$(sed -n '/^create or replace view public.zeus_uppdrag_utfall /,/^grant select on public.zeus_uppdrag_utfall/p' "$M331" \
  | sed "s/case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'underkand' else k.utfall end/case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'underkand' when k.kalla is null and b.event_type is not null then 'godkand' else k.utfall end/")" "11011"
mutant "$(sed -n '/^create or replace view public.zeus_uppdrag_utfall /,/^grant select on public.zeus_uppdrag_utfall/p' "$M331" \
  | sed "s/where t.goal like '\[TEXTLÄGE\] \[PROJEKTANALYS %' and e.task_id = t.id/where e.task_id = t.id/")" "11110"
echo "mutationer 331: 3/3"

# 5.
$Q -d "$DB" -f "$A331" >/dev/null
[ "$(vy)" = "$MD5_292" ] && [ "$(objekt)" = "000" ] && [ "$(st292)" = "1111111" ] || fel "återställningen: $(vy) $(objekt)"
$Q -d "$DB" -f "$A331" >/dev/null
[ "$(vy)" = "$MD5_292" ] && [ "$(objekt)" = "000" ] || fel "återställningen igen ändrade något"
$Q -d "$DB" -f "$M331" >/dev/null
[ "$(vy)" = "$V331" ] && [ "$(sjalvtest)" = "11111" ] || fel "331 efter återställningen"
echo "återställning 331: 292:s vy, igen utan ändring, 331 igen 5/5"
echo "prov 331: ok"
