#!/bin/sh
# Riktig 390-kö, två tjänstesessioner samt 118- och 140-krav genom den ordinarie provadaptern.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '392 kräver testdatabas' >&2; exit 1;; esac
case "$BASE" in *[!a-zA-Z0-9_]*) echo 'Ogiltigt databasnamn' >&2; exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB="zeus_selftest_pl392_$$"
P=34892b56-244f-4bb0-b2f0-b39827af8644
AGARE=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" "$DIR/projektledare_377_driftlik.sql")
test -n "$AGARE"
MIG="$REPO/supabase/migrations/390_projektledare_verkstall.sql"
FIXTURE="$DIR/projektledare_verkstall_390_kvitto_fixtur.sql"
test -r "$MIG" && test -r "$FIXTURE" || { echo '392: version 390 och provfixturen måste finnas i repot' >&2; exit 1; }
KRAV=$(cd "$REPO" && python3 -c 'import json; from scripts.elpriskollen_helhetsprov import CRITERIA; print(json.dumps([text for _, text, _ in CRITERIA], ensure_ascii=False))')
TMP=$(mktemp -d)
trap 'dropdb --if-exists -- "$DB"; rm -rf -- "$TMP"' EXIT
psql -Xq -v ON_ERROR_STOP=1 -d postgres -c "create database \"$DB\" template \"$BASE\" strategy file_copy"
q() { psql -XAtq -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
tjanst() {
  {
    printf '%s\n' 'begin;' 'set local role service_role;' "set local request.jwt.claims to '{\"role\":\"service_role\"}';"
    cat
    printf '%s\n' 'commit;'
  } | q -v "projekt=$P" "$@"
}
fel() { printf '%s\n' "392: $1" >&2; exit 1; }
krav() { [ "$1" = "$2" ] || fel "väntade $2, fick $1"; }

# Klonen kan redan ha fulla kedjan från Kontrakts nummerloop.
if [ "$(q -c "select to_regprocedure('public.zeus_projektslut_granskningsvillkor_402()') is not null")" = t ]; then
  q -1 -f "$REPO/supabase/rollback/402_projektslut_granskningsvillkor.sql"
fi
if [ "$(q -c "select to_regclass('public.zeus_projektslut_granskarbindning_398') is not null")" = t ]; then
  q -1 -f "$REPO/supabase/rollback/398_projektslut_granskarbevis.sql"
fi
if [ "$(q -c "select to_regclass('public.zeus_projektslut_kravunderlag_397') is not null")" = t ]; then
  q -1 -f "$REPO/supabase/rollback/397_projektslut_kravunderlag.sql"
fi
if [ "$(q -c "select to_regclass('public.zeus_projektslut_granskning_394') is not null")" = t ]; then
  q -1 -f "$REPO/supabase/rollback/394_projektslut_attestoverlamning.sql"
fi
# 393 bygger på denna fixtur. Det äldre 392-provet ska se sin exakta originalfunktion.
if [ "$(q -c "select to_regclass('public.zeus_besok_prov_393') is not null")" = t ]; then
  q -1 -f "$REPO/supabase/rollback/393_elpriskollen_mottagarkvitto.sql"
fi
if [ "$(q -c "select to_regclass('public.zeus_projektslut_prov_392') is null")" = t ]; then
  q -1 -f "$REPO/supabase/migrations/392_projektslut_verifierare.sql"
fi
if [ "$(q -c "select to_regclass('public.zeus_projektledare_arbete_390') is null")" = t ]; then
  utan390=$(tjanst <<'SQL'
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
SQL
)
  krav "$utan390" idle
  q -1 -f "$MIG"
fi
skapa_fixture() {
  q -v "agare=$AGARE" -v "kriterier=$KRAV" -v "kvitto_fixture=$FIXTURE" \
    -v "projekt=$P" -v "produktkrav=$1" -f "$DIR/projektslut_verifierare_392.sql"
}
skapa_fixture true > "$TMP/krav140.json"
(cd "$REPO" && python3 - "$TMP/krav140.json" <<'PY140'
import json
from pathlib import Path
import sys

from cloud.projektslut_prov import run_case
from cloud.test_projektslut_prov import LocalRunner

claim = json.loads(Path(sys.argv[1]).read_text())
underlag = claim['underlag']
assert claim['code'] == 'claimed' and underlag['kravversion'] == 1
assert type(underlag['krav_id']) is int and underlag['krav_id'] > 0
report = run_case(underlag, Path('/isolerad-produkt'), claim['team_id'],
                  signatur=claim['signatur'], invoke=LocalRunner())
assert report['code'] == 'mottagarkvitto_saknas', report
assert [row['status'] for row in report['fynd']] == ['pass', 'pass', 'pass', 'unknown', 'pass']
print(f"392: produktkrav v1 med krav_id={underlag['krav_id']} gav fem fynd, mottagarkvittot saknas.")
PY140
)
skapa_fixture false

if [ -r "$REPO/supabase/migrations/393_elpriskollen_mottagarkvitto.sql" ]; then
  sh "$DIR/elpriskollen_mottagarkvitto_393.sh" "$DB" "$P"
fi

vanta_pa_las() {
  i=0
  while [ "$(q -c "select exists(select from pg_stat_activity where datname=current_database() and application_name='$1' and wait_event='PgSleep')")" != t ]; do
    i=$((i + 1))
    [ "$i" -lt 50 ] || fel 'tjänstesessionen tog aldrig förväntat lås'
    sleep 0.1
  done
}

APP="zeus-392-forsta-$$"
PGAPPNAME="$APP" tjanst > "$TMP/forsta.json" <<'SQL' &
select public.zeus_projektslut_hamta_392(:'projekt'::uuid);
select pg_sleep(8);
SQL
HALLARE=$!
vanta_pa_las "$APP"
parallell=$(tjanst <<'SQL'
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
SQL
)
wait "$HALLARE"
krav "$parallell" idle
gallande_lease=$(tjanst <<'SQL'
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
SQL
)
krav "$gallande_lease" busy

# Filen är resultat från SQL, inte ett JSON-ärende som köraren har hittat på.
las_claim() {
  python3 -c 'import json,sys,uuid; d=json.load(sys.stdin); assert d["code"] == "claimed"; print(uuid.UUID(d[sys.argv[1]]))' "$1" < "$2"
}
ARANDE=$(las_claim arende_id "$TMP/forsta.json")
FORSTA=$(las_claim lease "$TMP/forsta.json")
fornyad=$(tjanst -v "arende=$ARANDE" -v "lease=$FORSTA" <<'SQL'
select public.zeus_projektslut_fornya_392(:'arende'::uuid, :'lease'::uuid)->>'code';
SQL
)
krav "$fornyad" renewed

BUDGET_APP="zeus-392-budget-$$"
PGAPPNAME="$BUDGET_APP" tjanst > "$TMP/budget-lock.log" <<'SQL' &
select pg_advisory_xact_lock(hashtext('zeus_byggorder_budget'), hashtext(:'projekt'));
select pg_sleep(8);
SQL
BUDGET_HALLARE=$!
vanta_pa_las "$BUDGET_APP"
budgetutfall=$(tjanst -v "arende=$ARANDE" -v "lease=$FORSTA" <<'SQL'
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
select public.zeus_projektslut_fornya_392(:'arende'::uuid, :'lease'::uuid)->>'code';
select public.zeus_projektslut_rapportera_392(:'arende'::uuid, :'lease'::uuid, '{}'::jsonb)->>'code';
SQL
)
wait "$BUDGET_HALLARE"
krav "$budgetutfall" "$(printf '%s\n' idle lost lost)"
q -v "arende=$ARANDE" <<'SQL'
update public.zeus_projektslut_prov_392 set lease_till=clock_timestamp()-interval '1 second' where arende_id=:'arende'::uuid;
SQL
kor_omtag() (
  cd "$REPO"
  python3 - "$DB" "$P" "$ARANDE" "$FORSTA" <<'PY'
from datetime import datetime, timedelta
import json
from pathlib import Path
import subprocess
import sys

from cloud import test_projektslut_prov as fixture
from cloud.projektslut_prov import run_case
from scripts import projektslut_verifierare as arbetare

db, project, issue, first_lease = sys.argv[1:]
statements = {
    arbetare.GET: "select public.zeus_projektslut_hamta_392(:'p_projekt'::uuid)",
    arbetare.RENEW: "select public.zeus_projektslut_fornya_392(:'p_arende'::uuid, :'p_lease'::uuid)",
    arbetare.REPORT: ("select public.zeus_projektslut_rapportera_392("
                      ":'p_arende'::uuid, :'p_lease'::uuid, :'p_rapport'::jsonb)"),
}
calls = []


def sql(statement, args=None):
    command = ['psql', '-XAtq', '-v', 'ON_ERROR_STOP=1', '-d', db]
    for key, value in (args or {}).items():
        encoded = json.dumps(value, ensure_ascii=False) if isinstance(value, dict) else value
        command.extend(('-v', f'{key}={encoded}'))
    transaction = (
        "begin;\nset local role service_role;\n"
        "set local request.jwt.claims to '{\"role\":\"service_role\"}';\n"
        f"{statement};\ncommit;\n"
    )
    return subprocess.run(command, input=transaction, capture_output=True, check=True, text=True).stdout.strip()


def rpc(name, data):
    result = json.loads(sql(statements[name], data))
    calls.append((name, data, result))
    if name == arbetare.REPORT and result['code'] == 'recorded':
        raise ConnectionError('Tappat transportkvitto efter riktig databascommit.')
    return result


def probe(claim, checkout, team, _renew):
    assert claim['arende_id'] == issue
    assert claim['lease'] != first_lease
    assert claim['team_id'] == team == fixture.TEAM
    assert claim['underlag']['kravversion'] == 0
    assert claim['underlag']['produktkrav'] is None
    start = datetime.fromisoformat(sql(
        """select to_char(clock_timestamp() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')"""
    ))
    fixture.TIDER = tuple(
        (start + timedelta(microseconds=i)).strftime('%Y-%m-%dT%H:%M:%S.%fZ') for i in range(4)
    )
    result = run_case(claim['underlag'], checkout, team, signatur=claim['signatur'], invoke=fixture.LocalRunner())
    assert result['code'] == 'mottagarkvitto_saknas', result
    assert result['release']['sha'] == claim['underlag']['slutlig_mergad_sha']
    assert [row['status'] for row in result['fynd']] == ['pass', 'pass', 'pass', 'unknown', 'pass']
    old = {'p_arende': issue, 'p_lease': first_lease}
    assert rpc(arbetare.RENEW, old)['code'] == 'lost'
    assert rpc(arbetare.REPORT, old | {'p_rapport': result})['code'] == 'lost'
    def prova_ogiltig_rapport(report, message):
        try:
            sql(statements[arbetare.REPORT],
                {'p_arende': issue, 'p_lease': claim['lease'], 'p_rapport': report})
        except subprocess.CalledProcessError as error:
            assert message in error.stderr, error.stderr
        else:
            raise AssertionError('Ett obundet rapportfält accepterades.')

    findings = [row.copy() for row in result['fynd']]
    findings[3]['status'] = 'pass'
    prova_ogiltig_rapport(result | {'fynd': findings}, 'ofullständigt eller felbundet kriterium')
    for field, invalid in [('project_id', None), ('repo_id', '0'), ('team_id', 'team_Annat')]:
        release = result['release'] | {field: invalid}
        prova_ogiltig_rapport(result | {'release': release}, 'fynden saknar aktuell fall- och releasebindning')
    return result


result = arbetare.once(project, Path('/isolerad-produkt'), fixture.TEAM, rpc, probe=probe)
assert result == {'code': 'already_recorded', 'arende_id': issue, 'utfall': 'mottagarkvitto_saknas'}, result
assert [reply['code'] for _, _, reply in calls] == [
    'claimed', 'renewed', 'lost', 'lost', 'recorded', 'already_recorded',
], calls
PY
)
kor_omtag
sparat=$(q -v "arende=$ARANDE" <<'SQL'
select w.forsok=2 and w.lease is null and w.nasta_at='infinity'::timestamptz and w.resultat#>>'{fynd,3,status}'='unknown'
  and exists (select from zeus_arende h where h.id=w.omtag_id and h.kalla='projektslut_omtag' and h.status='oppen')
  and a.status='oppen' and b.levererad_kravbindning is null
  and (select count(*)=1 and bool_and(data->'project_requirements_verified'='false'::jsonb) from agent_events
       where event_type='projektslut_provat_392' and data->>'arende_id'=w.arende_id::text)
from zeus_projektslut_prov_392 w join zeus_arende a on a.id=w.arende_id
  join zeus_projektbyggen b on b.project_id=w.project_id
where w.arende_id=:'arende'::uuid;
SQL
)
krav "$sparat" t
oforandrad_release=$(tjanst <<'SQL'
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
SQL
)
krav "$oforandrad_release" busy

# Kontrollera att bindningen stoppar inaktuellt arbete även när omtaget är förfallet.
hinder=$(q -v "arende=$ARANDE" -v "projekt=$P" -v "agare=$AGARE" <<'SQL'
begin;
update zeus_projektslut_prov_392 set nasta_at=clock_timestamp()-interval '1 second' where arende_id=:'arende'::uuid;
savepoint paus;
select set_config('request.jwt.claims', :'agare', true) as satt \gset
update board_projects set status='pausad' where id=:'projekt'::uuid;
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
rollback to paus;
savepoint plan;
update zeus_projektledare_arbete_390 set plan_sha=repeat('f',64) where project_id=:'projekt'::uuid;
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
rollback to plan;
select set_config('request.jwt.claims', :'agare', true) as satt \gset
select public.zeus_projekt_satt_produktkrav(:'projekt'::uuid, '["Nytt beslutat krav."]','[]','[]','agaren') as satt \gset
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
rollback;
SQL
)
krav "$hinder" "$(printf '%s\n' idle idle idle)"

OMTAG=$(q -v "arende=$ARANDE" <<'SQL'
select omtag_id from public.zeus_projektslut_prov_392 where arende_id=:'arende'::uuid;
SQL
)
q -v "arende=$ARANDE" <<'SQL'
update public.zeus_projektslut_prov_392 set nasta_at=clock_timestamp()-interval '1 second' where arende_id=:'arende'::uuid;
SQL
aktivt_ansprak=$(tjanst <<'SQL'
select public.zeus_projektslut_hamta_392(:'projekt'::uuid)->>'code';
SQL
)
krav "$aktivt_ansprak" claimed
krav "$(q -v "arende=$ARANDE" <<'SQL'
select lease is not null and lease_till>clock_timestamp() from public.zeus_projektslut_prov_392 where arende_id=:'arende'::uuid;
SQL
)" t
q -1 -f "$REPO/supabase/rollback/392_projektslut_verifierare.sql"
aterstallning=$(q -v "arende=$ARANDE" -v "projekt=$P" -v "omtag=$OMTAG" <<'SQL'
select to_regclass('public.zeus_projektslut_prov_392') is null
  and to_regprocedure('public.zeus_projektslut_hamta_392(uuid)') is null
  and exists (select from zeus_projektledare_arbete_390 where project_id=:'projekt'::uuid
              and arende_id=:'arende'::uuid and lage='vantar_slutbevis')
  and exists (select from zeus_arende where id=:'arende'::uuid and status in ('oppen','pagar'))
  and exists (select from zeus_arende where id=:'omtag'::uuid and kalla='projektslut_omtag' and status='oppen')
  and count(*)=1 and bool_and((e.data->>'forsok')::int=3)
  and bool_and(e.data->'resultat'->>'code'='mottagarkvitto_saknas')
  and bool_and(not (e.data ?| array['lease','lease_till','senaste_lease']))
from agent_events e where e.event_type='projektslut_aterstallt_392' and e.data->>'arende_id'=:'arende';
SQL
)
krav "$aterstallning" t
q -1 -f "$REPO/supabase/migrations/392_projektslut_verifierare.sql"
krav "$(q -c 'select count(*) from public.zeus_projektslut_prov_392')" 0
kor_omtag
samma_omtag=$(q -v "arende=$ARANDE" -v "omtag=$OMTAG" <<'SQL'
select w.forsok=1 and w.omtag_id=:'omtag'::uuid
  and (select count(*)=1 from zeus_arende
       where kalla='projektslut_omtag' and underlag->>'ursprungligt_arende'=w.arende_id::text)
  and (select count(*)=2 from agent_events
       where event_type='projektslut_provat_392' and data->>'arende_id'=w.arende_id::text)
from zeus_projektslut_prov_392 w where w.arende_id=:'arende'::uuid;
SQL
)
krav "$samma_omtag" t
printf '%s\n' '392: fryst 118-ärende passerade riktig 390-kö och provadapter. Samtidiga lease, omtag, replay, budgetlås, paus, ändrad plan, nya krav och återställning kontrollerade.'
