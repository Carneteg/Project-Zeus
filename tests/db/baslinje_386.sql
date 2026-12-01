-- 386: en nekad baslinjeanalys görs om med nejets skäl som underlag, högst två gånger, och blir sedan ett ärende hos
-- claude. Körs av tests/db/baslinje_386.sh på en kastbar kopia av en driftlik databas med 386 installerad, utan en
-- omslutande transaktion: varje sats är en egen transaktion, som i drift, där begar lägger uppdraget och workern svarar
-- i en senare transaktion (triggern lämnar ett uppdrag som svaras i samma transaktion åt svepet). Kopian kastas.
-- Fixturen är ett idéprojekt utan repo, i Lokal pantinsamlings form (drift 2026-11-27): utdragen ide/kort och
-- ide/efterfragan i omgång 1 och den korta mallen (kort_v1). Svaren är pantinsamlingens svar 441d2921 med samma citat.
-- Analysuppdragen läggs av den riktiga zeus_projektanalys_begar och svaren prövas av den riktiga
-- zeus_projektanalys_ur_uppdrag (triggern när uppdraget blir completed).
\set ON_ERROR_STOP on
select set_config('request.jwt.claims','',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','exekverare.molnet');
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update agent_tasks set status='cancelled' where status='pending' and goal like '[TEXTLÄGE] [PROJEKTANALYS %';

create temporary table prov386(namn text primary key, p uuid);
create function pg_temp.ok386(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '386 FEL: %', p_namn; end if;
  raise notice '386 OK: %', p_namn;
end $$;

-- Ett aktivt idéprojekt utan repo, med pantinsamlingens utdrag i omgång 1.
create function pg_temp.projekt386(p_namn text) returns uuid language plpgsql as $$
declare p uuid;
begin
  insert into board_projects (name, thesis, status) values ('Prov 386 ' || p_namn, 'Prov för 386. Rullas tillbaka.', 'aktiv')
  returning id into p;
  insert into prov386 values (p_namn, p);
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep') on conflict (project_id) do nothing;
  insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) values (p, false, 1, now() + interval '1 day')
    on conflict (project_id) do update set behovs = false, omgang = 1, retry_at = now() + interval '1 day';
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values
   (p, 1, 'ide', 'ide/kort', repeat('a', 64),
    E'Projektets godkända idé. Projektet har inget läsbart repo och inga ägarfiler; det här är dess underlag.\n'
    || E'Byggs inte i MVP: betalningar, Swish, koppling till Pantamera, chatt, ruttoptimering.\n'
    || E'Givare: hushåll i en kommun som vill bli av med pant utan eget konto.\n'
    || E'Grundtjänsten är permanent gratis för givare och lag.', true),
   (p, 1, 'ide', 'ide/efterfragan', repeat('b', 64),
    E'Efterfrågan ur idéns research (webbkällor om omvärlden, inte projektets nuläge):\n'
    || E'- belagg: Sidan beskriver ingen tjänst för hämtning hos hushåll. Betalningsvilja hos sponsorer och företag är inte belagd.; kalla: pantamera.nu\n', true);
  perform set_config('zeus.forstaelse_fn', '', true);
  return p;
end $$;

-- Pantinsamlingens svar (441d2921); det sista påståendet i nuläget citerar ide/efterfragan. Med p_pahittat är citatet
-- påhittat (står inte i utdraget).
create function pg_temp.svar386(p_pahittat boolean) returns text language sql as $$
  select E'Kort motivering.\n```json\n' || jsonb_build_object(
    'rapport', jsonb_build_object('format', 'kort_v1', 'projektets_namn', 'Lokal pantinsamling',
      'nulage', jsonb_build_object('finns', jsonb_build_array(
        jsonb_build_object('text', 'Idén är godkänd men inget är byggt: det finns inget repo och inga ägarfiler.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'Projektet har inget läsbart repo och inga ägarfiler; det här är dess underlag.'))),
        jsonb_build_object('text', 'Grundtjänsten är gratis.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/kort', 'citat', 'Grundtjänsten är permanent gratis för givare och lag.'))),
        jsonb_build_object('text', 'Betalningsvilja hos sponsorer och företag är inte belagd (omvärld, inte projektets bygge).',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat',
            case when p_pahittat then 'Tiotusen hushåll har redan anmält intresse för tjänsten.'
                 else 'Betalningsvilja hos sponsorer och företag är inte belagd.' end))))),
      'action_plan', jsonb_build_array(
        jsonb_build_object('nr', 1, 'text', 'Teknisk specifikation och databasdesign. Klart när båda ligger under docs/.'),
        jsonb_build_object('nr', 2, 'text', 'Prioriterad arbetslista för fas 1. Klart när den är ordnad efter beroenden.')),
      'oppna_fragor', jsonb_build_array('Vilken kommun ska piloten köras i?', 'Vilket är projektets syfte enligt dig?'),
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

