#!/usr/bin/env bash
set -euo pipefail
lage=baslinje
task=
annan=
fall=
db=()
while (($#)); do
    case "$1" in
        --dsn) db=(--dbname "${2:?DSN saknas}"); shift 2 ;;
        --lage) lage=${2:?Läge saknas}; shift 2 ;;
        --task) task=${2:?Uppdrag saknas}; shift 2 ;;
        --annan-task) annan=${2:?Andra cellens uppdrag saknas}; shift 2 ;;
        --fall) fall=${2:?Fall saknas}; shift 2 ;;
        *) echo "Okänt argument: $1" >&2; exit 2 ;;
    esac
done
case "$lage" in baslinje|kandidat) ;; *) exit 2 ;; esac
if [[ -z "$fall" ]]; then
    fall="kvot_policy verifierare format utan_mandat"
    if [[ -n "$annan" ]]; then fall+=" annan_cell"; fi
fi
dir=${BASH_SOURCE[0]%/*}
retur=0
for art in $fall; do
    case "$art" in kvot_policy|verifierare|format|utan_mandat|annan_cell) ;; *) echo "Okänt fall: $art" >&2; exit 2 ;; esac
    if [[ "$art" != utan_mandat && -z "$task" ]]; then echo "--task ska vara en körning från Worker och Edge" >&2; exit 2; fi
    if [[ "$art" == annan_cell && -z "$annan" ]]; then echo "--annan-task ska ha en senare verklig ranking i en annan cell" >&2; exit 2; fi
    psql -X -qAt --set ON_ERROR_STOP=1 --set "fall=$art" --set "lage=$lage" --set "task=$task" --set "annan=$annan" "${db[@]}" --file "$dir/fall.sql" ||
      { echo "1334 misslyckades: $art" >&2; retur=1; }
done
exit "$retur"
