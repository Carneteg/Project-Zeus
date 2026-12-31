-- 508 i X7:s driftlika bas: ett sakfel i sista rundan går till ägaren, inte till ett eget försök eller en ny plan utan
-- ägaren, och övriga fynd blir ett ärende. Allt rullas tillbaka.
begin;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');

-- Ett aktivt projekt med mandat, en godkänd plan och del 1 i granskning, på sista försöket (2) om inget annat sägs.
create function pg_temp.order508(p_namn text, p_forsok int default 2) returns uuid language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Startsida","mal":"Prov 508: en sida.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values (p_namn, 'Prov 508.', 'aktiv', 'Validering', 'Prov 508.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"problem": "Prov 508."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 1000, 0, 0, 0, '{}', 'Prov 508.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 10, repeat('8', 64), 'godkand', 'Prov 508: planen.', now()) returning id into plan;
  -- Startgrinden (481) gäller hur en order startas, inte hur den stoppas.
  perform set_config('session_replication_role', 'replica', true);
  for k in 0..p_forsok loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, bygg_leverantor, bygg_modell)
    values (plan, pid, 1, k, f, 'Startsida', 'Prov 508: en sida.', array['CI är grön'], array['ett/a'], 10,
            case when k < p_forsok then 'underkand' else 'granskas' end, 'koda-liten', 'anthropic', 'claude-sonnet-5-5')
    returning id into f;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  -- Planen lades samma dygn: utan 424:s händelse stoppar dygnsspärren omplaneringen (Elpriskollen 22/12).
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 508.',
    (select id from zeus_workspaces where slug = 'zeus')) returning id into ide;
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks set status = 'completed', created_at = now() - interval '2 hours', completed_at = now() - interval '2 hours' where id = ide;
  update zeus_byggplaner set foreslagen_av_task = ide where id = plan;
  perform set_config('session_replication_role', 'origin', true);
  update zeus_agarbeslut set status = 'inaktuell' where project_id = pid and status = 'vantar';
  return f;
end $f$;
create temp table o508 (lage text primary key, id uuid) on commit drop;
create function pg_temp.o(p text) returns zeus_byggorder language sql as $f$ select b from zeus_byggorder b join o508 x on x.id = b.id where x.lage = p $f$;

-- Före 508: stoppvakten tar delen utan ägaren.
insert into o508 values ('fore', pg_temp.order508('Prov 508 före'));
savepoint fore;
do $$
declare o zeus_byggorder := pg_temp.o('fore');
begin
  perform zeus_byggorder_granskad(o.id, false, 'Granskaren: Sakfel: vårens 23-timmarsdygn räknas som ett hål i priserna.');
  perform zeus_stopp_svep_339();
  if exists (select 1 from zeus_agarbeslut where project_id = o.project_id and status = 'vantar')
     or not (exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? o.id::text)
             or exists (select 1 from zeus_byggorder x where x.foregaende = o.id)) then
    raise exception '508: provet återskapar inte att delen går vidare utan ägaren';
  end if;
end $$;
rollback to fore;

\ir ../../supabase/migrations/508_granskningens_utfall.sql
insert into o508 values ('ja', pg_temp.order508('Prov 508 ja')), ('nej', pg_temp.order508('Prov 508 nej')),
  ('runda1', pg_temp.order508('Prov 508 runda 1', 0)), ('annat', pg_temp.order508('Prov 508 annat')),
  ('hinder', pg_temp.order508('Prov 508 hinder')), ('klar', pg_temp.order508('Prov 508 klar')),
  ('sand', pg_temp.order508('Prov 508 sandlåda'));

-- Runda 1: en rättning, ingen fråga. Startgrinden (481) kräver systemkarta och mätpunkt; den gäller inte här.
alter table zeus_byggorder disable trigger a001_start_481;
do $$
declare o zeus_byggorder := pg_temp.o('runda1'); r jsonb;
begin
  r := zeus_byggorder_granskad(o.id, false, 'Granskaren: Sakfel: höstens 25-timmarsdygn slår ihop två timmar.');
  if r ->> 'status' <> 'underkand' or r ->> 'rattning' is null
     or not exists (select 1 from zeus_byggorder x where x.id = (r ->> 'rattning')::uuid and x.forsok = 1 and x.mal like '%höstens 25-timmarsdygn%')
     or exists (select 1 from zeus_agarbeslut where project_id = o.project_id and status = 'vantar') then
    raise exception '508: sakfel i runda 1 gav inte bara en rättning: %', r;
  end if;