-- Projektets senaste analysuppdrag: det som väntar, annars det senaste.
create function pg_temp.senaste386(p uuid) returns uuid language sql as $$
  select id from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
   order by (status = 'pending') desc, created_at desc, id desc limit 1
$$;

-- Workern svarar (i en senare transaktion än begar): uppdraget blir running och completed. Med p_molnet skriver
-- molnets roll statusen, som i drift.
create function pg_temp.svara386(p_task uuid, p_pahittat boolean, p_molnet boolean default false) returns void language plpgsql as $$
begin
  update agent_tasks set status = 'running', started_at = clock_timestamp() where id = p_task;
  if p_molnet then
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    set local role service_role;
  end if;
  update agent_tasks set status = 'completed', result = pg_temp.svar386(p_pahittat), completed_at = clock_timestamp()
   where id = p_task;
  if p_molnet then
    reset role;
    perform set_config('request.jwt.claims', '', true);
  end if;
end $$;

create function pg_temp.antal386(p uuid) returns int language sql as $$
  select count(*)::int from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
$$;

-- ---------------------------------------------------------------- före installationen (som pantinsamlingen 27/11)
\ir ../../supabase/rollback/386_baslinje_omforsok.sql
select pg_temp.projekt386('fore');
select set_config('prov.fore_t', zeus_projektanalys_begar((select p from prov386 where namn = 'fore'), null)::text, false);
select pg_temp.svara386(current_setting('prov.fore_t')::uuid, false);
select pg_temp.ok386(exists (select 1 from agent_events e where e.task_id = current_setting('prov.fore_t')::uuid
                               and e.event_type = 'projektanalys_nekad'
                               and e.data ->> 'orsak' = 'zeus_spärr: citatet "…" står inte i ide/efterfragan')
  and not exists (select 1 from zeus_projektanalys a where a.project_id = (select p from prov386 where namn = 'fore')),
  'före 386 nekas pantinsamlingens svar med driftens skäl (citatet står ordagrant i ide/efterfragan)');
create temporary table fore386 as
  select (select to_jsonb(t) from agent_tasks t where t.id = current_setting('prov.fore_t')::uuid) f_uppdrag,
         (select count(*) from agent_tasks) uppdrag, (select count(*) from zeus_arende) arenden,
         (select count(*) from zeus_agarbeslut) fragor;
\ir ../../supabase/migrations/386_baslinje_omforsok.sql
select pg_temp.ok386((select f_uppdrag from fore386) = (select to_jsonb(t) from agent_tasks t where t.id = current_setting('prov.fore_t')::uuid)
  and (select uppdrag from fore386) = (select count(*) from agent_tasks)
  and (select arenden from fore386) = (select count(*) from zeus_arende)
  and (select fragor from fore386) = (select count(*) from zeus_agarbeslut),
  'installationen skriver inget uppdrag, ärende eller ägarbeslut');
