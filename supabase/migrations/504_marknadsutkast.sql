-- En intern beställning för Elpriskollen via 415. Ingen extern åtgärd eller ändring av rollmandat.
-- Driftordning: kräver 415 och 466. Kör efter 506.
-- Kör hela filen i en transaktion. Inget uppdrag vid installation. Se vantar/504.json.
do $kontroll$
begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_roller_svep_415()'::regprocedure)
      is distinct from '6a7d1f0c6e54ca9bf78cda69f9419dc2' then
    raise exception '504: rollsvepet har ändrats';
  end if;
end $kontroll$;

create function public.zeus_marknad_svar_504(s jsonb)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select case when jsonb_typeof(s) = 'object' then
    s - array['hypotes','utkast','kundinitiativ','matning'] = '{}'::jsonb
    and not exists (
      select from unnest(array['hypotes','utkast','kundinitiativ','matning']) f
      where jsonb_typeof(s->f) is distinct from 'string'
         or length(btrim(s->>f)) not between 10 and 500 or s->>f !~ '[[:alpha:]]'
    )
  else false end
$$;
revoke all on function public.zeus_marknad_svar_504(jsonb) from public, anon, authenticated, service_role;

create function public.zeus_marknad_svep_504()
returns text language plpgsql set search_path = public, pg_temp as $$
declare
  p constant uuid := '34892b56-244f-4bb0-b2f0-b39827af8644';
  ref jsonb;
  tidigare_ref jsonb;
  uppdrag uuid;
  rollhuvud constant text := '[TEXTLÄGE] [KLASS:skriva] [ROLL:marknadsforare '||p||'] %';
  paket constant text := 'Internt organiskt textutkast för Elpriskollen. Ingen publicering, kontakt, betalning, länk eller extern åtgärd. '
    || 'Använd bara givna fakta. Lägg inga löften om besparingar eller pris. Efterfrågan är okänd. '
    || 'Svara med ett enda json-block i finish_task, med exakt fyra textfält om 10–500 tecken vardera. '
    || 'hypotes: en möjlig målgrupp och dess problem. utkast: ett förslag för egen sida om elpriser. '
    || 'kundinitiativ: en frivillig handling efter visade villkor. matning: nämnare, mätperiod och hur interna prov utesluts.';
  t agent_tasks;
  r jsonb;
  utfall text;
  budget numeric;
begin
  -- Samma lås som rollbudgeten. Även två samtidiga svep får bara beställa en gång.
  perform pg_advisory_xact_lock(415, hashtext(p::text));
  -- Projekt och pilottyp bildar engångsnyckeln, även om en ny leverans tillkommer.
  select a.id, e.data->'ref' into uppdrag, tidigare_ref
    from agent_events e join agent_tasks a on a.id=e.task_id
   where e.event_type='roll_vackt' and e.data->>'project_id'=p::text and e.data->>'roll'='marknadsforare'
     and e.data#>>'{ref,typ}'='marknadsutkast_504' and e.data#>>'{ref,project_id}'=p::text
     -- 415:s rolluppdrag har normalt inget äldre projekt_id; rollhuvudet och händelsen binder projektet.
     and (a.projekt_id=p or a.projekt_id is null) and (a.board_project_id=p or a.board_project_id is null)
     and a.workspace_id=(select id from zeus_workspaces where slug='zeus') and a.goal like rollhuvud
   order by e.id limit 1;
  if uppdrag is not null then
    select * into strict t from agent_tasks where id=uppdrag;
    if exists (select from agent_events where task_id=t.id and event_type='marknad_svar_504') then
      return 'avslutat';
    end if;
  end if;

  -- För en ny order: filtrera bort ofullständiga/felaktiga kvitton före rangordning.
  -- För ett befintligt uppdrag: verifiera enbart den kanoniska referens som bands vid beställning.
  select k.ref into ref
    from board_projects b join zeus_projektbyggen g on g.project_id=b.id
    join lateral (
      select v.ref from zeus_projekt_leveranskvitton x
      join zeus_byggorder o on o.id=x.order_id and o.project_id=x.project_id
      cross join lateral (select jsonb_build_object('typ','marknadsutkast_504','project_id',p,
        'order_id',x.order_id,'kvitto_nyckel',x.nyckel,'mergad_sha',x.mergad_sha,'pr_nummer',x.pr_nummer) as ref) v
      where x.project_id=b.id and x.status='klar'
        and x.publiceringsgrind @> '{"byggd":{"godkand":true},"publik":{"godkand":true}}'
        and x.webblasarprov @> '{"gick":true}'
        and x.adress=rtrim(g.url,'/') and rtrim(x.projekt_url,'/')=x.adress
        and (uppdrag is null or v.ref=tidigare_ref)
      order by x.created_at desc, x.order_id desc limit 1
    ) k on true
    where b.id=p and b.slug='elpriskollen' and b.status='aktiv' and b.projektklass='intakt'
      and not b.sales_paused and not b.waiting_on_owner
      and not exists (select from zeus_projekt_paus where project_id=p and lage<>'aktiv')
      and g.slug=b.slug and g.status='klar' and g.publicerad_at is not null
      and zeus_installning('nodstopp')='false'::jsonb
      and zeus_projekt_mandat_tillater(p,'organiskt')
      and zeus_projekt_mandat_tillater(p,'salja')
      and zeus_projekt_mandat_tillater(p,'publicera')
      and zeus_rollmandat_tillater('projektledare','kalla_in_specialist');

  if t.id is null then
    if ref is null then return 'spärrat'; end if;
    if zeus_projekt_exekverare_finns_364() or exists (
      select from agent_tasks where projekt_id=p and projekt_typ='marknad'
    ) then return 'annan väg'; end if;
    budget := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
    if budget is null or budget not between 0.01 and 10
       or coalesce((zeus_roll_kvar(p)->>'kvar')::numeric,0)<budget then return 'budget'; end if;
    r := zeus_roll_vack_415(p,'marknadsforare','skriva',null,
       format('Leveranskvitto för PR %s är klart. QA är inte styrkt. Inga kundbevis. Utkastet kräver separat granskning.', ref->>'pr_nummer'),
       ref,paket);
    if r->>'lagt' is distinct from 'true' then return 'väntar'; end if;
    select * into strict t from agent_tasks where id=(r->>'task_id')::uuid;
    if t.budget_sek is null or t.budget_sek<=0 or t.budget_sek>budget then
      raise exception '504: uppdragsbudget avviker';
    end if;
    perform zeus_rollhandelse_lagg(p,'pm','Internt marknadsutkast beställt via 415','Klar leverans i pilotprojektet',
      'planerad',t.id::text,'Kontrollera utkastet utan extern åtgärd','roll');
    return 'beställt';
  end if;

  if t.status in ('pending','claimed','running','waiting_approval') and t.created_at>now()-interval '2 hours' then
    return 'pågår';
  end if;
  utfall := 'hinder';
  if ref is not null and t.status='completed' and not t.i_felko
     and t.workspace_id=(select id from zeus_workspaces where slug='zeus')
     and t.goal like rollhuvud then
    r := zeus_roll_svar_415(t.id);
    if r->>'project_id'=p::text and r->>'roll'='marknadsforare' and r->'ref'=ref
       and zeus_marknad_svar_504(r->'svar') then utfall := 'för granskning'; end if;
  end if;
  -- Varken modelltext eller påstådda affärsresultat förs vidare automatiskt.
  insert into agent_events(task_id,event_type,data) values(t.id,'marknad_svar_504',
    jsonb_build_object('project_id',p,'ref',tidigare_ref,'utfall',utfall,'status',t.status));
  perform zeus_rollhandelse_lagg(p,'pm','Internt marknadsutkast: '||utfall,'Ingen extern effekt verifierad',
    case when utfall='hinder' then 'hinder' else 'klar' end,t.id::text,
    case when utfall='hinder' then 'Zeus utreder uppdrag, mandat och svar före nytt beslut'
         else 'Marknadschefen behöver granska innan separat beslut' end,'roll');
  return utfall;
