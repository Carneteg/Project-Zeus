-- 521 på den driftlika basen: Zeus startar själv om en stoppad del en gång, när felet är nytt eller när orsaken i Zeus är
-- rättad, och aldrig annars. Fallen är Pants stopp 25–27 december 2026 (plan 12) och varje gräns för sig. Kräver 515.
-- Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');
-- Provet ska ge samma svar 03:00–03:45; fönstret prövas för sig nedan.
create function pg_temp.natt(p boolean) returns void language plpgsql as $f$
begin
  execute format('create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz) returns boolean language sql stable set search_path = public as %L', 'select ' || p);
end $f$;
select pg_temp.natt(false);
-- Startgrinden (481) kräver systemkarta och mätpunkt; tests/db/omstart_513.sql prövar den.
alter table zeus_byggorder disable trigger a001_start_481;
alter table agent_tasks disable trigger zeus_e_start_481;

create temp table o521 (lage text primary key, project_id uuid, plan_id uuid) on commit drop;
-- Ett aktivt projekt med mandat, en godkänd plan och del 1 med ett försök per text. Det sista försöket är i granskning.
create function pg_temp.del521(p_lage text, variadic p_utfall text[]) returns void language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Startsida","mal":"Prov 521: en sida.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values ('Prov 521 ' || p_lage, 'Prov 521.', 'aktiv', 'Validering', 'Prov 521.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'Prov 521 ' || p_lage, '{"problem": "Prov 521."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 100, 0, 0, 0, '{}', 'Prov 521.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  perform set_config('session_replication_role', 'replica', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 10, repeat('5', 64), 'godkand', 'Prov 521: planen.', now()) returning id into plan;
  for k in 1..cardinality(p_utfall) loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass,
                                bygg_leverantor, bygg_modell, utfall, kostnad_sek, uppdaterad_at)
    values (plan, pid, 1, k - 1, f, 'Startsida', 'Prov 521: en sida.', array['CI är grön'], array['ett/a'], 10,
            case when k < cardinality(p_utfall) then 'underkand' else 'granskas' end, 'koda-liten', 'anthropic', 'claude-sonnet-5-5',
            case when k < cardinality(p_utfall) then p_utfall[k] end, 5, now() - interval '1 hour')
    returning id into f;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  insert into o521 values (p_lage, pid, plan);
  if zeus_byggorder_granskad(f, false, p_utfall[cardinality(p_utfall)]) ->> 'status' <> 'stoppad' then
    raise exception '521: % stoppades inte', p_lage;
  end if;
  -- Stoppet ligger före rättningen i tid; provet kör allt i en transaktion, där now() står still.
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set uppdaterad_at = now() - interval '1 hour' where id = f;
  perform set_config('session_replication_role', 'origin', true);
end $f$;
create function pg_temp.sist(p text) returns zeus_byggorder language sql as $f$
  select b from zeus_byggorder b join o521 x on x.plan_id = b.plan_id where x.lage = p order by b.forsok desc limit 1 $f$;
create function pg_temp.kort(p text) returns zeus_agarbeslut language sql as $f$
  select b from zeus_agarbeslut b join o521 x on x.project_id = b.project_id where x.lage = p and b.status = 'vantar' $f$;
create function pg_temp.rattat(p text, p_pr int) returns void language sql as $f$
  select zeus_ingrepp_registrera('claude', p_pr, 'Carneteg/Project-Zeus', null, (pg_temp.sist(p)).id, 'Prov 521: rättat i Zeus.') $f$;
-- Orderns uppdrag körs och faller, genom de riktiga triggrarna: felkön, och för byggarens stopp 424.
create function pg_temp.faller(p text, p_fel text) returns void language plpgsql as $f$
declare t uuid; o zeus_byggorder := pg_temp.sist(p);
begin
  perform set_config('session_replication_role', 'replica', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, forsok, budget_sek, cost_sek, styrkontrakt_version, styrkontrakt_sha256)
  select '[BYGGORDER ' || o.id || '] Prov 521.', (select id from zeus_workspaces where slug = 'projekt'), o.project_id, 'bygg', 'running', 9, 10, 2, a.version, a.sha256
    from zeus_styrkontrakt_aktiv() a returning id into t;
  update zeus_byggorder set status = 'planerad', utfall = null, task_id = t where id = o.id;
  update zeus_agarbeslut set status = 'inaktuell' where project_id = o.project_id;
  delete from agent_events where data ->> 'order' = o.id::text;
  perform set_config('session_replication_role', 'origin', true);
  update agent_tasks set status = 'failed', error = p_fel, completed_at = now() where id = t;
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks set completed_at = now() - interval '1 hour', felko_at = now() - interval '1 hour' where id = t;
  update zeus_byggorder set uppdaterad_at = now() - interval '1 hour' where id = o.id;
  perform set_config('session_replication_role', 'origin', true);
end $f$;
create function pg_temp.felko(p text, p_fel text) returns void language plpgsql as $f$
begin
  perform pg_temp.del521(p, 'Prov 521: första.', 'Prov 521: andra.', 'Granskaren: Sakfel: a.js: fel.');
  perform pg_temp.faller(p, p_fel);
  if not exists (select 1 from agent_tasks t where t.id = (pg_temp.sist(p)).task_id and t.status = 'failed' and t.i_felko) then
    raise exception '521: uppdraget hamnade inte i felkön';
  end if;
end $f$;
create function pg_temp.startad(p text) returns boolean language sql as $f$
  select exists (select 1 from agent_events e join o521 x on x.plan_id::text = e.data ->> 'plan' where x.lage = p and e.event_type = 'sjalvstart_521') $f$;
-- Ägarens session, med adressen ur is_admin() i stället för i filen.
create function pg_temp.svara(p uuid, p_svar text) returns zeus_agarbeslut language plpgsql as $f$
declare b zeus_agarbeslut;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email',
    (select substring(prosrc from '[A-Za-z0-9._-]+@[A-Za-z0-9.-]+') from pg_proc where oid = 'public.is_admin()'::regprocedure))::text, true);
  perform zeus_agarbeslut_svara(p, p_svar, null);
  perform set_config('request.jwt.claims', '', true);
  set constraints all immediate;  -- 317 prövar svaret vid commit
  set constraints all deferred;
  select * into b from zeus_agarbeslut where id = p;
  return b;
