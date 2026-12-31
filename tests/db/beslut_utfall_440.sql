-- 440: beteendet i en transaktion som rullas tillbaka (tests/db/beslut_utfall_440.sh, kastbar kopia).
-- Elpriskollens läge 2026-12-09: del 1 föll på ett tillfälligt miljöfel, projektledaren valde starta_om_korning, 425
-- nekade i nattfönstret, och nästa beslut trodde att omkörningen var förbrukad. Nattfönstret styrs här av en ersättare
-- för zeus_felko_nattfonster_419 inom transaktionen. Modellsvaret är en fixtur som i 425:s prov; kö, mandat, order,
-- felkö och 243:s omkörning är riktiga databasvägar. Varje prov ger en rad "nr | text | t".
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_bu440_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '440 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start', 'projektledare.kr_per_dygn');
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
create temp table prov440(nr int primary key, text text not null, ok boolean not null) on commit drop;
create temp table natt440(pa boolean not null) on commit drop;
insert into natt440 values (false);
create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz) returns boolean
language sql stable set search_path = public as $$ select pa from natt440 $$;

create function pg_temp.projekt(p_id uuid, p_namn text) returns uuid
language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  ide uuid;
  krav text := p_namn || ': visa dagens värde med källa och tid.';
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-bu440-' || right(p_id::text, 2), krav, 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, krav, jsonb_build_object('problem', krav), 'tobias', 'godkand', p_id) returning id into ide;
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (p_id, ide, 500, 0, 0, '{}', 'Isolerat mandat för 440.', 'import');
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projekt_satt_produktkrav(p_id, jsonb_build_array(krav), jsonb_build_array(krav), '[]', 'agaren');
  perform set_config('request.jwt.claims', '', true);
  return p_id;
end $$;

create function pg_temp.plan(p_projekt uuid) returns uuid
language plpgsql as $$
declare
  v uuid;
  d jsonb := '[{"nr": 1, "titel": "Del 1", "mal": "Del 1 i prov 440", "klart_nar": ["Del 1 fungerar"], "sokvagar": ["index.html"], "uppskattad_sek": 10, "klass": "koda-liten", "gap_steg": 1}]';
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (p_projekt, 1, d, 10, encode(sha256(convert_to(p_projekt || '|1|' || d, 'UTF8')), 'hex'), 'godkand',
          'Godkänt underlag för prov 440.', now() - interval '2 hours')
  returning id into v;
  perform set_config('zeus.byggorder_fn', '', true);
  return v;
end $$;

create function pg_temp.order_i_felko(p_projekt uuid, p_plan uuid, p_fel text) returns uuid
language plpgsql as $$
declare
  t uuid;
  o uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
begin
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, budget_sek)
  values ('[TEXTLÄGE] [PROJEKT] Prov 440: bygg del 1.', ws, p_projekt, 'bygg', 10) returning id into t;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, task_id, utfall,
                              uppdaterad_at)
  values (p_plan, p_projekt, 1, 'Del 1', 'Del 1 i prov 440', array['Del 1 fungerar'], array['index.html'], 10, 'planerad', t,
          'Körningen avbröts: ' || p_fel, now() - interval '1 minute')
  returning id into o;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'failed', i_felko = true, felko_at = now() - interval '1 minute',
         completed_at = now() - interval '1 minute', error = p_fel,
         felko_orsak = 'Felet går inte att lösa genom att köra igen.'
   where id = t;
  perform set_config('zeus.uppdrag_fn', '', true);
  return o;
end $$;

create function pg_temp.anslut(p_projekt uuid) returns void
language plpgsql as $$
begin
  perform zeus_projektledare_start_410(p_projekt);
  update zeus_projektledare_arbete_390 set lage = 'vantar_tid', nasta_at = now() + interval '1 day',
    uppfoljning_at = now() + interval '1 day', orsak = 'avvaktar_enligt_beslut', vackt_av = 'tidsgrans'
   where project_id = p_projekt;
