#!/bin/sh
# Fristående 393-prov på en kopia av 392:s riktiga, isolerade projektfixtur.
set -eu
BASE=$1
P=$2
case "$BASE" in zeus_selftest_pl392_*) ;; *) echo '393 kräver 392:s lokala provbas' >&2; exit 1 ;; esac
case "$BASE" in *[!a-zA-Z0-9_]*) exit 1 ;; esac
case "${PGHOST:-localhost}" in localhost|127.0.0.1|::1|/*) ;; *) echo '393 kräver lokal Postgres' >&2; exit 1 ;; esac
DB="zeus_selftest_k4393_$$"
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH= cd -- "$DIR/../.." && pwd)
TMP=$(mktemp -d)
created_db=
cleanup() {
  if [ "$created_db" = "$DB" ]; then dropdb --if-exists -- "$DB" || true; fi
  rm -rf -- "$TMP"
}
trap cleanup EXIT
psql -Xq -v ON_ERROR_STOP=1 -d postgres -c "create database \"$DB\" template \"$BASE\" strategy file_copy"
created_db=$DB
psql -Xq -v ON_ERROR_STOP=1 -d postgres -c "alter database \"$DB\" set zeus.k4_test_fixture = 'local-only'"
q() { psql -XAtq -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
schema() { pg_dump --schema-only --no-owner --dbname "$DB" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
schema >"$TMP/fore"
q -1 -f "$REPO/supabase/migrations/393_elpriskollen_mottagarkvitto.sql"
test "$(q -c "select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_elpriskollen_mottagarkvitto_393()")" = 3/3
test "$(q -c "select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_elpris_bort()")" = 2/2
handoff="$REPO/supabase/migrations/394_projektslut_attestoverlamning.sql"
underlag="$REPO/supabase/migrations/397_projektslut_kravunderlag.sql"
if [ -f "$handoff" ]; then
  q -1 -f "$handoff"
  test "$(q -c "select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_projektslut_granskning_394()")" = 3/3
fi
q -v "projekt=$P" -f "$DIR/elpriskollen_mottagarkvitto_393.sql"
if [ -f "$handoff" ]; then
  if [ -f "$underlag" ]; then
    schema >"$TMP/fore397"
    q -1 -f "$underlag"
    test "$(q -c "select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_projektslut_kravunderlag_397()")" = 3/3
  fi
  q -v "projekt=$P" -f "$DIR/projektslut_granskning_394.sql"
  if [ -f "$underlag" ]; then
    if q -1 -f "$REPO/supabase/rollback/397_projektslut_kravunderlag.sql" 2>"$TMP/aktiv397"; then
      echo '397: återställning dolde ett aktivt uppdrag' >&2; exit 1
    fi
    grep -q 'aktiva specialuppdrag måste hanteras' "$TMP/aktiv397"
    q -v "projekt=$P" -f "$DIR/projektslut_kravunderlag_397.sql"
    q -1 -f "$REPO/supabase/rollback/397_projektslut_kravunderlag.sql"
    schema >"$TMP/efter397"
    cmp "$TMP/fore397" "$TMP/efter397"
    test "$(q -c "select count(*) from public.agent_events where event_type='projektslut_kravunderlag_sparat_397'")" = 1
  fi
  q -1 -f "$REPO/supabase/rollback/394_projektslut_attestoverlamning.sql"
  test "$(q -c "select count(*) from agent_events where event_type='projektslut_granskning_aterstalld_394'")" = 1
fi
q -1 -f "$REPO/supabase/rollback/393_elpriskollen_mottagarkvitto.sql"
schema >"$TMP/efter"
cmp "$TMP/fore" "$TMP/efter"
test "$(q -c "select count(*) from agent_events where event_type='besok_prov_aterstallt_393'")" = 1
echo '393: kvitto och återspel prövade, återställningen bevarade schema och mottagningsbevis.'
