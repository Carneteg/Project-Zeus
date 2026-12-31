-- 513 på den driftlika basen: ägarens ja på ett sakfelsstopp ger ett nytt försök med samma del, högst två gånger, och utan
-- ja händer inget. Kräver 508. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');

-- Ett aktivt projekt med mandat, en godkänd plan och del 1 i granskning, på sista försöket (2) om inget annat sägs.
create function pg_temp.order513(p_namn text, p_forsok int default 2) returns uuid language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Startsida","mal":"Prov 513: en sida.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values (p_namn, 'Prov 513.', 'aktiv', 'Validering', 'Prov 513.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"problem": "Prov 513."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 1000, 0, 0, 0, '{}', 'Prov 513.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 10, repeat('3', 64), 'godkand', 'Prov 513: planen.', now()) returning id into plan;
  -- Startgrinden (481) gäller hur en order startas, inte hur den stoppas.
  perform set_config('session_replication_role', 'replica', true);
  for k in 0..p_forsok loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, bygg_leverantor, bygg_modell)
    values (plan, pid, 1, k, f, 'Startsida', 'Prov 513: en sida.', array['CI är grön'], array['ett/a'], 10,
            case when k < p_forsok then 'underkand' else 'granskas' end, 'koda-liten', 'anthropic', 'claude-sonnet-5-5')
    returning id into f;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  -- Planens uppdrag, så att projektet liknar ett verkligt.
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 513.',
    (select id from zeus_workspaces where slug = 'zeus')) returning id into ide;
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks set status = 'completed', created_at = now() - interval '2 hours', completed_at = now() - interval '2 hours' where id = ide;
  update zeus_byggplaner set foreslagen_av_task = ide where id = plan;
  perform set_config('session_replication_role', 'origin', true);
  update zeus_agarbeslut set status = 'inaktuell' where project_id = pid and status = 'vantar';
  return f;
end $f$;
create temp table o513 (lage text primary key, id uuid) on commit drop;
create function pg_temp.o(p text) returns zeus_byggorder language sql as $f$ select b from zeus_byggorder b join o513 x on x.id = b.id where x.lage = p $f$;
-- Delens senaste order och ägarens väntande fråga om den.
create function pg_temp.sist(p text) returns zeus_byggorder language sql as $f$
  select b from zeus_byggorder b where b.plan_id = (pg_temp.o(p)).plan_id order by b.forsok desc limit 1 $f$;
create function pg_temp.kort(p text) returns zeus_agarbeslut language sql as $f$
  select b from zeus_agarbeslut b where b.project_id = (pg_temp.o(p)).project_id and b.status = 'vantar' $f$;
create function pg_temp.stoppa(p uuid, p_text text) returns void language plpgsql as $f$
begin
  if zeus_byggorder_granskad(p, false, 'Granskaren: Sakfel: ' || p_text) ->> 'status' <> 'stoppad' then
    raise exception '513: sista rundan stoppade inte delen';
  end if;
  perform zeus_stopp_svep_339();
end $f$;
-- Ett nytt försök som granskas, utan molnets väg dit.
create function pg_temp.till_granskning(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set status = 'granskas', klass = 'koda-liten', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5' where id = p;
  perform set_config('session_replication_role', 'origin', true);
end $f$;
-- Ägarens session, med adressen ur is_admin() i stället för i filen.
create function pg_temp.svara(p uuid, p_svar text, p_kommentar text default null) returns zeus_agarbeslut language plpgsql as $f$
declare b zeus_agarbeslut;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email',
    (select substring(prosrc from '[A-Za-z0-9._-]+@[A-Za-z0-9.-]+') from pg_proc where oid = 'public.is_admin()'::regprocedure))::text, true);
  perform zeus_agarbeslut_svara(p, p_svar, p_kommentar);
  perform set_config('request.jwt.claims', '', true);
  set constraints all immediate;  -- 317 prövar svaret vid commit
  set constraints all deferred;
  select * into b from zeus_agarbeslut where id = p;
  return b;