select pg_temp.ok386((select count(*) from zeus_selftest_baslinje_omforsok_386() where ok) = 7, 'självtestet 7/7 i provet');

-- ---------------------------------------------------------------- A: samma svar efter 386 sparas och får Proceed-frågan
select pg_temp.projekt386('A');
select set_config('prov.t', zeus_projektanalys_begar((select p from prov386 where namn = 'A'), null)::text, false);
select pg_temp.svara386(current_setting('prov.t')::uuid, false);
select pg_temp.ok386(exists (select 1 from zeus_projektanalys a join zeus_agarbeslut b on b.id = a.agarbeslut_id
                               where a.project_id = (select p from prov386 where namn = 'A') and a.status = 'vantar_svar'
                                 and a.citat = 3 and b.bunt = 'baslinje' and b.status = 'vantar')
  and not exists (select 1 from agent_events e join agent_tasks t on t.id = e.task_id
                   where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || (select p from prov386 where namn = 'A') || ']%'
                     and e.event_type in ('projektanalys_nekad', 'baslinje_omforsok_386', 'baslinje_omforsok_386_arende')),
  'A: nuläget belagt ordagrant ur ide/efterfragan godtas; rapporten sparas och ägaren får Proceed/Adjust');

-- ---------------------------------------------------------------- B: påhittat citat, två omförsök, sedan ärende
select pg_temp.projekt386('B');
select set_config('prov.b1', zeus_projektanalys_begar((select p from prov386 where namn = 'B'), null)::text, false);
select pg_temp.svara386(current_setting('prov.b1')::uuid, true, true);
select pg_temp.ok386(exists (select 1 from agent_events e where e.task_id = current_setting('prov.b1')::uuid and e.event_type = 'projektanalys_nekad')
  and pg_temp.antal386((select p from prov386 where namn = 'B')) = 2
  and (select status from agent_tasks where id = pg_temp.senaste386((select p from prov386 where namn = 'B'))) = 'pending'
  and strpos((select goal from agent_tasks where id = pg_temp.senaste386((select p from prov386 where namn = 'B'))),
             'FÖRRA KORTA FÖRSÖKET NEKADES: zeus_spärr: citatet "…" står inte i ide/efterfragan') > 0
  and exists (select 1 from agent_events e where e.task_id = current_setting('prov.b1')::uuid and e.event_type = 'baslinje_omforsok_386'
                and (e.data ->> 'forsok')::int = 2 and e.data ->> 'nytt_uppdrag' = pg_temp.senaste386((select p from prov386 where namn = 'B'))::text
                and e.data ->> 'skal' = 'zeus_spärr: citatet "…" står inte i ide/efterfragan'),
  'B: ett nej (statusen skriven av molnets roll) ger direkt ett nytt försök med nejets skäl i målet');
select set_config('prov.fraga', coalesce(zeus_baslinjehinder_fraga_270((select p from prov386 where namn = 'B'))::text, 'null'), false);
select pg_temp.ok386(current_setting('prov.fraga') = 'null'
  and not exists (select 1 from zeus_agarbeslut where project_id = (select p from prov386 where namn = 'B')),
  'B: medan omförsöket väntar ställer 270 ingen fråga');
select pg_temp.svara386(pg_temp.senaste386((select p from prov386 where namn = 'B')), true);
select pg_temp.ok386(pg_temp.antal386((select p from prov386 where namn = 'B')) = 3
  and (select status from agent_tasks where id = pg_temp.senaste386((select p from prov386 where namn = 'B'))) = 'pending',
  'B: det andra nejet ger det andra (sista) omförsöket');