end $$;

alter table zeus_byggorder enable trigger a001_start_481;

-- Sista rundan: ägaren får frågan, och varken 339, 367 eller 426 gör något medan den väntar.
do $$
declare o zeus_byggorder; k zeus_agarbeslut; v text; i int;
begin
  foreach v in array array['ja', 'nej'] loop
    o := pg_temp.o(v);
    if zeus_byggorder_granskad(o.id, false, 'Granskaren: Sakfel: vårens 23-timmarsdygn räknas som ett hål i priserna.') ->> 'status' <> 'stoppad' then
      raise exception '508: sista rundan stoppade inte delen';
    end if;
    for i in 1..3 loop perform zeus_stopp_svep_339(); end loop;
    select * into k from zeus_agarbeslut where project_id = o.project_id and status = 'vantar';
    if k.id is null or k.beslutsklass <> 'affar' or k.bunt <> 'stopp339:' || o.plan_id || ':1'
       or k.forklaring not like '%23-timmarsdygn%Granskaren fann ett sakfel%Inget är mergat%' or k.vid_ja not like 'Zeus lägger ett planeringsuppdrag%' then
      raise exception '508: ägaren fick inte frågan (%): %, %', v, to_jsonb(k), (select jsonb_agg(data) from agent_events where event_type like 'sakfel%');
    end if;
    if exists (select 1 from zeus_byggorder x where x.foregaende = o.id)
       or exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? o.id::text)
       or (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%') <> 1 then
      raise exception '508: delen gick vidare utan ägaren (%)', v;
    end if;
  end loop;
end $$;

-- Ägarens ja ger en ny plan att godkänna; ett nej låter delen stå, och Zeus frågar inte igen.
do $$ begin
  -- Ägarens session, med adressen ur is_admin() i stället för i filen.
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email',
    (select substring(prosrc from '[A-Za-z0-9._-]+@[A-Za-z0-9.-]+') from pg_proc where oid = 'public.is_admin()'::regprocedure))::text, true);
  perform zeus_agarbeslut_svara(b.id, x.lage, null) from o508 x join zeus_byggorder o on o.id = x.id
    join zeus_agarbeslut b on b.project_id = o.project_id and b.status = 'vantar' where x.lage in ('ja', 'nej');
  perform set_config('request.jwt.claims', '', true);
end $$;
do $$
declare j zeus_byggorder := pg_temp.o('ja'); n zeus_byggorder := pg_temp.o('nej');
begin
  if not exists (select 1 from agent_events e join agent_tasks t on t.id = e.task_id where e.event_type = 'byggplan_planering' and e.data ->> 'via' = 'stopp339'
                   and e.data ->> 'order' = j.id::text and t.goal like '%23-timmarsdygn%') then
    raise exception '508: ägarens ja gav inget planeringsuppdrag: %', (select jsonb_agg(jsonb_build_object('s', status, 'r', resultat)) from zeus_agarbeslut where project_id = j.project_id);
  end if;
  perform zeus_stopp_svep_339();
  if (select status from zeus_byggorder where id = n.id) <> 'stoppad' or exists (select 1 from zeus_byggorder x where x.foregaende = n.id)
     or exists (select 1 from zeus_agarbeslut where project_id = n.project_id and status = 'vantar')
     or (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || n.project_id || ']%') <> 1 then
    raise exception '508: ägarens nej följdes inte';
  end if;
end $$;

-- Ett annat underkännande går till stoppvakten som förut (501). Kan ett ja inte verkställas blir sakfelet ett ärende hos
-- Claude, och ingen annan del av Zeus tar över delen.
create temp table k508 on commit drop as select pg_get_functiondef('zeus_stopp_ja_hinder_339(uuid)'::regprocedure) as kalla;
create or replace function public.zeus_stopp_ja_hinder_339(p_projekt uuid) returns text language sql stable security definer set search_path = public
  as $f$ select 'Prov 508: ett hinder.'::text $f$;
