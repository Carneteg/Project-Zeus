-- 522 på den driftlika basen: en del som provaren (514) stoppar startas om av Zeus en gång när felet är nytt (521), och annars får
-- ägaren frågan med rätt avsändare. Provet visar också felet före 522. Kräver 515 och 521. Allt rullas tillbaka.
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

create temp table o522 (lage text primary key, project_id uuid, plan_id uuid) on commit drop;
-- Ett aktivt projekt med mandat, en godkänd plan och del 1 med ett försök per text. Det sista försöket är i granskning.
create function pg_temp.del522(p_lage text, variadic p_utfall text[]) returns void language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Startsida","mal":"Prov 522: en sida.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values ('Prov 522 ' || p_lage, 'Prov 522.', 'aktiv', 'Validering', 'Prov 522.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'Prov 522 ' || p_lage, '{"problem": "Prov 522."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 100, 0, 0, 0, '{}', 'Prov 522.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  perform set_config('session_replication_role', 'replica', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 10, repeat('5', 64), 'godkand', 'Prov 522: planen.', now()) returning id into plan;
  for k in 1..cardinality(p_utfall) loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass,
                                bygg_leverantor, bygg_modell, utfall, kostnad_sek, uppdaterad_at)
    values (plan, pid, 1, k - 1, f, 'Startsida', 'Prov 522: en sida.', array['CI är grön'], array['ett/a'], 10,
            case when k < cardinality(p_utfall) then 'underkand' else 'granskas' end, 'koda-liten', 'anthropic', 'claude-sonnet-5-5',
            case when k < cardinality(p_utfall) then p_utfall[k] end, 5, now() - interval '1 hour')
    returning id into f;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  k := cardinality(p_utfall);
  insert into o522 values (p_lage, pid, plan);
  if p_utfall[k] like 'Provaren kunde %' then  -- provet gick inte att göra: molnet anmäler ett hinder (365)
    perform set_config('session_replication_role', 'replica', true);
    update zeus_byggorder set head_sha = repeat('a', 40), pr_nummer = 7 where id = f;
    perform set_config('session_replication_role', 'origin', true);
    perform zeus_byggorder_granskningshinder(f, repeat('a', 40), p_utfall[k]);
  elsif zeus_byggorder_granskad(f, false, p_utfall[k]) ->> 'status' <> 'stoppad' then
    raise exception '522: % stoppades inte', p_lage;
  end if;
  -- Stoppet ligger före rättningen i tid; provet kör allt i en transaktion, där now() står still.
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set uppdaterad_at = now() - interval '1 hour' where id = f;
  perform set_config('session_replication_role', 'origin', true);
end $f$;
create function pg_temp.sist(p text) returns zeus_byggorder language sql as $f$
  select b from zeus_byggorder b join o522 x on x.plan_id = b.plan_id where x.lage = p order by b.forsok desc limit 1 $f$;
create function pg_temp.kort(p text) returns zeus_agarbeslut language sql as $f$
  select b from zeus_agarbeslut b join o522 x on x.project_id = b.project_id where x.lage = p and b.status = 'vantar' $f$;
create function pg_temp.rattat(p text, p_pr int) returns void language sql as $f$
  select zeus_ingrepp_registrera('claude', p_pr, 'Carneteg/Project-Zeus', null, (pg_temp.sist(p)).id, 'Prov 522: rättat i Zeus.') $f$;
create function pg_temp.startad(p text) returns boolean language sql as $f$
  select exists (select 1 from agent_events e join o522 x on x.plan_id::text = e.data ->> 'plan' where x.lage = p and e.event_type = 'sjalvstart_521') $f$;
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
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_(339|508|513|515|521)$';

-- Läget före 522 under eget namn, för jämförelsen nedan.
do $$ begin
  execute replace(pg_get_functiondef('public.zeus_sakfel_kvar_508(uuid)'::regprocedure), 'public.zeus_sakfel_kvar_508', 'pg_temp.kvar_fore');
end $$;

-- Före 522: ett nytt fel från provaren startar inget, och ägaren får det gamla sakfelet med orden att inget är mergat.
select pg_temp.del522('fore', 'Granskaren: Sakfel: a.js: fel summa.', 'CI är röd: enhetstesterna faller.', 'Provaren: Bokningen sparas två gånger.');
do $$ begin
  perform zeus_stopp_svep_339();
  if pg_temp.startad('fore') or zeus_sakfel_kvar_508((pg_temp.sist('fore')).id) not like 'Granskaren: Sakfel: a.js%' then
    raise exception '522: provet återskapar inte felet: %', zeus_sakfel_kvar_508((pg_temp.sist('fore')).id);
  end if;
end $$;

\ir ../../supabase/migrations/522_provarstopp.sql

-- Ett nytt fel startas om utan ägaren. Samma sorts fel igen gör det inte, om inte orsaken i Zeus är rättad.
select pg_temp.del522('forsta', 'CI är röd: enhetstesterna faller.', 'CI är röd: enhetstesterna faller.', 'Provaren: Bokningen sparas två gånger.'),
  pg_temp.del522('efter_sakfel', 'Granskaren: Sakfel: a.js: fel.', 'K1 stoppar publicering. målytor', 'Provaren: Bokningen sparas två gånger.'),
  pg_temp.del522('sakfel_efter', 'CI är röd: enhetstesterna faller.', 'Provaren: Bokningen sparas två gånger.', 'Granskaren: Sakfel: a.js: fel.'),
  pg_temp.del522('igen', 'Granskaren: Sakfel: a.js: fel.', 'Provaren: Bokningen sparas två gånger.', 'Provaren: Sidan slutar svara efter ett avbrott.'),
  pg_temp.del522('rattat', 'CI är röd: enhetstesterna faller.', 'Provaren: Bokningen sparas två gånger.', 'Provaren: Bokningen sparas två gånger.');
do $$
declare v text; n zeus_byggorder; b zeus_agarbeslut;
begin
  perform zeus_stopp_svep_339();
  select string_agg(lage, ' ' order by lage collate "C") into v from o522 where pg_temp.startad(lage);
  if v is distinct from 'efter_sakfel fore forsta sakfel_efter' then raise exception '522: fel delar startades: %', v; end if;
  n := pg_temp.sist('efter_sakfel');
  if n.forsok <> 3 or n.status <> 'planerad' or n.mal not like '%Nytt försök som Zeus startar själv.%Provaren: Bokningen sparas två gånger.%Rätta det%'
     or n.mal like '%inte är bekräftat rättat%' or (pg_temp.kort('efter_sakfel')).id is not null then
    raise exception '522: omstarten blev fel: %', to_jsonb(n);
  end if;
  b := pg_temp.kort('igen');
  if b.rubrik not like 'Ska Zeus försöka igen%' or b.forklaring not like 'Provaren hittade ett fel i den färdiga produkten%Koden är redan inlagd%Felet: Sidan slutar svara%'
     or b.forklaring like '%Inget av koden%' or b.forklaring like '%något annat%' then
    raise exception '522: ägarens fråga blev fel: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja');
  n := pg_temp.sist('igen');
  if n.forsok <> 3 or n.status <> 'planerad' or n.mal not like '%Provarens fel i den färdiga produkten: Sidan slutar svara%' or n.mal like '%stoppades av:%' then
    raise exception '522: ägarens ja gav inte ett nytt försök: %', to_jsonb(n);
  end if;
  perform pg_temp.rattat('rattat', 9);
  perform zeus_stopp_svep_339();
  if not pg_temp.startad('rattat') then
    raise exception '522: en rättning i Zeus startade inte delen: %', zeus_sjalvstart_hinder_521((pg_temp.sist('rattat')).id);
  end if;