end $f$;

create temp table kalla_fore on commit drop as select p.oid::regprocedure::text as fn, pg_get_functiondef(p.oid) as k
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_(339|508|513|515)$';

\ir ../../supabase/migrations/521_sjalvstart.sql

-- Pants plan 12, texterna ur G0 2026-12-27 (förkortade efter filnamnet).
select pg_temp.del521('del1_f2',  -- samma låsta prov ändrade i varje försök
  'Granskaren: Sakfel: db/kor-migrationer.js: bygg() stoppar. | tests/krav/K1.krav.mjs, tests/krav/K2.krav.mjs, tests/krav/K3.krav.mjs och tests/krav/K4.krav.mjs: ändrad innebörd.',
  'Granskaren: Sakfel: tests/krav/K1.krav.mjs: ersatt. | tests/krav/K2.krav.mjs: ersatt.',
  'Granskaren: Sakfel: tests/krav/K1.krav.mjs: ersatt. | docs/zeus/builds/1fc232ab-5ed7-4cb6-98f3-ce82c599a65e.md: fel uppgift.');
select pg_temp.del521('del1_f4',  -- ett nytt fel efter att de gamla är rättade
  'Granskaren: Sakfel: db/kor-migrationer.js: bygg() stoppar. | tests/krav/K1.krav.mjs: ändrad innebörd.',
  'Granskaren: Sakfel: tests/krav/K1.krav.mjs: ersatt.',
  'Granskningshinder (365): Ingen modell i en annan familj kunde granska: openai: växeln HTTP 409 ingen_modell',
  'Granskaren: Sakfel: api/_db.js: kontrolleraProjekt använder includes(ref) på både användarnamn och värdnamn.');