do $$
declare a zeus_byggorder := pg_temp.o('annat'); h zeus_byggorder := pg_temp.o('hinder');
begin
  if zeus_byggorder_granskad(h.id, false, 'Granskaren: Sakfel: besparingen räknas på fel period.') ->> 'status' <> 'stoppad' then
    raise exception '508: hindret stoppade orderns uppdatering';
  end if;
  perform zeus_stopp_svep_339();
  execute (select kalla from k508);
  perform zeus_byggorder_granskad(a.id, false, 'Kriterium 1 saknar prov som visar ändringen.');
  perform zeus_stopp_svep_339();
  if exists (select 1 from agent_events e where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'order' = a.id::text)
     or exists (select 1 from zeus_agarbeslut where project_id = a.project_id and status = 'vantar')
     or not exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? a.id::text) then
    raise exception '508: ett annat underkännande gick inte som förut';
  end if;
  if (select count(*) from zeus_arende x where x.order_id = h.id and x.status = 'oppen' and x.ansvarig = 'claude' and x.underlag ->> 'typ' = 'sakfel'
        and x.beskrivning like '%fel period%Prov 508: ett hinder.%') <> 1
     or (select count(*) from zeus_arende x where x.order_id = h.id) <> 1
     or exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? h.id::text)
     or exists (select 1 from zeus_byggorder x where x.foregaende = h.id) then
    raise exception '508: sakfelet utan fråga blev inte ett ärende som väntar: %', (select jsonb_agg(to_jsonb(x)) from zeus_arende x where x.order_id = h.id);
  end if;
end $$;

-- Rökprovets sandlåda (343) ger inga ägarfrågor: ett ärende, och delen står kvar. Molnets fynd efter mergen blir ett ärende
-- per order, och samma anrop igen ger inget nytt.
create function pg_temp.sandlada() returns uuid language sql as $f$ select project_id from pg_temp.o('sand') $f$;
create temp table s508 on commit drop as select pg_get_functiondef('zeus_rokprov_projekt()'::regprocedure) as kalla;
do $$
declare s zeus_byggorder := pg_temp.o('sand'); k zeus_byggorder := pg_temp.o('klar'); a uuid; b uuid;
begin
  execute format('create or replace function public.zeus_rokprov_projekt() returns uuid language sql stable security definer set search_path = public as $x$ select %L::uuid $x$', s.project_id);
  perform zeus_byggorder_granskad(s.id, false, 'Granskaren: Sakfel: markören har fel datum i filen.');
  perform zeus_stopp_svep_339();
  if exists (select 1 from zeus_agarbeslut where project_id = s.project_id and status = 'vantar')
     or not exists (select 1 from zeus_arende x where x.order_id = s.id and x.underlag ->> 'typ' = 'sakfel' and x.status = 'oppen') then
    raise exception '508: sandlådan gav en ägarfråga eller inget ärende';
  end if;
  execute (select kalla from s508);
  perform zeus_byggorder_granskad(k.id, true, 'CI grön och granskaren fann inget sakfel: sidan stämmer.');
  a := zeus_granskning_uppfoljning_508(k.id, 7, repeat('b', 40), '[{"typ": "bevis_saknas", "text": "Körningen i mobil visas inte."}, {"typ": "process", "text": "Journalen saknar datum."}]');
  b := zeus_granskning_uppfoljning_508(k.id, 7, repeat('b', 40), '[{"typ": "bevis_saknas", "text": "Körningen i mobil visas inte."}]');
  if a is null or a <> b or not exists (select 1 from zeus_arende x where x.id = a and x.status = 'oppen' and x.ansvarig = 'claude' and x.head_sha = repeat('b', 40) and x.pr_nummer = 7)
     or exists (select 1 from zeus_agarbeslut where project_id = k.project_id and status = 'vantar' and byggplan_id is null) then
    raise exception '508: övriga fynd blev inte ett ärende';
  end if;
  if (select string_agg(test, ', ') from zeus_selftest_granskningens_utfall_508() where ok is not true) is not null then
    raise exception '508: självtestet föll';
  end if;
  if exists (select 1 from agent_events where event_type = 'sakfel508_fel') then
    raise exception '508: triggern föll: %', (select jsonb_agg(data) from agent_events where event_type = 'sakfel508_fel');
  end if;
end $$;