end $f$;
create function pg_temp.planuppdrag(p text) returns bigint language sql as $f$
  select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || (pg_temp.o(p)).project_id || ']%' $f$;
-- Startgrinden (481) kräver systemkarta och mätpunkt; den prövas för sig sist.
alter table zeus_byggorder disable trigger a001_start_481;

-- Före 513: ägarens ja ger en ny plan, aldrig ett nytt försök. Kortet 'vantar' ligger kvar när 513 installeras.
insert into o513 values ('fore', pg_temp.order513('Prov 513 före')), ('vantar', pg_temp.order513('Prov 513 väntar')),
  ('besvarad', pg_temp.order513('Prov 513 besvarad')), ('planerad', pg_temp.order513('Prov 513 planerad'));
do $$ begin perform pg_temp.stoppa(id, 'summan räknas på fel period.') from o513; end $$;
savepoint fore;
do $$
declare b zeus_agarbeslut;
begin
  b := pg_temp.svara((pg_temp.kort('fore')).id, 'ja');
  if (pg_temp.sist('fore')).forsok <> 2 or pg_temp.planuppdrag('fore') <> 2 then
    raise exception '513: provet återskapar inte att en stoppad del saknar omstart: %', to_jsonb(b);
  end if;
end $$;
rollback to fore;
-- Pants läge 2026-12-26: ägaren svarade ja på en ny plan före 513, och planeringen föll. 'planerad' fick sin nya plan.
create function pg_temp.planering(p text, p_status text) returns void language plpgsql as $f$
begin
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks set status = p_status where goal like '[TEXTLÄGE] [BYGGPLAN ' || (pg_temp.o(p)).project_id || ']%' and status = 'pending';
  update zeus_agarbeslut set verkstalld_at = now() - interval '2 hours' where project_id = (pg_temp.o(p)).project_id and svar = 'ja';
  perform set_config('session_replication_role', 'origin', true);
end $f$;
do $$ begin
  if (pg_temp.svara((pg_temp.kort('besvarad')).id, 'ja')).status <> 'verkstalld' or (pg_temp.svara((pg_temp.kort('planerad')).id, 'ja')).status <> 'verkstalld' then
    raise exception '513: provet återskapar inte det besvarade kortet';
  end if;
  perform pg_temp.planering('besvarad', 'failed');
  perform pg_temp.planering('planerad', 'completed');
  perform set_config('session_replication_role', 'replica', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  select project_id, 2, delar, total_sek, repeat('4', 64), 'forslag', motivering from zeus_byggplaner where id = (pg_temp.o('planerad')).plan_id;
  perform set_config('session_replication_role', 'origin', true);
end $$;
create temp table kalla_fore on commit drop as select pg_get_functiondef('public.zeus_stopp_svar_339()'::regprocedure) as k,
  pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure) as s,
  pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure) as t;

\ir ../../supabase/migrations/513_omstart_av_stoppad_del.sql
insert into o513 values ('nej', pg_temp.order513('Prov 513 nej')), ('nod', pg_temp.order513('Prov 513 nödstopp')),
  ('annat', pg_temp.order513('Prov 513 annat')), ('grind', pg_temp.order513('Prov 513 startgrind'));

