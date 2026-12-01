-- 385: ett ägaruppdrag på en mening blir ett idékort utan kundbevis (G0, Tobias 2026-12-01).
-- Körs av tests/db/agaruppdrag_385.sh på en kastbar driftlik databas med 385 installerad. Allt rullas tillbaka.
-- Fixturen går genom de riktiga funktionerna: zeus_ide_underlag_skicka (ägaren), zeus_ide_skapa (exekveraren),
-- zeus_ide_underlag_ofullstandigt och The boards slutförda uppdrag (zeus_frys_board, beslutskön).
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims', '', true);
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '20' where nyckel = 'ide.underlag_per_dygn';
update zeus_installningar set varde = to_jsonb(greatest(20, (select count(*)::int + 10 from zeus_rad
 where created_at at time zone 'Europe/Stockholm' >= date_trunc('day', now() at time zone 'Europe/Stockholm'))))
 where nyckel = 'rad.per_dygn';

create function pg_temp.ok385(villkor boolean, vad text) returns void language plpgsql as $$
begin
  if villkor is not true then raise exception '385 FEL: %', vad; end if;
  raise notice '385 OK: %', vad;
end $$;

-- Ägaren lämnar ett underlag (som Kommandobryggan → Idéer → Ny idé) och uppdraget börjar köras.
create function pg_temp.underlag385(p_namn text) returns uuid language plpgsql as $$
declare
  svar jsonb;
  tid uuid;
  sokvag text := gen_random_uuid() || '/' || p_namn;
begin
  insert into storage.objects (bucket_id, name, metadata)
  values ('zeus-ideunderlag', sokvag, '{"size": 100, "mimetype": "text/plain"}');
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  svar := zeus_ide_underlag_skicka(sokvag, null);
  tid := (svar ->> 'task_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'running' where id = tid;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  return tid;
end $$;

create function pg_temp.nekad385(p_titel text, p_kort jsonb, p_task uuid) returns text language plpgsql as $$
begin
  perform zeus_ide_skapa(p_titel, p_kort, p_task);
  return null;
exception when others then
  return sqlerrm;
end $$;

do $prov$
declare
  -- Agentens kort ur en mening: Zeus utkast för affärsfälten, märkta som antaganden, och ingen belagd efterfrågan.
  v_kort constant jsonb := '{
    "anvandning": "affarside",
    "problem": "Badgäster vet inte dagens vattenstånd och badtemperatur innan de åker till badplatsen.",
    "malgrupp": "Badgäster vid tre svenska badplatser",
    "efterfragan": [],
    "konkurrenter": "ANTAGANDE (Zeus): SMHI och kommunernas badplatssidor visar delar av uppgifterna.",
    "intaktsmodell": "ANTAGANDE (Zeus): gratis sida i första versionen; intäkt prövas senare.",
    "kostnad": "ANTAGANDE (Zeus): under 100 kr i månaden för drift.",
    "risker": "ANTAGANDE (Zeus): öppna data kan saknas eller ändra format.",
    "stoppvillkor": "ANTAGANDE (Zeus): ingen öppen datakälla för vattenstånd eller temperatur."}'::jsonb;
  v_belagg constant jsonb := '[{"belagg": "Badgäster frågar efter vattentemperaturen", "kalla": "forum",
                              "url": "https://example.com/bad", "signal": "kundproblem"}]'::jsonb;
  fragor int := (select count(*) from zeus_agarbeslut);
  tid uuid;
  ide uuid;
  rad uuid;
  bt uuid;
  sched uuid;
  svar jsonb;
  fel text;