-- Molnets roll får lägga ärendet men inget annat, och inloggade får det inte.
set local role service_role;
do $$ begin
  begin
    perform zeus_granskning_uppfoljning_508(gen_random_uuid(), 7, repeat('a', 40), '[]');
  exception when raise_exception then return; end;
  raise exception '508: en okänd order godtogs';
end $$;
reset role;
set local role authenticated;
do $$ begin
  begin
    perform zeus_granskning_uppfoljning_508(gen_random_uuid(), 7, repeat('a', 40), '[]');
  exception when insufficient_privilege then return; end;
  raise exception '508: en inloggad fick lägga ärendet';
end $$;
reset role;

-- Mutation: utan triggern går delen vidare utan ägaren, och självtestet ser den avstängda triggern.
-- Sakfel i runda 1 och 2, röd CI i sista: ingen granskning har visat att felet är rättat, så ägaren får frågan. Har en
-- senare granskning passerat (K1 föll sedan) gäller sakfelet inte längre.
insert into o508 values ('ci', pg_temp.order508('Prov 508 röd CI')), ('k1', pg_temp.order508('Prov 508 K1'));
do $$
declare c zeus_byggorder := pg_temp.o('ci'); k zeus_byggorder := pg_temp.o('k1');
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set utfall = 'Granskaren: Sakfel: besparingen räknas på fel period.' where plan_id in (c.plan_id, k.plan_id) and forsok < 2;
  update zeus_byggorder set utfall = 'K1 stoppar publicering. pris' where plan_id = k.plan_id and forsok = 1;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_byggorder_granskad(c.id, false, 'Kriterium 1 faller i projektets prov.');
  perform zeus_byggorder_granskad(k.id, false, 'Kriterium 1 faller i projektets prov.');
  perform zeus_stopp_svep_339();
  if (select count(*) from zeus_agarbeslut where project_id = c.project_id and status = 'vantar' and forklaring like '%Sakfelet: besparingen räknas på fel period.%') <> 1
     or exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? c.id::text) then
    raise exception '508: ett orättat sakfel nådde inte ägaren när sista rundan föll på annat: %', (select jsonb_agg(to_jsonb(b)) from zeus_agarbeslut b where project_id = c.project_id);
  end if;
  if exists (select 1 from agent_events e where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'order' = k.id::text) then
    raise exception '508: ett rättat sakfel gick till ägaren';
  end if;
end $$;

-- En paus gör inte frågan inaktuell, och efter pausen planerar Zeus inte om delen. Läggs projektet ned släpps frågan.
do $$
declare c zeus_byggorder := pg_temp.o('ci');
begin
  update board_projects set status = 'pausad' where id = c.project_id;
  perform zeus_stopp_svep_339();
  update board_projects set status = 'aktiv' where id = c.project_id;
  perform zeus_stopp_svep_339();
  if (select count(*) from zeus_agarbeslut where project_id = c.project_id and status = 'vantar') <> 1
     or exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? c.id::text) then
    raise exception '508: pausen tog bort frågan';
  end if;
  update board_projects set status = 'dödad' where id = c.project_id;
  perform zeus_stopp_svep_339();
  if exists (select 1 from zeus_agarbeslut where project_id = c.project_id and status = 'vantar') then
    raise exception '508: frågan står kvar för ett nedlagt projekt';
  end if;
end $$;

