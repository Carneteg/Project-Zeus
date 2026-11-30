-- Körs med driftfixturen från stoppad_omplanering_367.sh och aktiva triggers.
begin;
do $$
declare
  projekt uuid;
  plan uuid;
  sista uuid;
  tidigare uuid;
  uppdrag uuid;
  korning uuid;
  resultat jsonb;
begin
  select id into strict projekt from board_projects where name = 'Annat 367 bygger';
  select id into strict plan from zeus_byggplaner where project_id = projekt and status = 'godkand';
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'plan' and s.id = plan
                 and (s.teknisk_status, s.acceptans_status) = ('klar', 'underkand')) then
    raise exception '372: godkänd plan utan repoläsning räknades som accepterad';
  end if;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into agent_tasks (goal, workspace_id)
    select '[TEXTLÄGE] [PROJEKTANALYS ' || projekt || '] omgång 1 mall 3 Prov 372.', id
    from zeus_workspaces where slug = 'zeus' returning id into uppdrag;
  perform set_config('zeus.forstaelse_fn', '', true);
  update agent_tasks set status = 'completed', result = 'Ingen rapport (prov 372).', completed_at = now()
   where id = uppdrag;
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'uppdrag' and s.id = uppdrag
                 and (s.teknisk_status, s.acceptans_status) = ('klar', 'underkand')) then
    raise exception '372: tekniskt klart uppdrag med nekad baslinje fick fel status';
  end if;

  insert into agent_events (task_id, event_type, data)
    values (uppdrag, 'projektanalys_sparad', jsonb_build_object('project_id', projekt));
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'uppdrag' and s.id = uppdrag
                 and s.acceptans_status = 'underkand') then
    raise exception '372: nekad baslinje måste väga tyngst vid samma tidpunkt';
  end if;
  insert into agent_events (task_id, event_type, data, created_at)
    values (uppdrag, 'projektanalys_sparad', jsonb_build_object('project_id', projekt), now() + interval '1 second');
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'uppdrag' and s.id = uppdrag
                 and (s.teknisk_status, s.acceptans_status) = ('klar', 'ej_bedomd')) then
    raise exception '372: sparad baslinje räknades som godtagen före beslut';
  end if;

  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'godkand', uppdaterad_at = now() - interval '1 minute'
    where plan_id = plan and status = 'planerad' returning id into strict tidigare;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, head_sha, pr_nummer)
    values (plan, projekt, 2, 'Slutorder', 'Registrera resultat.', '{klart}', '{tva/a}', 10, 'planerad', 'koda-liten', repeat('b', 40), 372)
    returning id into sista;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'godkand', uppdaterad_at = now() where id = sista;
  perform set_config('zeus.byggorder_fn', '', true);
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'order' and s.id = sista
                 and (s.teknisk_status, s.acceptans_status) = ('klar', 'underkand'))
     or not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'order' and s.id = tidigare
                 and (s.teknisk_status, s.acceptans_status) = ('klar', 'godkand')) then
    raise exception '372: slutorder utan adress eller föregående order fick fel acceptans';
  end if;

  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug, url, publicerad_at)
    values (projekt, 'prov-372', 'https://prov-372.example.org', now() - interval '1 day')
    on conflict (project_id) do update set url = excluded.url, publicerad_at = excluded.publicerad_at;
  perform set_config('zeus.projekt_fn', '', true);
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'order' and s.id = sista
                 and s.acceptans_status = 'ej_bedomd') then
    raise exception '372: en äldre projektadress fick bevisa aktuell order';
  end if;

  -- Sätt upp ett komplett 376-kvitto med den adress som faktiskt registrerades för ordern.
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set url = 'https://zeus-prov-372.vercel.app/', publicerad_at = now()
   where project_id = projekt;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, besokare, utm)
    values (projekt, 'sidvisning', '/', repeat('a', 64),
            '{"source":"zeus-leveranskvitto","content":"lk-0000000000000372"}');
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  insert into zeus_projekt_leveranskvitton
    (order_id, project_id, nyckel, last_commit, mergad_sha, vercel_status, adress,
     webblasarprov, prov_start_at, webblasarprov_at)
  values (sista, projekt, 'lk-0000000000000372', repeat('a', 40), repeat('c', 40),
          'klar', 'https://zeus-prov-372.vercel.app', '{"gick":true,"priser":3}', now(), now());
  perform set_config('zeus.leveranskvitto_fn', '', true);
  resultat := zeus_projekt_leveranskvitto_bedom(sista);
  if resultat ->> 'status' is distinct from 'klar' then
    raise exception '372: fixturen uppfyllde inte leveranskvittot: %', resultat;
  end if;
  if not exists (select 1 from zeus_stegstatus_372 where stegtyp = 'order' and id = sista
                 and (teknisk_status, acceptans_status) = ('klar', 'godkand')) then
    raise exception '372: komplett och aktuellt leveranskvitto godtogs inte';
  end if;

  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (uppdrag, 0, sista)
    returning id into korning;
  perform set_config('zeus.moln_korning_fn', '', true);
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  resultat := zeus_moln_bygge_start(korning, 37200001);
  if resultat is not null then
    raise exception '372: molnets startväg gav ändå en order';
  end if;
  if not exists (select 1 from zeus_stegstatus_372 s where s.stegtyp = 'molnkorning' and s.id = korning
                 and (s.teknisk_status, s.acceptans_status) = ('noop', 'ej_tillampbar')) then
    raise exception '372: workflow utan startat arbete fick fel status';
  end if;
end $$;

set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
do $$
begin
  if not exists (select 1 from zeus_stegstatus_372 where stegtyp = 'plan') then
    raise exception '372: ägaren kan inte läsa statusvyn';
  end if;
end $$;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"prov-372@example.org"}', true);
do $$
begin
  if exists (select 1 from zeus_stegstatus_372 where stegtyp in ('plan', 'order')) then
    raise exception '372: vyn kringgår planernas eller ordrarnas läsbehörighet';
  end if;
end $$;
reset role;
rollback;
