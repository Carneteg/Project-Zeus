#!/bin/sh
# Projektanalysens databasgrind mot workern (granskningen av projektanalysen, L5): en completed baslinje prövas av
# 319:s trigger zeus_projektanalys_ur_uppdrag i en riktig PG, och workerns logga_baslinje_provning läser grindens
# händelser med samma frågeform som mot PostgREST (tests/db/projektanalys_grind_319.py). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. Allt i en transaktion som rullas tillbaka.
# $1 kedjans databas (mall, utan 319), $2 319:s migration (kedjan har 319 bara i kastbara kopior; drift har den).
# Fallen, i samma projekt och omgång genom den riktiga vägen (zeus_projektanalys_begar och statusbytet):
#   sparad:  en giltig rapport ger projektanalys_sparad och en rad i zeus_projektanalys; workern loggar sparad med
#            samma analys_id och version.
#   nekad:   ogiltig JSON ger projektanalys_nekad med felkoden 22P02 och en fast orsak, och ingen ny rapport; workern
#            loggar nekad med samma kod och orsak.
#   versal:  samma giltiga rapport under ett mål med versala hexsiffror i projektets uuid nekas av triggern (den läser
#            bara gemena) och sparar inget. Godtar workern målet som baslinje loggar den nekad, aldrig sparad; annars
#            läser den inget.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
M319=${2:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo 'projektanalysens grind kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_pagrind_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "PA-grind FEL: $1" >&2; exit 1; }
[ -n "$M319" ] || fel '319 saknas'
createdb --template="$BASE" -- "$DB"
$Q -d "$DB" -f "$M319" >/dev/null 2>&1 || fel '319 gick inte att köra i kopian'
test "$($Q -At -d "$DB" -c "select count(*) from pg_trigger where tgname = 'zeus_projektanalys_ur_uppdrag_z319' and tgenabled = 'O'")" = 1 \
  || fel '319:s trigger saknas'

cat > "$TMP/fall.sql" <<'SQL'
begin;
create temp table prov_pa (namn text primary key, task_id uuid, goal text);
do $f$
declare
  p uuid; t uuid; g text; v_mall int;
  v_rapport jsonb; v_framtid jsonb; v_gap jsonb; v_svar text;
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet');
  v_mall := (zeus_promptmall('projekt_baseline')).version;
  insert into board_projects (name, thesis, status) values ('Grind PA', 'Prov för projektanalysens grind.', 'aktiv') returning id into p;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep') on conflict (project_id) do nothing;
  insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) values (p, false, 1, now() + interval '1 day')
    on conflict (project_id) do update set behovs = false, omgang = 1, retry_at = now() + interval '1 day';
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values
    (p, 1, 'repo', 'README.md', repeat('a', 40),
     E'# Grind PA\nGrundarbeslut 4: appen är gratis för alla medlemmar.\nPiloten körs med tio testare i Göteborg.\nAppen har inga betalande kunder ännu.', true),
    (p, 1, 'repo', 'package.json', repeat('b', 40), '{"dependencies": {"next": "15.0.0", "@supabase/supabase-js": "2.45.0"}}', true),
    (p, 1, 'struktur', '(struktur)', null, E'README.md\npackage.json\nsrc/index.ts', true);
  perform set_config('zeus.forstaelse_fn', '', true);
  -- Rapporten ur 319:s självtest (zeus_selftest_rapport_uppfoljning_319), som klarar baslinje-, framtids- och
  -- avsiktskontrollen.
  v_rapport := jsonb_build_object(
    'projektets_namn', 'Grind PA',
    'primart_syfte', jsonb_build_object('text', 'En gratis app i pilot.',
      'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'appen är gratis för alla medlemmar'))),
    'teknisk_stack', jsonb_build_array(jsonb_build_object('text', 'Next och Supabase.',
      'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'package.json', 'citat', '"next": "15.0.0", "@supabase/supabase-js"')))),
    'nuvarande_status', jsonb_build_object('procent', 30, 'fas', 'Pilot', 'text', 'Piloten körs.',
      'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare i Göteborg')),
      'saknas', jsonb_build_array()),
    'risker', jsonb_build_array(jsonb_build_object('text', 'Inga betalande kunder.',
      'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Appen har inga betalande kunder ännu')))),
    'integration', jsonb_build_object('typ', 'fristaende', 'text', 'Egen app.',
      'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare'))),
    'admin_sida', jsonb_build_object('finns', false, 'text', 'Ingen adminsida i strukturen.'),
    'action_plan', jsonb_build_array(jsonb_build_object('nr', 1, 'text', 'Mät piloten.'), jsonb_build_object('nr', 2, 'text', 'Intervjua.'),
                                     jsonb_build_object('nr', 3, 'text', 'Fråga ägaren om avsikten.')),
    'nulage', jsonb_build_object(
      'finns', jsonb_build_array(jsonb_build_object('text', 'En app i pilot.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare i Göteborg')))),
      'hinder_for_intakt', jsonb_build_array(jsonb_build_object('text', 'Gratis enligt grundarbeslutet.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 4: appen är gratis'))))),
    'oppna_fragor', jsonb_build_array('Vad är målet med tillväxten?'),
    'agarens_avsikt', jsonb_build_object(
      'syfte', 'okänt – fråga ägaren', 'malgrupp', 'okänt – fråga ägaren',
      'intaktsmodell', jsonb_build_object('text', 'Gratis för alla medlemmar (grundarbeslut 4).',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 4: appen är gratis för alla medlemmar'))),
      'tillvaxtmal', 'okänt – fråga ägaren', 'exit_agande', 'okänt – fråga ägaren', 'marknadsposition', 'okänt – fråga ägaren',
      'framgang', 'okänt – fråga ägaren', 'hemsida', 'okänt – fråga ägaren', 'adminsida', 'okänt – fråga ägaren'));
  v_framtid := jsonb_build_object('intaktsmodell', jsonb_build_object('vem_betalar', 'Ingen användare betalar',
    'for_vad', 'Appen är gratis', 'pris_ungefar', '0 kr'), 'intakt_3m_sek', 0, 'intakt_12m_sek', 0,
    'malkund', 'okänt – fråga ägaren', 'aldrig', jsonb_build_array('En betalvägg för medlemmarna'), 'karaktar', 'Gratis app.');
  v_gap := jsonb_build_array(
    jsonb_build_object('nr', 1, 'steg', 'Mät aktiva testare', 'flyttar', 'validering', 'utfall', 'Veckoaktiva', 'klass', 'A'),
    jsonb_build_object('nr', 2, 'steg', 'Publicera hemsidan med väntelista', 'flyttar', 'validering', 'utfall', 'Anmälningar', 'klass', 'A'),
    jsonb_build_object('nr', 3, 'steg', 'Intervjua fem medlemmar', 'flyttar', 'validering', 'utfall', 'Behov', 'klass', 'B'));
  v_svar := E'Motivering.\n```json\n' || jsonb_build_object('rapport', v_rapport, 'framtid', v_framtid, 'gap', v_gap)::text || E'\n```';

  -- sparad
  t := zeus_projektanalys_begar(p, null);
  update agent_tasks set status = 'completed', result = v_svar where id = t;
  insert into prov_pa select 'sparad', t, goal from agent_tasks where id = t;
  -- nekad
  t := zeus_projektanalys_begar(p, null);
  update agent_tasks set status = 'completed', result = E'Motivering.\n```json\n{"rapport": inte json}\n```' where id = t;
  insert into prov_pa select 'nekad', t, goal from agent_tasks where id = t;
  -- versal: samma mål med projektets uuid i versaler, lagt som begar lägger det (zeus.forstaelse_fn).
  g := replace((select goal from agent_tasks where id = t), p::text, upper(p::text));
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into agent_tasks (goal, workspace_id) values (g, (select id from zeus_workspaces where slug = 'zeus')) returning id into t;
  perform set_config('zeus.forstaelse_fn', '', true);
  update agent_tasks set status = 'completed', result = v_svar where id = t;
  insert into prov_pa select 'versal', t, goal from agent_tasks where id = t;
