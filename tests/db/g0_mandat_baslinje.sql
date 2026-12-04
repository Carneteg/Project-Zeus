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
-- 408 (Tobias 2026-12-04, "kör borttagning 1–4"): ägarens ja på idékortet räknas som Proceed för projektets första
-- baslinje när den bara har byggsteg i klass A och målkunden är okänd. Beslutsraden finns och är besvarad med källan
-- agarkort_408, och målprofilen är sparad från just den citerade baslinjen.
select pg_temp.bekrafta((
  select count(*) = 1 from zeus_projektanalys a join zeus_agarbeslut b on b.id=a.agarbeslut_id
  where a.project_id=:'projekt'::uuid and b.project_id=a.project_id
    and a.citat=3 and b.bunt='baslinje'
) and exists (
  select 1 from zeus_projektanalys a join zeus_agarbeslut b on b.id=a.agarbeslut_id
   where a.project_id=:'projekt'::uuid and a.citat=3 and a.status='godkand' and b.bunt='baslinje'
     and b.status='verkstalld' and b.svar='ja' and b.svar_av like 'agarkort_408%'
     and exists (select 1 from zeus_malprofil m where m.project_id=a.project_id and m.analys_id=a.id and m.status='gallande')
) and (select count(*)=2 from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :'projekt' || ']%')
  and exists (select 1 from zeus_projektmandat where project_id=:'projekt'::uuid and board_sha=:'board_sha'),
  'omtaget och nytt svep ska bevara mandatet och ge precis en citerad rapport med dess Proceed/Adjust-beslut, besvarat av idékortets ja (agarkort_408) med en sparad målprofil');
\echo G0: samma attesterade projekt gav tre låsta krav i ide/kort. Ett felcitat gav omtag, tre korrekta citat gav en sparad baslinje vars Proceed besvarades av idékortets ja (408).

-- Fortsätt med beslutsraden från just den citerade baslinjen.
select a.id as g0_analys, a.agarbeslut_id as g0_beslut
from zeus_projektanalys a join zeus_agarbeslut b on b.id=a.agarbeslut_id
where a.project_id=:'projekt'::uuid and a.citat=3
  and b.project_id=a.project_id and b.bunt='baslinje' \gset

begin;
-- Efter 408:s Proceed är startprofilen den gällande målprofilen (inte 332:s provisoriska utkast). I detta prov står
-- den ordinarie planinställningen av.
select pg_temp.bekrafta((zeus_startprofil_332(:'projekt'::uuid)).status='gallande'
  and (zeus_startprofil_332(:'projekt'::uuid)).analys_id=:'g0_analys'::uuid
  and zeus_startklar_332(:'projekt'::uuid)
  and (zeus_installning('bygge.planera_auto') #>> '{}')='false'
  and (select count(*)=1 from zeus_malprofil where project_id=:'projekt'::uuid),
  'startprofilen ska vara den gällande målprofilen från den citerade baslinjen; automatiken är av');

-- Ägarclaims i direkt SQL (utan authenticator) ändrar inget: beslutet är redan besvarat och låst (317), och
-- målprofilen står kvar som den är.
create function pg_temp.neka_falsk_proceed(beslut uuid)
returns void language plpgsql as $$
begin
  perform zeus_agarbeslut_svara(beslut, 'ja', null);
  raise exception 'G0: ägarclaims i direkt SQL gick igenom utan authenticator';
exception when raise_exception then
  if sqlerrm not like 'zeus_spärr: bara ägaren svarar på baslinjen%'
     and sqlerrm not like 'zeus_spärr: frågan är redan besvarad%' then raise; end if;
end $$;

set local role authenticated;
select set_config('request.jwt.claims', :'g0_fixture_owner_claims', true) as satt \gset
select pg_temp.neka_falsk_proceed(:'g0_beslut'::uuid);
reset role;
select set_config('request.jwt.claims', '', true) as satt \gset
select pg_temp.bekrafta(exists (select 1 from zeus_agarbeslut where id=:'g0_beslut'::uuid and status='verkstalld'
                                  and svar='ja' and svar_av like 'agarkort_408%')
  and (select count(*)=1 from zeus_malprofil where project_id=:'projekt'::uuid),
  'försöket med falsk SQL-session ändrade beslutet eller målprofilen');

-- Proceed (408:s, med idékortets ja) sparade den exakta målprofilen genom samma svarsväg som ägarens Proceed.
select pg_temp.bekrafta((
  select count(*)=1 from zeus_malprofil m
  join zeus_projektanalys a on a.id=m.analys_id and a.project_id=m.project_id
  join zeus_agarbeslut b on b.id=a.agarbeslut_id and b.project_id=m.project_id
  where m.project_id=:'projekt'::uuid and m.analys_id=:'g0_analys'::uuid and b.id=:'g0_beslut'::uuid
    and m.status='gallande' and m.kalla='agare_proceed' and m.profil=a.framtid and m.gap=a.gap
    and a.status='godkand' and a.godkand_kalla='beslutskon' and b.status='verkstalld'
    and b.svar='ja' and b.svar_av like 'agarkort_408%'
    and m.intakt_3m_sek is null and m.intakt_12m_sek is null
) and zeus_projekt_baslinje_godkand(:'projekt'::uuid)
  and not exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'projekt' || ']%')
  and zeus_nasta_plan_hinder(:'projekt'::uuid) like '%bygge.planera_auto är av%',
  'ägarsvaret ska spara den exakta målprofilen och respektera avstängd planering');

-- Testar den befintliga inställningen påslagen i just den kastbara klonen.
-- Inga plan-, order- eller repoobjekt läggs in för hand.
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select pg_temp.bekrafta(zeus_nasta_plan_hinder(:'projekt'::uuid) is null,
  'planering hindras i den positiva klonen: ' || coalesce(zeus_nasta_plan_hinder(:'projekt'::uuid), 'okänt'));
select zeus_byggplan_planera() as g0_planering \gset
commit;

-- Nästa ordinarie svep ser det första uppdraget efter commit.
begin;
select zeus_byggplan_planera();
select pg_temp.bekrafta((
  select count(*)=1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || :'projekt' || ']%'
) and exists (
  select 1 from agent_tasks t join agent_events e on e.task_id=t.id join zeus_workspaces w on w.id=t.workspace_id
  where t.id=:'g0_planering'::uuid and t.status='pending' and w.slug='zeus'
    and t.goal like '[TEXTLÄGE] [BYGGPLAN ' || :'projekt' || '] [KLASS:skriva] [KRITISK] %'
    and t.goal like '%vattenstånd och badtemperatur%'
    and t.goal like '%[BASELINE ' || :'g0_analys' || ']%'
    and t.goal like '%"repo_last": false%' and t.goal like '%"repo_orsak": "repo_saknas"%'
    and e.event_type='byggplan_planering' and e.data->>'project_id'=:'projekt' and e.data->>'klass'='A'
) and zeus_projekt_kallrepo(:'projekt'::uuid) is null
  and not exists (select 1 from zeus_byggplaner where project_id=:'projekt'::uuid)
  and not exists (select 1 from zeus_byggorder where project_id=:'projekt'::uuid),
  'svepet ska köa exakt en A-planering med samma baslinje och båda mätvärdena, utan repo, plan eller order');
commit;
\echo G0: Proceed genom idékortets ja (408) sparade samma projekts målprofil. Automatiken av gav ingen planering. Lokalt påslagen automatik gav exakt ett A-planeringsuppdrag, inget repokvitto, ingen order.
