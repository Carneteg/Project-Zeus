#!/bin/sh
# 243: spärren överst och omkörningen, prövade mot databasen som selftest.sh har byggt (alla migrationer i drift-
# ordning). (a) Saknas 230:s objekt avbryter 243 med felet "243 kräver 230" innan något ändras. (b) 243 kan köras
# igen på en databas där den redan finns (if not exists, drop ... if exists, create or replace) och självtestet är
# fortfarande grönt; värdet kanvas läggs inte till två gånger i zeus_sjalvandring_vad_check. Båda proven körs i en
# transaktion som rullas tillbaka, så databasen lämnas orörd.
set -eu

DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
F="$REPO/supabase/migrations/243_projektkanvas.sql"
DB=${ZEUS_TEST_DB:-zeus_selftest}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"; export PGOPTIONS

# (a) Utan zeus_byggplan_gallande (230) avbryts 243 överst.
{ echo "begin;"; echo "alter function zeus_byggplan_gallande(uuid) rename to zeus_byggplan_gallande_prov243;"
  cat "$F"; echo "rollback;"; } > "$T/a.sql"
if psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$T/a.sql" >/dev/null 2>"$T/a.err"; then
  echo "kanvas_ordning_243: 243 gick in utan 230" >&2; exit 1
fi
if ! grep -q "243 kräver 230" "$T/a.err"; then
  echo "kanvas_ordning_243: fel orsak utan 230:" >&2; cat "$T/a.err" >&2; exit 1
fi

# (b) Omkörning: 243 går in igen och självtestet är grönt; kanvas finns en gång i villkoret.
{ echo "begin;"; cat "$F"
  echo "do \$\$ begin"
  echo "  if exists (select 1 from zeus_selftest_kanvas_243() where ok is not true) then"
  echo "    raise exception 'självtestet är rött efter omkörningen'; end if;"
  echo "  if (select (length(d) - length(replace(d, '''kanvas''', ''))) / length('''kanvas''')"
  echo "        from (select pg_get_constraintdef(oid) d from pg_constraint where conname = 'zeus_sjalvandring_vad_check') x) <> 1 then"
  echo "    raise exception 'kanvas står inte exakt en gång i zeus_sjalvandring_vad_check'; end if;"
  echo "end \$\$;"
  echo "rollback;"; } > "$T/b.sql"
if ! psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$T/b.sql" >/dev/null 2>"$T/b.err"; then
  echo "kanvas_ordning_243: omkörningen misslyckades:" >&2; cat "$T/b.err" >&2; exit 1
fi
echo "kanvas_ordning_243: spärren och omkörningen 2/2"