select set_config('prov.b3', pg_temp.senaste386((select p from prov386 where namn = 'B'))::text, false);
select pg_temp.svara386(current_setting('prov.b3')::uuid, true);
select pg_temp.ok386(pg_temp.antal386((select p from prov386 where namn = 'B')) = 3
  and exists (select 1 from zeus_arende z where z.project_id = (select p from prov386 where namn = 'B')
                and z.kalla = 'baslinje_omforsok' and z.klass = 'arbete' and z.ansvarig = 'claude' and z.status = 'oppen'
                and z.migration = '386' and z.task_id = current_setting('prov.b3')::uuid
                and z.signatur = 'baslinje386:' || (select p from prov386 where namn = 'B') || ':1'
                and strpos(z.beskrivning, 'försöken är slut (3 av 3)') > 0
                and strpos(z.beskrivning, 'citatet "…" står inte i ide/efterfragan') > 0)
  and exists (select 1 from agent_events e where e.task_id = current_setting('prov.b3')::uuid and e.event_type = 'baslinje_omforsok_386_arende'),
  'B: efter det tredje nejet inget nytt försök utan ett ärende hos claude (klass arbete)');
select zeus_baslinjehinder_fraga_270((select p from prov386 where namn = 'B'));
select zeus_baslinjehinder_svep_270();
select pg_temp.ok386(not exists (select 1 from zeus_agarbeslut where project_id = (select p from prov386 where namn = 'B'))
  and not exists (select 1 from zeus_baslinjehinder_arenden_337 where project_id = (select p from prov386 where namn = 'B'))
  and not exists (select 1 from zeus_arende where project_id = (select p from prov386 where namn = 'B') and kalla = 'baslinjehinder'),
  'B: ingen ägarfråga "Baslinjerapport saknas" och inget 337-ärende hos codex, varken från 270 eller dess svep');
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep') = '0' and pg_temp.antal386((select p from prov386 where namn = 'B')) = 3
  and (select antal from zeus_arende where project_id = (select p from prov386 where namn = 'B') and kalla = 'baslinje_omforsok') = 1,
  'B: svepet gör inget mer med ett hanterat nej');
-- Claude rättar och beställer en ny baslinje; den sparas, och svepet löser ärendet.
select set_config('prov.t', zeus_projektanalys_begar((select p from prov386 where namn = 'B'), null)::text, false);
select pg_temp.svara386(current_setting('prov.t')::uuid, false);
select pg_temp.ok386(exists (select 1 from zeus_projektanalys a where a.project_id = (select p from prov386 where namn = 'B')), 'B: Claudes nya baslinje sparas');
select zeus_baslinje_omforsok_svep_386();
select pg_temp.ok386(exists (select 1 from zeus_arende where project_id = (select p from prov386 where namn = 'B')
                               and kalla = 'baslinje_omforsok' and status = 'lost' and stangd_at is not null),
  'B: svepet löser ärendet när en rapport har sparats');

-- ---------------------------------------------------------------- C: triggern missar, svepet tar nejet
select pg_temp.projekt386('C');
alter table agent_tasks disable trigger zeus_projektanalys_ur_uppdrag_z386;
select set_config('prov.t', zeus_projektanalys_begar((select p from prov386 where namn = 'C'), null)::text, false);
select pg_temp.svara386(current_setting('prov.t')::uuid, true);
alter table agent_tasks enable trigger zeus_projektanalys_ur_uppdrag_z386;
select set_config('prov.fraga', coalesce(zeus_baslinjehinder_fraga_270((select p from prov386 where namn = 'C'))::text, 'null'), false);
select pg_temp.ok386(pg_temp.antal386((select p from prov386 where namn = 'C')) = 1
  and current_setting('prov.fraga') = 'null'
  and not exists (select 1 from zeus_agarbeslut where project_id = (select p from prov386 where namn = 'C')),
  'C: ett nej som triggern missade ger ingen ägarfråga före svepet');
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep')::int >= 1 and pg_temp.antal386((select p from prov386 where namn = 'C')) = 2,
  'C: svepet ger ett nytt försök');
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep') = '0' and pg_temp.antal386((select p from prov386 where namn = 'C')) = 2,
  'C: ett andra svep gör inget mer');

