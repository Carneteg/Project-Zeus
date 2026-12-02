#!/usr/bin/env bash
# Fortsätt frysta #1231 i en separat kopia före dess avsiktliga svep utan repo.
set -euo pipefail
[[ $# -le 1 ]]
REPO=$(cd "$(dirname "$0")/.." && pwd)
X6="$REPO"
if [[ $# == 1 ]]; then X6=$(cd "$1" && pwd); fi
BASELINE=tests/db/g0_mandat_baslinje.sql
HARNESS=scripts/g0_mandat.sh
MIG=supabase/migrations/383_planens_repokvitto.sql
ATER=supabase/rollback/383_planens_repokvitto.sql
verifiera() {
    local faktiskt
    faktiskt=$(git hash-object -- "$1")
    if [[ "$faktiskt" != "$2" ]]; then
        printf 'Fel provkälla för %s, väntade %s, fick %s\n' "$1" "$2" "$faktiskt" >&2
        exit 1
    fi
}
if [[ $# == 1 ]]; then
    [[ "$(git -C "$X6" rev-parse --verify HEAD)" == 3264da733183115a9fbdf0610e98e5c055ba5d60 ]]
    verifiera "$X6/$MIG" 98b60c81f513931e4e33b1580443324d57145957
    verifiera "$X6/$ATER" c0193b71c9c67e008fff85f9a0df8abb9d717718
    verifiera "$X6/cloud/provision.py" e1f03d3e8c087feeaa853d7f317b9e6f953e02c7
    verifiera "$X6/cloud/rpc_http.py" f82a4c5fcaf1aec8c2db4e3322bbee954c104d5f
    verifiera "$REPO/$BASELINE" d4985b725fea8054f9173ff32728b681ca5349a8
    verifiera "$REPO/$HARNESS" 67877fb15ebae1ffb4f4ee94b835c917274de071
    echo 'Stapelprov med separat pinnad 383.'
else
    [[ -r "$X6/$MIG" && -r "$X6/$ATER" ]]
    echo 'Ordinarie regression med kandidatens 383- och baslinjefiler.'
fi

PROVTMP=$(mktemp -d)
trap 'rm -rf -- "$PROVTMP"' EXIT
mkdir "$PROVTMP/repo"
git -C "$REPO" archive --output="$PROVTMP/base.tar" HEAD
tar -xf "$PROVTMP/base.tar" -C "$PROVTMP/repo"
cp -- "$X6/$MIG" "$PROVTMP/repo/tests/db/g0_repokvitto_383.sql"
cp -- "$X6/$ATER" "$PROVTMP/repo/tests/db/g0_repokvitto_383_ater.sql"
if [[ $# == 1 ]]; then
    cp -- "$X6/cloud/provision.py" "$X6/cloud/rpc_http.py" "$PROVTMP/repo/cloud/"
else
    # 383 installeras och rullas tillbaka i de två projektklonerna, inte i basen.
    rm -- "$PROVTMP/repo/$MIG"
fi
python3 -I - "$PROVTMP/repo" <<'PY'
from pathlib import Path
import sys

repo = Path(sys.argv[1])
baslinje = repo / "tests/db/g0_mandat_baslinje.sql"
punkt = "-- Testar den befintliga inställningen påslagen i just den kastbara klonen.\n"
old = baslinje.read_text()
if old.count(punkt) != 1:
    raise SystemExit("Kan inte identifiera det frysta steget före planering.")
baslinje.write_text(old.partition(punkt)[0] + "commit;\n")

harness = repo / "scripts/g0_mandat.sh"
kallrad = '    pg -At -d "$FALL_DB" -v "g0_fixture_owner_claims=$AGARE" -f - < "$DB_DIR/g0_mandat_baslinje.sql"\n'
old = harness.read_text()
if old.count(kallrad) != 1:
    raise SystemExit("Kan inte identifiera rätt positivt mandatscenario.")
harness.write_text(old.replace(kallrad, kallrad +
    '    python3 -I "$DB_DIR/g0_repokvitto_worker.py" "$PG_CONTAINER" "$FALL_DB" "$TMP"\n'))
PY
env -i PATH="$PATH" LANG=C.UTF-8 LC_ALL=C.UTF-8 bash "$PROVTMP/repo/$HARNESS"
mkdir -p "$REPO/.zeus-ci/buildstart-result"
cp "$PROVTMP/repo/g0-buildstart-evidence/index.html" "$PROVTMP/repo/g0-buildstart-evidence/buildstart.json" \
  "$PROVTMP/repo/g0-rad-rolloutputs.json" "$PROVTMP/repo/g0-rad-simulation-results.json" \
  "$REPO/.zeus-ci/buildstart-result/"
git -C "$REPO" rev-parse HEAD > "$REPO/.zeus-ci/buildstart-result/candidate-sha.txt"