-- Den besvarade delen får en ny fråga, och ja startar försöket. Delen som har en ny plan att ta ställning till får ingen.
do $$
declare b zeus_agarbeslut := pg_temp.kort('besvarad');
begin
  if b.rubrik not like 'Ska Zeus försöka igen%' or (pg_temp.kort('planerad')).id is not null then
    raise exception '513: den besvarade delen fick fel fråga: %, %', to_jsonb(b), to_jsonb(pg_temp.kort('planerad'));
  end if;
  perform zeus_stopp_svep_339();
  if (pg_temp.kort('besvarad')).id <> b.id then raise exception '513: frågan ställdes två gånger'; end if;
  perform pg_temp.svara(b.id, 'ja');
  if (pg_temp.sist('besvarad')).forsok <> 3 or pg_temp.planuppdrag('besvarad') <> 2 then raise exception '513: ja på den nya frågan startade inget försök'; end if;
  -- Stoppas försöket av K1 finns inget sakfel att fråga om: Claude får ett ärende, aldrig ett tyst stopp.
  begin
    perform pg_temp.till_granskning((pg_temp.sist('besvarad')).id);
    perform zeus_byggorder_granskad((pg_temp.sist('besvarad')).id, false, 'K1 stoppar publicering: provet saknas.');
    perform zeus_stopp_svep_339();
    perform zeus_stopp_svep_339();
    if (pg_temp.sist('besvarad')).status <> 'stoppad' or (pg_temp.kort('besvarad')).id is not null
       or (select count(*) from zeus_arende a where a.kalla = 'stoppad_del' and a.order_id = (pg_temp.sist('besvarad')).id and a.status = 'oppen') <> 1 then
      raise exception '513: tyst stopp efter K1: %', to_jsonb(pg_temp.sist('besvarad'));
    end if;
    raise exception using errcode = 'P0513', message = 'ångra K1-fallet';
  exception when sqlstate 'P0513' then null; end;
  -- Det gamla svaret spärrar 339:s kort. Nästa sakfel ger ändå en fråga, och efter två försök ett ärende hos Claude.
  perform pg_temp.till_granskning((pg_temp.sist('besvarad')).id);
  perform pg_temp.stoppa((pg_temp.sist('besvarad')).id, 'fel tidszon.');
  b := pg_temp.kort('besvarad');
  if b.forklaring is null or b.forklaring not like '%fel tidszon.%' then raise exception '513: tyst stopp efter det nya försöket: %', to_jsonb(b); end if;
  perform pg_temp.svara(b.id, 'ja');
  perform pg_temp.till_granskning((pg_temp.sist('besvarad')).id);
  perform pg_temp.stoppa((pg_temp.sist('besvarad')).id, 'fel vecka.');
  if (pg_temp.sist('besvarad')).forsok <> 4 or (pg_temp.kort('besvarad')).id is not null
     or not exists (select 1 from zeus_arende a where a.kalla = 'stoppad_del' and a.order_id = (pg_temp.sist('besvarad')).id and a.status = 'oppen') then
    raise exception '513: tyst stopp efter två nya försök';
  end if;
end $$;

