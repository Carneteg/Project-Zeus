-- Ordinarie underlagssvep och analys efter att den lokala G0-idén har fått mandat.
-- Modellens två svar är syntetiska. Källutdrag, claim, omtag och beslutskö skapas av Zeus.
\set ON_ERROR_STOP on
do $guard$
begin
  if current_database() <> 'zeus_selftest_g0_med_produkttester'
     or current_setting('zeus.g0_fixture', true) is distinct from 'local-only'
     or inet_server_addr() is not null
     or to_regclass('supabase_migrations.schema_migrations') is not null then
    raise exception 'Baslinjeprovet kräver mandatprovets lokala kastbara projektkopia';
  end if;
end $guard$;
set statement_timeout = '30s';
set zeus.moln_dispatch_av = '1';

select m.project_id as projekt, m.board_sha as board_sha
from zeus_projektmandat m join zeus_ideer i on i.id = m.ide_id
where i.titel = 'G0 lokalt vattenstånd' and i.status = 'godkand' and m.project_id = i.project_id \gset
select id as worker from agent_workers where name = 'g0-mandat-fixture' \gset

create function pg_temp.bekrafta(villkor boolean, krav text)
returns void language plpgsql as $$
begin
  if villkor is not true then raise exception 'G0 baslinje: %', krav; end if;
end $$;

select zeus_projektforstaelse_svep();
select pg_temp.bekrafta(exists (
  select 1 from zeus_projekt_utdrag where project_id = :'projekt'::uuid
    and sokvag = 'ide/kort' and last and text like '%Vattenstånd i centimeter visas%'
    and text like '%Badtemperatur i grader Celsius visas med mättid och ort%' and text like '%Saknad data visas tydligt%'
), 'svepet gav inte ett läst källutdrag med mandatets tre låsta krav');
select id as forsta from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :'projekt' || ']%'
  and status = 'pending' \gset

create function pg_temp.modellsvar(p_fel_citat boolean) returns text language sql as $$
  select E'Kort motivering.\n```json\n' || jsonb_build_object(
    'rapport', jsonb_build_object('format', 'kort_v1', 'projektets_namn', 'G0 lokalt vattenstånd',
      'nulage', jsonb_build_object('finns', jsonb_build_array(
        jsonb_build_object('text', 'Idén är godkänd men inget är byggt: det finns inget repo och inga ägarfiler.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'Projektet har inget läsbart repo och inga ägarfiler; det här är dess underlag.'))),
        jsonb_build_object('text', 'Mandatet kräver att vattenståndet visas i centimeter.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'Vattenstånd i centimeter visas'))),
        jsonb_build_object('text', 'Mandatet kräver att badtemperatur i grader Celsius, mättid och ort går att se.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat',
            case when p_fel_citat then 'Vattenståndet är bekräftat av tiotusen betalande användare.'
                 else 'Badtemperatur i grader Celsius visas med mättid och ort' end))))),
      'action_plan', jsonb_build_array(
        jsonb_build_object('nr', 1, 'text', 'Teknisk specifikation och databasdesign. Klart när båda ligger under docs/.'),
        jsonb_build_object('nr', 2, 'text', 'Prioriterad arbetslista för fas 1. Klart när den är ordnad efter beroenden.')),
      'oppna_fragor', jsonb_build_array('Vilken mätort ska prioriteras?', 'Vilket är projektets syfte enligt dig?'),
      'agarens_avsikt', jsonb_build_object('syfte', 'okänt – fråga ägaren', 'malgrupp', 'okänt – fråga ägaren',
        'intaktsmodell', 'okänt – fråga ägaren', 'tillvaxtmal', 'okänt – fråga ägaren', 'exit_agande', 'okänt – fråga ägaren',
        'marknadsposition', 'okänt – fråga ägaren', 'framgang', 'okänt – fråga ägaren', 'hemsida', 'okänt – fråga ägaren',
        'adminsida', 'okänt – fråga ägaren')),
    'framtid', jsonb_build_object('format', 'kort_v1', 'malkund', 'okänt – fråga ägaren',
      'intaktsmodell', jsonb_build_object('vem_betalar', 'okänt – fråga ägaren', 'for_vad', 'okänt – fråga ägaren',
                                          'pris_ungefar', 'okänt – fråga ägaren'),
      'intakt_3m_sek', null, 'intakt_12m_sek', null, 'aldrig', jsonb_build_array('Inga externa effekter utan mandat'),
      'karaktar', 'Kompletteras av ägaren'),
    'gap', jsonb_build_array(
      jsonb_build_object('nr', 1, 'steg', 'Teknisk specifikation och databasdesign', 'utfall', 'Specifikation som textdokument',
        'flyttar', 'validering', 'typ', 'bygg', 'klass', 'A', 'arbetsform', 'isolerad', 'kraver', '[]'::jsonb,
        'avsikt', '[]'::jsonb, 'vantar_pa', '[]'::jsonb)))::text || E'\n```'