select pg_temp.del521('del2',  -- går inte att bygga förrän ordern är rättad i Zeus (PR 1808)
  'Granskaren: Sakfel: api/inbjudan.js, api/_session.js, api/_roller.js och docs/zeus/builds/58385f20-3a8f-44a9-8beb-fe3fb53bf80d.md: inget annonsflöde.',
  'CI är röd: enhetstesterna faller.',
  'CI är röd: enhetstesterna faller.');
select pg_temp.faller('del2', 'Bygget stoppades: ordern går inte att bygga: Kriteriet går inte att uppfylla inom orderns sökvägar.');
do $$ begin
  if (pg_temp.sist('del2')).utfall not like 'Byggaren stoppade (424): %' or not exists (select 1 from agent_events e
       where e.task_id = (pg_temp.sist('del2')).task_id and e.event_type = 'felko_avfarda' and e.data ->> 'aktor' = 'zeus') then
    raise exception '521: del 2 gick inte genom 424: %', to_jsonb(pg_temp.sist('del2'));
  end if;
end $$;
select pg_temp.felko('del3', 'Bygget stoppades: GitHub svarade inte före start (tillfälligt fel)');  -- PR 1812
select pg_temp.del521('del9', 'Granskaren: Sakfel: index.html och de tre nya HTML-sidorna: routning saknas.',
  'K1 stoppar publicering. målytor', 'K1 stoppar publicering. målytor');  -- PR 1811
select pg_temp.del521('del10', 'K1 stoppar publicering. avsändare /om, favicon eller delningsbild /om', 'K1 stoppar publicering. avsändare /om, säkerhetsheaders /om',
  'Granskaren: Sakfel: sitemap.xml: bara sökvägar. | robots.txt: relativ sökväg. | index.html, om.html, kontakt.html och integritet.html: og:image anges som sökväg.');
select pg_temp.felko('del11', 'Bygget stoppades: kravprov: orderns krav går inte igenom: K1, K2. Kraven i tests/krav/ är låsta; ändra koden, inte proven.');  -- PR 1823