end $$;

-- En gång per del: nästa stopp går till ägaren.
do $$
declare o zeus_byggorder := pg_temp.sist('forsta');
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set status = 'granskas', klass = 'koda-liten', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5' where id = o.id;
  perform set_config('session_replication_role', 'origin', true);
  perform zeus_byggorder_granskad(o.id, false, 'Provaren: Bokningen sparas fortfarande två gånger.');
  perform zeus_stopp_svep_339();
  if (pg_temp.sist('forsta')).id <> o.id or (pg_temp.kort('forsta')).rubrik not like 'Ska Zeus försöka igen%' then
    raise exception '522: en andra omstart, eller ingen fråga: %', to_jsonb(pg_temp.kort('forsta'));
  end if;
end $$;

-- Gick provet inte att göra: ett rättat sakfel frågas inte om igen, men provarens eget fel står kvar.
select pg_temp.del522('hinder', 'CI är röd: enhetstesterna faller.', 'Granskaren: Sakfel: a.js: fel.', 'Provaren kunde inte genomföra provet: tiden tog slut.'),
  pg_temp.del522('hinder_efter', 'CI är röd: enhetstesterna faller.', 'Provaren: Bokningen sparas två gånger.', 'Provaren kunde inte genomföra provet: tiden tog slut.');