end $f$;
-- En rad per fall: namnet, målets början (för workerns markörprov), rapporterna med uppdragets task_id och grindens
-- händelser för uppdraget.
select json_build_object('namn', x.namn, 'task_id', x.task_id, 'goal', left(x.goal, 200),
         'rapporter', (select coalesce(json_agg(json_build_object('id', a.id, 'version', a.version) order by a.version), '[]')
                         from zeus_projektanalys a where a.task_id = x.task_id),
         'handelser', (select coalesce(json_agg(json_build_object('task_id', e.task_id, 'event_type', e.event_type, 'data', e.data,
                                                                  'created_at', e.created_at) order by e.id), '[]')
                         from agent_events e where e.task_id = x.task_id
                          and e.event_type in ('projektanalys_nekad', 'projektanalys_sparad')))::text
  from prov_pa x order by x.namn;
rollback;
SQL
$Q -At -d "$DB" -f "$TMP/fall.sql" >"$TMP/fall.json" 2>"$TMP/fall.err" || fel "fallen kunde inte köras: $(grep ERROR "$TMP/fall.err" | head -1)"
test "$(grep -c '^{' "$TMP/fall.json")" = 3 || fel "fallen gav inte tre rader: $(head -c 400 "$TMP/fall.json")"
python3 "$DIR/projektanalys_grind_319.py" <"$TMP/fall.json" || fel 'workerns läsning av grinden stämmer inte med triggern'
echo 'antal 3'