-- Utan rättning i Zeus startar bara de två delarna med ett nytt fel, och deras kort avslutas.
do $$
declare v text; n zeus_byggorder; m int;
begin
  perform zeus_stopp_svep_339();
  select string_agg(lage, ' ' order by lage) into v from o521 where pg_temp.startad(lage);
  if v is distinct from 'del1_f4 del10' and v is distinct from 'del10 del1_f4' then raise exception '521: fel delar startades: %', v; end if;
  n := pg_temp.sist('del1_f4');
  if n.forsok <> 4 or n.status <> 'planerad' or n.mal not like 'Prov 521: en sida.%Nytt försök som Zeus startar själv.%api/_db.js: kontrolleraProjekt%Rätta det%'
     or n.mal like '%ägarens ja%' or (pg_temp.kort('del1_f4')).id is not null
     or not exists (select 1 from zeus_agarbeslut b where b.project_id = n.project_id and b.status = 'inaktuell' and b.svar is null and b.resultat like 'Klart: Zeus startade om delen själv%') then
    raise exception '521: omstarten blev fel: %, %', to_jsonb(n), to_jsonb(pg_temp.kort('del1_f4'));
  end if;
  if (pg_temp.kort('del1_f2')).rubrik not like 'Ska Zeus försöka igen%' or (pg_temp.kort('del9')).rubrik not like 'Ska Zeus försöka igen%' then
    raise exception '521: ägaren fick inte frågan om en del som Zeus inte startar';
  end if;
  -- En rättning utan PR är inget bevis, och en rättning före stoppet gäller inte det.
  perform zeus_ingrepp_registrera('claude', null, null, null, (pg_temp.sist('del9')).id, 'Prov 521: utan PR.');
  insert into zeus_ingrepp (part, omfang, order_id, project_id, repo, pr_nummer, beskrivning, skapad_at)
  values ('claude', 'order', (pg_temp.sist('del9')).id, (pg_temp.sist('del9')).project_id, 'Carneteg/Project-Zeus', 1, 'Prov 521: före stoppet.', now() - interval '2 hours');
  perform zeus_stopp_svep_339();
  if pg_temp.startad('del9') then raise exception '521: del 9 startades utan rättning'; end if;
  -- Rättningarna registreras. Allt utom del 1:s låsta prov går vidare, utan ägaren.
  perform pg_temp.rattat('del2', 1808), pg_temp.rattat('del3', 1812), pg_temp.rattat('del9', 1811), pg_temp.rattat('del11', 1823);
  perform zeus_stopp_svep_339();
  select count(*) into m from o521 where pg_temp.startad(lage);
  if m <> 6 or pg_temp.startad('del1_f2') then raise exception '521: % delar startades, väntat 6', m; end if;
  if (pg_temp.sist('del2')).mal not like '%Byggaren stoppade (424)%Ett tidigare fel som inte är bekräftat rättat: Granskaren: Sakfel: api/inbjudan.js%Orsaken i Zeus är rättad sedan dess (PR 1808)%'
     or (pg_temp.sist('del9')).mal not like '%K1 stoppar publicering. målytor%' or (pg_temp.sist('del9')).forsok <> 3 then
    raise exception '521: uppdraget efter en rättning: %, %', (pg_temp.sist('del2')).mal, (pg_temp.sist('del9')).mal;
  end if;
  if exists (select 1 from o521 x join zeus_byggorder o on o.plan_id = x.plan_id join agent_tasks t on t.id = o.task_id
              where x.lage in ('del3', 'del11') and (o.status <> 'planerad' or o.forsok <> 2 or t.status <> 'pending' or t.i_felko or t.forsok <> 0
                 or t.tidigare_kostnad_sek <> 2 or t.completed_at is not null or t.felko_orsak not like '%Körs igen av Zeus: orsaken är rättad (521, PR 18%'
                 or not exists (select 1 from agent_events e where e.task_id = t.id and e.event_type = 'felko_kor_igen'))) then
    raise exception '521: uppdraget i felkön körs inte igen';
  end if;
  raise notice '521: 6 av 7 av Pants stopp startas om utan ägaren (2 direkt, 4 när orsaken är rättad)';
end $$;

-- En gång per del: nästa stopp går till ägaren, också med ett nytt fel och en ny rättning. Hans ja ger högst ett försök till.
do $$
declare o zeus_byggorder := pg_temp.sist('del1_f4'); b zeus_agarbeslut;
begin
  for i in 1..2 loop
    perform set_config('session_replication_role', 'replica', true);
    update zeus_byggorder set status = 'granskas', klass = 'koda-liten', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5' where id = o.id;
    perform set_config('session_replication_role', 'origin', true);
    if zeus_byggorder_granskad(o.id, false, 'Granskaren: Sakfel: nytt/fel' || i || '.js: fel.') ->> 'status' <> 'stoppad' then raise exception '521: stoppades inte'; end if;
    perform set_config('session_replication_role', 'replica', true);
    update zeus_byggorder set uppdaterad_at = now() - interval '1 hour' where id = o.id;
    perform set_config('session_replication_role', 'origin', true);
    perform pg_temp.rattat('del1_f4', 9);
    perform zeus_stopp_svep_339();
    b := pg_temp.kort('del1_f4');
    if (pg_temp.sist('del1_f4')).id <> o.id or zeus_sjalvstart_hinder_521(o.id) <> 'Delen har redan startats om.' then raise exception '521: en andra omstart'; end if;
    if i = 1 then
      if b.rubrik not like 'Ska Zeus försöka igen%' then raise exception '521: ägaren fick inte frågan: %', to_jsonb(b); end if;
      perform pg_temp.svara(b.id, 'ja');
      o := pg_temp.sist('del1_f4');
      if o.forsok <> 5 or o.status <> 'planerad' then raise exception '521: ägarens ja gav inget försök'; end if;
    elsif b.rubrik not like 'Stoppad del i %' then
      raise exception '521: 513:s gräns gäller inte: %', to_jsonb(b);
    end if;
  end loop;
