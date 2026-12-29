-- 514 på den driftlika basen: underlaget följer spärren och planen, och provarens nej stoppar delen och ger högst tre
-- varv genom den väg som redan finns (zeus_byggorder_granskad). Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '2' where nyckel = 'bygge.max_rattningar';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
create temp table fore514 on commit drop as
  select p.oid::regprocedure::text f, md5(pg_get_functiondef(p.oid)) m from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
\ir ../../supabase/migrations/514_provarloop.sql

-- Startgrinden (481) kräver systemkarta och mätpunkt. Den gäller hur ett projekt startas, inte hur en del granskas.
do $$ declare t text; begin
  for t in select tgname from pg_trigger where tgfoid = 'zeus_projektstart_grind_481'::regproc and tgrelid = 'zeus_byggorder'::regclass loop
    execute format('alter table zeus_byggorder disable trigger %I', t);
  end loop;
end $$;
create temp table o514 (del int primary key, id uuid) on commit drop;
do $$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Boka","mal":"Prov 514: boka.","klart_nar":["Besökaren kan boka"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"},
                   {"nr":2,"titel":"Avboka","mal":"Prov 514: avboka.","klart_nar":["Besökaren kan avboka"],"sokvagar":["tva/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values ('Prov 514', 'Prov 514.', 'aktiv', 'Validering', 'Prov 514.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'Prov 514', '{"problem": "Prov 514."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 1000, 0, 0, 0, '{}', 'Prov 514.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 20, repeat('4', 64), 'godkand', 'Prov 514: planen.', now()) returning id into plan;
  perform set_config('session_replication_role', 'replica', true);
  for k in 1..2 loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, bygg_leverantor, bygg_modell)
    values (plan, pid, k, 0, delar -> (k - 1) ->> 'titel', delar -> (k - 1) ->> 'mal', array[delar -> (k - 1) -> 'klart_nar' ->> 0],
            array[delar -> (k - 1) -> 'sokvagar' ->> 0], 10, 'granskas', 'koda-liten', 'anthropic', 'claude-sonnet-5-5') returning id into f;
    insert into o514 values (k, f);
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
end $$;

-- Underlaget: null när spärren är av, bara den egna delen tills de andra är klara, hela planen vid den sista.
do $$
declare d1 uuid := (select id from o514 where del = 1); d2 uuid := (select id from o514 where del = 2); u jsonb;
begin
  if exists (select 1 from zeus_selftest_provarloop_514() where ok is not true) or (select count(*) from zeus_selftest_provarloop_514()) <> 5 then
    raise exception '514: självtestet: %', (select string_agg(t.test || ' ' || t.detalj, '; ') from zeus_selftest_provarloop_514() t where t.ok is not true);
  end if;
  if zeus_provarloop_underlag_514(d1) is not null then raise exception '514: underlag fast spärren är av'; end if;
  update zeus_installningar set varde = 'true' where nyckel = 'provarloop.aktiv';
  if exists (select 1 from zeus_selftest_provarloop_514() where ok is not true)
     or zeus_installning('provarloop.aktiv') <> 'true'::jsonb then raise exception '514: självtestet med spärren på'; end if;
  u := zeus_provarloop_underlag_514(d1);
  if u <> '{"hela": false, "delar": [{"nr": 1, "titel": "Boka", "klart_nar": ["Besökaren kan boka"]}]}' then raise exception '514: del 1: %', u; end if;
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set status = 'godkand' where id = d1;
  perform set_config('session_replication_role', 'origin', true);
  u := zeus_provarloop_underlag_514(d2);
  if u -> 'hela' <> 'true' or jsonb_array_length(u -> 'delar') <> 2 then raise exception '514: sista delen: %', u; end if;
  if zeus_provarloop_underlag_514(d1) -> 'hela' <> 'false' then raise exception '514: del 1 räknas som sist'; end if;
end $$;

-- Provarens nej: en rättning med provarens text i målet, sedan en till, sedan stopp. Aldrig ett miljö- eller CI-fel.
do $$
declare
  o zeus_byggorder; r jsonb; varv int;
  v_mot text := 'Provaren: Ett dubbelklick på Boka sparar samma bokning två gånger. Gjorde: klicka "Boka" 2 gånger snabbt. Hände: två rader.';
begin
  if zeus_felsignatur(v_mot) <> 'ovrigt' then raise exception '514: felsignaturen är %', zeus_felsignatur(v_mot); end if;
  select b.* into o from zeus_byggorder b join o514 x on x.id = b.id and x.del = 2;
  for varv in 0..2 loop
    perform set_config('session_replication_role', 'replica', true);
    update zeus_byggorder set status = 'granskas', klass = 'koda-liten', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5' where id = o.id;
    perform set_config('session_replication_role', 'origin', true);
    r := zeus_byggorder_granskad(o.id, false, v_mot);
    if varv < 2 then
      if r ->> 'status' <> 'underkand' then raise exception '514: varv % gav %', varv, r; end if;
      select * into o from zeus_byggorder where id = (r ->> 'rattning')::uuid;
      if o.forsok <> varv + 1 or o.mal not like '%Ett dubbelklick på Boka%' then raise exception '514: rättning % är %', varv + 1, to_jsonb(o); end if;
    elsif r ->> 'status' <> 'stoppad' then raise exception '514: det tredje nejet gav %', r;
    end if;
  end loop;
  if exists (select 1 from zeus_byggorder where plan_id = o.plan_id and del_nr = 2 and status = 'godkand') then
    raise exception '514: en underkänd del blev godkänd';
  end if;
end $$;

-- Mutation: utan spärren i funktionen ska självtestet falla.
savepoint mutation;
do $$ begin
  execute replace(pg_get_functiondef('public.zeus_provarloop_underlag_514(uuid)'::regprocedure), 'is distinct from ''true''::jsonb', 'is null');
  if (select ok from zeus_selftest_provarloop_514() where test like '2.%') then raise exception '514: självtestet missar spärren'; end if;
end $$;
rollback to mutation;

-- Återställningen: två gånger, och inga andra funktioner har ändrats.
\ir ../../supabase/rollback/514_provarloop.sql
\ir ../../supabase/rollback/514_provarloop.sql
do $$ begin
  if exists (select 1 from zeus_installningar where nyckel = 'provarloop.aktiv')
     or exists ((select f, m from fore514) except (select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)) from pg_proc p
                 where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'))
     or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_514$') then
    raise exception '514: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/migrations/514_provarloop.sql
rollback;
\echo '514 OK: underlag efter spärr och plan, provarens nej ger två rättningar och sedan stopp, mutation och återställning'