-- ---------------------------------------------------------------- D: ett misslyckat analysuppdrag (failed) görs om
select pg_temp.projekt386('D');
select set_config('prov.d1', zeus_projektanalys_begar((select p from prov386 where namn = 'D'), null)::text, false);
update agent_tasks set status = 'running', started_at = clock_timestamp() where id = current_setting('prov.d1')::uuid;
-- Försöken är slut: uppdraget hamnar i ägarens felkö i samma uppdatering som statusen (som 154:s och 042:s väg).
do $d$ begin
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'failed', error = 'Modellsvaret nådde max_tokens.', i_felko = true, felko_at = now(),
         felko_orsak = 'Försöken är slut.'
   where id = current_setting('prov.d1')::uuid;
  perform set_config('zeus.uppdrag_fn', '', true);
end $d$;
select pg_temp.ok386(pg_temp.antal386((select p from prov386 where namn = 'D')) = 2
  and exists (select 1 from agent_events e where e.task_id = current_setting('prov.d1')::uuid and e.event_type = 'baslinje_omforsok_386'
                and e.data ->> 'skal' = 'Analysuppdraget misslyckades utan sparad rapport.'),
  'D: ett misslyckat analysuppdrag får ett nytt försök; modellens fel kopieras inte');
-- Granskningen av 4ebe2947: originalet lämnar felkön när omförsöket beställs, så att Kör igen inte ger en andra analys.
select pg_temp.ok386((select status = 'failed' and not i_felko and strpos(felko_orsak, 'Avfärdad av Zeus (386)') > 0
                        from agent_tasks where id = current_setting('prov.d1')::uuid)
  and not exists (select 1 from zeus_felko where id = current_setting('prov.d1')::uuid)
  and exists (select 1 from agent_events e where e.task_id = current_setting('prov.d1')::uuid and e.event_type = 'felko_avfarda'
                and e.data ->> 'aktor' = 'zeus' and e.data ->> 'nytt_uppdrag' = pg_temp.senaste386((select p from prov386 where namn = 'D'))::text),
  'D: originalet avfärdas ur ägarens felkö (felko_avfarda, aktör zeus) när omförsöket beställs');
do $d$ begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_felko_atgard(current_setting('prov.d1')::uuid, 'kor_igen');
  raise exception '386 FEL: D: ägarens Kör igen gick på ett avfärdat original';
exception when others then
  if sqlerrm <> 'zeus_spärr: uppdraget ligger inte i felkön' then raise; end if;
end $d$;
select pg_temp.ok386(pg_temp.antal386((select p from prov386 where namn = 'D')) = 2
  and (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || (select p from prov386 where namn = 'D') || ']%'
         and status in ('pending', 'claimed', 'running')) = 1,
  'D: Kör igen i felkön nekas (uppdraget ligger inte i felkön); bara omförsöket väntar');

-- ---------------------------------------------------------------- E: nödstoppet
select pg_temp.projekt386('E');
update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
select set_config('prov.e1', coalesce(zeus_projektanalys_begar((select p from prov386 where namn = 'E'), null)::text, 'null'), false);
select pg_temp.ok386(current_setting('prov.e1') = 'null', 'E: under nödstoppet beställs ingen analys (begar som förut)');
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
select set_config('prov.e1', zeus_projektanalys_begar((select p from prov386 where namn = 'E'), null)::text, false);
update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
select pg_temp.svara386(current_setting('prov.e1')::uuid, true);
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep') = '0'
  and pg_temp.antal386((select p from prov386 where namn = 'E')) = 1
  and not exists (select 1 from zeus_arende where project_id = (select p from prov386 where namn = 'E')),
  'E: ett nej under nödstoppet ger varken försök eller ärende');
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep')::int >= 1 and pg_temp.antal386((select p from prov386 where namn = 'E')) = 2,
  'E: efter nödstoppet ger svepet det nya försöket');