end $$;

-- Ägarens avfärdande i felkön gäller, också när orsaken rättas.
select pg_temp.felko('avfard', 'Bygget stoppades: kravprov: orderns krav går inte igenom: K1.');
insert into agent_events (task_id, event_type, data) values ((pg_temp.sist('avfard')).task_id, 'felko_avfarda', jsonb_build_object('aktor', zeus_owner_actor()));
select pg_temp.rattat('avfard', 9);
do $$ begin
  if zeus_sjalvstart_hinder_521((pg_temp.sist('avfard')).id) is distinct from 'Ägaren har stoppat eller avfärdat delen.' then
    raise exception '521: ägarens avfärdande gäller inte';
  end if;
end $$;

-- Varje gräns för sig: hindret stoppar omstarten, och utan det går den igenom.
select pg_temp.del521('grans', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: b.js: fel.');
create function pg_temp.grans(p_sql text, p_hinder text) returns void language plpgsql as $f$
declare o zeus_byggorder := pg_temp.sist('grans'); v text;
begin
  begin
    perform set_config('session_replication_role', 'replica', true);
    execute replace(replace(replace(p_sql, ':order', quote_literal(o.id)), ':plan', quote_literal(o.plan_id)), ':projekt', quote_literal(o.project_id));
    perform set_config('session_replication_role', 'origin', true);
    v := zeus_sjalvstart_hinder_521(o.id);
    if v not like p_hinder or v is null or zeus_sjalvstart_521(o.id) or (pg_temp.sist('grans')).id <> o.id then
      raise exception '521: gränsen % gav %', p_hinder, v;
    end if;
    raise exception using errcode = 'P0521', message = 'ångra';
  exception when sqlstate 'P0521' then null; end;
end $f$;
do $$
declare v text;
begin
  v := zeus_sjalvstart_hinder_521((pg_temp.sist('grans')).id);
  if v is not null then raise exception '521: gränsprovet startar inte fritt: %', v; end if;
end $$;
select pg_temp.grans($q$update zeus_installningar set varde = 'true' where nyckel = 'nodstopp'$q$, 'Nödstoppet%'),
  pg_temp.grans($q$select pg_temp.natt(true)$q$, 'Inget startas 03:00%'),
  pg_temp.grans($q$select set_config('zeus.rokprov_prov_projekt', :projekt, true)$q$, 'Rökprovets%'),
  pg_temp.grans($q$update zeus_byggplaner set status = 'ersatt' where id = :plan$q$, 'Planen gäller inte%'),
  pg_temp.grans($q$insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering) select project_id, 2, delar, total_sek, repeat('6', 64), 'forslag', motivering from zeus_byggplaner where id = :plan$q$, 'En ny plan%'),
  pg_temp.grans($q$insert into agent_tasks (goal, workspace_id, status, styrkontrakt_version, styrkontrakt_sha256) select '[TEXTLÄGE] [BYGGPLAN ' || :projekt || '] Prov 521.', (select id from zeus_workspaces where slug = 'zeus'), 'running', a.version, a.sha256 from zeus_styrkontrakt_aktiv() a$q$, 'En ny plan%'),
  pg_temp.grans($q$update board_projects set phase = 'Pausat' where id = :projekt$q$, 'Projektet är inte aktivt%'),
  pg_temp.grans($q$update zeus_agarbeslut set svar = 'nej', status = 'verkstalld' where project_id = :projekt and status = 'vantar'$q$, 'Ägaren har svarat%'),
  pg_temp.grans($q$update zeus_agarbeslut set svar = 'ja', status = 'misslyckad' where project_id = :projekt and status = 'vantar'$q$, 'Ägaren har svarat%'),
  pg_temp.grans($q$select pg_temp.rattat('grans', 9); update zeus_byggorder set utfall = 'Ägaren avfärdade orderns uppdrag.' where id = :order$q$, 'Ägaren har stoppat%'),
  pg_temp.grans($q$update zeus_projektmandat set budget_bygge_sek = 9.99 where project_id = :projekt$q$, 'Projektets byggbudget%'),
  pg_temp.grans($q$update zeus_byggorder set kostnad_sek = 100.01 where id = :order$q$, 'Projektets byggbudget%'),
  pg_temp.grans($q$delete from zeus_projektmandat where project_id = :projekt$q$, 'Projektets byggbudget%'),
  pg_temp.grans($q$update zeus_installningar set varde = '0' where nyckel = 'budget.manadstak_totalt_sek'$q$, 'Månadstaket%'),
  pg_temp.grans($q$update zeus_byggorder set utfall = 'Granskaren: Sakfel: a.js: igen. | b.js: fel.' where id = :order$q$, 'En omstart skulle ge samma stopp%'),
  pg_temp.grans($q$update zeus_byggorder set utfall = 'K1 stoppar publicering. målytor' || case when id = :order then ' 339: stoppet hävs; en annan modell bygger.' else '' end where plan_id = :plan$q$, 'En omstart skulle ge samma stopp%'),
  pg_temp.grans($q$update zeus_byggorder set utfall = 'CI är röd: enhetstesterna faller.' where id = :order$q$, 'En omstart skulle ge samma stopp%'),
  pg_temp.grans($q$update zeus_byggorder set utfall = 'K1 stoppar publicering. DPIA, målytor' where id = :order$q$, 'En omstart skulle ge samma stopp%'),
  pg_temp.grans($q$update zeus_byggorder set utfall = 'Granskaren: Sakfel: summan är fel.' where plan_id = :plan and forsok = 0$q$, 'En omstart skulle ge samma stopp%'),
  pg_temp.grans($q$update zeus_byggorder set utfall = 'Granskaren: Sakfel: b.js: Skyddsregeln stoppade.' where id = :order$q$, 'Stoppet gäller en skyddsregel%'),
  pg_temp.grans($q$select pg_temp.rattat('grans', 9); update zeus_byggorder set utfall = 'governance_escalation: [GOVERNANCE_FLAG] Tar bort verifieringen av betalningar.' where id = :order$q$, 'Stoppet gäller en skyddsregel%'),
  pg_temp.grans($q$select zeus_ingrepp_registrera('claude', 9, 'zeus-projekt/prov', null, :order, 'Prov 521: i projektets repo.'); update zeus_byggorder set utfall = 'CI är röd: enhetstesterna faller.' where id = :order$q$, 'En omstart skulle ge samma stopp%'),
  pg_temp.grans($q$insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek) select plan_id, project_id, 2, titel, mal, klart_nar, array['ett/b'], 95 from zeus_byggorder where id = :order$q$, 'Projektets byggbudget%'),
  pg_temp.grans($q$insert into agent_events (event_type, data) values ('omstart_513', jsonb_build_object('plan', :plan, 'del_nr', 1))$q$, 'Delen har redan startats om%');