-- Kunde ingen modell granska rättningen, eller föll miljön två gånger, loggas inte 424:s händelse. Frågan ska ändå ställas,
-- också när 367:s dygnsspärr har gått ut och Zeus annars planerar om delen.
savepoint familj;
-- En annan modellfamilj kan bygga: 339 får inte dra tillbaka frågan för ett eget försök.
create or replace function public.zeus_modell_valbar(p_klass text, p_provider text, p_model text) returns boolean
language sql stable security definer set search_path = public as $f$ select p_provider in ('openai', 'anthropic') $f$;
alter table zeus_byggorder disable trigger a001_start_481;
insert into o508 values ('h', pg_temp.order508('Prov 508 granskningshinder')), ('mi', pg_temp.order508('Prov 508 miljö'));
do $$
declare h zeus_byggorder := pg_temp.o('h'); m zeus_byggorder := pg_temp.o('mi'); o zeus_byggorder;
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set utfall = 'Granskaren: Sakfel: besparingen räknas på fel period.' where plan_id in (h.plan_id, m.plan_id) and forsok < 2;
  -- Utan underkända försök i loggen har 339 inget att byta modellfamilj från, och provet vore grönt även utan rättningen.
  insert into zeus_forsok (project_id, order_id, uppgiftstyp, provider, model, resultat, felsignatur)
  select project_id, id, 'koda-liten', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'ovrigt'
    from zeus_byggorder where plan_id in (h.plan_id, m.plan_id) and forsok < 2;
  update zeus_byggorder set head_sha = repeat('c', 40), pr_nummer = 9 where id = h.id;
  update agent_tasks set created_at = now() - interval '30 hours'
   where id in (select foreslagen_av_task from zeus_byggplaner where id in (h.plan_id, m.plan_id));
  perform set_config('session_replication_role', 'origin', true);
  insert into agent_events (event_type, data) values ('miljo_omforsok', jsonb_build_object('order', m.id));
  perform zeus_byggorder_granskningshinder(h.id, repeat('c', 40), 'Ingen modell i en annan familj kunde granska: växeln svarade inte');
  if not zeus_byggorder_granskad(m.id, false, 'CI är röd: CI kunde inte läsas') ? 'miljo_undersok' then
    raise exception '508: provet återskapar inte ett upprepat miljöfel';
  end if;
  perform zeus_stopp_svep_339();
  foreach o in array array[h, m] loop
    if (select count(*) from zeus_agarbeslut where project_id = o.project_id and status = 'vantar' and bunt = 'stopp339:' || o.plan_id || ':1'
          and forklaring like '%Sakfelet: besparingen räknas på fel period.%') <> 1
       or exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? o.id::text)
       or exists (select 1 from zeus_byggorder x where x.foregaende = o.id) then
      raise exception '508: ett orättat sakfel nådde inte ägaren efter ett hinder: %, %', o.titel, (select jsonb_agg(to_jsonb(b)) from zeus_agarbeslut b where project_id = o.project_id);
    end if;
  end loop;
end $$;

-- Hämtas ordern igen och stoppas av ett nytt sakfel får ägaren en ny fråga.
do $$
declare h zeus_byggorder := pg_temp.o('h');
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas' where id = h.id;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_stopp_svep_339();
  if exists (select 1 from zeus_agarbeslut where project_id = h.project_id and status = 'vantar') then
    raise exception '508: frågan står kvar fast delen granskas igen';
  end if;
  perform zeus_byggorder_granskad(h.id, false, 'Granskaren: Sakfel: priset visas i fel enhet.');
  perform zeus_stopp_svep_339();
  if (select count(*) from zeus_agarbeslut where project_id = h.project_id and status = 'vantar' and forklaring like '%fel enhet%') <> 1
     or exists (select 1 from zeus_byggorder x where x.foregaende = h.id) then
    raise exception '508: ett nytt sakfel på samma order nådde inte ägaren: %', (select jsonb_agg(to_jsonb(b)) from zeus_agarbeslut b where project_id = h.project_id);
  end if;
end $$;
rollback to familj;

insert into o508 values ('m1', pg_temp.order508('Prov 508 mutation 1'));
savepoint m;
do $$
declare o zeus_byggorder := pg_temp.o('m1');
begin
  alter table agent_events disable trigger zeus_sakfel_till_agaren_508;
  if exists (select 1 from zeus_selftest_granskningens_utfall_508() where test like '1.%' and ok) then
    raise exception '508: självtestet såg inte den avstängda triggern';
  end if;
  perform zeus_byggorder_granskad(o.id, false, 'Granskaren: Sakfel: fel period i jämförelsen.');
  perform zeus_stopp_svep_339();
  if exists (select 1 from zeus_agarbeslut where project_id = o.project_id and status = 'vantar') then
    raise exception '508: mutationen utan trigger fångades inte';
  end if;
end $$;
rollback to m;

\ir ../../supabase/rollback/508_granskningens_utfall.sql
do $$ begin
  if exists (select 1 from pg_proc where proname ~ '_508$') or exists (select 1 from pg_trigger where tgname ~ '_508$') then
    raise exception '508: återställningen lämnade något kvar';
  end if;
end $$;
\ir ../../supabase/migrations/508_granskningens_utfall.sql
rollback;