-- Kortet som redan väntade gäller nu ett nytt försök. Ja startar exakt ett, med granskarens fel och ägarens kommentar.
do $$
declare b zeus_agarbeslut := pg_temp.kort('vantar'); o zeus_byggorder := pg_temp.o('vantar'); n zeus_byggorder; i int; v_fel text;
begin
  if b.rubrik not like 'Ska Zeus försöka igen med del 1 i Prov 513 väntar%' or b.forklaring not like '%summan räknas på fel period.%'
     or b.vid_ja not like 'Zeus bygger delen en gång till%' or b.rekommendation not like 'Ja – ett nytt försök%' then
    raise exception '513: kortet fick inte texten om ett nytt försök: %', to_jsonb(b);
  end if;
  for i in 1..3 loop perform zeus_stopp_svep_339(); end loop;
  if (pg_temp.sist('vantar')).id <> o.id or (pg_temp.kort('vantar')).id <> b.id or pg_temp.planuppdrag('vantar') <> 1 then
    raise exception '513: delen gick vidare utan ägarens ja';
  end if;
  -- Spärren på byggordern står kvar för alla andra.
  begin
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
    values (o.plan_id, o.project_id, 1, 9, 'Startsida', 'Prov 513: förbi spärren.', array['CI är grön'], array['ett/a'], 10);
  exception when raise_exception then v_fel := sqlerrm; end;
  if v_fel is null or v_fel not like '%(185)%' then raise exception '513: spärren släppte en order: %', v_fel; end if;

  b := pg_temp.svara(b.id, 'ja', 'Räkna per kalendermånad.');
  n := pg_temp.sist('vantar');
  if n.forsok <> 3 or n.foregaende <> o.id or n.status <> 'planerad' or n.budget_sek <> o.budget_sek or n.sokvagar <> o.sokvagar
     or n.klart_nar <> o.klart_nar or n.mal not like 'Prov 513: en sida.%summan räknas på fel period.%Ägarens kommentar: Räkna per kalendermånad.'
     or (select status from zeus_byggorder where id = o.id) <> 'underkand' then
    raise exception '513: ägarens ja gav inte ett nytt försök: %, %', to_jsonb(n), to_jsonb(b);
  end if;
  if b.status <> 'inaktuell' or b.svar <> 'ja' or b.resultat not like 'Klart: Zeus startade%' or pg_temp.planuppdrag('vantar') <> 1 then
    raise exception '513: kortet eller planeringen blev fel: %', to_jsonb(b);
  end if;
  if coalesce(current_setting('zeus.byggorder_fn', true), '') = '1' then raise exception '513: spärren lämnades öppen'; end if;
  perform zeus_stopp_svep_339();
  if (select count(*) from zeus_byggorder where plan_id = o.plan_id) <> 4 then raise exception '513: fler än ett försök'; end if;

  -- Ett nytt sakfel ger en ny fråga och ett sista försök. Därefter gäller frågan om en ny plan.
  perform pg_temp.till_granskning(n.id);
  perform pg_temp.stoppa(n.id, 'avrundningen är fel.');
  b := pg_temp.kort('vantar');
  if b.forklaring not like '%avrundningen är fel.%' or b.rubrik not like 'Ska Zeus försöka igen%' then
    raise exception '513: andra stoppet gav inte en ny fråga: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja');
  n := pg_temp.sist('vantar');
  if n.forsok <> 4 or n.mal not like '%avrundningen är fel.%' then raise exception '513: andra försöket: %', to_jsonb(n); end if;
  perform pg_temp.till_granskning(n.id);
  perform pg_temp.stoppa(n.id, 'valutan saknas.');
  b := pg_temp.kort('vantar');
  if b.rubrik not like 'Stoppad del i %' or b.vid_ja not like 'Zeus lägger ett planeringsuppdrag%' then
    raise exception '513: ett tredje försök erbjöds: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja');
  if (pg_temp.sist('vantar')).id <> n.id or pg_temp.planuppdrag('vantar') <> 2 then
    raise exception '513: ja på en ny plan fungerar inte som förut';
  end if;
end $$;

-- Nej låter delen stå, och Zeus frågar inte igen.
do $$ begin perform pg_temp.stoppa((pg_temp.o('nej')).id, 'fel datum.'); end $$;
do $$
declare b zeus_agarbeslut;
begin
  b := pg_temp.svara((pg_temp.kort('nej')).id, 'nej');
  perform pg_temp.planering('nej', 'failed');
  perform zeus_stopp_svep_339();
  if b.status <> 'verkstalld' or (pg_temp.sist('nej')).status <> 'stoppad' or (pg_temp.sist('nej')).forsok <> 2
     or (pg_temp.kort('nej')).id is not null or pg_temp.planuppdrag('nej') <> 1 then
    raise exception '513: ägarens nej följdes inte: %', to_jsonb(b);
  end if;
end $$;