-- Går omstarten inte att göra står delen och kortet orörda, och efter tre fel slutar Zeus försöka.
do $$
declare o zeus_byggorder; b uuid;
begin
  o := pg_temp.sist('grans');
  b := (pg_temp.kort('grans')).id;
  create function pg_temp.fall() returns trigger language plpgsql as $t$ begin raise exception 'prov 521: insert nekas'; end $t$;
  create trigger prov521 before insert on zeus_byggorder for each row execute function pg_temp.fall();
  for i in 1..5 loop perform zeus_stopp_svep_339(); end loop;
  if (select count(*) from agent_events where event_type = 'sjalvstart_fel_521' and data ->> 'order' = o.id::text) <> 3
     or (pg_temp.sist('grans')).status <> 'stoppad' or b is null or (pg_temp.kort('grans')).id is distinct from b
     or coalesce(current_setting('zeus.byggorder_fn', true), '') <> '' then
    raise exception '521: ett fel i omstarten lämnade spår: %', to_jsonb(pg_temp.sist('grans'));
  end if;
  drop trigger prov521 on zeus_byggorder;
end $$;

-- Två delar i samma svep, där försöken har kostat 40 kr var mot 10 kr i budget: 50 kr räcker till en. När den första har fått
-- ett uppdrag gäller samma sak vid nästa svep. Med pengar till båda startar också den andra.
select pg_temp.del521('pengar', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: b.js: fel.');
do $$
declare o zeus_byggorder := pg_temp.sist('pengar'); n zeus_byggorder; t uuid;
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set kostnad_sek = 40 where plan_id = o.plan_id;
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, bygg_leverantor, bygg_modell, utfall, kostnad_sek, uppdaterad_at)
  select plan_id, project_id, 2, forsok, titel, mal, klart_nar, array['ett/b'], budget_sek, status, klass, bygg_leverantor, bygg_modell, utfall, kostnad_sek, uppdaterad_at
    from zeus_byggorder where plan_id = o.plan_id;
  update zeus_projektmandat set budget_bygge_sek = 50 where project_id = o.project_id;
  perform set_config('session_replication_role', 'origin', true);
  perform zeus_sjalvstart_svep_521();
  if (select count(*) from agent_events where event_type = 'sjalvstart_521' and data ->> 'plan' = o.plan_id::text) <> 1 then
    raise exception '521: pengar till en del startade inte exakt en';
  end if;
  select * into n from zeus_byggorder where plan_id = o.plan_id and status = 'planerad';
  perform set_config('session_replication_role', 'replica', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, budget_sek, styrkontrakt_version, styrkontrakt_sha256)
  select '[BYGGORDER ' || n.id || '] Prov 521.', (select id from zeus_workspaces where slug = 'projekt'), n.project_id, 'bygg', 'running', 10, a.version, a.sha256
    from zeus_styrkontrakt_aktiv() a returning id into t;
  update zeus_byggorder set task_id = t, status = 'byggs' where id = n.id;
  perform set_config('session_replication_role', 'origin', true);
  perform zeus_sjalvstart_svep_521();
  if (select count(*) from agent_events where event_type = 'sjalvstart_521' and data ->> 'plan' = o.plan_id::text) <> 1 then
    raise exception '521: den andra delen startades på den förstas pengar';
  end if;
  perform set_config('session_replication_role', 'replica', true);
  update zeus_projektmandat set budget_bygge_sek = 80 where project_id = o.project_id;
  perform set_config('session_replication_role', 'origin', true);
  perform zeus_sjalvstart_svep_521();
  if (select count(*) from agent_events where event_type = 'sjalvstart_521' and data ->> 'plan' = o.plan_id::text) <> 2 then
    raise exception '521: den andra delen startades inte när pengarna räckte: %',
      (select zeus_sjalvstart_hinder_521(x.id) from zeus_byggorder x where x.plan_id = o.plan_id and x.status = 'stoppad');
  end if;
end $$;

-- Återställningen: ordagrant som före, två körningar är som en, och inget startas mer.
\ir ../../supabase/rollback/521_sjalvstart.sql
\ir ../../supabase/rollback/521_sjalvstart.sql
select pg_temp.del521('ater', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: b.js: fel.');
do $$ begin
  perform zeus_stopp_svep_339();
  if exists (select 1 from kalla_fore f where pg_get_functiondef(f.fn::regprocedure) <> f.k)
     or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_521$') or (pg_temp.sist('ater')).forsok <> 2 then
    raise exception '521: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/migrations/521_sjalvstart.sql
rollback;
\echo '521 OK: Pants stopp återspelade, en omstart per del, varje gräns, fel under omstart och återställning'