-- ---------------------------------------------------------------- F: ett fel i hanteringen stoppar aldrig statusen
select pg_temp.projekt386('F');
select set_config('prov.f1', zeus_projektanalys_begar((select p from prov386 where namn = 'F'), null)::text, false);
alter function zeus_projektanalys_begar(uuid, text) rename to zeus_projektanalys_begar_prov386;
select pg_temp.svara386(current_setting('prov.f1')::uuid, true);
select pg_temp.ok386((select status from agent_tasks where id = current_setting('prov.f1')::uuid) = 'completed'
  and exists (select 1 from agent_events e where e.task_id = current_setting('prov.f1')::uuid and e.event_type = 'baslinje386_fel'
                and e.data ->> 'del' = 'trigger'),
  'F: ett fel i triggern loggas som baslinje386_fel och statusen blir completed');
alter function zeus_projektanalys_begar_prov386(uuid, text) rename to zeus_projektanalys_begar;
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep')::int >= 1 and pg_temp.antal386((select p from prov386 where namn = 'F')) = 2,
  'F: svepet tar nejet efter felet');

-- ---------------------------------------------------------------- G: uppdrag och svar i samma transaktion (fixtur)
select pg_temp.projekt386('G');
begin;
select set_config('prov.g1', zeus_projektanalys_begar((select p from prov386 where namn = 'G'), null)::text, false);
select pg_temp.svara386(current_setting('prov.g1')::uuid, true);
commit;
select pg_temp.ok386(pg_temp.antal386((select p from prov386 where namn = 'G')) = 1
  and exists (select 1 from agent_events e where e.task_id = current_setting('prov.g1')::uuid and e.event_type = 'projektanalys_nekad')
  and not exists (select 1 from agent_events e where e.task_id = current_setting('prov.g1')::uuid and e.event_type like '%386%'),
  'G: triggern lämnar ett uppdrag som svarades i samma transaktion som det lades (ett självtests fixtur)');
select set_config('prov.svep', zeus_baslinje_omforsok_svep_386()::text, false);
select pg_temp.ok386(current_setting('prov.svep')::int >= 1 and pg_temp.antal386((select p from prov386 where namn = 'G')) = 2,
  'G: svepet tar det');

-- ---------------------------------------------------------------- före installationen: orört
select zeus_baslinje_omforsok_svep_386();
select pg_temp.ok386((select f_uppdrag from fore386) = (select to_jsonb(t) from agent_tasks t where t.id = current_setting('prov.fore_t')::uuid)
  and pg_temp.antal386((select p from prov386 where namn = 'fore')) = 1
  and not exists (select 1 from agent_events e where e.task_id = current_setting('prov.fore_t')::uuid
                    and (e.event_type like 'baslinje_omforsok_386%' or e.event_type = 'baslinje386_fel'))
  and not exists (select 1 from zeus_arende where project_id = (select p from prov386 where namn = 'fore') and kalla = 'baslinje_omforsok'),
  'ett nej från före installationen (som pantinsamlingens och BugHunters) rörs varken av triggern eller svepet');
select set_config('prov.fraga', coalesce(zeus_baslinjehinder_fraga_270((select p from prov386 where namn = 'fore'))::text, 'null'), false);
select pg_temp.ok386(current_setting('prov.fraga') <> 'null'
  and exists (select 1 from zeus_agarbeslut where project_id = (select p from prov386 where namn = 'fore')
                and bunt like 'baslinjehinder270:%' and status = 'vantar'),
  'för ett nej från före installationen beter sig 270 som före 386');

select pg_temp.ok386(not exists (select 1 from agent_events where event_type = 'baslinje386_fel'
                                   and task_id <> current_setting('prov.f1')::uuid),
  'inga andra fel i hanteringen');
select pg_temp.ok386(true, 'alla delar');
