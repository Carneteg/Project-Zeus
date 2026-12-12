\set ON_ERROR_STOP 1
begin;
do $guard$
begin
  if current_database() !~ '^zeus_selftest($|_)' or current_setting('server_version_num')::int / 10000 <> 16 then
    raise exception '1334 kräver kastbar zeus_selftest-databas på PG16';
  end if;
end $guard$;
set local zeus.moln_dispatch_av = '1';
set local client_min_messages = notice;
\ir forvillkor.sql
select set_config('zeus.prov1334_fall', :'fall', true) as fall,
       set_config('zeus.prov1334_lage', :'lage', true) as lage,
       set_config('zeus.prov1334_task', :'task', true) as task,
       set_config('zeus.prov1334_annan', :'annan', true) as annan \gset
do $prov$
declare
  art text := current_setting('zeus.prov1334_fall');
  bas boolean := current_setting('zeus.prov1334_lage')='baslinje';
  t uuid := nullif(current_setting('zeus.prov1334_task'),'')::uuid;
  annan uuid := nullif(current_setting('zeus.prov1334_annan'),'')::uuid;
  p uuid; annan_cell uuid; a zeus_arende; beslut jsonb;
  journal jsonb; efter jsonb; egennamn text; frammande text; valtid timestamptz; annan_tid timestamptz;
  nytt uuid; hinder text; taskfel text; ver boolean; tek boolean; nekat text; belopp numeric; antal int;
