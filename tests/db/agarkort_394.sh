#!/bin/sh
# 394 (gränsen för ägarkortet, del 2): stopp vid okänd källa, installation, en andra installation, självtesterna,
# återställningen till före-läget, och att allt rullas tillbaka. Körs på kedjans kastbara testdatabas (slutprov 394).
set -eu
DB=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
# Kedjans bas har 316 men inte 320 (320 prövas i ett parallellt block i kastbara kopior); drift har 320, så provet
# lägger 320 först, i samma transaktion.
M320="$REPO/supabase/migrations/320_cockpit_fraga_uppfoljning.sql"
MIG="$REPO/supabase/migrations/394_agarkort_godkann.sql"
ATER="$REPO/supabase/rollback/394_agarkort_godkann.sql"
Q="psql -X -v ON_ERROR_STOP=1 -q -d $DB"
# Stopp vid okänd källa: ett främmande självtest 394 eller en ändrad läst funktion ger fel och ändrar ingenting.
for mut in \
  "create function zeus_selftest_agarkort_grans_394() returns table (test text, ok boolean, detalj text) language sql as 'select null::text, null::boolean, null::text'" \
  "create or replace function zeus_merge_identitet_277(p jsonb, p_pr int, p_merge text) returns boolean language sql as 'select false'" \
  "create or replace function zeus_merge_vakt() returns jsonb language sql security definer set search_path = public as 'select null::jsonb'"; do
  if ut=$($Q -c 'begin' -f "$M320" -c "$mut" -f "$MIG" 2>&1); then
    echo "394: installationen gick igenom trots okänd källa" >&2; exit 1
  fi
  case "$ut" in *"okänd källtext"*) ;; *) echo "394: fel orsak vid okänd källa: $ut" >&2; exit 1 ;; esac
done
$Q -v m320="$M320" -v mig="$MIG" -v ater="$ATER" -f "$DIR/agarkort_394.sql"
echo '394: källkontroll, installation, självtester och återställning OK'