do $$ begin
  perform zeus_stopp_svep_339();
  if (pg_temp.sist('hinder')).status <> 'stoppad' or (pg_temp.kort('hinder')).id is not null or pg_temp.startad('hinder')
     or (pg_temp.kort('hinder_efter')).forklaring not like 'Provaren hittade ett fel%Felet: Bokningen sparas%något annat: Granskningshinder%' then
    raise exception '522: hindret: %, %', to_jsonb(pg_temp.kort('hinder')), to_jsonb(pg_temp.kort('hinder_efter'));
  end if;
end $$;

-- Vilket fel som är kvar när två stopp följer på röd CI, och sedan när provarens fel ligger först.
do $$
declare
  r record; o zeus_byggorder := pg_temp.sist('hinder'); v text;
  s text := 'Granskaren: Sakfel: a.js: fel.'; k text := 'K1 stoppar publicering. målytor'; p text := 'Provaren: Bokningen sparas två gånger.';
  h text := 'Granskningshinder (365): Provaren ';
  n int := 0; f text;
  alla text[] := array[s, k, p, 'CI är röd: x', 'Godkänd men PR #7 kunde inte mergas', 'K1 kunde inte verifiera bygget. APIError',
    'Granskaren: Sakfel: b.js: annat fel.', 'Granskningshinder (365): Ingen modell kunde granska', 'Byggaren stoppade (424): x',
    h || 'kunde inte starta: ingen modell', h || 'kunde inte genomföra provet: Vercel blev inte klar', h || 'stannade med ett oväntat fel'];
begin
  perform set_config('session_replication_role', 'replica', true);
  for r in select * from (values
      (1, s, p, p), (2, p, s, s), (3, p, k, k), (4, k, p, p), (5, p, 'CI är röd: x', p),
      (6, p, 'Godkänd men PR #7 kunde inte mergas', p), (7, s, 'Godkänd men PR #7 kunde inte mergas', null),
      (8, k, 'Godkänd men PR #7 kunde inte mergas', null), (9, p, 'K1 kunde inte verifiera bygget. APIError', p),
      (10, s, h || 'kunde inte starta: ingen modell', null), (11, k, h || 'kunde inte starta: ingen modell', k),
      (12, k, h || 'kunde inte genomföra provet: Vercel blev inte klar', null), (13, k, h || 'stannade med ett oväntat fel', null),
      (14, s, 'Granskningshinder (365): Ingen modell kunde granska', s), (15, k, 'Granskningshinder (365): Ingen modell kunde granska', k)
    ) x(nr, forra, sista, vantat) loop
    update zeus_byggorder set utfall = case forsok when 0 then 'CI är röd: x' when 1 then r.forra else r.sista end where plan_id = o.plan_id;
    v := zeus_sakfel_kvar_508(o.id);
    if v is distinct from r.vantat then raise exception '522: fall % gav %', r.nr, v; end if;
  end loop;
  for r in select * from (values
      (1, s, 'Godkänd men PR #7 kunde inte mergas', p), (2, k, 'Godkänd men PR #7 kunde inte mergas', p), (3, s, h || 'stannade med ett oväntat fel', p),
      (4, s, 'K1 kunde inte verifiera bygget. APIError', p), (5, s, 'CI är röd: x', s), (6, s, k, k), (7, k, h || 'kunde inte starta: ingen modell', k)
    ) x(nr, forra, sista, vantat) loop
    update zeus_byggorder set utfall = case forsok when 0 then p when 1 then r.forra else r.sista end where plan_id = o.plan_id;
    if zeus_sakfel_kvar_508(o.id) is distinct from r.vantat then raise exception '522: efter provarens fel, fall % gav %', r.nr, zeus_sakfel_kvar_508(o.id); end if;
  end loop;
  -- Varje ordning av tre stopp. Utan provaren är svaret som före 522. Provarens fel står kvar tills ett nyare fel tar över, och kortet
  -- säger aldrig att inget är inlagt när provaren har hunnit börja.
  for r in select a.t as t1, b.t as t2, c.t as t3 from unnest(alla) a(t) cross join unnest(alla) b(t) cross join unnest(alla) c(t) loop
    update zeus_byggorder set utfall = (array[r.t1, r.t2, r.t3])[forsok + 1] where plan_id = o.plan_id;
    v := zeus_sakfel_kvar_508(o.id);
    n := n + 1;
    if concat(r.t1, r.t2, r.t3) !~ 'Provaren' then
      if v is distinct from pg_temp.kvar_fore(o.id) or zeus_inlagd_522(o.id) is not null then raise exception '522: ändrat svar utan provaren: %, %', r, v; end if;
    elsif p = any(array[r.t1, r.t2, r.t3]) and v is null then
      raise exception '522: provarens fel tappades: %', r;
    end if;
    f := zeus_omstart_text_513(o.id) ->> 'forklaring';
    if v is not null and (f like '%Inget av koden är inlagt%') <> (concat(r.t1, r.t2, r.t3) !~ 'Provaren(: | stannade| kunde inte genomföra)') then
      raise exception '522: kortet säger fel om vad som är inlagt: %, %', r, f;
    end if;
    if p = any(array[r.t1, r.t2, r.t3]) and strpos(f, 'Bokningen sparas') = 0 then raise exception '522: kortet nämner inte provarens fel: %, %', r, f; end if;
  end loop;
  if n <> 1728 then raise exception '522: % ordningar prövades', n; end if;
  update zeus_byggorder set utfall = p where id = o.id;
  perform set_config('zeus.rokprov_prov_projekt', o.project_id::text, true);
  if zeus_sakfel_kvar_508(o.id) is not null then raise exception '522: rökprovets sandlåda ger ägaren en fråga'; end if;
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  perform set_config('session_replication_role', 'origin', true);
end $$;