begin
  if art='utan_mandat' then
    p := pg_temp.projekt(art);
    belopp := zeus_projekt_budget_400(p);
    hinder := zeus_nasta_plan_hinder(p);
    nytt := zeus_nasta_plan_lagg(p,'planera');
    perform pg_temp.krav(belopp=0 and hinder like 'budget:%' and nytt is null, 'inget budgetstopp utan mandat');
    perform pg_temp.krav(not exists(select 1 from zeus_projektmandat where project_id=p)
      and not exists(select 1 from zeus_byggorder where project_id=p), 'mandat eller order skapades');
    raise notice '1334 %',jsonb_build_object('fall',art,'projekt',p,'budget',belopp,'hinder',hinder);
    return;
  end if;
  select substring(goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f-]{36})\]')::uuid into strict p from agent_tasks where id=t;
  perform pg_temp.krav(p is not null and exists(select 1 from zeus_repo_lasningar where task_id=t and status='ok'),
    'ange ett riktigt BYGGPLAN-uppdrag med godkänt repoläskvitto');
  select jsonb_agg(to_jsonb(l) order by l.id) into journal from zeus_vaxel_log l where task_id=t;
  perform pg_temp.krav(exists(select 1 from zeus_vaxel_log where task_id=t and status='klar' and kostnad_sek>0),
    'saknar redan registrerat svar från integrationens riktiga Växelanrop');
  perform pg_temp.krav(not exists(select 1 from agent_events where task_id=t and event_type in ('byggplan_forslag_nekat','byggplan_foreslagen')),
    'förvillkoret kräver källstoppet före ett faktiskt planförslag');
  select e.data->'selected'->>'provider' || '/' || (e.data->'selected'->>'model'),e.created_at into egennamn,valtid
    from agent_events e where e.task_id=t and e.event_type='modellval' and e.data->>'phase'='ranking'
      and e.data->>'locked'='false' and e.data->'selected'->>'provider' is not null order by e.created_at desc,e.id desc limit 1;
  perform pg_temp.krav(egennamn is not null,'den körda uppgiften har inget faktiskt fritt modellval');
  if art='kvot_policy' then
    select error into taskfel from agent_tasks where id=t;
    select count(*) into antal from zeus_vaxel_log where task_id=t and status='klar';
    perform pg_temp.krav(taskfel like 'växeln HTTP 409%' and antal=5 and exists(
      select 1 from zeus_vaxel_log where task_id=t and status='hoppad' group by trace_id
      having count(*) filter (where fel='kvot')=1 and count(*) filter (where fel='policy')=6),
      'saknar den faktiskt avräknade stoppsekvensen med fem svar och 1 kvot/6 policyavslag på samma spår');
  elsif art='format' then
    -- Enbart svaret till triggern varieras. Inget kvitto eller modellval ändras.
    update agent_tasks set status='completed', completed_at=clock_timestamp(), result='Kraven är lästa. Här saknas JSON-blocket.' where id=t;
  else
    update agent_tasks set status='failed', error='Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).' where id=t;
  end if;
  select zeus_plan_tekniskt_fel_400(t),zeus_plan_verifierarfel_400(t),zeus_plan_omforsok_356(p) into tek,ver,beslut;
  select e.data->>'orsak' into nekat from agent_events e where e.task_id=t and e.event_type='byggplan_forslag_nekat' order by e.created_at desc limit 1;
  perform pg_temp.krav(ver=(art in ('verifierare','annan_cell')) and tek=(art<>'format')
    and (nekat is not null)=(art='format'), '400/356 blandade tekniskt fel, verifierarkrasch och reellt nekat förslag');
  if art='kvot_policy' then
    perform zeus_byggplan_planera();
    perform zeus_byggplan_planera();
    select * into strict a from zeus_arende where project_id=p and task_id=t and kalla='byggplan_omforsok' and status in ('oppen','pagar');
    perform pg_temp.krav(a.ansvarig=case when bas then 'claude' else 'zeus' end,'tekniskt ärende hos '||a.ansvarig);
    if bas then
      perform pg_temp.krav(zeus_utredning_starta(a.id,'svep') is null and not exists(
        select 1 from zeus_utredning where arende_id=a.id),'Claude-ägt arbetsärende utreddes av Zeus');
    end if;
  elsif art='format' then
    perform pg_temp.krav(nekat like '%svaret saknar ett JSON-block med planen%' and
      (select status='failed' from agent_tasks where id=t), 'ordinarie plantrigger nekade inte svaret');
  elsif art='annan_cell' then
    select substring(goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f-]{36})\]')::uuid into strict annan_cell from agent_tasks where id=annan;
    select e.data->'selected'->>'provider'||'/'||(e.data->'selected'->>'model'),e.created_at into frammande,annan_tid
      from agent_events e where e.task_id=annan and e.event_type='modellval' and e.data->>'phase'='ranking'
        and e.data->>'locked'='false' and e.data->'selected'->>'provider' is not null order by e.created_at desc,e.id desc limit 1;
    perform pg_temp.krav(annan_cell<>p and frammande<>egennamn and annan_tid>valtid,'andra uppgiften måste ha ett senare och annat verkligt modellval i en annan projektcell');
    if bas then
      perform pg_temp.krav(beslut->>'vaxelns_val'=frammande,'356 använde inte den senare rankningen på baslinjen');
    else
      perform pg_temp.krav((beslut->>'vaxelns_val') is distinct from frammande and
        ((beslut->>'vaxelns_val')=egennamn or ((beslut->>'tillats')::boolean=false and nullif(beslut->>'orsak','') is not null)),
        'svaret saknar ett eget val eller ett förklarat vänteläge');
    end if;
  end if;
  if ver then
    perform pg_temp.krav(beslut->'misslyckade_familjer'='[]'::jsonb,'verifierarkraschen belastade modellfamiljen');
    if bas then perform pg_temp.krav((beslut->>'tillats')::boolean,'verifierarundantaget uteblev'); end if;
  end if;
  select jsonb_agg(to_jsonb(l) order by l.id) into efter from zeus_vaxel_log l where task_id=t;
  perform pg_temp.krav(efter=journal,'provsekvensen ändrade modelljournalen');
  raise notice '1334 %',jsonb_build_object('fall',art,'projekt',p,'task',t,'annan_cell',annan_cell,'annan_task',annan,
    'lasta_modellrader',jsonb_array_length(journal),'nekat',nekat,'tekniskt',tek,'verifierarkrasch',ver,
    'omforsok',beslut,'ansvarig',a.ansvarig,'arende',a.id);
end $prov$;
rollback;