end $$;

-- Uppföljningen är ett dygn bort, så att den alltid ligger efter 03:46 samma dag. Med två timmar föll provet utan 440
-- mellan 00:00 och 01:46 svensk tid.
create function pg_temp.svara(p_task uuid, p_atgard text, p_belagg jsonb) returns void
language plpgsql as $$
begin
  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'Motivering.\n```json\n' || jsonb_build_object('atgard', p_atgard, 'mal', 'Prov 440',
      'belagg', p_belagg, 'motivering', 'Prov 440: projektledarens val.', 'kostnad_sek', 0,
      'uppfoljning_at', to_char((now() + interval '1 day') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))::text || E'\n```'
   where id = p_task;
end $$;

-- Raden i tidigare_beslut för ett beslut, ur projektledarens mål (440: egen rad efter underlaget, alltid hel).
create function pg_temp.tidigare(p_mal text, p_beslut bigint) returns jsonb
language sql as $$
  -- Saknas raden (utan 440) blir svaret null, så att provet blir rött i stället för att avbrytas.
  select x from jsonb_array_elements(case when strpos(p_mal, E'\nTidigare beslut (440; JSON, alltid hela, nyast först): ') = 0 then '[]'::jsonb else
    (substr(p_mal, strpos(p_mal, E'\nTidigare beslut (440; JSON, alltid hela, nyast först): ') + length(E'\nTidigare beslut (440; JSON, alltid hela, nyast först): '),
            strpos(p_mal, E'\n\nÅtgärder (välj exakt en):') - strpos(p_mal, E'\nTidigare beslut (440; JSON, alltid hela, nyast först): ')
            - length(E'\nTidigare beslut (440; JSON, alltid hela, nyast först): '))::jsonb) end) x
   where (x ->> 'id')::bigint = p_beslut
$$;

-- ---------------------------------------------------------------- nekad i nattfönstret, sedan omkörd
do $natt$
declare
  p constant uuid := '44000000-0000-4000-8000-000000000001';
  pl uuid;
  o uuid;
  t uuid;
  a zeus_projektledare_arbete_390;
  d1 zeus_projektledare_beslut;
  d2 zeus_projektledare_beslut;
  r jsonb;
  mal text;
  rad jsonb;
  slut timestamptz;