-- Går frågan inte att ställa får Claude ett ärende med rätt rubrik.
select pg_temp.del522('arende', 'CI är röd: enhetstesterna faller.', 'CI är röd: enhetstesterna faller.', 'CI är röd: enhetstesterna faller.');
do $$
declare o zeus_byggorder := pg_temp.sist('arende');
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set utfall = 'Provaren: Bokningen sparas två gånger.' where id = o.id;
  perform set_config('session_replication_role', 'origin', true);
  create function pg_temp.nej() returns trigger language plpgsql as $t$ begin raise exception 'prov 522: frågan nekas'; end $t$;
  create trigger prov522 before insert on zeus_agarbeslut for each row execute function pg_temp.nej();
  insert into agent_events (event_type, data) values ('byggorder_tekniskt_stopp_424', jsonb_build_object('order', o.id));
  drop trigger prov522 on zeus_agarbeslut;
  if not exists (select 1 from zeus_arende a where a.order_id = o.id and a.kalla = 'stoppad_del' and a.rubrik like 'Provaren stoppar del 1%'
                   and a.beskrivning like 'Provaren fann ett fel%') then
    raise exception '522: ärendet: %', (select jsonb_agg(to_jsonb(a)) from zeus_arende a where a.order_id = o.id);
  end if;
  update zeus_agarbeslut set status = 'inaktuell' where project_id = o.project_id and status = 'vantar';
  delete from agent_events where data ->> 'order' = o.id::text;
  insert into agent_events (event_type, data) values ('byggorder_tekniskt_stopp_424', jsonb_build_object('order', o.id));
  if not exists (select 1 from agent_events e where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'order' = o.id::text) then
    raise exception '522: händelsen saknas';
  end if;
end $$;

-- Återställningen: ordagrant som före, och två körningar är som en.
\ir ../../supabase/rollback/522_provarstopp.sql
\ir ../../supabase/rollback/522_provarstopp.sql
do $$ begin
  if exists (select 1 from kalla_fore f where pg_get_functiondef(f.fn::regprocedure) <> f.k)
     or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_522$')
     or exists (select 1 from zeus_selftest_sjalvstart_521() where ok is not true) then
    raise exception '522: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/migrations/522_provarstopp.sql
rollback;
\echo '522 OK: provarens stopp startas om en gång, annars rätt fråga till ägaren; hinder, sandlåda, ärende och återställning'