-- Med nödstoppet på startar inget: svaret blir misslyckat med orsaken, delen står kvar och Claude får ett ärende.
do $$ begin perform pg_temp.stoppa((pg_temp.o('nod')).id, 'fel enhet.'); end $$;
do $$
declare b zeus_agarbeslut;
begin
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  b := pg_temp.svara((pg_temp.kort('nod')).id, 'ja');
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  if b.status <> 'misslyckad' or b.resultat not like '%Nödstoppet är på.%frågar Zeus dig igen.' or (pg_temp.sist('nod')).status <> 'stoppad' or (pg_temp.sist('nod')).forsok <> 2
     or pg_temp.planuppdrag('nod') <> 1 or not exists (select 1 from zeus_arende a where a.kalla = 'svar_ej_verkstallt' and a.underlag ->> 'agarbeslut_id' = b.id::text) then
    raise exception '513: nödstoppet: %', to_jsonb(b);
  end if;
  -- Ärendet är öppet: ingen ny fråga. När det är stängt frågar Zeus igen, och ja startar försöket.
  perform zeus_stopp_svep_339();
  if (pg_temp.kort('nod')).id is not null then raise exception '513: frågan kom innan hindret var utrett'; end if;
  perform zeus_arende_uppdatera((select a.id from zeus_arende a where a.kalla = 'svar_ej_verkstallt' and a.underlag ->> 'agarbeslut_id' = b.id::text),
    'lost', 'Prov 513: nödstoppet är av.');
  perform zeus_stopp_svep_339();
  if (pg_temp.kort('nod')).rubrik is distinct from b.rubrik then raise exception '513: ingen ny fråga när hindret är borta: %', to_jsonb(pg_temp.kort('nod')); end if;
  perform pg_temp.svara((pg_temp.kort('nod')).id, 'ja');
  if (pg_temp.sist('nod')).forsok <> 3 then raise exception '513: ja efter hindret startade inget försök'; end if;
end $$;

-- Nej på 513:s eget kort gäller också för gott.
savepoint eget_nej;
do $$
declare o zeus_byggorder := pg_temp.sist('nod');
begin
  perform pg_temp.till_granskning(o.id);
  perform pg_temp.stoppa(o.id, 'fel ton.');
  if (pg_temp.svara((pg_temp.kort('nod')).id, 'nej')).status <> 'verkstalld' then raise exception '513: nej på det egna kortet'; end if;
  perform zeus_stopp_svep_339();
  if (pg_temp.kort('nod')).id is not null or (pg_temp.sist('nod')).id <> o.id then raise exception '513: Zeus frågade igen efter nej'; end if;
end $$;
rollback to eget_nej;

-- Stoppas det nya försöket av något annat än ett sakfel visar både kortet och uppdraget det.
do $$
declare o zeus_byggorder := pg_temp.sist('nod'); b zeus_agarbeslut;
begin
  perform pg_temp.till_granskning(o.id);
  perform zeus_byggorder_granskad(o.id, false, 'CI är röd: enhetstesterna faller i datum.test.js.');
  perform zeus_stopp_svep_339();
  b := pg_temp.kort('nod');
  if b.rubrik not like 'Ska Zeus försöka igen%' or b.forklaring not like '%fel enhet.%stoppades av något annat: CI är röd%datum.test.js%' then
    raise exception '513: kortet visar inte det senaste stoppet: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja', repeat('å', 1000));
  o := pg_temp.sist('nod');
  if o.forsok <> 4 or o.mal not like '%fel enhet.%Det senaste försöket stoppades av: CI är röd%' or right(o.mal, 1000) <> repeat('å', 1000) then
    raise exception '513: uppdraget saknar det senaste stoppet eller kommentaren: %', to_jsonb(o);
  end if;
end $$;

-- Startgrinden (481) gäller också det nya försöket, och ett nekande lämnar inget halvt.
do $$ begin perform pg_temp.stoppa((pg_temp.o('grind')).id, 'fel sida.'); end $$;
alter table zeus_byggorder enable trigger a001_start_481;
do $$
declare b zeus_agarbeslut;
begin
  b := pg_temp.svara((pg_temp.kort('grind')).id, 'ja');
  if b.status <> 'misslyckad' or b.resultat not like '%481%' or (pg_temp.sist('grind')).status <> 'stoppad' or (pg_temp.sist('grind')).forsok <> 2 then
    raise exception '513: startgrinden: %', to_jsonb(b);
  end if;
end $$;
alter table zeus_byggorder disable trigger a001_start_481;