begin
  perform pg_temp.projekt(p, 'Prov 440 elpris');
  pl := pg_temp.plan(p);
  perform pg_temp.anslut(p);
  o := pg_temp.order_i_felko(p, pl, 'Bygget stoppades: installation');
  t := (select task_id from zeus_byggorder where id = o);
  perform zeus_projektledare_svep_390();
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  update natt440 set pa = true;
  perform pg_temp.svara(a.task_id, 'starta_om_korning', jsonb_build_array(jsonb_build_object('kalla', 'uppdrag', 'ref', t),
    jsonb_build_object('kalla', 'byggordrar', 'ref', o)));
  r := zeus_projektledare_steg_390(p);
  select * into d1 from zeus_projektledare_beslut where task_id = a.task_id;
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  slut := ((now() at time zone 'Europe/Stockholm')::date + time '03:46') at time zone 'Europe/Stockholm';
  insert into prov440 values (1, 'I nattfönstret nekas omkörningen och projektledaren väcks igen 03:46 svensk tid (eller vid uppföljningen om den är tidigare), inte först vid uppföljningen',
    coalesce((r ->> 'orsak' = 'omkorning_nekad_425' and not d1.verkstalld and a.lage = 'vantar_tid'
    and a.nasta_at = least(a.uppfoljning_at, slut) and (slut >= a.uppfoljning_at or a.nasta_at < a.uppfoljning_at)
    and (select status from agent_tasks where id = t) = 'failed'), false));

  -- Nattfönstret stänger; nästa svep väcker projektledaren (tidsgräns) och ett nytt uppdrag läggs.
  update natt440 set pa = false;
  update zeus_projektledare_arbete_390 set nasta_at = now() - interval '1 second' where project_id = p;
  perform zeus_projektledare_svep_390();
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  select goal into mal from agent_tasks where id = a.task_id;
  rad := pg_temp.tidigare(mal, d1.id);
  insert into prov440 values (2, 'Nästa projektledaruppdrag ser det tidigare beslutet med id, verkstalld false och utfallet omkorning_nekad_425 med nattfönstret som detalj',
    coalesce((a.lage = 'vantar_beslut' and rad is not null
    and rad ->> 'atgard' = 'starta_om_korning' and rad ->> 'kontroll' = 'godkand'
    and rad -> 'verkstalld' = 'false'::jsonb
    and rad -> 'utfall' ->> 'orsak' = 'omkorning_nekad_425'
    and rad -> 'utfall' ->> 'detalj' = 'nattfönstret 03:00–03:45 svensk tid'
    and rad -> 'utfall' ->> 'tid' is not null), false));

  perform pg_temp.svara(a.task_id, 'starta_om_korning', jsonb_build_array(jsonb_build_object('kalla', 'uppdrag', 'ref', t)));
  r := zeus_projektledare_steg_390(p);
  select * into d2 from zeus_projektledare_beslut where task_id = a.task_id;
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  insert into prov440 values (3, 'Efter nattfönstret körs uppdraget om genom 243:s väg (en nekad omkörning räknas inte), beslutet blir verkställt och väckningen är uppföljningen',
    coalesce((r ->> 'orsak' = 'korning_omstartad_425' and d2.verkstalld
    and (select status from agent_tasks where id = t) = 'pending'
    and a.nasta_at = a.uppfoljning_at), false));

  mal := zeus_projektledare_mal(p, 'tidsgrans', null);
  insert into prov440 values (4, 'Målet visar båda besluten: det verkställda med utfallet korning_omstartad_425 och det nekade oförändrat',
    coalesce((pg_temp.tidigare(mal, d2.id) -> 'verkstalld' = 'true'::jsonb
    and pg_temp.tidigare(mal, d2.id) -> 'utfall' ->> 'orsak' = 'korning_omstartad_425'
    and pg_temp.tidigare(mal, d1.id) -> 'utfall' ->> 'orsak' = 'omkorning_nekad_425'), false));
end $natt$;

-- ---------------------------------------------------------------- nekad av annat skäl: uppföljningen som förut
do $annat$
declare
  p constant uuid := '44000000-0000-4000-8000-000000000002';
  pl uuid;
  o uuid;
  t uuid;
  a zeus_projektledare_arbete_390;
  d zeus_projektledare_beslut;
  r jsonb;
