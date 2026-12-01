#!/bin/sh
# Kör acceptansprov 3 i en egen kopia av samma kastbara PG16-bas som provet för 390.
set -eu
[ "$#" -eq 2 ] || { [ "$#" -eq 3 ] && [ "$3" = utan-x6 ]; }
BASE=$1
AGARE=$2
LAGE=${3:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo 'Acceptansprov 3 kräver testdatabas' >&2; exit 1 ;; esac
case "$BASE" in *[!a-zA-Z0-9_]*) echo 'Ogiltigt testdatabasnamn' >&2; exit 1 ;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB="zeus_selftest_pl390_$$"
A=39000000-0000-4000-8000-000000000001
APP="zeus-acceptans3-$$"
TMP=$(mktemp -d)
cleanup() {
  if [ -n "${HOLD_PID:-}" ]; then wait "$HOLD_PID" || true; fi
  dropdb --if-exists -- "$DB"
  rm -rf -- "$TMP"
}
psql -Xq -v ON_ERROR_STOP=1 -d postgres -c "create database \"$DB\" template \"$BASE\" strategy file_copy"
trap cleanup EXIT
q() { psql -XAtq -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
fel() { printf '%s\n' "Acceptansprov 3: $1" >&2; exit 1; }

X6="$REPO/supabase/migrations/383_planens_repokvitto.sql"
har_x6() {
  test "$(q -c "select to_regclass('public.zeus_planrepo_383') is not null")" = t
}
if [ "$LAGE" = utan-x6 ]; then
  ! har_x6 || fel 'kontrollen utan X6 fick en redan migrerad bas'
elif [ -r "$X6" ] && ! har_x6; then
  q -1 -f "$X6"
fi
if har_x6; then
  FALL='Positivt isoleringsprov med X6'
else
  FALL='Negativ kontroll utan X6'
fi
printf '%s\n' "$FALL."
if [ "$(q -c "select to_regclass('public.zeus_projektledare_arbete_390') is null")" = t ]; then
  q -1 -f "$REPO/supabase/migrations/390_projektledare_verkstall.sql"
fi
q -v "agare=$AGARE" -v acceptansprov3=1 -f "$DIR/projektledare_verkstall_390.sql"
q -f "$DIR/acceptansprov_3_a.sql"
A_FORE=$(q -v "a=$A" -f "$DIR/acceptansprov_3_avtryck.sql")

PGAPPNAME="$APP" q -c 'begin;' \
  -c "select project_id from zeus_projektledare_arbete_390 where project_id='$A' for update;" \
  -c 'select pg_sleep(15);' -c 'commit;' >"$TMP/las.log" 2>&1 &
HOLD_PID=$!
har_las() {
  test "$(q -c "select exists(select from pg_stat_activity where datname = current_database()
    and application_name = '$APP' and wait_event = 'PgSleep')")" = t
}
i=0
while ! har_las; do
  i=$((i + 1))
  [ "$i" -lt 50 ] || { cat "$TMP/las.log" >&2; fel 'A:s separata session tog aldrig sitt radlås'; }
  sleep 0.1
done

q -v "agare=$AGARE" -f "$DIR/acceptansprov_3_b.sql"
har_las || fel 'A:s radlås släpptes innan B:s verifiering var klar'
q -f "$DIR/acceptansprov_3_aterstart.sql"
har_las || fel 'A:s radlås släpptes innan B:s omstartprov var klart'
[ "$(q -v "a=$A" -f "$DIR/acceptansprov_3_avtryck.sql")" = "$A_FORE" ] || fel 'B ändrade A:s underlag, beslut eller kostnad'
wait "$HOLD_PID"
HOLD_PID=
printf '%s: %s\n' "$FALL" 'A låg först med låst arbetsrad, öppet teknikärende och obesvarad affärsfråga. Det ordinarie svepet fortsatte B till den väntade slutgrinden. Omstart, data-, kostnads- och behörighetsgräns passerade.'