begin
  -- 1. Ägarens uppdrag på en mening: idékortet skapas med efterfrågan som Zeus antagande.
  tid := pg_temp.underlag385('egen_ide.txt');
  svar := zeus_ide_skapa('Vattenstånd och badtemperatur vid tre badplatser', v_kort, tid);
  ide := (svar ->> 'ide_id')::uuid;
  rad := (svar ->> 'rad_id')::uuid;
  perform pg_temp.ok385((select kalla = 'tobias' and status = 'analys' from zeus_ideer where id = ide)
    and (select i.kort -> 'efterfragan' = '[]'::jsonb
                and i.kort #>> '{antaganden,efterfragan}'
                    = 'Inte belagd; ägarens uppdrag, bevis krävs inte före bygget (ägarbeslut 2026-11-28)'
                and i.kort ->> 'kostnad' like 'ANTAGANDE (Zeus):%'
           from zeus_ideer i where i.id = ide),
    'ägarens underlag utan belägg blir ett idékort med efterfrågan märkt som Zeus antagande');
  perform pg_temp.ok385((select status = 'ide_skapad' and ide_id = ide and saknas is null
                           from zeus_ide_underlag where task_id = tid),
    'underlaget blir ide_skapad, inte ofullstandigt');
  perform pg_temp.ok385(exists (select 1 from agent_tasks where rad_id = rad and rad_roll = 'board')
    and exists (select 1 from agent_tasks where rad_id = rad and rad_roll = 'expert'),
    'idén går till rådets skills och The board som vanligt');
  perform pg_temp.ok385(zeus_ide_fraga(ide) like '%Kundproblem: inget belägg%'
    and zeus_ide_fraga(ide) like '%ÄGARENS EGET UNDERLAG: efterfrågan är inte belagd och krävs inte före bygget%'
    and zeus_ide_fraga(ide) like '%Zeus antaganden: efterfragan: Inte belagd; ägarens uppdrag, bevis krävs inte före bygget%'
    and zeus_ide_fraga(ide) not like '%rekommendera inte KÖR%',
    'frågan till rådet säger att efterfrågan inte är belagd och inte krävs, och visar Zeus antaganden');
  perform pg_temp.ok385((select fraga like '%ÄGARENS EGET UNDERLAG%' from zeus_rad where id = rad),
    'rådslaget (rådets skills, Domaren och The board) får samma fråga');

  -- 2. The board svarar: idén hamnar i beslutskön, där Tobias godkänner med budget och mandat.
  select id into bt from agent_tasks where rad_id = rad and rad_roll = 'board' order by created_at desc limit 1;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'running' where id = bt;
  update agent_tasks set status = 'completed', result = 'ÄNDRA. Säkerhet: medel. Prova med en badplats först.' where id = bt;
  perform pg_temp.ok385((select status = 'vantar_godkannande' from zeus_ideer where id = ide)
    and exists (select 1 from zeus_ide_status where ide_id = ide and status = 'vantar_godkannande'),
    'idébeslutet ligger i beslutskön (vantar_godkannande)');
  perform pg_temp.ok385((select project_id is null from zeus_ideer where id = ide)
    and not exists (select 1 from zeus_projektmandat where ide_id = ide),
    'inget projekt, mandat eller budget utan ägarens godkännande');
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);

  -- 3. Kortkravet i övrigt gäller som förut, också i ägarens uppdrag.
  tid := pg_temp.underlag385('utan_nyckel.txt');
  fel := pg_temp.nekad385('Badplatser utan nyckel', v_kort - 'efterfragan', tid);
  perform pg_temp.ok385(fel like '%saknar belagd efterfrågan%', 'ett kort utan nyckeln efterfragan nekas som förut: ' || coalesce(fel, 'godtogs'));
  fel := pg_temp.nekad385('Badplatser utan kostnad', v_kort - 'kostnad', tid);
  perform pg_temp.ok385(fel like '%idékortet saknar kostnad%', 'ett saknat affärsfält nekas: ' || coalesce(fel, 'godtogs'));
  fel := pg_temp.nekad385('Badplatser utan url', jsonb_set(v_kort, '{efterfragan}',
                          '[{"belagg": "tro mig", "kalla": "x", "url": "ingen"}]'), tid);
  perform pg_temp.ok385(fel like '%belägg och en källa med url%', 'ett belägg utan url nekas som förut: ' || coalesce(fel, 'godtogs'));
  svar := zeus_ide_skapa('Badtemperatur med belägg', jsonb_set(v_kort, '{efterfragan}', v_belagg), tid);
  perform pg_temp.ok385((select i.kort -> 'efterfragan' = v_belagg and not i.kort ? 'antaganden'
                           from zeus_ideer i where i.id = (svar ->> 'ide_id')::uuid),
    'ett kort med belägg sparas oförändrat, utan antagande');
  perform pg_temp.ok385(zeus_ide_fraga((svar ->> 'ide_id')::uuid) like '%saknar belägg för betalningsvilja%'
    and zeus_ide_fraga((svar ->> 'ide_id')::uuid) not like '%ÄGARENS EGET UNDERLAG%',
    'ett kort med belägg får samma fråga som förut');

  -- 4. Andra källor beter sig som förut: bevakningen och ägarens formulär kräver belagd efterfrågan.
  perform set_config('request.jwt.claims', '', true);
  insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
  values ('selftest-385-bevakning', '[TEXTLÄGE] [IDÉBEVAKNING] prov 385', '06:00', false,
          (select id from zeus_workspaces where slug = 'zeus'))
  returning id into sched;
  insert into agent_tasks (goal, workspace_id, schedule_id, status)
  values ('[TEXTLÄGE] [IDÉBEVAKNING] prov 385', (select id from zeus_workspaces where slug = 'zeus'), sched, 'running')
  returning id into bt;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  fel := pg_temp.nekad385('Badplatser från bevakningen', v_kort, bt);
  perform pg_temp.ok385(fel like '%saknar belagd efterfrågan%', 'bevakningens kort utan belägg nekas som förut: ' || coalesce(fel, 'godtogs'));
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  fel := pg_temp.nekad385('Badplatser i formuläret', v_kort, null);
  perform pg_temp.ok385(fel like '%saknar belagd efterfrågan%', 'ägarens direkta formulär utan belägg nekas som förut: ' || coalesce(fel, 'godtogs'));

  -- 5. Ett underlag kan fortfarande bli ofullständigt (titel eller problem går inte att utläsa).
  tid := pg_temp.underlag385('oklar.txt');
  perform pg_temp.ok385((select goal like '%Anropa idea_incomplete bara om titel eller problem%'
                                and goal like '%finns inga lämnas efterfragan som en tom lista%'
                                and goal not like '%Hittar du inte belägg%' from agent_tasks where id = tid),
    'målet för ett nytt underlag ber om utkast, inte om idea_incomplete för affärsfält');
  perform zeus_ide_underlag_ofullstandigt(tid, array['problem'], '{"problem": "ANTAGANDE: badgäster saknar besked"}'::jsonb);
  perform pg_temp.ok385((select status = 'ofullstandigt' and saknas = array['problem'] from zeus_ide_underlag where task_id = tid),
    'ofullstandigt finns kvar för underlag där titel eller problem saknas');

  perform pg_temp.ok385((select count(*) from zeus_agarbeslut) = fragor, 'ingen ny ägarfråga');
end
$prov$;
rollback;