end $$;
revoke all on function public.zeus_marknad_svep_504() from public, anon, authenticated, service_role;

create or replace function public.zeus_roller_svep_415()
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k record;
  r jsonb;
  v_lagt int := 0;
  pilot text;
begin
  begin
    pilot := zeus_marknad_svep_504();
  exception when others then
    pilot := 'fel';
    insert into agent_events(event_type,data) values ('marknad_fel_504',jsonb_build_object('sqlstate',sqlstate));
  end;
  if not coalesce((zeus_installning('qa.automatisk') #>> '{}') = 'true', false) then
    return jsonb_build_object('marknad_504',pilot,'qa', 0, 'hoppat', 'qa.automatisk');
  end if;
  for k in select x.order_id from zeus_projekt_leveranskvitton x
            where x.status = 'klar' and x.klar_at > now() - interval '7 days'
              and not exists (select 1 from zeus_qa_prov q where q.order_id = x.order_id and q.utfall <> 'nekad'
                                and q.kvitto_uppdaterad_at is not distinct from x.uppdaterad_at)
            order by x.klar_at limit 20 loop
    begin
      r := zeus_qa_vack_415(k.order_id, 'svep');
      if (r ->> 'lagt')::boolean then v_lagt := v_lagt + 1; end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('qa_fel', jsonb_build_object('order_id', k.order_id, 'orsak', left(sqlerrm, 300)));
    end;
  end loop;
  return jsonb_build_object('marknad_504',pilot,'qa', v_lagt);
end $$;

revoke all on function public.zeus_roller_svep_415() from public, anon, authenticated, service_role;

create function public.zeus_selftest_marknad_504()
returns table(test text, ok boolean, detalj text) language sql set search_path = public, pg_temp as $$
  select 'svar', zeus_marknad_svar_504('{"hypotes":"Möjlig grupp","utkast":"Exempeltext","kundinitiativ":"Frivillig handling","matning":"Mått under en vecka"}')
    and not zeus_marknad_svar_504('{}') and not zeus_marknad_svar_504(null), 'Bara komplett internt utkast'
  union all
  select 'behörighet', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'public.zeus_marknad_svep_504()','execute')
       or has_function_privilege(r,'public.zeus_marknad_svar_504(jsonb)','execute')
       or has_function_privilege(r,'public.zeus_roller_svep_415()','execute')
  ), 'Ingen API-roll startar piloten'
$$;
revoke all on function public.zeus_selftest_marknad_504() from public, anon, authenticated, service_role;