$$;

-- Workerns behörighet används även när felcitatet avsiktligt slutför det första analysuppdraget.
create function pg_temp.svara(uppdrag uuid, arbetare uuid, fel_citat boolean)
returns void language plpgsql as $$
begin
  if not exists (select 1 from claim_specific_task_ws(arbetare, array['zeus'], uppdrag) where id = uppdrag) then
    raise exception 'G0 baslinje: workern kunde inte ta analysuppdrag %', uppdrag;
  end if;
  update agent_tasks set status='running', started_at=clock_timestamp()
  where id=uppdrag and claimed_by=arbetare;
  if not found then raise exception 'G0 baslinje: workern kunde inte starta sitt analysuppdrag'; end if;
  update agent_tasks set status='completed', result=pg_temp.modellsvar(fel_citat), completed_at=clock_timestamp()
  where id=uppdrag and claimed_by=arbetare and status='running';
  if not found then raise exception 'G0 baslinje: workern kunde inte slutföra sitt analysuppdrag'; end if;
end $$;

set role service_role;
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select pg_temp.svara(:'forsta'::uuid, :'worker'::uuid, true);
reset role;
select set_config('request.jwt.claims', '', false);
select (data->>'nytt_uppdrag')::uuid as omtag from agent_events
where task_id=:'forsta'::uuid and event_type='baslinje_omforsok_386'
  and (data->>'forsok')::int=2 and (data->>'skal') like '%citat%' \gset
select pg_temp.bekrafta(exists (
  select 1 from agent_tasks where id=:'omtag'::uuid and status='pending'
    and goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :'projekt' || ']%'
    and goal like '%FÖRRA KORTA FÖRSÖKET NEKADES%'
) and not exists (select 1 from zeus_projektanalys where project_id=:'projekt'::uuid)
  and not exists (select 1 from zeus_agarbeslut where project_id=:'projekt'::uuid and bunt='baslinje'),
  'ett felcitat ska ge ett nytt uppdrag med felorsaken och vänta med baslinjebeslutet');
select pg_temp.bekrafta(zeus_baslinjehinder_fraga_270(:'projekt'::uuid) is null,
  'teknisk komplettering ska skötas internt');

set role service_role;
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select pg_temp.svara(:'omtag'::uuid, :'worker'::uuid, false);
reset role;
select set_config('request.jwt.claims', '', false);
select zeus_baslinje_omforsok_svep_386();
select zeus_projektforstaelse_svep();
select pg_temp.bekrafta((
  select count(*) = 1 from zeus_projektanalys a join zeus_agarbeslut b on b.id=a.agarbeslut_id
  where a.project_id=:'projekt'::uuid and b.project_id=a.project_id
    and a.citat=3 and a.status='vantar_svar' and b.bunt='baslinje' and b.status='vantar'
) and (select count(*)=2 from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :'projekt' || ']%')
  and exists (select 1 from zeus_projektmandat where project_id=:'projekt'::uuid and board_sha=:'board_sha'),
  'omtaget och nytt svep ska bevara mandatet och ge precis en citerad rapport med dess Proceed/Adjust-beslut');
\echo G0: samma attesterade projekt gav tre låsta krav i ide/kort. Ett felcitat gav omtag, tre korrekta citat gav en sparad baslinje och en väntande beslutsfråga.