-- Ett stopp utan sakfel får inget kort av 513.
do $$ begin
  perform zeus_byggorder_granskad((pg_temp.o('annat')).id, false, 'Kriterium 1 saknar prov som visar ändringen.');
  perform zeus_stopp_svep_339();
  if exists (select 1 from agent_events where event_type = 'omstart_erbjuden_513' and data ->> 'order' = (pg_temp.o('annat')).id::text) then
    raise exception '513: ett annat stopp fick frågan';
  end if;
  if exists (select 1 from zeus_arende where rubrik like '%omstart513%') then raise exception '513: kortserien saknar klass i ägarens kö'; end if;
  if exists (select 1 from agent_events where event_type in ('omstart_fel_513', 'sakfel508_fel')) then
    raise exception '513: en trigger föll: %', (select jsonb_agg(data) from agent_events where event_type in ('omstart_fel_513', 'sakfel508_fel'));
  end if;
  if (select string_agg(test, ', ') from zeus_selftest_omstart_513() where ok is not true) is not null
     or (select string_agg(test, ', ') from zeus_selftest_stoppad_omplanering_367() where ok is not true) is not null
     or (select string_agg(test, ', ') from zeus_selftest_granskningens_utfall_508() where ok is not true) is not null then
    raise exception '513: självtestet föll: %', (select jsonb_agg(to_jsonb(t)) from zeus_selftest_omstart_513() t);
  end if;
end $$;

-- Mutation: utan gränsen erbjuds ett tredje försök, och utan triggern märker självtestet det.
savepoint mutation;
do $$ begin
  execute replace(pg_get_functiondef('public.zeus_omstart_hinder_513(uuid)'::regprocedure), '>= 2 then', '>= 99 then');
  if (select count(*) from agent_events where event_type = 'omstart_513' and data ->> 'plan' = (pg_temp.o('vantar')).plan_id::text) <> 2
     or zeus_omstart_hinder_513((pg_temp.sist('vantar')).id) is not null then
    raise exception '513: gränsen på två försök är inte det som stoppar';
  end if;
  alter table agent_events disable trigger zeus_omstart_erbjud_513;
  if (select ok from zeus_selftest_omstart_513() where test like '1.%') then raise exception '513: självtestet missar triggern'; end if;
end $$;
rollback to mutation;

-- Återställningen: ett väntande kort får tillbaka frågan om en ny plan, och 339 är ordagrant som före 513.
insert into o513 values ('ater', pg_temp.order513('Prov 513 åter'));
do $$ begin perform pg_temp.stoppa((pg_temp.o('ater')).id, 'fel färg.'); end $$;
\ir ../../supabase/rollback/513_omstart_av_stoppad_del.sql
\ir ../../supabase/rollback/513_omstart_av_stoppad_del.sql
savepoint ater;
do $$
declare b zeus_agarbeslut := pg_temp.kort('ater');
begin
  if b.rubrik not like 'Stoppad del i Prov 513 åter%' or b.vid_ja not like 'Zeus lägger ett planeringsuppdrag%' or b.forklaring not like '%fel färg.%'
     or pg_get_functiondef('public.zeus_stopp_svar_339()'::regprocedure) <> (select k from kalla_fore)
     or pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure) <> (select s from kalla_fore)
     or pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure) <> (select t from kalla_fore)
     or exists (select 1 from zeus_agarko_klass where bunt_prefix = 'omstart513')
     or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_513$') then
    raise exception '513: återställningen är inte exakt: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja');
  if pg_temp.planuppdrag('ater') <> 2 or (pg_temp.sist('ater')).forsok <> 2 then raise exception '513: 339 fungerar inte efter återställningen'; end if;
end $$;
rollback to ater;
-- Installeras 513 igen gäller kortet åter ett nytt försök, och svaret gör det kortet säger.
\ir ../../supabase/migrations/513_omstart_av_stoppad_del.sql
do $$
declare b zeus_agarbeslut := pg_temp.kort('ater');
begin
  if b.rubrik not like 'Ska Zeus försöka igen%' then raise exception '513: kortet efter ny installation: %', to_jsonb(b); end if;
  perform pg_temp.svara(b.id, 'ja');
  if pg_temp.planuppdrag('ater') <> 1 or (pg_temp.sist('ater')).forsok <> 3 then raise exception '513: ja efter ny installation'; end if;
end $$;
rollback;
\echo '513 OK: ägarens ja ger ett nytt försök, högst två per del; nej, nödstopp, startgrind, mutation och återställning'
