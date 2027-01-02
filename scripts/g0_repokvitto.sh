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
    verifiera "$REPO/$BASELINE" 41a17d9b2a6c159d3ea2e6d0bf50959bc668d5fb
    verifiera "$REPO/$HARNESS" 2efcd270fc8a8aa40027025bad1430bb39188fcd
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
if [[ -n "${ZEUS_G0_B18_KALLA:-}" ]]; then
    B18=$(cd "$REPO/$ZEUS_G0_B18_KALLA" && pwd)
    B18_SHA=b7ed988f054cf506e64868fc0cf813a6d7f00146
    if [[ "$(git -C "$B18" rev-parse --verify HEAD)" != "$B18_SHA" ]]; then
        echo "Fel B18-revision för korsprovet, väntade $B18_SHA." >&2
        exit 1
    fi
    PAKET="$PROVTMP/repo/tests/db/g0_orderkvitto_b18_kalla"
    # Testdata utanför ordinarie cloud och migrationskatalog. Den separata
    # processen läser provkällorna härifrån och arbetar i egna databaskloner.
    mkdir -- "$PAKET"
    while read -r sokvag vantad; do
        verifiera "$B18/$sokvag" "$vantad"
        mkdir -p -- "$PAKET/$(dirname "$sokvag")"
        cp -- "$B18/$sokvag" "$PAKET/$sokvag"
    done <<'B18_BLOBS'
cloud/projektpr.py 0c70c351468bc31019f3167c8eef8e48ca0177ce
cloud/production_release.py e0506febcda4af5d3e61d476e6560d90a2c92d9c
cloud/leveransprov.py 69b098d34b3a2937e95c5be48f706efa778ab335
supabase/migrations/387_funktionskvitto.sql a65f1bd64c53abbdcd76ab1a5c896514bd28a5e7
B18_BLOBS
    printf '%s\n' "Korsprovet fick verifierade B18-källor från $B18_SHA."
fi
PROJEKT_390=supabase/migrations/390_projektledare_verkstall.sql
if [[ -f "$REPO/$PROJEKT_390" ]]; then
    cp -- "$REPO/$PROJEKT_390" "$PROVTMP/repo/tests/db/g0_orderkvitto_390.sql"
else
    PIN390="$REPO/.zeus-ci/g0-390"
    [[ "$(git -C "$PIN390" rev-parse --verify HEAD)" == 8e6dd789fb9abab0207a373962718dffdf1efbc1 ]]
    verifiera "$PIN390/$PROJEKT_390" 98cd1bd0a478a4fe400320069c86c575c2b800b0
    cp -- "$PIN390/$PROJEKT_390" "$PROVTMP/repo/tests/db/g0_orderkvitto_390.sql"
fi
cp -- "$X6/$MIG" "$PROVTMP/repo/tests/db/g0_repokvitto_383.sql"
cp -- "$X6/$ATER" "$PROVTMP/repo/tests/db/g0_repokvitto_383_ater.sql"
if [[ $# == 1 ]]; then
    cp -- "$X6/cloud/provision.py" "$X6/cloud/rpc_http.py" "$PROVTMP/repo/cloud/"
else
    # 383 installeras och rullas tillbaka i de två projektklonerna, inte i basen.
    rm -- "$PROVTMP/repo/$MIG"
fi
# 456 ändrar också 327/330:s källpar. G0:s sena 383-installation ska
# därför gå före 456. Behåll 383:s återställningsfall på föregående bas;
# kör 456 och dess isoleringsprov i byggorderklonen efter installerad 383.
MIG456=supabase/migrations/456_projektlardomar.sql
if [[ -f "$PROVTMP/repo/$MIG456" ]]; then
    mv -- "$PROVTMP/repo/$MIG456" "$PROVTMP/repo/tests/db/g0_orderkvitto_456.sql"
fi
# 461 och 464 kontrollerar källor som 456 byter. När 456 lyfts ur basen
# tappar 464 också sitt indirekta beroende på 447. Behåll hela nattserien
# i nummerordning efter 456 i byggorderklonen. Bara arkivkopian flyttas.
# 466 kräver de färdiga självtesterna från 464, även i repokvittoprovet.
# 481 läser 466:s mätkolumner. 485 byter källor i 466. 486 byter 485:s rollpaket_433 (i basen
# kastar 466 "oväntad källa"). 489 kräver 466:s zeus_nasta_plan_lagg. 493 lägger en mening i rollpaketet
# efter 485 och 486. 494 byter text i 493:s rollpaket och 466:s underlag. 495 lägger en mening i 494:s rollpaket.
# 497 kräver 464:s självtest. 496–501, 505–508, 511–517, 521, 523, 524, 527, 531 och 532 följer därför med i nummerordning.
# 510 kräver både 456:s projektlärdomar och 466:s testklassning.
# Samma lista styr flytten och installationen.
# 504 följer driftordningen efter 506 trots det lägre numret, och 514 efter 520. 521, 523, 524, 522, 527, 519, 518, 533, 531, 532, 534, 536, 537, 535, 540, 539 och 538 läggs sist.
for nr in 460 461 462 463 464 466 469 470 481 485 486 489 493 494 495 496 497 498 499 500 501 505 506 504 507 508 510 511 512 513 515 516 517 520 514 521 523 524 522 527 519 518 533 531 532 534 536 537 535 540 539 538; do
    mv -- "$PROVTMP/repo/supabase/migrations/${nr}_"*.sql "$PROVTMP/repo/tests/db/g0_orderkvitto_${nr}.sql"
    echo "$nr"
done > "$PROVTMP/repo/tests/db/g0_orderkvitto_ordning.txt"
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
env -i PATH="$PATH" LANG=C.UTF-8 LC_ALL=C.UTF-8 ZEUS_AVSANDARE="G0 Testutgivare" bash "$PROVTMP/repo/$HARNESS"