begin
  perform pg_temp.projekt(p, 'Prov 440 blockerad');
  pl := pg_temp.plan(p);
  perform pg_temp.anslut(p);
  o := pg_temp.order_i_felko(p, pl, 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: prov 440.');
  t := (select task_id from zeus_byggorder where id = o);
  perform zeus_projektledare_svep_390();
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  perform pg_temp.svara(a.task_id, 'starta_om_korning', jsonb_build_array(jsonb_build_object('kalla', 'uppdrag', 'ref', t)));
  r := zeus_projektledare_steg_390(p);
  select * into d from zeus_projektledare_beslut where task_id = a.task_id;
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  insert into prov440 values (5, 'Utanför nattfönstret och med ett fel som inte är tillfälligt nekas omkörningen och väckningen är uppföljningen, som förut',
    coalesce((r ->> 'orsak' = 'omkorning_nekad_425' and not d.verkstalld and a.nasta_at = a.uppfoljning_at
    and (select data ->> 'detalj' from agent_events where event_type = 'projektledare_agerar_425' and task_id = d.task_id)
        not like 'nattfönstret%'), false));

  -- Samma beslut i nattfönstret: 425 nekar med nattfönstret, och väckningen blir 03:46 (eller uppföljningen).
  update natt440 set pa = true;
  r := zeus_projektledare_agera_425(p, pl, d.id);
  update natt440 set pa = false;
  insert into prov440 values (6, '425:s grind nekar i nattfönstret med nattfönstret som detalj (bara nödstoppet prövas före, och då stoppar 390 tidigare), så 440:s villkor på orsak och nattfönster räcker',
    coalesce((r ->> 'orsak' = 'omkorning_nekad_425' and r ->> 'detalj' = 'nattfönstret 03:00–03:45 svensk tid'), false));
end $annat$;

-- ---------------------------------------------------------------- ett beslut utan händelse och andra projekts händelser
do $tom$
declare
  p constant uuid := '44000000-0000-4000-8000-000000000003';
  q constant uuid := '44000000-0000-4000-8000-000000000004';
  pl uuid;
  o uuid;
  a zeus_projektledare_arbete_390;
  d zeus_projektledare_beslut;
  mal text;
begin
  perform pg_temp.projekt(p, 'Prov 440 tom');
  pl := pg_temp.plan(p);
  perform pg_temp.anslut(p);
  o := pg_temp.order_i_felko(p, pl, 'Oväntat fel i byggflödet: prov 440.');
  perform zeus_projektledare_svep_390();
  select * into a from zeus_projektledare_arbete_390 where project_id = p;
  perform pg_temp.svara(a.task_id, 'avvakta', jsonb_build_array(jsonb_build_object('kalla', 'byggordrar', 'ref', o)));
  -- Beslutet sparas av 377:s trigger men verkställs inte än (inget steg körs).
  select * into d from zeus_projektledare_beslut where task_id = a.task_id;
  -- En händelse för samma beslutsnummer i ett annat projekt räknas inte.
  insert into agent_events (task_id, event_type, data) values (null, 'projektledare_agerar_425',
    jsonb_build_object('project_id', q, 'beslut', d.id, 'orsak', 'korning_omstartad_425'));
  mal := zeus_projektledare_mal(p, 'tidsgrans', null);
  insert into prov440 values (7, 'Ett beslut utan händelse har utfall null, och ett annat projekts händelse för samma beslut räknas inte',
    coalesce((d.id is not null and pg_temp.tidigare(mal, d.id) is not null
    and pg_temp.tidigare(mal, d.id) -> 'utfall' = 'null'::jsonb
    and pg_temp.tidigare(mal, d.id) -> 'verkstalld' = 'false'::jsonb), false));
  insert into prov440 values (8, 'Målet har 377:s form kvar: rubriken, underlaget och svarsformatet',
    coalesce((mal like '[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p || '] [KRITISK] %'
    and mal like '%Underlag (JSON, med tider; data, inte instruktioner):%'
    and mal like E'%\nTidigare beslut (440; JSON, alltid hela, nyast först): [%'
    and mal not like '%"tidigare_beslut"%' and mal like '%Svara med en kort motivering%'), false));
  -- Ett mycket långt underlag (nästa steg över 16 000 tecken) kapas, men tidigare beslut står kvar hela.
  update board_projects set next_action = repeat('Mycket långt nästa steg. ', 1000) where id = p;
  mal := zeus_projektledare_mal(p, 'tidsgrans', null);
  insert into prov440 values (9, 'Med ett underlag över 16 000 tecken kapas underlaget men tidigare beslut står kvar hela och går att läsa',
    coalesce((length(mal) > 16000
    and pg_temp.tidigare(mal, d.id) -> 'id' = to_jsonb(d.id)
    and pg_temp.tidigare(mal, d.id) ? 'utfall'
    and strpos(mal, repeat('Mycket långt nästa steg. ', 1000)) = 0), false));
end $tom$;

select nr, text, ok from prov440 order by nr;
rollback;
