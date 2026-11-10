-- 279: provider-neutral ordering for the EXISTING builder/investigation/recovery selectors.
-- No queue, key, budget, retry limit, checkpoint or historical row is changed.
-- This removes ordning/exploration as a model preference. Metadata eligibility
-- requires a fresh finite settled receipt for the workspace and exact role;
-- Edge repeats its request-specific checks before paid transport.
-- Full invocation availability must never be inferred from this ranking alone.

create or replace function zeus_modellanslutning_gate_intern_279(p_workspace uuid,p_provider text,p_model text,p_probe uuid default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare c zeus_modellanslutningar; p zeus_modellanslutning_prov; allowed boolean;
begin
  select * into c from zeus_modellanslutningar where workspace_id=p_workspace and provider=p_provider and model=p_model and access_path='vaxel';
  if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
    where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel' and x.status='reconcile') then
    return jsonb_build_object('allowed',false,'status','reconcile','id',c.id,'last_anrop_id',c.last_anrop_id);end if;
  if not found then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel'
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then
      return jsonb_build_object('allowed',false,'status','shared_connection_blocked','id',null,'last_anrop_id',null);end if;
    return jsonb_build_object('allowed',p_probe is null,'status','untracked','id',null,'last_anrop_id',null);end if;
  allowed:=c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id);
  if p_probe is not null then
    select * into p from zeus_modellanslutning_prov where id=p_probe and connection_id=c.id;
    allowed:=p.id is not null and p.status in ('claimed','transport') and p.lease_until>now()
      and c.status='probing' and p.connection_version=c.version and zeus_modellanslutning_nyckel_gallande(c.id)
      and zeus_modellanslutning_prov_tillaten(c.id);
  end if;
  if exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.access_path=c.access_path
    and x.id<>c.id and (x.status in ('paused','reconcile') or p_probe is null and x.status<>'available' and x.reason='credits')) then allowed:=false;end if;
  return jsonb_build_object('allowed',coalesce(allowed,false),'status',c.status,'id',c.id,'last_anrop_id',c.last_anrop_id);
end $$;

revoke all on function zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid) from public,anon,authenticated,service_role;

create or replace function zeus_modell_ranking(p_workspace text,p_klass text,p_tools boolean default false)
returns table(provider text,model text,ordning int,eligible boolean,reason text,
  expected_cost_sek numeric,active bigint,receipt_id uuid,receipt_at timestamptz,approved bigint,rejected bigint,
  acceptance_probability numeric)
language sql stable security definer set search_path=public as $$
  with candidates as (
    select q.provider,q.model,q.ordning,w.id as workspace_id,
      case
        when w.id is null or w.status<>'aktiv' or not w.vaxel_pa then 'workspace_unavailable'
        when not q.provider=any(w.tillatna_leverantorer) then 'provider_not_allowed'
        when not q.provider=any(zeus_vaxel_implementerade()) then 'adapter_missing'
        when not coalesce(pr.aktiv,false) then 'provider_unavailable'
        when not coalesce(mp.aktiv,false) or coalesce(mp.tier,'')='abonnemang'
          or mp.sek_per_mtok_in is null or mp.sek_per_mtok_out is null
          or mp.sek_per_mtok_in::text in ('NaN','Infinity','-Infinity')
          or mp.sek_per_mtok_out::text in ('NaN','Infinity','-Infinity')
          or mp.sek_per_mtok_in<0 or mp.sek_per_mtok_out<0 then 'active_price_missing'
        when p_tools and not zeus_utredning_verktygskompatibel(q.provider,q.model) then 'tools_incompatible'
        when key_now.id is null or coalesce(key_now.status,'') in ('','fel_nyckel','saldo_slut') then 'key_unavailable'
        when exists(select 1 from zeus_secrets duplicate where duplicate.workspace_id=w.id and duplicate.kind=q.provider
          and duplicate.aktiv and duplicate.id<>key_now.id and duplicate.nyckel_satt_den=key_now.nyckel_satt_den) then 'key_epoch_ambiguous'
        when not coalesce((zeus_modellanslutning_gate_intern_279(w.id,q.provider,q.model)->>'allowed')::boolean,false)
          then 'connection_unavailable'
        else null end as blocker,
      zeus_modell_prognos_sek(q.provider,q.model,p_klass) as forecast,key_now.nyckel_satt_den as key_set_at
    from zeus_routing q
    left join zeus_workspaces w on w.slug=p_workspace
    left join zeus_providers pr on pr.id=q.provider
    left join zeus_model_prices_idag mp on mp.provider=q.provider and mp.model=q.model
    left join lateral (select s.id,s.status,s.nyckel_satt_den from zeus_secrets s where s.workspace_id=w.id
      and s.kind=q.provider and s.aktiv order by s.nyckel_satt_den desc,s.id limit 1) key_now on true
    where q.klass=p_klass
  ), observations as (
    select c.*, hist.approved,hist.rejected,load.active,proof.id as receipt_id,proof.created_at as receipt_at,
      (hist.approved+1)::numeric/(hist.approved+hist.rejected+2) as probability
    from candidates c
    cross join lateral (select count(*) filter(where l.godkand is true and l.status='klar') as approved,
      count(*) filter(where l.godkand is false and l.status in ('klar','fel')) as rejected
      from (select v.godkand,v.status from zeus_vaxel_log v where v.workspace_id=c.workspace_id
        and v.provider=c.provider and v.model=c.model and v.klass=p_klass
        and v.status in ('klar','fel') and v.created_at<=now()
        order by v.created_at desc,v.id desc limit 100) l) hist
    cross join lateral (select count(*) as active from zeus_vaxel_log v where v.provider=c.provider
      and v.model=c.model and v.status='reserverad') load
    left join lateral (select v.id,v.created_at from zeus_vaxel_log v where v.workspace_id=c.workspace_id
      and v.provider=c.provider and v.model=c.model and v.klass=p_klass and v.status='klar'
      and v.tokens_out>0 and v.kostnad_sek>=0 and v.kostnad_sek::text not in ('NaN','Infinity','-Infinity')
      and v.created_at>now()-interval '24 hours' and v.created_at<=now()
      and v.created_at>=c.key_set_at
      order by v.created_at desc,v.id desc limit 1) proof on true
  )
  select o.provider,o.model,o.ordning,o.blocker is null and o.forecast is not null
      and o.forecast::text not in ('NaN','Infinity','-Infinity') and o.forecast>=0 and o.receipt_id is not null,
    coalesce(o.blocker,case when o.forecast is null or o.forecast::text in ('NaN','Infinity','-Infinity') or o.forecast<0 then 'cost_unknown'
      when o.receipt_id is null then 'fresh_role_receipt_missing' else 'metadata_and_fresh_role_receipt' end),
    o.forecast/o.probability,o.active,o.receipt_id,o.receipt_at,o.approved,o.rejected,o.probability
  from observations o
$$;
revoke all on function zeus_modell_ranking(text,text,boolean) from public,anon,authenticated,service_role;

-- Preserve the existing proposal JSON contract. Actual route number is retained
-- as evidence only and is never compared by the ordering expression.
create or replace function zeus_modell_forslag(p_klass text)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare min_ordrar int:=coalesce((zeus_installning('bygge.modell_min_ordrar')#>>'{}')::int,3);
  min_andel numeric:=coalesce((zeus_installning('bygge.modell_min_andel')#>>'{}')::numeric,70);
begin
  if zeus_request_role() not in ('service_role','') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren ser modellförslagen';end if;
  return jsonb_build_object('klass',p_klass,'utforska_procent',0,
    'kandidater',coalesce((select jsonb_agg(jsonb_build_object(
      'leverantor',r.provider,'modell',r.model,'routning',r.ordning,
      'ordrar',coalesce(e.ordrar,0),'andel_godkanda',e.andel_godkanda,
      'kostnad_per_godkand_sek',case when historical.unknown_cost then null else e.kostnad_per_godkand_sek end,
      'historical_cost_unknown',historical.unknown_cost,
      'kvalificerad',coalesce(e.ordrar,0)>=min_ordrar and coalesce(e.andel_godkanda,0)>=min_andel,
      'expected_cost_sek',r.expected_cost_sek,'active',r.active,'receipt_id',r.receipt_id,'receipt_at',r.receipt_at,
      'acceptance_probability',r.acceptance_probability)
      order by (coalesce(e.ordrar,0)>=min_ordrar and coalesce(e.andel_godkanda,0)>=min_andel) desc,
        case when coalesce(e.ordrar,0)>=min_ordrar and coalesce(e.andel_godkanda,0)>=min_andel and not historical.unknown_cost
          then e.kostnad_per_godkand_sek else r.expected_cost_sek end asc nulls last,
        r.active,md5(p_klass||'/'||r.provider||'/'||r.model))
      from zeus_modell_ranking('projekt',p_klass,true) r
      left join zeus_modell_effektivitet e on e.klass=p_klass and e.leverantor=r.provider and e.modell=r.model
      cross join lateral(select exists(select 1 from zeus_byggorder past where past.klass=p_klass
        and past.bygg_leverantor=r.provider and past.bygg_modell=r.model and past.status in ('godkand','underkand','stoppad')
        and past.kostnad_sek is null) as unknown_cost) historical
      where r.eligible), '[]'::jsonb),
    'uteslutna',coalesce((select jsonb_agg(to_jsonb(r)) from zeus_modell_ranking('projekt',p_klass,true) r
      where not r.eligible),'[]'::jsonb));
end $$;
revoke all on function zeus_modell_forslag(text) from public,anon;
grant execute on function zeus_modell_forslag(text) to authenticated,service_role;

-- Optional reviewer candidates use the same neutral cost/load comparison;
-- preferred role remains granska, with existing other-role fallback preserved.
create or replace function zeus_granskare_kandidater()
returns jsonb language sql stable security definer set search_path=public as $$
  select coalesce(jsonb_agg(jsonb_build_object('leverantor',x.provider,'modell',x.model,
    'kalla',case when x.klass='granska' then 'granska' else 'annan klass ('||x.klass||')' end,
    'expected_cost_sek',x.expected_cost_sek,'active',x.active,'receipt_id',x.receipt_id,'receipt_at',x.receipt_at)
    order by (x.klass='granska') desc,x.expected_cost_sek,x.active,md5(x.provider||'/'||x.model)),'[]'::jsonb)
  from (select distinct on(r.provider,r.model) r.provider,r.model,k as klass,r.expected_cost_sek,r.active,
      proof.id as receipt_id,proof.created_at as receipt_at
    from (select distinct klass from zeus_routing) roles(k)
    cross join lateral zeus_modell_ranking('projekt',k,true) r
    join lateral(select v.id,v.created_at from zeus_vaxel_log v join zeus_workspaces w on w.id=v.workspace_id
      where w.slug='projekt' and v.provider=r.provider and v.model=r.model and v.klass='granska'
        and v.status='klar' and v.tokens_out>0 and v.kostnad_sek>=0
        and v.kostnad_sek::text not in ('NaN','Infinity','-Infinity')
        and v.created_at>now()-interval '24 hours' and v.created_at<=now()
        and v.created_at>=(select sk.nyckel_satt_den from zeus_secrets sk where sk.workspace_id=w.id
          and sk.kind=r.provider and sk.aktiv order by sk.nyckel_satt_den desc,sk.id limit 1)
      order by v.created_at desc,v.id desc limit 1) proof on true
    where r.eligible
    order by r.provider,r.model,(k='granska') desc,r.expected_cost_sek,r.active) x
$$;
revoke all on function zeus_granskare_kandidater() from public,anon,authenticated,service_role;

create or replace function zeus_granskare_valbar(p_provider text,p_model text)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from jsonb_array_elements(zeus_granskare_kandidater()) candidate
    where candidate->>'leverantor'=p_provider and candidate->>'modell'=p_model)
$$;
revoke all on function zeus_granskare_valbar(text,text) from public,anon,authenticated,service_role;

create or replace function zeus_byggorder_valj_auto(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  bed jsonb;
  v_klass text;
  v_skal text;
  f jsonb;
  g jsonb := zeus_granskare_kandidater();
  b jsonb;
  gr jsonb;
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);
  v_annan boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  v_tal int;
  v_fel int;
  v_maxpris numeric := nullif(current_setting('zeus.modellval_maxpris', true), '')::numeric;
  v_kvar numeric;
  v_prognos jsonb;
  r jsonb;
  v_hoj text;  -- 229
  v_min_prognos numeric;  -- 229
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  bed := zeus_byggorder_bedom_klass(o.id);
  v_klass := bed ->> 'klass';
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  select count(*) into v_fel from zeus_byggorder_modellfel where order_id = o.id;
  -- Kandidaterna i klassen, utan modeller som redan misslyckats med ordern, efter budgetstopp inte dyrare
  -- (200), och bara de vars prognos ryms i orderns återstående budget och i modellens månadstak (201).
  -- Finns ingen kvar bland de små går Zeus upp till de stora.
  for i in 1..2 loop
    select coalesce(jsonb_agg(k order by n), '[]'::jsonb) into f
      from jsonb_array_elements(zeus_modell_forslag(v_klass) -> 'kandidater') with ordinality e(k, n)
     where not exists (select 1 from zeus_byggorder_modellfel m
                        where m.order_id = o.id and m.leverantor = k ->> 'leverantor' and m.modell = k ->> 'modell')
       and not exists(select 1 from zeus_byggorder busy left join zeus_moln_korningar km
         on km.byggorder_id=busy.id and km.status in ('begard','startad')
         where busy.project_id=o.project_id and busy.id<>o.id and busy.bygg_leverantor=k->>'leverantor'
           and (busy.status in ('byggs','granskas') or km.id is not null))
       and (v_maxpris is null or exists (select 1 from zeus_model_prices_idag p
                                          where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell'
                                            and p.sek_per_mtok_out <= v_maxpris))
       and zeus_modell_ryms(k ->> 'leverantor', k ->> 'modell', v_klass, v_kvar);
    exit when jsonb_array_length(f) > 0 or v_klass = 'koda-stor';
    v_klass := 'koda-stor';
    bed := jsonb_build_object('klass', v_klass, 'skal', (bed ->> 'skal') || '; ingen oprövad liten modell kvar som ryms');
  end loop;
  if jsonb_array_length(f) = 0 then
    -- A stale assignment must not survive a failed re-selection and later be
    -- dispatched again merely because its metadata/key still looks callable.
    perform set_config('zeus.byggorder_fn','1',true);
    update zeus_byggorder set bygg_leverantor=null,bygg_modell=null,
      granskare_leverantor=null,granskare_modell=null,vald_at=null,
      valmotivering='Ingen verifierad behörig modell kvar för det aktuella försöket.',uppdaterad_at=clock_timestamp()
      where id=o.id and status='planerad';
    perform set_config('zeus.byggorder_fn','',true);
    -- Missing capability/availability is not a budget shortage. Preserve the
    -- order/checkpoint and explain why no paid assignment was made; never
    -- raise its budget or ask the owner to fund an unverified model.
    if not exists(select 1 from jsonb_array_elements(zeus_modell_forslag(v_klass)->'kandidater') k
      where not exists(select 1 from zeus_byggorder_modellfel failed where failed.order_id=o.id
        and failed.leverantor=k->>'leverantor' and failed.modell=k->>'modell')
      and not exists(select 1 from zeus_byggorder busy left join zeus_moln_korningar km
        on km.byggorder_id=busy.id and km.status in ('begard','startad')
        where busy.project_id=o.project_id and busy.id<>o.id and busy.bygg_leverantor=k->>'leverantor'
          and (busy.status in ('byggs','granskas') or km.id is not null))) then
      insert into agent_events(task_id,event_type,data) values(o.task_id,'modellval',jsonb_build_object(
        'version','objective-db-routing-1','source','byggorder','order_id',o.id,'project_id',o.project_id,
        'klass',v_klass,'selected',null,'candidates','[]'::jsonb,
        'excluded',zeus_modell_forslag(v_klass)->'uteslutna','reason','no_verified_capable_model'));
      return null;
    end if;
    v_prognos := zeus_byggorder_prognos(o.id);
    perform zeus_byggorder_modellval_saknas_logga(  -- 229: ingen ny likadan händelse sedan senaste försöket
      jsonb_build_object('order', o.id, 'prognos', v_prognos, 'orsak', case when v_fel > 0
        then 'ingen modell som inte redan misslyckats ryms i budgeten'
        else 'ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr) eller i sitt månadstak' end));
    -- 229: Zeus höjer budgeten själv så att den billigaste modellen som inte redan misslyckats och ryms i sitt
    -- månadstak får plats (bristen gånger 1,2), inom planens återstående byggbudget, månadstaken och 500 kr, och väljer
    -- igen. Höjningen loggas i zeus_sjalvandring och kan ångras; ingen fråga ställs. Ryms höjningen inte, eller ryms
    -- ingen modell ändå, frågar Zeus ägaren som förut. En höjning per order och val; inte i äldre självtester (201).
    if coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
       and coalesce(current_setting('zeus.budget_sjalv_order', true), '') <> o.id::text then
      select min((m ->> 'prognos_sek')::numeric) into v_min_prognos
        from jsonb_array_elements(v_prognos -> 'modeller') m
       where (m ->> 'prognos_sek') is not null
         and (m ->> 'tak_sek_manad' is null
              or coalesce((m ->> 'forbrukat_manad')::numeric, 0) + (m ->> 'prognos_sek')::numeric <= (m ->> 'tak_sek_manad')::numeric)
         and not exists (select 1 from zeus_byggorder_modellfel mf where mf.order_id = o.id
                          and mf.leverantor = m ->> 'leverantor' and mf.modell = m ->> 'modell');
      if v_min_prognos > v_kvar then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((v_min_prognos - v_kvar) * 1.2),
          'Modellvalet (229): ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr); billigaste prognos '
          || v_min_prognos || ' kr. Zeus höjer med bristen gånger 1,2.',
          'modellval', jsonb_build_object('prognos_sek', v_min_prognos, 'kvar_sek', v_kvar));
        if v_hoj is null then
          perform set_config('zeus.budget_sjalv_order', o.id::text, true);
          r := zeus_byggorder_valj_auto(o.id);
          perform set_config('zeus.budget_sjalv_order', '', true);
          return r;
        end if;
      end if;
    end if;
    -- 201: fråga ägaren, en gång per order och dag.
    if not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'modellbudget' and a.status = 'vantar'
                     and a.forklaring like '%' || o.id || '%' and a.skapad_at > now() - interval '1 day') then
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
      values ('ovrigt',
              left('Budgeten räcker inte för Del ' || o.del_nr || ': ' || o.titel, 200),
              left('Order ' || o.id || '. Kvar av orderns budget: ' || v_kvar || ' kr av ' || o.budget_sek || ' kr.'
                   || chr(10) || 'Prognos per modell (' || (v_prognos ->> 'klass') || ', underlag: '
                   || (v_prognos -> 'underlag' ->> 'kalla') || '): '
                   || coalesce((select string_agg((m ->> 'leverantor') || '/' || (m ->> 'modell') || ' ≈ ' || (m ->> 'prognos_sek') || ' kr'
                                                  || case when m ->> 'tak_sek_manad' is not null
                                                          then ' (tak ' || (m ->> 'tak_sek_manad') || ' kr/mån, förbrukat ' || (m ->> 'forbrukat_manad') || ' kr)'
                                                          else '' end, '; ')
                                 from jsonb_array_elements(v_prognos -> 'modeller') m), 'ingen modell kan anropas'), 4000),
              'Claude höjer orderns budget så att den billigaste lämpliga modellen ryms och kör ordern igen.',
              'Ordern väntar; inget körs och inget kostar.',
              'modellbudget', o.project_id, 'hog',
              greatest(0, coalesce((select min((m ->> 'prognos_sek')::numeric) from jsonb_array_elements(v_prognos -> 'modeller') m), 0) - v_kvar));
    end if;
    return null;
  end if;
  b := f -> 0;
  v_skal := 'förmåga och godkänd kvalitet; förväntad kostnad per godkänt resultat '
    || coalesce(b->>'expected_cost_sek','okänd') || ' kr, belastning ' || coalesce(b->>'active','okänd')
    || '; listordning och leverantör är inte poäng';
  insert into agent_events(task_id,event_type,data) values(o.task_id,'modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','byggorder','order_id',o.id,'project_id',o.project_id,
    'klass',v_klass,'selected',b,'candidates',f,'excluded',zeus_modell_forslag(v_klass)->'uteslutna',
    'budget_excluded',coalesce((select jsonb_agg(k||jsonb_build_object('reason','budget_or_price_ceiling'))
      from jsonb_array_elements(zeus_modell_forslag(v_klass)->'kandidater') k
      where not zeus_modell_ryms(k->>'leverantor',k->>'modell',v_klass,v_kvar)
         or v_maxpris is not null and exists(select 1 from zeus_model_prices_idag mp where mp.provider=k->>'leverantor'
           and mp.model=k->>'modell' and mp.sek_per_mtok_out>v_maxpris)),'[]'::jsonb),
    'failed_models',coalesce((select jsonb_agg(jsonb_build_object('provider',m.leverantor,'model',m.modell,'reason','previous_attempt_failed'))
      from zeus_byggorder_modellfel m where m.order_id=o.id),'[]'::jsonb)));
  v_skal := v_skal || '; prognos ' || zeus_modell_prognos_sek(b ->> 'leverantor', b ->> 'modell', v_klass)
            || ' kr av ' || v_kvar || ' kr kvar';
  if v_fel > 0 then
    v_skal := v_skal || '; ' || v_fel || ' försök med andra modeller har misslyckats och de väljs inte igen';
  end if;
  if v_maxpris is not null then
    v_skal := v_skal || '; efter budgetstoppet bara modeller som inte är dyrare (högst ' || v_maxpris || ' kr per miljon utdatatoken)';
  end if;
  select k into gr from jsonb_array_elements(g) with ordinality e(k, n)
   where not v_annan or k ->> 'leverantor' <> b ->> 'leverantor' order by n limit 1;
  -- 276: separat granskare är en frivillig preferens. Saknad kandidat lämnas NULL/NULL.
  perform set_config('zeus.modellval_auto', '1', true);
  r := zeus_byggorder_valj_modell(o.id, v_klass, b ->> 'leverantor', b ->> 'modell',
                                  gr ->> 'leverantor', gr ->> 'modell',
                                  left('Zeus automatiska val (190): ' || (bed ->> 'skal') || '; ' || v_skal || case when gr is null
                                         then '. Ingen AI-granskare vald; riskbaserad verifiering krävs före leverans.'
                                         else '. Frivillig AI-granskare '||(gr->>'leverantor')||'/'||(gr->>'modell')||' ur '||(gr->>'kalla')||'.' end, 1000));
  perform set_config('zeus.modellval_auto', '', true);
  return r;
end $$;
revoke all on function zeus_byggorder_valj_auto(uuid) from public,anon,authenticated,service_role;


create or replace function zeus_utredning_valj_modell(p_inblandade jsonb)
returns jsonb language plpgsql volatile security definer set search_path=public as $$
declare
  v_lev text[]:=array(select jsonb_array_elements_text(coalesce(p_inblandade->'leverantorer','[]'::jsonb)));
  v_mod text[]:=array(select jsonb_array_elements_text(coalesce(p_inblandade->'modeller','[]'::jsonb)));
  candidates jsonb; chosen jsonb;
begin
  select coalesce(jsonb_agg(to_jsonb(x) order by x.relaxed,x.expected_cost_sek,x.active,
      md5(coalesce(p_inblandade::text,'{}')||x.provider||'/'||x.model)),'[]'::jsonb)
    into candidates
    from (select distinct on(r.provider,r.model) r.provider,r.model,r.expected_cost_sek,r.active,
        proof.id as receipt_id,proof.created_at as receipt_at,r.approved,r.rejected,r.acceptance_probability,
        not(r.provider<>all(v_lev)) as relaxed
      from unnest(array['skriva','granska','sammanfatta','klassa']) k
      cross join lateral zeus_modell_ranking('zeus',k,true) r
      join lateral (select v.id,v.created_at from zeus_vaxel_log v join zeus_workspaces w on w.id=v.workspace_id
        where w.slug='zeus' and v.provider=r.provider and v.model=r.model and v.klass='skriva' and v.status='klar'
          and v.tokens_out>0 and v.kostnad_sek>=0 and v.kostnad_sek::text not in ('NaN','Infinity','-Infinity')
          and v.created_at>now()-interval '24 hours' and v.created_at<=now()
          and v.created_at>=(select sk.nyckel_satt_den from zeus_secrets sk where sk.workspace_id=w.id
            and sk.kind=r.provider and sk.aktiv order by sk.nyckel_satt_den desc,sk.id limit 1)
        order by v.created_at desc,v.id desc limit 1) proof on true
      where r.eligible and zeus_utredning_anropbar(r.provider,r.model)
        and not(r.provider||'/'||r.model)=any(v_mod)
      order by r.provider,r.model,r.expected_cost_sek,r.active) x;
  chosen:=candidates->0;
  insert into agent_events(event_type,data) values('modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','utredning','selected',chosen,'candidates',candidates,
    'excluded_families',to_jsonb(v_lev),'excluded_models',to_jsonb(v_mod)));
  if chosen is null then return null;end if;
  return jsonb_build_object('leverantor',chosen->>'provider','modell',chosen->>'model',
    'avslappad',(chosen->>'relaxed')::boolean);
end $$;
revoke all on function zeus_utredning_valj_modell(jsonb) from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutning_reserv(p_task uuid,p_klass text,p_failed_anrop uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare l zeus_vaxel_log;o zeus_byggorder;u zeus_utredning;c zeus_modellanslutningar;r record;
  b zeus_modellanslutning_byten;t agent_tasks; v_head text; v_old_flag text;v_cause text;
begin
  perform zeus_modellanslutning_service();
  if p_task is null or p_klass not in ('koda-liten','koda-stor','granska','skriva','sammanfatta','klassa') then return null;end if;
  if coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then return null;end if;
  select * into t from agent_tasks where id=p_task for update;
  if t.id is null or t.status not in ('claimed','running') then return null;end if;
  select * into l from zeus_vaxel_log where id=p_failed_anrop;
  if l.id is null or l.workspace_id is distinct from t.workspace_id or not (
      l.status='fel' and l.kostnad_sek=0 and coalesce(l.fel,'') ~ 'HTTP (400|401|402|403|404|422|429)( |$)'
      or (l.status in ('reserverad','osaker') or l.status='fel' and l.kostnad_sek is null)
        and l.task_id is distinct from p_task and (l.task_id is not null or nullif(l.idempotency_key,'') is not null)) then
    raise exception 'zeus_spärr: reservövertagande kräver ett säkert avvisat, avstämt anrop';end if;
  if not (zeus_modellanslutning_opgate(t.workspace_id,p_task)->>'allowed')::boolean then return null;end if;
  -- The outage belongs to a connection, not the task that happened to discover it.
  -- An unrelated operation may switch routes while the original reservation remains unresolved.
  select * into c from zeus_modellanslutningar where last_anrop_id=l.id and access_path='vaxel'
    and workspace_id=t.workspace_id and provider=l.provider and model=l.model for update;
  if c.id is null or c.status='available' or not zeus_modellanslutning_nyckel_gallande(c.id) then return null;end if;
  select * into o from zeus_byggorder where task_id=p_task and status in ('byggs','granskas') for update;
  select * into u from zeus_utredning where task_id=p_task and status='pagar' for update;
  if o.id is null and u.id is null then return null;end if;
  if u.id is null and p_klass<>'granska' and p_klass is distinct from o.klass then return null;end if;
  if p_klass='granska' then
    if o.id is null or o.status<>'granskas' or o.head_sha is null or o.bygg_leverantor is null then return null;end if;
    v_head:=o.head_sha;
  end if;
  select * into b from zeus_modellanslutning_byten where failed_anrop_id=l.id and task_id=p_task;
  if found then
    if (u.id is not null and (u.leverantor,u.modell) is distinct from(b.provider,b.model)) or
      (u.id is null and p_klass='granska' and (o.granskare_leverantor,o.granskare_modell,o.head_sha) is distinct from(b.provider,b.model,b.head_sha)) or
      (u.id is null and p_klass<>'granska' and (o.bygg_leverantor,o.bygg_modell) is distinct from(b.provider,b.model)) then
      raise exception 'zeus_spärr: äldre reservbeslut gäller inte nuvarande uppdragsläge';end if;
    return jsonb_build_object('provider',b.provider,'model',b.model,'ordning',1,'head_sha',b.head_sha);
  end if;
  if u.id is not null and (u.leverantor,u.modell) is distinct from(l.provider,l.model) then return null;end if;
  if u.id is null and ((p_klass='granska' and (o.granskare_leverantor,o.granskare_modell) is distinct from(l.provider,l.model)) or
    (p_klass<>'granska' and (o.status<>'byggs' or (o.bygg_leverantor,o.bygg_modell) is distinct from(l.provider,l.model)))) then return null;end if;
  select q.provider,q.model,q.ordning into r from zeus_routing q
    join lateral zeus_modell_ranking((select slug from zeus_workspaces where id=l.workspace_id),p_klass,
      coalesce(c.capability,'text')='tools') score on score.provider=q.provider and score.model=q.model
      and score.eligible and score.receipt_id is not null
    join zeus_providers pr on pr.id=q.provider and pr.aktiv
    join zeus_model_prices_idag mp on mp.provider=q.provider and mp.model=q.model and mp.aktiv
    join zeus_modell_godkannande g on g.klass=q.klass and g.provider=q.provider and g.model=q.model and g.godkand
    join zeus_workspaces w on w.id=l.workspace_id and w.status='aktiv' and w.vaxel_pa and q.provider=any(w.tillatna_leverantorer)
    where q.klass=p_klass and (q.provider,q.model) is distinct from(l.provider,l.model)
    and q.provider=any(zeus_vaxel_implementerade())
    and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
    and (coalesce(c.capability,'text')<>'tools' or zeus_utredning_verktygskompatibel(q.provider,q.model))
    and (p_klass<>'granska' or zeus_modellanslutning_familj(q.provider)<>zeus_modellanslutning_familj(o.bygg_leverantor))
    and (u.id is null or not exists(select 1 from unnest(u.uteslutna) ex where zeus_modellanslutning_familj(ex)=zeus_modellanslutning_familj(q.provider)))
    and not exists(select 1 from zeus_model_locks k where k.workspace_id=l.workspace_id and k.giltig_till>now()
      and (k.klass is null or k.klass=p_klass) and (k.provider,k.model) is distinct from(q.provider,q.model))
    and not exists(select 1 from zeus_modellanslutningar x where x.workspace_id=l.workspace_id and x.provider=q.provider
      and x.model=q.model and x.access_path='vaxel' and x.status<>'available')
    and coalesce((zeus_modellanslutning_gate(l.workspace_id,q.provider,q.model)->>'allowed')::boolean,false)
    and exists(select 1 from (select s.status from zeus_secrets s where s.workspace_id=l.workspace_id
      and s.kind=q.provider and s.aktiv order by s.nyckel_satt_den desc,s.id limit 1) key_now
      where key_now.status not in ('fel_nyckel','saldo_slut') or exists(select 1 from zeus_modellanslutningar x
        where x.workspace_id=l.workspace_id and x.provider=q.provider and x.model=q.model and x.status='available'
          and zeus_modellanslutning_nyckel_gallande(x.id)))
    and exists(select 1 from zeus_vaxel_log v where v.provider=q.provider and v.model=q.model
      and v.klass=p_klass and v.status='klar' and v.kostnad_sek is not null and v.tokens_out>0)
    order by score.expected_cost_sek,score.active,md5(p_task::text||q.provider||'/'||q.model) limit 1;
  insert into agent_events(task_id,event_type,data) values(p_task,'modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','reserv','klass',p_klass,'failed_anrop_id',l.id,
    'selected',case when r.provider is null then null else jsonb_build_object('provider',r.provider,'model',r.model) end,
    'assessments',(select jsonb_agg(to_jsonb(x)) from zeus_modell_ranking(
      (select slug from zeus_workspaces where id=l.workspace_id),p_klass,coalesce(c.capability,'text')='tools') x)));
  if r.provider is null then
    if c.id is not null then update zeus_modellanslutningar set blocked_step='Ingen verifierad behörig reserv för arbetsrollen',active_fallback=null where id=c.id;end if;
    return null;
  end if;
  if u.id is not null then update zeus_utredning set leverantor=r.provider,modell=r.model where id=u.id;
  else
    v_old_flag:=coalesce(current_setting('zeus.byggorder_fn',true),'');perform set_config('zeus.byggorder_fn','1',true);
    if p_klass='granska' then update zeus_byggorder set granskare_leverantor=r.provider,granskare_modell=r.model,uppdaterad_at=now() where id=o.id;
    else update zeus_byggorder set bygg_leverantor=r.provider,bygg_modell=r.model,uppdaterad_at=now() where id=o.id;end if;
    perform set_config('zeus.byggorder_fn',v_old_flag,true);
  end if;
  insert into zeus_modellanslutning_byten(failed_anrop_id,task_id,provider,model,klass,head_sha,previous_provider,previous_model)
    values(l.id,p_task,r.provider,r.model,p_klass,v_head,l.provider,l.model);
  update zeus_modellanslutningar set affected_tasks=case when p_task=any(affected_tasks) then affected_tasks else array_append(affected_tasks,p_task) end where id=c.id;
  insert into agent_events(task_id,event_type,data) values(p_task,'modellanslutning_reserv',
    jsonb_build_object('failed_anrop_id',l.id,'provider',r.provider,'model',r.model,'klass',p_klass,'head_sha',v_head));
  return jsonb_build_object('provider',r.provider,'model',r.model,'ordning',r.ordning,'head_sha',v_head);
end $$;
revoke all on function zeus_modellanslutning_reserv(uuid,text,uuid) from public,anon,authenticated;
grant execute on function zeus_modellanslutning_reserv(uuid,text,uuid) to service_role;

-- Legacy selftests previously supplied keys only. Their test fixtures must now
-- supply capability receipts too. These are synthetic observations, generated
-- through real reserve/settle guards inside the selftests' rollback blocks;
-- neither a runtime bypass flag nor a production probe is introduced.
create or replace function zeus_testhjalp_modellbevis_279(p_workspace text)
returns void language plpgsql set search_path=public as $$
declare q record;l uuid;gv record;
begin
  select version,sha256 into gv from zeus_styrkontrakt_aktiv();
  for q in select distinct w.id as ws,actual_role as klass,r.provider,r.model
    from zeus_workspaces w cross join unnest(array['klassa','sammanfatta','skriva','granska','koda-liten','koda-stor']) k
    cross join lateral zeus_modell_ranking(w.slug,k,true) r
    cross join lateral unnest(case when w.slug='zeus' then array[k,'skriva'] else array[k,'granska'] end) actual_role
    where w.slug=p_workspace and r.reason='fresh_role_receipt_missing'
  loop
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
      exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values(q.ws,q.klass,q.provider,q.model,'reserverad',0.0001,gen_random_uuid()::text,
      'selftest279-synthetic',gv.version,gv.sha256) returning id into l;
    update zeus_vaxel_log set status='klar',kostnad_sek=0,tokens_in=2,tokens_out=2 where id=l;
  end loop;
end $$;
revoke all on function zeus_testhjalp_modellbevis_279(text) from public,anon,authenticated,service_role;

do $fixtures$
declare d text;
begin
  d:=pg_get_functiondef('zeus_testhjalp_projekt_nycklar()'::regprocedure);
  if position('zeus_testhjalp_modellbevis_279' in d)=0 then
    d:=replace(d,'end $function$',E'  perform zeus_testhjalp_modellbevis_279(''projekt'');\nend $function$');
    if position('zeus_testhjalp_modellbevis_279' in d)=0 then raise exception '279 private key fixture anchor missing';end if;
    execute d;
  end if;
  d:=pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
  if position('zeus_testhjalp_modellbevis_279' in d)=0 then
    d:=replace(d,'    -- 3. Granskaren tas från en annan leverantör',
      E'    perform zeus_testhjalp_modellbevis_279(''projekt'');\n    -- 3. Granskaren tas från en annan leverantör');
    if position('zeus_testhjalp_modellbevis_279' in d)=0 then raise exception '279 callable fixture anchor missing';end if;
    execute d;
  end if;
  d:=pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure);
  if position('zeus_testhjalp_modellbevis_279' in d)=0 then
    d:=replace(d,'    -- Den inblandade modellen ur routningen',
      E'    perform zeus_testhjalp_modellbevis_279(''zeus'');\n    -- Den inblandade modellen ur routningen');
    if position('zeus_testhjalp_modellbevis_279' in d)=0 then raise exception '279 investigation fixture anchor missing';end if;
    execute d;
  end if;
end $fixtures$;

create or replace function zeus_modell_valbar(p_klass text,p_provider text,p_model text)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from zeus_workspaces w
    join zeus_providers pr on pr.id=p_provider and pr.aktiv
    join zeus_model_prices_idag mp on mp.provider=p_provider and mp.model=p_model and mp.aktiv
    join lateral(select sk.id,sk.status,sk.nyckel_satt_den from zeus_secrets sk where sk.workspace_id=w.id
      and sk.kind=p_provider and sk.aktiv order by sk.nyckel_satt_den desc,sk.id limit 1) key_now on true
    where w.slug='projekt' and w.status='aktiv' and w.vaxel_pa and p_provider=any(w.tillatna_leverantorer)
      and p_provider=any(zeus_vaxel_implementerade()) and zeus_utredning_verktygskompatibel(p_provider,p_model)
      and coalesce(key_now.status,'') not in ('','fel_nyckel','saldo_slut')
      and not exists(select 1 from zeus_secrets duplicate where duplicate.workspace_id=w.id and duplicate.kind=p_provider
        and duplicate.aktiv and duplicate.id<>key_now.id and duplicate.nyckel_satt_den=key_now.nyckel_satt_den)
      and coalesce(mp.tier,'')<>'abonnemang' and mp.sek_per_mtok_in>=0 and mp.sek_per_mtok_out>=0
      and mp.sek_per_mtok_in::text not in ('NaN','Infinity','-Infinity')
      and mp.sek_per_mtok_out::text not in ('NaN','Infinity','-Infinity')
      and exists(select 1 from zeus_routing q where q.klass=p_klass and q.provider=p_provider and q.model=p_model)
      and coalesce((zeus_modellanslutning_gate_intern_279(w.id,p_provider,p_model)->>'allowed')::boolean,false)
      and exists(select 1 from zeus_vaxel_log proof where proof.workspace_id=w.id and proof.provider=p_provider
        and proof.model=p_model and proof.klass=p_klass and proof.status='klar' and proof.tokens_out>0
        and proof.kostnad_sek>=0 and proof.kostnad_sek::text not in ('NaN','Infinity','-Infinity')
        and proof.created_at>now()-interval '24 hours' and proof.created_at<=now()
        and proof.created_at>=key_now.nyckel_satt_den))
$$;
revoke all on function zeus_modell_valbar(text,text,text) from public,anon,authenticated,service_role;

create or replace function zeus_byggorder_scope_revision_279(o zeus_byggorder)
returns text language sql immutable set search_path=public as $$
  select zeus_sha256(jsonb_build_object('order_id',o.id,'plan_id',o.plan_id,'project_id',o.project_id,
    'del_nr',o.del_nr,'titel',o.titel,'mal',o.mal,'klart_nar',to_jsonb(o.klart_nar),'sokvagar',to_jsonb(o.sokvagar),
    'base_sha',to_jsonb(o)->'base_sha','head_sha',to_jsonb(o)->'head_sha')::text)
$$;
revoke all on function zeus_byggorder_scope_revision_279(zeus_byggorder) from public,anon,authenticated,service_role;

create or replace function zeus_byggorder_formaga_vanta_279(p_order uuid,p_task uuid,p_checkpoint jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare o zeus_byggorder;t agent_tasks;n int;prior_flag text;reconcile boolean;cp jsonb;
begin
  select * into o from zeus_byggorder where id=p_order and task_id=p_task for update;
  select * into t from agent_tasks where id=p_task for update;
  if o.id is null or t.id is null or t.status not in ('running','pending') then
    raise exception 'zeus_spärr: teknisk modellväntan saknar aktuellt uppdrag';end if;
  reconcile:=not coalesce((zeus_modellanslutning_opgate_intern_279(t.workspace_id,t.id)->>'allowed')::boolean,false);
  n:=coalesce((zeus_byggorder_vantan(o.id)->>'antal')::int,0)+1;
  cp:=jsonb_build_object('order_id',o.id,'task_id',t.id,'order_revision',zeus_byggorder_scope_revision_279(o),
    'bedomning',(p_checkpoint-'_checkpoint_binding')||jsonb_build_object('delningsforslag',coalesce(p_checkpoint->'delningsforslag','[]'::jsonb)));
  insert into zeus_byggorder_forbedomning(order_id,task_id,typ,svarighet,risk,min_niva,steg,tokens_in,tokens_out,
    minuter,risk_tid,dela,delningsforslag,motivering,kostnad_per_niva,bygg,val)
  values(o.id,t.id,p_checkpoint->>'typ',p_checkpoint->>'svarighet',zeus_byggorder_risk(o.id),
    (p_checkpoint->>'min_niva')::int,(p_checkpoint->>'min_niva')::int,
    greatest(1000,least((p_checkpoint->>'tokens_in')::bigint,20000000)),
    greatest(100,least((p_checkpoint->>'tokens_out')::bigint,2000000)),
    (p_checkpoint->>'minuter')::numeric,p_checkpoint->>'risk_tid',(p_checkpoint->>'dela')::boolean,
    coalesce(p_checkpoint->'delningsforslag','[]'::jsonb),left(p_checkpoint->>'motivering',2000),'{}'::jsonb,false,
    jsonb_build_object('vanta',true,'vanta_nr',n,'reason','no_verified_capable_model','checkpoint',cp,
      'reconcile_required',reconcile,'current_cost_sek',t.cost_sek,'previous_cost_sek',t.tidigare_kostnad_sek));
  insert into agent_events(task_id,event_type,data) values(t.id,'modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','forbedomning','order_id',o.id,'project_id',o.project_id,
    'selected',null,'reason',case when reconcile then 'cost_reconciliation_required' else 'no_verified_capable_model' end,
    'checkpoint',cp,'current_cost_sek',t.cost_sek,'reconcile_required',reconcile,
    'assessments',(select jsonb_agg(to_jsonb(r)||jsonb_build_object('klass',k))
      from unnest(array['koda-liten','koda-stor']) k cross join lateral zeus_modell_ranking('projekt',k,true) r)));
  prior_flag:=coalesce(current_setting('zeus.uppdrag_fn',true),'');perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='pending',nasta_forsok_at=case when reconcile then 'infinity'::timestamptz
      else now()+zeus_byggorder_vantetid(n) end,
    claimed_by=null,claimed_at=null,started_at=null,completed_at=null,
    tidigare_kostnad_sek=case when t.cost_sek is null then t.tidigare_kostnad_sek else t.cost_sek end,
    tidigare_tokens_in=case when t.tokens_in is null then t.tidigare_tokens_in else t.tokens_in end,
    tidigare_tokens_out=case when t.tokens_out is null then t.tidigare_tokens_out else t.tokens_out end
    where id=t.id and status=t.status and claimed_by is not distinct from t.claimed_by and started_at is not distinct from t.started_at;
  if not found then raise exception 'zeus_spärr: uppdragets claim ändrades under teknisk modellväntan';end if;
  perform set_config('zeus.uppdrag_fn',prior_flag,true);
  prior_flag:=coalesce(current_setting('zeus.byggorder_fn',true),'');perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set status='planerad',bygg_leverantor=null,bygg_modell=null,
    granskare_leverantor=null,granskare_modell=null,vald_at=null,
    utfall=case when reconcile then 'Teknisk väntan: osäker kostnad måste stämmas av före ett nytt betalt försök.'
      else 'Teknisk väntan: inget färskt verifierat rollkvitto för en behörig modell.' end,
    uppdaterad_at=now() where id=o.id and task_id=t.id and status in ('planerad','byggs');
  if not found then raise exception 'zeus_spärr: ordern ändrades under teknisk modellväntan';end if;
  perform set_config('zeus.byggorder_fn',prior_flag,true);
  return jsonb_build_object('bygg',false,'vanta',true,'checkpoint',cp,'reconcile_required',reconcile,
    'orsak',case when reconcile then 'Teknisk väntan: osäker kostnad måste stämmas av.'
      else 'Teknisk väntan: inget färskt verifierat rollkvitto för en behörig modell.' end);
end $$;
revoke all on function zeus_byggorder_formaga_vanta_279(uuid,uuid,jsonb) from public,anon,authenticated,service_role;

create or replace function zeus_byggorder_fri_modell(p_niva int, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('provider', c.provider, 'model', c.model, 'niva', c.niva, 'prognos', c.prognos,
                            'per_godkand', c.per_godkand, 'egen', false)
    from (select f.provider, f.model, f.niva, p.prognos,
                 round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
            from zeus_modell_formaga f
            cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, p_tin, p_tout) as prognos) p
           where f.vag = 'api' and f.niva = p_niva and p.prognos is not null
             and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                           and r.klass in ('koda-liten', 'koda-stor'))
             and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
             and not f.provider = any(coalesce(p_upptagna, '{}'))
             and (p_kvar is null or (p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos)))) c
   order by c.per_godkand, (select count(*) from zeus_vaxel_log l where l.provider=c.provider and l.model=c.model and l.status='reserverad'),md5(c.provider||'/'||c.model)
   limit 1
$$;
revoke all on function zeus_byggorder_fri_modell(int, bigint, bigint, text[], numeric) from public, anon, authenticated, service_role;

-- Orderns eget modellval, om leverantören är ledig, modellen kan anropas och är minst på nivån. Med p_kvar prövas
-- också budget och månadstak.
create or replace function zeus_byggorder_egen_modell(p_order uuid, p_niva int, p_tin bigint, p_tout bigint,
                                                      p_upptagna text[], p_kvar numeric)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('provider', f.provider, 'model', f.model, 'niva', f.niva, 'prognos', p.prognos,
                            'per_godkand', round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                            'egen', true)
    from zeus_byggorder o
    join zeus_modell_formaga f on f.provider = o.bygg_leverantor and f.model = o.bygg_modell
    cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, p_tin, p_tout) as prognos) p
   where o.id = p_order and f.vag = 'api'
     and f.niva >= p_niva and p.prognos is not null and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
     and not f.provider = any(coalesce(p_upptagna, '{}'))
     and (p_kvar is null or (p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos)))
$$;
revoke all on function zeus_byggorder_egen_modell(uuid, int, bigint, bigint, text[], numeric) from public, anon, authenticated, service_role;

create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_est numeric;  -- 207: väntad tid i minuter (modellens bedömning och orderns egen historik)
  v_bid uuid;
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
  v_agar jsonb;  -- 210: ägarens val för ordern (zeus_beslut_overstyr), annars null
  v_auto_max numeric := coalesce((zeus_installning('bygge.tid_auto_max_min') #>> '{}')::numeric, 30);  -- 224
  v_tid uuid;  -- 224
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);  -- 226
  v_tal int;  -- 226: orderns tal 0–99, samma som 189/190
  v_utf boolean := false;  -- 226: valet gjordes genom utforskning
  v_utf_avstod text;  -- 226: utforskningen prövades men modellen rymdes inte
  v_billigast text;  -- 226: trappans billigaste val när utforskningen valde en annan
  u record;  -- 226: den minst prövade kandidaten på steget
  v_provade bigint;  -- 226: avslutade byggförsök för den utforskade modellen
  v_hoj text;  -- 229
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
  v_samma boolean;  -- 251: samma fel två gånger i rad på olika nivåer (inaktuella bevis räknas inte)
  v_utr text;  -- 251: utredningen som gäller (samma_fel, trappan eller order), annars null
  v_utr_niva int;  -- 251: den högsta nivån bland delens misslyckade försök
  v_misslyckade text[] := '{}';  -- 251: leverantörer med misslyckade försök på delen
  v_utr_order uuid;  -- 251: utredningsordern som tar över delen
  v_uppdrag agent_tasks;  -- 251: uppdraget som ersätts, låst
  v_utr_hinder text;  -- 251: varför utredningsordern inte kunde läggas
  v_vanta_niva int;  -- 251: nivån som utredningens väntan sparar (den bästa upptagna andra leverantörens)
  v_vanta_pa boolean := coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false);  -- 251: som 227
  v_261 jsonb;  -- 261: utredningen före ett nytt försök
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  -- 229: låset för budgethöjningar först, före orderns rad (samma ordning som höjningarna).
  perform zeus_byggorder_budget_las((select x.id from zeus_byggorder x where x.task_id = p_task and x.status in ('planerad', 'byggs') limit 1));
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  if b ? '_checkpoint_binding' then
    perform 1 from agent_tasks t where t.id=p_task and t.status='running'
      and t.claimed_by is not null and t.claimed_at is not null and t.started_at is not null for update;
    if not found then
      raise exception 'zeus_spärr: förbedömningens checkpoint saknar aktivt claimat uppdrag';end if;
    if b->'_checkpoint_binding' is distinct from jsonb_build_object('order_id',o.id,'task_id',p_task,
        'order_revision',zeus_byggorder_scope_revision_279(o))
      or not exists(select 1 from zeus_byggorder_forbedomning f where f.order_id=o.id and f.task_id=p_task
        and f.val->>'reason'='no_verified_capable_model'
        and f.val->'checkpoint'->>'order_revision'=zeus_byggorder_scope_revision_279(o)
        and f.val->'checkpoint'->'bedomning'=b-'_checkpoint_binding'
        and f.id=(select max(z.id) from zeus_byggorder_forbedomning z where z.order_id=o.id and z.task_id=p_task)) then
      raise exception 'zeus_spärr: förbedömningens checkpoint gäller inte aktuellt uppdrag och scope';end if;
    b:=b-'_checkpoint_binding';
  end if;
  -- 226: förbedömningar i samma projekt körs en i taget, så att två syskon inte väljer samma lediga leverantör utan
  -- att se varandras val. Transaktionslåset släpps när förbedömningen avslutas, även vid fel.
  perform pg_advisory_xact_lock(hashtext('zeus_forbedomning_projekt'), hashtext(o.project_id::text));
  -- 210: ägarens val gäller före Zeus eget. En godkänd tid från ägaren följer med till en rättningsorder.
  v_agar := zeus_byggorder_agarval(o.id);
  -- 261: samma fel två gånger eller trappan slut ger en utredning (regel 2), inte 251:s utredningsorder med en ny byggare.
  v_261 := zeus_utredning_forbedomning(o, p_task, b, v_agar);
  if v_261 is not null then
    return v_261;
  end if;
  if (v_agar ->> 'godkand_min') is not null and o.godkand_min is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_agar ->> 'godkand_min')::numeric where id = o.id returning * into o;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg_aktuell(o.id, v_niva);  -- 251: stopp vid kostnadstaket före 245 räknas inte
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand'
            and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)  -- 251
          order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;
  -- 251: nästa åtgärd i stället för stopp. Samma fel två gånger i rad (miljöfel undantagna, 249/250) eller slut på
  -- trappan ger en utredningsorder, högst en per plandel (zeus_nasta_atgard_tillaten). En utredningsorder som ännu inte
  -- har misslyckats (zeus_nasta_atgard_ar_utredning) byggs med en annan leverantör än kedjans.
  v_samma := coalesce(array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
                      and v_senaste[1].niva is distinct from v_senaste[2].niva, false);
  if v_agar ->> 'modell' is null and not (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    if (v_samma and v_senaste[1].felsignatur is distinct from 'miljo') or (not v_samma and v_steg > 3) then
      if zeus_nasta_atgard_tillaten(o.id) then
        v_utr := case when v_samma then 'samma_fel' else 'trappan' end;
      end if;
    elsif not v_samma and zeus_nasta_atgard_ar_utredning(o.id) then
      v_utr := 'order';
    end if;
  end if;
  -- 251: samma fel eller slut på trappan. Ordern avslutas som underkänd och en utredningsorder tar över med ett eget
  -- uppdrag (egna försök enligt governance.v1.json, inte det här uppdragets), samma budgetram och 245:s tak per
  -- körning (tid och steg). Uppdraget avslutas här (cancelled) och molnet loggar inget försök (vanta).
  if v_utr in ('samma_fel', 'trappan') and not exists (
       select 1 from zeus_modell_formaga f
        where f.vag = 'api' and f.niva >= v_niva and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
          and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                        and r.klass in ('koda-liten', 'koda-stor'))
          and not f.provider = any(coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]))) then
    v_utr_hinder := 'nyckel';  -- ingen annan leverantör kan anropas: gaffeln nyckel nedan, ingen utredningsorder
    v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]);
    v_utr := null;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    -- Granskningen av #587 (Qodo): uppdraget låses och måste köras av den här körningen (running); det avslutas nedan
    -- bara om status, claimed_by och started_at är desamma som när det låstes. Körs det inte skapas ingen
    -- utredningsorder och förbedömningen stoppar som före 251 (203:s regel; stänger i osäkra fall, och 252:s självtest
    -- prövar loop-skyddet så med ett väntande uppdrag).
    select * into v_uppdrag from agent_tasks where id = p_task for update;
    if v_uppdrag.id is null or v_uppdrag.status <> 'running' then
      v_utr := null;
    end if;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    v_utr_order := zeus_nasta_atgard_utredningsorder(o.id, p_task, v_utr,
      case when v_utr = 'samma_fel'
           then 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer (försök ' || v_senaste[2].id
                || ' och ' || v_senaste[1].id || ')'
           else 'Trappan är slut: nivå 3 har underkänts två gånger' end);
    if v_utr_order is not null then
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', 'Utredning (251): utredningsorder ' || v_utr_order, 'utredning', v_utr, 'utredningsorder', v_utr_order));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'cancelled', completed_at = now(), i_felko = false,
             error = left('Ersatt av utredningsorder ' || v_utr_order || ' (251).', 2000)
       where id = p_task and status = 'running'
         and claimed_by is not distinct from v_uppdrag.claimed_by and started_at is not distinct from v_uppdrag.started_at;
      if not found then
        raise exception 'zeus_spärr: uppdraget ändrades under förbedömningen (251)';
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      return jsonb_build_object('bygg', false, 'vanta', true, 'utredning', v_utr, 'utredningsorder', v_utr_order,
                                'orsak', 'Förbedömningen (251): ' || v_utr || ', utredningsorder ' || v_utr_order || ' tar över delen.',
                                'delningsforslag', v_forslag);
    end if;
    v_utr := null;  -- ingen utredningsorder: förbedömningen stoppar som före 251
  end if;
  if v_utr is not null then
    v_steg := least(v_steg, 3);
  end if;

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva and v_utr is null then  -- 251
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251: utredningen är gjord; det som återstår är en gaffel för ägaren
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer, också efter Zeus utredning '
                 || 'med en annan leverantör (251); Zeus slutar försöka. Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  elsif v_agar ->> 'modell' is null and v_steg > 3 and v_utr is null then  -- 251
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger, också efter Zeus utredning med en annan leverantör (251). '
                 || 'Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  else
    if v_agar ->> 'modell' is not null then
      -- 210: ägarens modell, om den kan anropas. Trappan och billigaste valet styr inte; budget, tak och
      -- granskare från en annan leverantör kontrolleras som för Zeus eget val.
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.provider = v_agar ->> 'leverantor' and f.model = v_agar ->> 'modell'
         and p.prognos is not null and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model));
    else
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
    if v_utr is not null then
      -- 251: utredningsordern. Billigast per godkänt resultat bland modeller från leverantörer som inte misslyckades
      -- före den (den föregående orderns kedja, zeus_nasta_atgard_leverantorer) och inte har ett syskon som bygger; helst
      -- på minst den högsta nivån som misslyckades, annars på lägsta nivån eller högre. Ingen utforskning: utredningen
      -- är redan ett byte. Budget, tak och granskare prövas som för trappans val nedan.
      v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.foregaende), '{}');  -- felen före utredningsordern
      v_utr_niva := greatest(v_niva, coalesce(zeus_nasta_atgard_niva(o.foregaende), v_niva));
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
         and not f.provider = any(v_misslyckade)
         and (not f.provider = any(coalesce(v_upptagna, '{}'::text[])) or zeus_byggorder_vantetak(o.id)
              or not v_vanta_pa)  -- 251: väntan är av (bygge.vanta_pa): den upptagna väljs, som trappans val i 227
       order by (f.niva >= v_utr_niva) desc, per_godkand, p.prognos, f.provider, f.model
       limit 1;
      -- Granskningen av #587 (Qodo): finns en anropbar annan leverantör som bara är upptagen av ett syskon väntar
      -- utredningen som 227 (tills taket för väntan är nått, då väljs den ändå); gaffeln nyckel gäller bara när ingen
      -- annan leverantör kan anropas alls. Väntan sparar nivån för den andra leverantör som valet ovan skulle ta om den
      -- vore ledig (samma villkor och ordning), inte valets tomma nivå: annars letar molnets urval
      -- (zeus_byggorder_vantar) efter en ledig modell på nivån null och släpper inte ordern förrän taket för väntan.
      if k.model is null then
        select f.niva into v_vanta_niva
          from zeus_modell_formaga f
          cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
         where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
           and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                         and r.klass in ('koda-liten', 'koda-stor'))
           and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
           and not f.provider = any(v_misslyckade)
         order by (f.niva >= v_utr_niva) desc,
                  round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                  p.prognos, f.provider, f.model
         limit 1;
        if v_vanta_niva is not null then
          v_vanta := 'Utredningen (251): alla anropbara leverantörer utom ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-')
                     || ' har ett syskon som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || ').';
        end if;
      end if;
    else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and (zeus_modell_valbar('koda-liten',f.provider,f.model) or zeus_modell_valbar('koda-stor',f.provider,f.model))
       order by per_godkand, (select count(*) from zeus_vaxel_log l where l.provider=f.provider and l.model=f.model and l.status='reserverad'),md5(o.id::text||f.provider||'/'||f.model)
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    -- 227: nivån väljs som förut, utan hänsyn till syskon. Är trappans billigaste val hos en upptagen leverantör
    -- väljs den billigaste lediga modellen på samma nivå som ryms i budget och månadstak. Finns ingen behålls
    -- orderns eget modellval på samma villkor. Annars väntar ordern, tills taket för väntan är nått; då byggs den
    -- som i 226 med trappans val.
    if k.model is not null and k.provider = any(v_upptagna) then
      v_upptagen_billigast := k.provider || '/' || k.model;
      if zeus_byggorder_vantetak(o.id) then
        v_vantetak := true;
      else
        v_x := coalesce(zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, v_kvar),
                        zeus_byggorder_egen_modell(o.id, k.niva, v_tin, v_tout, v_upptagna, v_kvar));
        if v_x is not null then
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := coalesce((v_x ->> 'egen')::boolean, false);
        elsif not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
          v_vanta_av := true;  -- 227: väntan är av (bygge.vanta_pa); trappans val gäller som i 226
        else
          v_vanta := 'Alla leverantörer med en modell på nivå ' || k.niva || ' som ryms i budget och tak har ett syskon '
                     || 'som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || '), och orderns eget val '
                     || coalesce(o.bygg_leverantor || '/' || o.bygg_modell, 'saknas') || ' kan inte användas.';
        end if;
      end if;
    end if;
    -- 229: väntar ordern (eller gäller trappans upptagna val för att väntan är av, bygge.vanta_pa) för att ingen ledig
    -- modell på nivån ryms i budgeten (227), men en ledig modell finns och dess prognos ryms i månadstaket, höjer Zeus
    -- budgeten själv (bristen gånger 1,2, inom planens återstod, månadstaken och 500 kr) och väljer den lediga modellen,
    -- så att ordern inte krockar med 211:s spärr. Ryms höjningen inte gäller 227 som förut. Inte i äldre självtester (201).
    if (v_vanta is not null or v_vanta_av) and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_x := zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, null);
      if v_x is not null and (v_x ->> 'prognos')::numeric > v_kvar
         and zeus_modell_inom_tak(v_x ->> 'provider', v_x ->> 'model', (v_x ->> 'prognos')::numeric) then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil(((v_x ->> 'prognos')::numeric - v_kvar) * 1.2),
          'Förbedömningen (229): ' || (v_x ->> 'provider') || '/' || (v_x ->> 'model') || ' är ledig på nivå ' || k.niva
          || ' men väntas kosta ' || (v_x ->> 'prognos') || ' kr och ' || v_kvar || ' kr är kvar; Zeus höjer i stället för att vänta.',
          'forbedomning_vantan', jsonb_build_object('prognos_sek', (v_x ->> 'prognos')::numeric, 'kvar_sek', v_kvar, 'task', p_task,
                                                    'leverantor', v_x ->> 'provider', 'modell', v_x ->> 'model'));
        if v_hoj is null then
          select * into o from zeus_byggorder where id = o.id;
          v_kvar := zeus_byggorder_kvar_sek(o.id);
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := false;
          v_vanta := null;
          v_vanta_av := false;  -- 229: den lediga modellen gäller, inte den upptagna (211:s spärr)
        end if;
      end if;
    end if;
    -- 279: exploration cannot override verified capability, expected cost or
    -- load. Untried models establish capability through the bounded existing
    -- probe path; they never replace an objectively better paid builder here.
    v_utf := false;
    end if;  -- retained251 investigation-versus-level branch
    end if;  -- retained owner-versus-automatic branch
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva,
              coalesce(v_vanta_niva, k.niva),  -- 251: utredningens väntan har ingen vald modell (k.niva är null)
              v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', v_vanta, 'vanta', true, 'vanta_nr', v_n, 'upptagna', to_jsonb(v_upptagna)));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0)
       where id = p_task and status = 'running';
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', utfall = left('Väntar på en ledig leverantör (227): ' || v_vanta, 2000),
             uppdaterad_at = now()
       where id = o.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_vantar',
        jsonb_build_object('order', o.id, 'orsak', v_vanta, 'upptagna', to_jsonb(v_upptagna), 'vanta_nr', v_n,
                           'nasta_forsok_at', (select nasta_forsok_at from agent_tasks where id = p_task)));
      return jsonb_build_object('bygg', false, 'vanta', true, 'orsak', 'Förbedömningen: ' || v_vanta,
                                'delningsforslag', v_forslag);
    end if;
    -- 229: ryms modellen inte i orderns återstående budget höjer Zeus budgeten själv med bristen gånger 1,2, inom
    -- planens återstående byggbudget, månadstaken och 500 kr. Höjningen loggas i zeus_sjalvandring och kan ångras;
    -- ingen fråga ställs. Ryms höjningen inte stoppar förbedömningen som förut. Inte i äldre självtester (201).
    if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak(k.provider, k.model, k.prognos)
       and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((k.prognos - v_kvar) * 1.2),
        'Förbedömningen (229): ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta ' || k.prognos
        || ' kr och ' || v_kvar || ' kr är kvar av orderns budget; Zeus höjer med bristen gånger 1,2.',
        'forbedomning', jsonb_build_object('prognos_sek', k.prognos, 'kvar_sek', v_kvar, 'task', p_task,
                                           'leverantor', k.provider, 'modell', k.model));
      if v_hoj is null then
        select * into o from zeus_byggorder where id = o.id;
        v_kvar := zeus_byggorder_kvar_sek(o.id);
      end if;
    end if;
    if k.model is null then
      return zeus_byggorder_formaga_vanta_279(o.id,p_task,p_bedomning);
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider
         and zeus_granskare_valbar(o.granskare_leverantor,o.granskare_modell) then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass,k.provider,k.model) then
        return zeus_byggorder_formaga_vanta_279(o.id,p_task,p_bedomning);
      end if;
    end if;
  end if;

  -- 207: ingen fast tidsgräns. Zeus uppskattar tiden och ägaren godkänner den innan delen byggs.
  if v_orsak is null then
    v_est := zeus_forsok_tid_prognos(o.id, v_min);
    -- 224: tiden ingår i ägarens ja till planen. En order i en godkänd plan får den väntade tiden som godkänd tid
    -- utan en egen fråga, om tiden är högst bygge.tid_auto_max_min och kostnaden ryms i orderns återstående budget.
    -- Annars frågar Zeus som i 207. Godkänd tid är minst 10 min men aldrig mer än gränsen (v_est <= gränsen, så den
    -- räcker alltid för prognosen; samma krav som 207 ställer på en godkänd tid). En tid som ägaren själv har godkänt (210:s val
    -- eller ett ja på 207:s fråga) höjs aldrig automatiskt: bara en tid som 224 själv har satt (händelsen
    -- byggorder_tid_auto med samma godkand_min) får höjas. Är ägarens tid för kort frågar Zeus som i 207.
    if (o.godkand_min is null
        or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null
            and exists (select 1 from agent_events e where e.event_type = 'byggorder_tid_auto'
                          and e.data ->> 'order' = o.id::text
                          and (e.data ->> 'godkand_min')::numeric = o.godkand_min)))
       and v_auto_max > 0 and v_est <= v_auto_max
       and k.prognos <= v_kvar  -- extra skydd: en prognos över budgeten har redan stoppats ovan (v_orsak)
       and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = least(greatest(v_est, 10), v_auto_max), uppdaterad_at = now() where id = o.id returning * into o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_tid_auto',
        jsonb_build_object('order', o.id, 'plan', o.plan_id, 'minuter', v_est, 'godkand_min', o.godkand_min,
                           'max_min', v_auto_max, 'prognos_sek', k.prognos, 'kvar_sek', v_kvar));
      -- En äldre fråga om tiden för ordern gäller inte längre: ett sent ja får inte ändra den godkända tiden.
      for v_tid in select t.agarbeslut_id from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                    where t.order_id = o.id and a.status = 'vantar' loop
        perform zeus_agarbeslut_verkstall(v_tid, 'inaktuell',
          'Tiden ' || o.godkand_min || ' min ingår i ditt ja till byggplanen (224); frågan behövs inte längre.');
      end loop;
    end if;
    if o.godkand_min is null or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null) then  -- 210: ägarens tid gäller
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', 'tidsestimat', 'minuter', v_est));
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
        jsonb_build_object('order', o.id, 'orsak', 'tidsestimat', 'minuter', v_est));
      v_bid := zeus_byggorder_paus(o, p_task, 'tidsestimat', 'väntar på ditt ja till tiden',
        'Rekommendation: Ja – godkänn ' || v_est || ' min.' || chr(10)
        || 'Varför: ' || k.provider || '/' || k.model || ' väntas behöva ' || v_est || ' min'
        || case when v_est > v_min then ' (tidigare försök på delen tog längre än modellens egen bedömning, ' || v_min || ' min)' else '' end
        || '. Kostnaden väntas bli ' || k.prognos || ' kr.' || chr(10)
        || 'Vid ja körs delen med högst ' || zeus_tid_tak_min(v_est) || ' min.',
        'Ja – godkänn ' || v_est || ' min',
        jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), k.prognos);
      if v_bid is not null then
        insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (v_bid, o.id, p_task, v_est);
      end if;
      return jsonb_build_object('bygg', false, 'orsak', 'Förbedömningen: väntar på ägarens ja till tiden (' || v_est || ' min).',
                                'rekommendation', 'Godkänn ' || v_est || ' min',
                                'alternativ', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'),
                                'delningsforslag', v_forslag, 'minuter', v_est);
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_est, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen
                              'granskare_leverantor', gr ->> 'leverantor', 'granskare_modell', gr ->> 'modell');  -- 226
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  -- 226: om valet gjordes genom utforskning, och vad det billigaste valet var
  v_val := v_val || jsonb_build_object('utforskning', v_utf);
  if v_utf then
    v_val := v_val || jsonb_build_object('utforskning_billigast', v_billigast, 'utforskning_provade', v_provade,
                                         'utforskning_procent', v_utforska);
  elsif v_utf_avstod is not null then
    v_val := v_val || jsonb_build_object('utforskning_avstod', v_utf_avstod);
  end if;
  -- 227: upptagna leverantörer, trappans upptagna billigaste val, orderns eget val och taket för väntan
  if cardinality(v_upptagna) > 0 then
    v_val := v_val || jsonb_build_object('upptagna', to_jsonb(v_upptagna));
  end if;
  if v_upptagen_billigast is not null then
    v_val := v_val || jsonb_build_object('upptagen_billigast', v_upptagen_billigast, 'egen_modell', v_egen,
                                         'vantetak', v_vantetak, 'vanta_av', v_vanta_av);
  end if;
  -- 251: utredningsorderns val (loggad i zeus_sjalvandring när ordern lades).
  if v_utr is not null then
    v_val := v_val || jsonb_build_object('utredning', v_utr, 'misslyckade', to_jsonb(v_misslyckade));
  end if;
  insert into agent_events(task_id,event_type,data) values(p_task,'modellval',jsonb_build_object(
    'version','objective-db-routing-1','source','forbedomning','order_id',o.id,'project_id',o.project_id,'klass',v_klass,
    'selected',v_val,'required_min_level',v_niva,'selected_level',k.niva,'task_tokens_in',v_tin,'task_tokens_out',v_tout,
    'budget_remaining_sek',v_kvar,'occupied_providers',to_jsonb(v_upptagna),'owner_constraint',v_agar,
    'previous_failed_models',(select coalesce(jsonb_agg(jsonb_build_object('provider',mf.leverantor,'model',mf.modell)),'[]'::jsonb)
      from zeus_byggorder_modellfel mf where mf.order_id=o.id),
    'assessments',(select jsonb_agg(to_jsonb(r)||jsonb_build_object('capability_level',mf.niva,
      'expected_task_cost_sek',cp.per_accepted,'task_cost_sek',cp.prognos,
      'eligible',r.eligible and mf.niva>=v_niva and (not r.provider=any(v_upptagna) or (r.provider=k.provider and r.model=k.model))
        and cp.prognos<=v_kvar and zeus_modell_inom_tak(r.provider,r.model,cp.prognos),
      'reason',case when r.provider=k.provider and r.model=k.model then 'selected_by_current_task_requirements'
        when not r.eligible then r.reason when mf.niva is null or mf.niva<v_niva then 'below_required_capability'
        when cp.prognos>v_kvar or not zeus_modell_inom_tak(r.provider,r.model,cp.prognos) then 'task_budget_or_model_cap'
        when r.provider=any(v_upptagna) then 'sibling_provider_occupied'
        when mf.niva<>k.niva then 'outside_selected_capability_level' else 'higher_expected_task_cost_or_load' end))
      from zeus_modell_ranking('projekt',v_klass,true) r
      left join zeus_modell_formaga mf on mf.vag='api' and mf.provider=r.provider and mf.model=r.model
      cross join lateral(select zeus_modell_prognos_tokens_sek(r.provider,r.model,v_tin,v_tout) as prognos,
        round(zeus_modell_prognos_tokens_sek(r.provider,r.model,v_tin,v_tout)/
          greatest(coalesce(zeus_modell_andel_godkanda(r.provider,r.model,'bygg'),1),0.2),2) as per_accepted) cp)));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(coalesce('Utredning (251, ' || v_utr || '): en annan leverantör än '
                                       || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-') || '. ', '')
                              || case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). '
                              || case when v_utf  -- 226
                                      then 'Utforskning (226, ' || v_utforska || ' % av ordrarna prövar den minst prövade modellen): '
                                           || k.provider || '/' || k.model || ' med ' || v_provade || ' avslutade byggförsök i stället för '
                                           || v_billigast
                                      else 'Billigast per godkänt resultat: ' || k.provider || '/' || k.model end
                              || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || coalesce('Utforskning (226) avstod: ' || v_utf_avstod || ' ', '')  -- 226
                              || coalesce('Upptagen leverantör (227): ' || v_upptagen_billigast || ' har ett syskon som kör; '
                                          || case when v_vantetak then 'taket för väntan är nått, trappans val gäller. '
                                                  when v_vanta_av then 'väntan är av, trappans val gäller. '
                                                  when v_egen then 'orderns eget val behölls. '
                                                  else 'billigaste lediga valdes. ' end, '')
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true,
                                     'tidigare', case when v_utr is not null then zeus_nasta_atgard_bevis(o.id) else v_tidigare end);  -- 251
end $$;
revoke all on function zeus_byggorder_forbedomning_spara(uuid,jsonb) from public,anon,authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid,jsonb) to service_role;


do $policy_tests$
declare d text;
begin
  d:=pg_get_functiondef('zeus_selftest_modellval_uppgift()'::regprocedure);
  if position('utan underlag ska Opus 5.5 väljas först' in d)>0 then
    d:=replace(d,
      E'elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag(''koda-stor'') -> ''kandidater'') k where (k ->> ''kvalificerad'')::boolean) and v not like ''%claude-opus-5-5'' then
          msg := ''utan underlag ska Opus 5.5 väljas först för en stor del, inte '' || v;',
      E'elsif not zeus_modell_valbar(''koda-stor'',split_part(v,''/'',2),split_part(v,''/'',3)) then
          msg := ''den stora modellen saknar verifierad rollförmåga: ''||v;');
    -- v has format klass provider/model; preserve exact parsing of klass too.
    d:=replace(d,'split_part(v,''/'',2),split_part(v,''/'',3)',
      'split_part(split_part(v,'' '',2),''/'',1),split_part(split_part(v,'' '',2),''/'',2)');
    if position('utan underlag ska Opus 5.5 väljas först' in d)>0 then raise exception '279 obsoleteOpus assertion anchor missing';end if;
    d:=replace(d,'Zeus bedömer storleken själv: liten del liten, stor del stor och då den starkaste stora modellen (utan underlag Opus 5.5)',
      'Zeus bedömer storleken själv och väljer verifierad rollförmåga med objektiv kostnad');
    execute d;
  end if;
end $policy_tests$;
create or replace function zeus_byggorder_forbedomning_underlag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget läser förbedömningens underlag';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs');
  if o.id is null then
    return null;
  end if;
  return jsonb_build_object(
    'order_id',o.id,'task_id',p_task,'order_revision',zeus_byggorder_scope_revision_279(o),
    'checkpoint',(select f.val->'checkpoint' from zeus_byggorder_forbedomning f where f.order_id=o.id
      and f.task_id=p_task and f.val->>'reason'='no_verified_capable_model'
      and f.id=(select max(z.id) from zeus_byggorder_forbedomning z where z.order_id=o.id and z.task_id=p_task)
      order by f.id desc limit 1),
    'kvar_sek', zeus_byggorder_kvar_sek(o.id),
    'risk', to_jsonb(zeus_byggorder_risk(o.id)),
    'forsok', coalesce((select jsonb_agg(jsonb_build_object('modell', f.provider || '/' || f.model, 'niva', f.niva,
                                                           'resultat', f.resultat, 'felsignatur', f.felsignatur,
                                                           'sammanfattning', f.sammanfattning) order by f.id)
                          from zeus_forsok f where f.order_id = o.id), '[]'::jsonb),
    'modeller', coalesce((select jsonb_agg(jsonb_build_object('modell', f.provider || '/' || f.model, 'niva', f.niva,
                                                             'vag', f.vag, 'anteckning', f.anteckning,
                                                             'kan_valjas', f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model))
                                           order by f.niva, f.provider, f.model)
                            from zeus_modell_formaga f), '[]'::jsonb));
end $$;


-- Updated 226 policy scenarios, with all budget, sibling, lease, role and
-- isolation assertions retained. Legacy226 mutations run before279 in CI.
CREATE OR REPLACE FUNCTION public.zeus_selftest_utforska_226()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; tk1 uuid; tk2 uuid; tk3 uuid; msg text; i int; fel text;
  v_tal int; n_s int; g_s int; n_k int; a_n int; n_o0 int; n_h0 int; n_k0 int; n_s0 int;
  x record;
  byggs_fel text;
  start_fel text;
  stopp_fel text;
  kid uuid;
  lock_fel text;
  kapp_fel text;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  res text[] := array[]::text[];
  m text[] := array[]::text[];
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 226: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    -- Isolate nonterminal Zeus control tasks, including resumable approved
    -- waiting_approval tasks. This is inside the existing exception rollback:
    -- no real task is cancelled after the selftest returns.
    -- Fail closed outside a quiescent maintenance window. The SHARE lock
    -- fences worker registration/activation; setting row locks fence cloud-on.
    if not pg_try_advisory_xact_lock(hashtext('zeus_selftest_226_maintenance')) then
      raise exception 'selftest226_maintenance_busy';
    end if;
    lock table agent_workers in share mode nowait;
    perform 1 from zeus_installningar where nyckel = 'exekverare.molnet' for share nowait;
    if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, true)
       or exists(select 1 from agent_workers where enabled and name <> 'zeus-cloud')
       or exists(select 1 from zeus_moln_korningar where status in ('begard','startad'))
       or exists(select 1 from agent_tasks where status in ('claimed','running') and claimed_by is not null) then
      raise exception 'selftest226_requires_quiescent_maintenance';
    end if;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    -- Only Zeus control work competes in zeus_moln_nasta_uppdrag. Do not lock
    -- unrelated workspace tasks. NOWAIT refuses an already locked task row.
    perform 1 from agent_tasks where workspace_id = (select id from zeus_workspaces where slug = 'zeus')
      and status in ('pending', 'claimed', 'running', 'waiting_approval') for update nowait;
    update agent_tasks set status = 'cancelled'
      where status in ('pending', 'claimed', 'running', 'waiting_approval')
        and workspace_id = (select id from zeus_workspaces where slug = 'zeus');
    -- The 36 cases below deliberately compare the original Sonnet/Kimi
    -- fixtures. Live credentials for additional providers must not silently
    -- add cheaper candidates to that controlled comparison. This assignment
    -- is INSIDE the existing rollback block; real workspace policy and all
    -- provider-neutral runtime selectors remain unchanged after the test.
    update zeus_workspaces set tillatna_leverantorer =
      array['anthropic','moonshot','gemini_vertex_eu'] where slug = 'projekt';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Utforskning självtest 226', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/226')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 226: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null then
      raise exception 'provet fick inte tre ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100 where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100 where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100 where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);

    -- Underlaget: sonnet 5 avslutade byggförsök, kimi 2 (ett godkänt, ett som slog i tidsgränsen). Kimi har också
    -- 10 granskningar, som inte är byggförsök och inte räknas.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'godkand', null from generate_series(1, 5)
    union all select p, 'bygg', 2, 'moonshot', kim, 'godkand', null
    union all select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans'
    union all select p, 'granska', 2, 'moonshot', kim, 'godkand', null from generate_series(1, 10);
    if (select count(*) from zeus_forsok where order_id in (o1, o2, o3)) <> 0 then
      raise exception 'ordrarna har redan försök';
    end if;
    -- Befintliga byggförsök (i drift finns redan avslutade försök). Räkningen i förbedömningen är global per modell,
    -- så provet läser antalen och jämför relativt. Det fyller bara på där provets premisser annars inte håller; i en
    -- tom databas läggs inget till. Premisserna: kimi och sonnet har andel godkända minst 0,75 (eller okänd), så att
    -- sonnet är billigast per godkänt och kimi kan bli det i provet med lika många försök; kimi har fler försök än
    -- opus och haiku; sonnet har minst 3 fler än kimi.
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) filter (where model = kim), count(*) filter (where model = 'claude-opus-5-5'),
           count(*) filter (where model = 'claude-haiku-5-5')
      into n_k0, n_o0, n_h0 from zeus_forsok
     where uppgiftstyp = 'bygg' and ((provider = 'moonshot' and model = kim) or (provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-haiku-5-5')));
    if n_k0 <= greatest(n_o0, n_h0) then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans' from generate_series(1, greatest(n_o0, n_h0) - n_k0 + 1);
      n_k0 := greatest(n_o0, n_h0) + 1;
    end if;
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) into n_s0 from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if n_s0 < n_k0 + 3 then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, n_k0 + 3 - n_s0);
      n_s0 := n_k0 + 3;
    end if;

    -- (a) 0 %: alltid billigast
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son then '0 % valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades inte som false'
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'false' then 'förbedömningens rad saknar utforskning false'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Billigast per godkänt resultat: anthropic/' || son || '%'
                        then 'valmotiveringen säger inte billigast' else 'ok' end);

    -- Gränsen: talet ur orderns id (189/190) avgör. Procent = talet utforskar inte, talet + 1 gör det. Prövas för alla
    -- tre ordrarna, så att ett annat tal (en annan hash) inte råkar ge samma utfall.
    fel := null;
    for x in select * from unnest(array[o1, o2, o3], array[tk1, tk2, tk3]) as z(o, t) loop
      v_tal := abs(('x' || substr(md5(x.o::text), 1, 7))::bit(28)::int) % 100;
      update zeus_installningar set varde = to_jsonb(v_tal) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                then 'procent ' || v_tal || ' (= orderns tal) utforskade: ' || coalesce(v ->> 'modell', v::text) end);
      update zeus_installningar set varde = to_jsonb(v_tal + 1) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                then 'procent ' || (v_tal + 1) || ' (orderns tal + 1) utforskade inte: ' || coalesce(v ->> 'modell', v::text) end);
    end loop;
    res := res || coalesce(fel, 'ok');

    -- (b) 100 %: den minst prövade modellen på steget, loggat. Orderns granskare är från Moonshot före valet, så
    -- granskaren måste bytas till en annan leverantör än den utforskade byggaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'moonshot', granskare_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' is distinct from 'anthropic' or v ->> 'modell' is distinct from son then '100 % valde ' || coalesce((v ->> 'leverantor') || '/' || coalesce(v ->> 'modell', v::text), v::text)
                        when (v ->> 'niva')::int is distinct from 2 then 'utforskningen lämnade steget'
                        else 'ok' end);
    res := res || (case when (v->>'utforskning') is distinct from 'false'
                          or v ? 'utforskning_provade' or v ? 'utforskning_billigast'
                        then 'listordning/procent gav ett icke-objektivt modellval: '||v::text
                        when not exists(select 1 from agent_events e where e.task_id=tk1 and e.event_type='modellval'
                          and e.data->>'source'='forbedomning' and e.data->'selected'->>'modell'=son)
                        then 'det faktiska objektiva modellvalet saknar sparad motivering'
                        when (select bygg_leverantor||'/'||bygg_modell from zeus_byggorder where id=o1)
                          is distinct from 'anthropic/'||son then 'sparad byggare skiljer sig från objektivt val'
                        when coalesce(v->>'granskare','anthropic/') like 'anthropic/%'
                        then 'frivillig granskare följer inte den bevarade andra-leverantörspreferensen'
                        when v->>'granskare_leverantor' is distinct from (select granskare_leverantor from zeus_byggorder where id=o1)
                          or v->>'granskare_modell' is distinct from (select granskare_modell from zeus_byggorder where id=o1)
                        then 'svaret anger inte orderns granskare' else 'ok' end);
    -- Förbedömningen håller ett transaktionslås på projektet (samtidiga förbedömningar av syskon körs en i taget).
    lock_fel := case when not exists (select 1 from pg_locks l
                                       where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                         and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                         and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                     then 'förbedömningen tog inget lås på projektet' end;

    -- (e) utforskningsmodellen ryms inte i budgeten (3 kr kvar): billigast, inget stopp
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över budget valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when (v->>'prognos_sek')::numeric>(v->>'kvar_sek')::numeric
                          or not zeus_modell_inom_tak(v->>'leverantor',v->>'modell',(v->>'prognos_sek')::numeric)
                        then 'objektivt val överskrider orderbudget eller månadstak' else 'ok' end);
    -- (e) gränsen: kvar är exakt utforskningsmodellens prognos: den ryms och väljs
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = zeus_modell_prognos_tokens_sek('anthropic', son, 200000, 3000) where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (v ->> 'kvar_sek')::numeric is distinct from (v ->> 'prognos_sek')::numeric
                        then 'kontroll: kvar är inte lika med prognosen: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'prognos lika med kvar utforskade inte: ' || v::text else 'ok' end);
    -- (e) negativt: inget ryms (2 kr kvar): Zeus stoppar som förut med det billigaste valet
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null;
    begin
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      fel := case when coalesce((v ->> 'bygg')::boolean, true) then 'delen byggdes över budget: ' || v::text
                  when coalesce(v ->> 'orsak', '') not like 'Budgeten räcker inte: anthropic/' || son || '%'
                  then 'stoppet gäller inte det billigaste valet: ' || coalesce(v ->> 'orsak', v::text) end;
    exception when others then fel := 'undantag: ' || sqlerrm;
    end;
    res := res || coalesce(fel, 'ok');
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (e) utforskningsmodellens månadstak nås: billigast, inget stopp
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över månadstaket valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when (v->>'prognos_sek')::numeric>(v->>'kvar_sek')::numeric
                          or not zeus_modell_inom_tak(v->>'leverantor',v->>'modell',(v->>'prognos_sek')::numeric)
                        then 'objektivt val överskrider orderbudget eller månadstak' else 'ok' end);
    delete from zeus_modell_budget;

    -- (f) bara en kandidat på steget (kimi flyttad till nivå 3): billigast, ingen utforskning
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'en kandidat gav ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'en kandidat loggades som utforskning: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;

    -- Alla avslutade byggförsök räknas, även fel och tidsgräns: kimi med så många till som slog i tidsgränsen att den
    -- har 7 fler än sonnet (10 i en tom databas) är mer prövad än sonnet. Då är den minst prövade det billigaste
    -- valet, och det är ingen utforskning.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans226' from generate_series(1, n_s0 - n_k0 + 7);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'fel och tidsgräns räknades inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod' or v ? 'utforskning_billigast'
                        then 'samma modell som det billigaste loggades som utforskning: ' || v::text else 'ok' end);
    delete from zeus_forsok where provider = 'moonshot' and model = kim and felsignatur = 'tidsgrans226';

    -- Försöken räknas per modell, inte per leverantör: opus (anthropic, färre försök än kimi; inga i en tom databas)
    -- på steget är minst prövad fast anthropic har fler försök än moonshot.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-opus-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                          or v ? 'utforskning_provade'
                        then 'försöken räknades inte per modell: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 3 where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Samma villkor som vanliga valet: en anropbar modell utan kodroutning, eller som inte går via api, prövas inte.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-haiku-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from son then 'modell utan kodroutning: ' || coalesce(v ->> 'modell', v::text) end;
    update zeus_modell_formaga set vag = 'agent' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'anthropic', 'claude-haiku-5-5');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when v ->> 'modell' is distinct from son then 'modell utan api: ' || coalesce(v ->> 'modell', v::text) end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'anthropic' and model = 'claude-haiku-5-5';
    update zeus_modell_formaga set niva = 1, vag = 'api' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    res := res || coalesce(fel, 'ok');

    -- (c) negativt: ett godkänt försök på ordern gör den inte till ett omförsök: utforskar
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'godkand');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'ett godkänt försök stoppade utforskningen: ' || coalesce(v ->> 'modell', v::text) else 'ok' end);
    -- (c) omförsök efter ett försök som slog i tidsgränsen (fel, inte underkänt): utforskar inte heller
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'fel', 'tidsgrans');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'omförsöket efter tidsgränsen utforskade: ' || v::text else 'ok' end);
    -- (c) omförsök efter ett underkänt försök: trappan styr (samma val som med 0 %)
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'omförsöket utforskade: ' || v::text
                        when (v ->> 'modell', v ->> 'niva') is distinct from (r ->> 'modell', r ->> 'niva')
                        then 'omförsöket följde inte trappan: ' || v::text || ' mot ' || r::text else 'ok' end);

    -- (c) en rättningsorder vars föregående order har ett underkänt försök utforskar inte (del 1 pekar på del 2)
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = o2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (r ->> 'utforskning') is distinct from 'false' then 'kontroll: del 1 utan kedja utforskade inte: ' || r::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'rättningsordern utforskade: ' || v::text else 'ok' end);

    -- (d) ägarens modellval gäller före utforskningen
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_beslut_overstyr('forbedomning', (select max(id) from zeus_byggorder_forbedomning where order_id = o3)::text,
                              jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                              'Selftest 226: ägaren vill ha opus för delen.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from 'claude-opus-5-5' then 'ägarens val gällde inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or not v ? 'agarval'
                        then 'ägarens val loggades som utforskning: ' || v::text else 'ok' end);

    -- Utforskningen väljer aldrig en leverantör som har ett syskon som bygger, granskas eller körs. Del 3 bygger med
    -- moonshot: del 1 (100 %) får trappans val i stället för kimi, och byggs inte bredvid ett moonshot-bygge.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    -- 227: del 3 bygger med moonshot, så dess ägarval för nästa försök sätts också till moonshot. Ägarvalet från
    -- prov (d) (opus) skulle annars göra anthropic upptaget, och sedan 227 väntar del 1 när båda leverantörerna på
    -- nivån är upptagna.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: del 3 bygger med kimi.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' = 'moonshot' then 'utforskningen valde moonshot bredvid ett moonshot-bygge: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'trappans val gällde inte: ' || v::text else 'ok' end);
    -- Del 3 granskas med en annan leverantör men ägaren har valt moonshot för dess nästa försök: moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = 'gemini-3.5-flash-lite' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 3.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                then 'syskonets ägarval räknades inte som upptaget: ' || v::text end;
    -- Kontroll: del 3 kör inte (planerad): kimi utforskas som förut.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                     then 'kontroll: ett syskon som inte kör hindrade utforskningen: ' || v::text else 'ok' end);

    -- Lika många försök: billigast per godkänt resultat. Sonnet får så många underkända att kimi blir billigast per
    -- godkänt, och kimi lika många avslutade försök som sonnet. Den minst prövade är då trappans val, alltså ingen
    -- utforskning; med en annan ordning vid lika (t.ex. prognosen) hade sonnet valts.
    select count(*), count(*) filter (where resultat = 'godkand') into n_s, g_s from zeus_forsok
     where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod' from generate_series(1, 2 * g_s);
    n_s := n_s + 2 * g_s;
    select count(*) into n_k from zeus_forsok
     where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, n_s - n_k);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when r ->> 'modell' is distinct from kim then 'kontroll: kimi är inte billigast per godkänt: ' || r::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'false'
                        then 'lika många försök gav inte den billigaste (som då inte är utforskning): ' || v::text else 'ok' end);

    -- Molnets urval (zeus_moln_nasta_bygge) med ägarens modellval. Del 1 granskas med anthropic; del 2 är äldst och
    -- väntar på att starta; del 3 har ingen byggare (utanför provet, som i 224). Sökvägarna krockar inte.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son, created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = 'gemini-3.5-flash-lite' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval och utan lagrad modell startar ordern inte (kravet på en användbar modell gäller som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 utan modell och utan ägarval valdes' end;
    -- Utan ägarval och med en lagrad modell som inte kan anropas startar ordern inte heller (som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'deepinfra', bygg_modell = 'moonshotai/Kimi-K3' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                          then 'del 2 med en lagrad modell som inte kan anropas valdes' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval oförändrat: samma leverantör som syskonet väntar, en annan startar.
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid samma leverantör utan ägarval'
                    when not zeus_modell_anropbar('gemini_vertex_eu', 'gemini-3.5-flash-lite') then 'provets granskare kan inte anropas'
                    else 'ok' end);
    -- Samma med ett syskon som bygger (status byggs) i stället för granskas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    byggs_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid ett syskon som bygger med samma leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 med en annan leverantör startade inte (kontroll)' else 'ok' end);
    -- Ägarval till syskonets leverantör (del 2 har kvar moonshot i bygg_leverantor): del 2 väntar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till syskonets leverantör startade del 2' else 'ok' end);
    -- Ägarval till en annan leverantör (del 2 har anthropic i bygg_leverantor, som syskonet): del 2 startar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'ägarval till en annan leverantör startade inte del 2' else 'ok' end);
    -- Ägarval till en modell som inte kan anropas (ingen nyckel för deepinfra): del 2 startar inte.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'deepinfra', 'modell', 'moonshotai/Kimi-K3'),
                                 'Selftest 226: ägaren vill ha deepinfra för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3') then 'provets modell kan anropas'
                    when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till en modell som inte kan anropas startade del 2'
                    else 'ok' end);
    -- Ett syskon som granskas spärrar med den leverantör som faktiskt kör. Del 1 granskas med anthropic och ägaren
    -- har valt moonshot för dess nästa försök; del 2 (ägarval anthropic) väntar ändå.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 2.');
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'del 2 startade bredvid en anthropic-körning som ägaren överstyrt för nästa försök' else 'ok' end);
    -- Del 1 granskas med moonshot men ägaren har valt anthropic för nästa försök: del 2 (anthropic) väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'syskonets ägarval till samma leverantör räknades inte' else 'ok' end);
    -- Kontroll: del 1 granskas med moonshot och ägarvalet är moonshot: del 2 startar. Ett syskon som inte kör
    -- (planerad, anthropic) spärrar inte, oavsett ägarval.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1 igen.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startade inte bredvid ett syskon med en annan leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                 then 'ett syskon som inte kör spärrade del 2' else 'ok' end);
    -- Modelldelen av den effektiva byggaren: ägarens val är en modell hos samma leverantör (opus) som inte kan
    -- anropas, medan orderns egen modell (sonnet) kan det. Del 1 granskas med moonshot.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'kontroll: del 2 med opus startade inte' end;
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model = 'claude-opus-5-5';
    m := m || coalesce(fel, case when zeus_modell_anropbar('anthropic', 'claude-opus-5-5') then 'kontroll: opus kan fortfarande anropas'
                                 when not zeus_modell_anropbar('anthropic', son) then 'kontroll: sonnet kan inte anropas'
                                 when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'ägarens modell som inte kan anropas startade del 2' else 'ok' end);
    update zeus_model_prices set aktiv = true where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Starten använder den effektiva byggaren. Del 2 har ingen lagrad modell och en granskare från moonshot; ägaren
    -- har valt kimi. Del 1 kör inte. Urvalet väljer del 2, och molnets start ger kimi med en granskare från en
    -- annan leverantör, skrivet i ordern.
    -- Utgångsläge som i 188:s självtest: bara zeus-cloud påslagen, växeln och molnet på, inget anrop till GitHub.
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null
      and workspace_id = (select id from zeus_workspaces where slug = 'zeus');
    update agent_workers set enabled = false where enabled;
    if exists (select 1 from agent_workers where name = 'zeus-cloud') then
      update agent_workers set enabled = true where name = 'zeus-cloud';
    else
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null, vald_at = '2000-01-01',
           valmotivering = 'Selftest 226: tidigare val.',
           granskare_leverantor = 'moonshot', granskare_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                          then 'del 2 utan lagrad modell men med ägarval valdes inte' end);
    -- Säkert stopp: ägarens val går inte längre att använda när körningen startar. Körningen avbryts före start.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov226'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    kid := zeus_moln_begar_intern();
    if start_fel is null and (select byggorder_id from zeus_moln_korningar where id = kid) is distinct from o2 then
      start_fel := 'ingen körning begärdes för del 2: ' || coalesce(zeus_moln_bygghinder(), 'inget hinder');
    end if;
    update zeus_model_prices set aktiv = false where provider = 'moonshot' and model = kim;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4226);
    exception when others then
      stopp_fel := 'starten kastade i stället för att avbryta: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    -- Starten av ordern (zeus_byggorder_starta) nekar också ett ägarval som inte kan användas.
    begin
      perform zeus_byggorder_starta(o2);
      stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta startade ordern med ett ägarval som inte kan anropas');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägarens modellval%' then
        stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta nekade av fel orsak: ' || sqlerrm);
      end if;
    end;
    stopp_fel := coalesce(stopp_fel, case when v is not null then 'starten gav en order fast ägarens val inte kan anropas: ' || v::text
                      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
                           is distinct from 'avbruten:stoppad_fore_start:byggare'
                      then 'körningen avbröts inte före start: '
                           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
                      when (select status from zeus_byggorder where id = o2) <> 'planerad'
                        or (select status from agent_tasks where id = tk2) <> 'pending'
                      then 'ordern eller uppdraget startade' end);
    update zeus_model_prices set aktiv = true where provider = 'moonshot' and model = kim;
    -- Ägaren byter val efter urvalet till en leverantör som ett syskon bygger med: starten avbryts (211:s spärr).
    kid := zeus_moln_begar_intern();
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren byter till sonnet för del 2.');
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4228);
    exception when others then
      kapp_fel := 'starten kastade: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    kapp_fel := coalesce(kapp_fel, case
      when v is not null then 'starten gav en order bredvid ett syskon med samma leverantör: ' || v::text
      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
           is distinct from 'avbruten:stoppad_fore_start:leverantor'
      then 'körningen avbröts inte för leverantören: '
           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
      when (select status from zeus_byggorder where id = o2) <> 'planerad' then 'ordern startade' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Kontroll: syskonet kör inte, samma val startar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2 igen.');
    perform set_config('request.jwt.claims', '', true);
    -- Nu går valet att använda: starten ger den effektiva byggaren och granskaren.
    kid := zeus_moln_begar_intern();
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4227);
    exception when others then
      start_fel := coalesce(start_fel, 'starten kastade: ' || sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case
      when v is null then 'starten gav ingen order'
      when v #>> '{bygg,leverantor}' is distinct from 'moonshot' or v #>> '{bygg,modell}' is distinct from kim
      then 'starten gav inte ägarens modell: ' || v::text
      when coalesce(v #>> '{granskare,leverantor}', 'moonshot') = 'moonshot' or v #>> '{granskare,modell}' is null
      then 'granskaren är inte från en annan leverantör: ' || v::text
      when (select bygg_leverantor || '/' || bygg_modell || ':' || status from zeus_byggorder where id = o2)
           is distinct from 'moonshot/' || kim || ':byggs'
      then 'ordern fick inte den effektiva byggaren'
      when (select granskare_leverantor from zeus_byggorder where id = o2) is distinct from v #>> '{granskare,leverantor}'
      then 'orderns granskare stämmer inte med starten'
      when not exists (select 1 from agent_events where event_type = 'byggorder_agarval_startad' and data ->> 'order' = o2::text)
      then 'händelsen byggorder_agarval_startad saknas'
      when coalesce((select valmotivering from zeus_byggorder where id = o2), '') not like 'Ägarens val (226, överstyrning %): moonshot/' || kim || '%'
        or (select vald_at from zeus_byggorder where id = o2) is distinct from now()
      then 'orderns valmotivering och vald_at anger inte ägarens val: '
           || coalesce((select valmotivering from zeus_byggorder where id = o2), 'tom') end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := '(a) 0 %: alltid billigast, utforskning false loggas'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := '279: ändrad procent/hash får inte ersätta billigare verifierad modell'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := '279: 100 procent äldre utforskning väljer fortfarande objektivt billigast'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := '279: faktisk objektiv tilldelning sparas med motivering och frivillig granskare'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := '(e) utforskningsmodellen över budget: billigast i stället, inget stopp'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := '(e) gränsen: prognos lika med kvar ryms'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := '(e) negativt: ryms inte heller det billigaste stoppar Zeus som förut'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := '(e) utforskningsmodellens månadstak nås: billigast i stället, inget stopp'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := '(f) bara en kandidat på steget: billigast, ingen utforskning'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'fel och tidsgräns räknas som prövade; samma modell som billigast är ingen utforskning'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := '279: färre försök ger ingen förtur före förväntad kostnad'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'samma villkor: utan kodroutning eller utan api prövas modellen inte'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := '279: tidigare godkänt försök åsidosätter inte objektiv urvalsregel'; ok := res[13] = 'ok'; detalj := res[13]; return next;
  test := '(c) omförsök efter ett försök som slog i tidsgränsen: ingen utforskning'; ok := res[14] = 'ok'; detalj := res[14]; return next;
  test := '(c) omförsök efter ett underkänt försök: trappan styr, ingen utforskning'; ok := res[15] = 'ok'; detalj := res[15]; return next;
  test := '(c) rättningsorder: ett underkänt försök på föregående order hindrar utforskningen'; ok := res[16] = 'ok'; detalj := res[16]; return next;
  test := '(d) ägarens modellval gäller före utforskningen'; ok := res[17] = 'ok'; detalj := res[17]; return next;
  test := 'upptagen leverantör: ett syskon som bygger med leverantören utforskas inte'; ok := res[18] = 'ok'; detalj := res[18]; return next;
  test := 'upptagen leverantör: syskonets ägarval räknas, ett syskon som inte kör hindrar inte'; ok := res[19] = 'ok'; detalj := res[19]; return next;
  test := 'lika många försök: billigast per godkänt resultat'; ok := res[20] = 'ok'; detalj := res[20]; return next;
  test := 'molnet: utan ägarval oförändrat, samma leverantör som ett syskon som granskas väntar'; ok := m[1] = 'ok'; detalj := m[1]; return next;
  test := 'molnet: samma leverantör som ett syskon som bygger väntar'; ok := byggs_fel is null; detalj := byggs_fel; return next;
  test := 'molnet: utan ägarval oförändrat, en annan leverantör startar'; ok := m[2] = 'ok'; detalj := m[2]; return next;
  test := 'molnet: ägarval till syskonets leverantör väntar'; ok := m[3] = 'ok'; detalj := m[3]; return next;
  test := 'molnet: ägarval till en annan leverantör startar bredvid syskonet med den ursprungliga'; ok := m[4] = 'ok'; detalj := m[4]; return next;
  test := 'molnet: ägarval till en modell som inte kan anropas startar inte'; ok := m[5] = 'ok'; detalj := m[5]; return next;
  test := 'molnet: ett syskon som kör spärrar med sin faktiska leverantör, även när ägaren valt en annan för nästa försök'; ok := m[6] = 'ok'; detalj := m[6]; return next;
  test := 'molnet: ett syskon som kör spärrar också med sitt ägarval för nästa försök'; ok := m[7] = 'ok'; detalj := m[7]; return next;
  test := 'molnet: kontroll, annan leverantör startar och ett syskon som inte kör spärrar inte'; ok := m[8] = 'ok'; detalj := m[8]; return next;
  test := 'molnet: modelldelen av ägarvalet, en modell hos samma leverantör som inte kan anropas startar inte'; ok := m[9] = 'ok'; detalj := m[9]; return next;
  test := 'molnet: modellkravet med den effektiva byggaren (utan modell och ägarval väljs ordern inte, med ägarval väljs den); starten ger ägarens modell och en granskare från en annan leverantör'; ok := start_fel is null; detalj := start_fel; return next;
  test := 'molnet: går ägarens val inte att använda vid starten avbryts körningen före start'; ok := stopp_fel is null; detalj := stopp_fel; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := lock_fel is null; detalj := lock_fel; return next;
  test := 'molnet: ett ägarval som byts efter urvalet till ett syskons leverantör avbryter starten'; ok := kapp_fel is null; detalj := kapp_fel; return next;
  test := '(g) rättigheter: förbedömningen och molnets start bara för service_role, byggaren och självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_starta(uuid,uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_bygge_start(uuid,bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_bygge_start(uuid,bigint)', 'execute');
  detalj := null; return next;
  test := 'inställningen: bygge.modell_utforska_procent finns med standard 10 och max 50';
  ok := exists (select 1 from zeus_installningar where nyckel = 'bygge.modell_utforska_procent' and standard = '10'::jsonb and max = 50);
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $function$;

revoke all on function zeus_selftest_utforska_226() from public,anon,authenticated,service_role;

-- Add fresh role observations to the existing provider fixture setup.
CREATE OR REPLACE FUNCTION public.zeus_selftest_openai_aistudio_244()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  n int;
  r record;
  pws uuid;
  k text;
  val jsonb;
  ovriga text[];
begin
  begin
    -- 1. Växelns kod: listan är exakt kodens, med de två nya.
    test := 'zeus_vaxel_implementerade har openai och gemini_aistudio, i kodens ordning';
    ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo'];  -- 247
    detalj := case when ok then 'ok' else zeus_vaxel_implementerade()::text end; return next;

    -- 2. Priserna: aktiva, med cachepriser och faktor för långt underlag; gpt-6.1-sol exakt; AI Studio med cacheträff.
    msg := null;
    for r in select v.model, p.aktiv, p.sek_per_mtok_in, p.sek_per_mtok_out, p.sek_per_mtok_cache_las, p.sek_per_mtok_cache_skriv,
                    p.lang_kontext_troskel, p.lang_kontext_faktor
               from (values ('gpt-6-luna'), ('gpt-6.1-sol'), ('gpt-6-astra')) v(model)
               left join zeus_model_prices_idag p on p.provider = 'openai' and p.model = v.model loop
      if r.aktiv is not true or r.sek_per_mtok_in is null or r.sek_per_mtok_out is null or r.sek_per_mtok_cache_las is null
         or r.sek_per_mtok_cache_skriv is null then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar aktivt pris eller cachepris';
      end if;
      if r.lang_kontext_troskel is distinct from 272000 or r.lang_kontext_faktor is distinct from 2.00 then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar faktorn för långt underlag';
      end if;
    end loop;
    if not exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'gpt-6.1-sol'
                    and (sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, sek_per_mtok_cache_skriv) = (22.00, 110.00, 1.10, 27.50)) then
      msg := coalesce(msg || '; ', '') || 'gpt-6.1-sol har inte 22/110/1,10/27,50 kr';
    end if;
    if not exists (select 1 from zeus_model_prices_idag where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash'
                    and aktiv and sek_per_mtok_in is not null and sek_per_mtok_cache_las is not null) then
      msg := coalesce(msg || '; ', '') || 'gemini-3.8-flash (AI Studio) saknar aktivt pris med cacheträff';
    end if;
    if exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'codex' and tier <> 'abonnemang') then
      msg := coalesce(msg || '; ', '') || 'codex är inte längre abonnemang';
    end if;
    test := 'priserna för gpt-6-luna, gpt-6.1-sol och gpt-6-astra är aktiva med cache och långt underlag; AI Studio med cacheträff';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen: byggarklasserna har de nya modellerna, ingen av dem först, och DeepSeek och MiMo står kvar sist.
    msg := null;
    for r in select * from (values ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'), ('koda-liten', 'openai', 'gpt-6.1-sol'),
                                   ('koda-stor', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                   ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
      select count(*) into n from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model;
      if n <> 1 then msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' i ' || r.klass || ': ' || n || ' rader'; end if;
      if exists (select 1 from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model
                  and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = r.klass)) then
        msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' står först i ' || r.klass;
      end if;
    end loop;
    for r in select x.klass, x.provider from zeus_routing x
              where x.provider in ('deepseek', 'xiaomi_mimo')
                and x.ordning < (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) loop
      msg := coalesce(msg || '; ', '') || r.provider || ' står inte sist i ' || r.klass;
    end loop;
    test := 'routningen: de nya i koda-liten och koda-stor, aldrig först; deepseek och xiaomi_mimo kvar sist';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: bara Vertex EU, och spärren nekar de nya leverantörerna.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['openai', 'gemini_aistudio'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'openai' then 'gpt-6.1-sol' else 'gemini-3.8-flash' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar openai och gemini_aistudio';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Förmågan: api-väg och rätt nivå för trappan.
    select count(*) into n from zeus_modell_formaga f
     where f.vag = 'api' and ((f.provider, f.model, f.niva) in (('openai', 'gpt-6.1-sol', 2), ('openai', 'gpt-6-astra', 3),
                                                                 ('gemini_aistudio', 'gemini-3.8-flash', 2)));
    test := 'förmågan: gpt-6.1-sol nivå 2, gpt-6-astra nivå 3, gemini-3.8-flash (AI Studio) nivå 2, alla api';
    ok := n = 3; detalj := case when ok then 'ok' else n || ' av 3' end; return next;

    -- 6. Anropbarhetskontrollen: utan nyckel i projekt är ingen av dem valbar som byggare.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('openai', 'gemini_aistudio');
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                     ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if zeus_modell_anropbar(r.provider, r.model) or zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' valbar utan nyckel';
        end if;
      end loop;
    end if;
    test := 'utan nyckel i projekt är openai och gemini_aistudio inte valbara som byggare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Med en fungerande nyckel i projekt: valbara i båda byggarklasserna och i trappan; abonnemangen fortfarande inte.
    msg := null;
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
      update zeus_providers set aktiv = true where id in ('openai', 'gemini_aistudio') and not aktiv;
      foreach k in array array['openai', 'gemini_aistudio'] loop
        update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array[k]
         where id = pws and not (k = any(tillatna_leverantorer));
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), pws, k, 'självtest 244', gen_random_uuid(), 'zzzz', 'fungerar');
      end loop;
      perform zeus_testhjalp_modellbevis_279('projekt');
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6.1-sol'),
                                     ('koda-stor', 'openai', 'gpt-6-astra'), ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'),
                                     ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if zeus_modell_valbar(r.klass,r.provider,r.model) is distinct from zeus_utredning_verktygskompatibel(r.provider,r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' inte valbar i ' || r.klass;
        end if;
      end loop;
      if zeus_modell_anropbar('openai', 'codex') or zeus_modell_anropbar('gemini_aistudio', 'jules') then
        msg := coalesce(msg || '; ', '') || 'en abonnemangsagent blev anropbar';
      end if;
      -- Trappan (227): med alla andra leverantörer upptagna väljer nivå 2 en av de nya, och nivå 3 gpt-6-astra.
      if to_regprocedure('zeus_byggorder_fri_modell(integer,bigint,bigint,text[],numeric)') is not null then
        select array_agg(p.id) into ovriga from zeus_providers p where p.id not in ('openai', 'gemini_aistudio');
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 2, 20000::bigint, 4000::bigint, ovriga;
        if val is null or not (val ->> 'provider') in ('openai', 'gemini_aistudio') then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 2 valde ' || coalesce(val::text, 'ingen');
        end if;
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 3, 20000::bigint, 4000::bigint, ovriga;
        if val is not null then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 3 valde ' || coalesce(val::text, 'ingen');
        end if;
      end if;
    end if;
    test := '279: nyckel och färskt rollbevis krävs; verktygsinkompatibla OpenAI-modeller väljs aldrig';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;


-- Add fresh role observations to the existing provider fixture setup.
CREATE OR REPLACE FUNCTION public.zeus_selftest_personuppgifter_228()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; pws uuid; msg text; k text; v record; x uuid; y uuid; egen uuid; poly uuid; v_order uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Ingen leverantör har kvar personuppgifter_ok = false (241: inte heller DeepSeek och MiMo), och varje anteckning
    --    har beslutsraden. Bara det: en anteckning är information som ägaren får redigera, och en redigering ska inte ge rött.
    msg := null;
    ok := not exists (select 1 from zeus_providers where not personuppgifter_ok);
    if not ok then
      msg := 'personuppgifter_ok är false för: ' || (select string_agg(id, ', ' order by id) from zeus_providers
                                                      where not personuppgifter_ok);
    end if;
    for v in select id, anteckning from zeus_providers order by id loop
      if coalesce(v.anteckning, '') not like '%Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).%' then
        msg := coalesce(msg || '; ', '') || v.id || ': anteckningen saknar beslutsraden';
      end if;
    end loop;
    if (select column_default from information_schema.columns where table_schema = 'public' and table_name = 'zeus_providers'
         and column_name = 'personuppgifter_ok') is distinct from 'true' then
      msg := coalesce(msg || '; ', '') || 'standardvärdet för personuppgifter_ok är inte true';
    end if;
    test := 'alla leverantörer: personuppgifter_ok = true (228, och 241 för deepseek och xiaomi_mimo); beslutsraden i varje anteckning (Tobias 2026-11-05)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;


    -- 2. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. En testorder med aktiva nycklar, även för deepseek och xiaomi_mimo i projekt: valet är anropbart, byggaren och
    --    granskaren är olika leverantörer och ordern väntar inte på ett modellval. 241: de två får väljas som övriga.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 228', gen_random_uuid(), 'zzzz', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
      perform zeus_testhjalp_modellbevis_279('projekt');
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Personuppgifter självtest 228', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/228')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 228: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if (select bygg_modell from zeus_byggorder where id = o) is null then perform zeus_byggorder_valj_auto(o); end if;
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.bygg_leverantor = v.granskare_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart: molnets urval (zeus_moln_nasta_bygge) skulle aldrig ta den';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'testorder med aktiva nycklar (även deepseek och mimo i projekt): valet är anropbart, olika leverantörer, och ordern väntar inte (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma order med DeepSeek först i klassen (som efter Sätt först): ordern får ett anropbart val (241: DeepSeek
    --    får väljas; zeus_selftest_utan_sparr_241 prövar att den väljs).
    msg := null;
    update zeus_routing set ordning = ordning + 100
     where klass = 'koda-liten' and not (provider = 'deepseek' and model = 'deepseek-flash');
    update zeus_routing set ordning = 1 where klass = 'koda-liten' and provider = 'deepseek' and model = 'deepseek-flash';
    perform zeus_byggorder_valj_auto(o);
    select * into v from zeus_byggorder where id = o;
    if v.bygg_modell is null or v.granskare_modell is null then
      msg := 'ordern fick inget val';
    elsif v.granskare_leverantor = v.bygg_leverantor then
      msg := 'byggaren och granskaren är samma leverantör';
    elsif not (zeus_modell_anropbar(v.bygg_leverantor, v.bygg_modell) and zeus_modell_anropbar(v.granskare_leverantor, v.granskare_modell)) then
      msg := 'orderns val är inte anropbart';
    elsif exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o::text) then
      msg := 'ordern fick byggorder_modellval_saknas';
    end if;
    test := 'med DeepSeek först i koda-liten får ordern ett anropbart val med olika leverantörer (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Anteckningsfunktionen, prövad på fasta texter (inte på driftens anteckningar, som ägaren får redigera).
    msg := null;
    -- Redigerade anteckningar: bara de exakta ursprungliga meningarna byts; allt annat står kvar oförändrat och
    -- beslutsraden läggs till sist. Moonshots krav läggs till om det saknas, aldrig två gånger.
    for v in select * from (values
        ('moonshot', '0.6: inga personuppgifter och inget opublicerat material utan Tobias uttryckliga tillstånd. Ägarens rad.', '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Ägarens rad.'),
        ('moonshot', 'Ägarens rad. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd.', 'Ägarens rad. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', 'OpenAI-format. Ägaren skrev om allt.', 'OpenAI-format. Ägaren skrev om allt. 0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', '', '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('moonshot', null, '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('nebius', 'Personuppgifter kräver kryptering. Aldrig nycklar.', 'Personuppgifter kräver kryptering. Aldrig nycklar. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('deepseek', 'Personuppgifter kräver kryptering. Aldrig nycklar.', 'Personuppgifter kräver kryptering. Aldrig nycklar. Aldrig kunddata eller nycklar och aldrig las-stor. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('deepseek', 'Ägarens rad. Aldrig kunddata.', 'Ägarens rad. Aldrig kunddata. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('xiaomi_mimo', 'Skicka aldrig personuppgifter hit. Aldrig las-stor.', 'Skicka aldrig personuppgifter hit. Aldrig las-stor. Aldrig kunddata eller nycklar och aldrig las-stor. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('xiaomi_mimo', 'OpenAI-format. Data behandlas var som helst (Tobias 2026-11-05) men aldrig personuppgifter, kunddata eller nycklar, och aldrig las-stor.',
         'OpenAI-format. Data behandlas var som helst (Tobias 2026-11-05). Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('gemini_aistudio', 'AI Studio-nyckel. Inte för personuppgifter (0.8).', 'AI Studio-nyckel. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('mistral', 'Mistral. personuppgifter_ok sätts av Tobias när villkoren är uppfyllda.', 'Mistral. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'),
        ('anthropic', 'Ägarens egen text. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).', 'Ägarens egen text. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).')) x(id, fore, vantat) loop
      k := zeus_personuppgifter_anteckning_228(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'anteckningsfunktionen: bara exakta spärrmeningar byts; moonshot behåller kravet på tillstånd, deepseek och xiaomi_mimo kravet att aldrig skicka kunddata';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Datakategorin (standardnej). Ett nytt uppdrag är kund. Bara självbyggets väg i Zeus egen cell ger intern kod:
    --    zeus_byggorder_uppdrag kopplar uppdraget till en cellorder och triggern märker det. Varje avvikelse från det
    --    ursprunget nekas, och ingen roll utom service_role och SQL kan märka.
    msg := null;
    if has_function_privilege('authenticated', 'zeus_uppdrag_intern_kod(uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_uppdrag_intern_kod(uuid)', 'execute') then
      msg := 'authenticated eller anon får anropa zeus_uppdrag_intern_kod';
    end if;
    if exists (select 1 from pg_proc where proname = 'zeus_uppdrag_intern_kod' and pronargs <> 1) then
      msg := coalesce(msg || '; ', '') || 'zeus_uppdrag_intern_kod tar fortfarande ett repo från anroparen';
    end if;
    egen := (select project_id from zeus_projekt_infra where sjalv);
    if egen is null or not zeus_ar_egen_cell(egen) then msg := coalesce(msg || '; ', '') || 'Zeus egen cell saknas eller känns inte igen'; end if;
    if zeus_ar_egen_cell(p) or zeus_ar_egen_cell(null) or zeus_ar_egen_cell(gen_random_uuid()) then
      msg := coalesce(msg || '; ', '') || 'ett annat projekt räknades som Zeus egen cell';
    end if;
    -- Självbyggets väg: ägaren godkänner en plan i cellen, och zeus_byggorder_uppdrag skapar och kopplar uppdraget.
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'aktiv' where id = egen;
    r := zeus_byggplan_foresla(egen, delar, 'Selftest 228: en del i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = egen;
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'intern_kod' then
      msg := coalesce(msg || '; ', '') || 'självbyggets uppdrag märktes inte: '
             || coalesce((select data ->> 'orsak' from agent_events where task_id = x and event_type = 'datakategori_ej_markerad' limit 1), 'ingen orsak');
    end if;
    -- Varje villkor: samma giltiga uppdrag med ett fält ändrat ger ett hinder.
    if zeus_datakategori_hinder((select t from agent_tasks t where t.id = x)) is not null then
      msg := coalesce(msg || '; ', '') || 'det giltiga uppdraget har ett hinder';
    end if;
    for k in select unnest(array['projekt_id:annat', 'projekt_id:null', 'id:utan_order', 'workspace:mingle', 'workspace:aurefold',
                                 'projekt_typ:marknad', 'board_project_id', 'schedule_id', 'rad_id', 'source:board',
                                 'source:ide_underlag', 'source:stripe', 'goal:[UTSKICK]', 'goal:[IDÉBEVAKNING]', 'goal:[STYRELSE]']) loop
      if zeus_datakategori_hinder(jsonb_populate_record((select t from agent_tasks t where t.id = x),
           case k when 'projekt_id:annat' then jsonb_build_object('projekt_id', p)
                  when 'projekt_id:null' then jsonb_build_object('projekt_id', null)
                  when 'id:utan_order' then jsonb_build_object('id', gen_random_uuid())
                  when 'workspace:mingle' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'mingle'))
                  when 'workspace:aurefold' then jsonb_build_object('workspace_id', (select id from zeus_workspaces where slug = 'aurefold'))
                  when 'projekt_typ:marknad' then jsonb_build_object('projekt_typ', 'marknad')
                  else case when k like 'source:%' then jsonb_build_object('source', split_part(k, ':', 2))
                            when k like 'goal:%' then jsonb_build_object('goal', split_part(k, ':', 2) || ' självtest')
                            else jsonb_build_object(k, gen_random_uuid()) end end)) is null then
        msg := coalesce(msg || '; ', '') || 'intern kod godtogs med ' || k;
      end if;
    end loop;
    -- Ett intern-kod-uppdrag kan inte senare flyttas till ett annat projekt.
    begin
      perform set_config('zeus.projekt_fn', '1', true);
      update agent_tasks set projekt_id = p where id = x;
      msg := coalesce(msg || '; ', '') || 'ett intern-kod-uppdrag fick ett annat projekt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('zeus.projekt_fn', '', true);
    -- Direkt skrivning och fel roll nekas.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, source)
    values ('självtest 228 direkt', (select id from zeus_workspaces where slug = 'projekt'), egen, 'bygg', 'projekt')
    returning id into y;
    perform set_config('zeus.projekt_fn', '', true);
    if (select datakategori from agent_tasks where id = y) <> 'kund' then msg := coalesce(msg || '; ', '') || 'standardvärdet är inte kund'; end if;
    begin
      update agent_tasks set datakategori = 'intern_kod' where id = y;
      msg := coalesce(msg || '; ', '') || 'intern_kod sattes direkt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara zeus_uppdrag_intern_kod%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_uppdrag_intern_kod(x);
      msg := coalesce(msg || '; ', '') || 'ägarens inloggning (authenticated) anropade märkningen';
    exception when others then null;
    end;
    begin
      perform set_config('zeus.datakategori_fn', '1', true);
      update agent_tasks set datakategori = 'intern_kod' where id = y;
      msg := coalesce(msg || '; ', '') || 'authenticated satte intern_kod med flaggan';
    exception when others then null;
    end;
    perform set_config('zeus.datakategori_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    -- 241 (Tobias 2026-11-06): DeepSeek och MiMo är tillåtna i projekt som övriga leverantörer; datakategorin styr inte
    -- leverantörsvalet.
    if not exists (select 1 from zeus_workspaces where slug = 'projekt' and tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
      msg := coalesce(msg || '; ', '') || 'deepseek och xiaomi_mimo är inte tillåtna i projekt (241)';
    end if;
    test := 'datakategori: bara självbyggets väg i Zeus egen cell ger intern kod; varje avvikande fält, direkt skrivning och fel roll nekas; deepseek och mimo tillåtna i projekt (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Utanför självbyggets väg blir inget intern kod: ett uppdrag i cellen utan cellorder, ett uppdrag utan markörer
    --    vars mål bär kundtext, och Polymorphic-, Mingle- och Aurefold-byggen (även med en byggorder) förblir kund.
    msg := null;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('Sammanfatta kundens mejl: anna.andersson@example.com, 070-123 45 67, Exempelföretaget AB 556677-8899.',
            (select id from zeus_workspaces where slug = 'zeus'), 'cancelled')
    returning id into y;
    begin
      perform zeus_uppdrag_intern_kod(y);
      msg := 'ett uppdrag med kundtext utan markörer märktes';
    exception when others then
      if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget har inget självbyggets ursprung%' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || gen_random_uuid() || '] Del 1: utan cellorder', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, egen, 'bygg', 'pending')  -- pending: bara cellordern saknas (kravet på pending, #546 P3)
    returning id into y;
    if (select datakategori from agent_tasks where id = y) <> 'kund' then
      msg := coalesce(msg || '; ', '') || 'ett celluppdrag utan cellorder märktes';
    end if;
    begin
      perform zeus_uppdrag_intern_kod(y);
      msg := coalesce(msg || '; ', '') || 'ett celluppdrag utan cellorder godtogs av märkningen';
    exception when others then null;
    end;
    -- En infrarad med Zeus repo men utan sjalv är inte Zeus egen cell.
    insert into board_projects (name, slug) values ('Kopia självtest 228', 'kopia-sjalvtest-228') returning id into y;
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (y, 'kopia-sjalvtest-228', 'Carneteg/Project-Zeus', '', 'klar', false);
    if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'en infrarad utan sjalv räknades som Zeus egen cell'; end if;
    -- Även projektet project-zeus är ingen cell när sjalv är av (slugen räcker inte ensam).
    begin
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      if zeus_ar_egen_cell(egen) then msg := coalesce(msg || '; ', '') || 'project-zeus utan sjalv räknades som Zeus egen cell'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'utan sjalv: ' || sqlerrm; end if;
    end;
    -- Kundprojekt med egna infrarader och ett bygguppdrag kopplat till en byggorder (som självbyggets väg gör det).
    foreach k in array array['Polymorphic', 'Mingle', 'Aurefold'] loop
      insert into board_projects (name, slug) values (k || ' självtest 228', lower(k) || '-sjalvtest-228') returning id into y;
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
      values (y, lower(k) || '-sjalvtest-228', 'Carneteg/' || lower(k), '', 'klar', false);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
      values ('[BYGGORDER ' || gen_random_uuid() || '] Del 1: ' || k, (select id from zeus_workspaces where slug = 'projekt'),
              'projekt', 5, y, 'bygg', 'cancelled')
      returning id into x;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, task_id)
      select o2.plan_id, y, length(k) % 7 + 2, k, 'Självtest 228: ' || k, array['a'], array['a'], 5, x from zeus_byggorder o2 where o2.id = o
      returning id into v_order;
      if k = 'Polymorphic' then poly := v_order; end if;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select datakategori from agent_tasks where id = x) <> 'kund' then
        msg := coalesce(msg || '; ', '') || k || ' märktes som intern kod';
      end if;
      begin
        perform zeus_uppdrag_intern_kod(x);
        msg := coalesce(msg || '; ', '') || k || ': märkningen godtog bygget';
      exception when others then
        if sqlerrm not like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget hör till ett annat projekt%' then
          msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
        end if;
      end;
      begin
        update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus' where project_id = y;
        msg := coalesce(msg || '; ', '') || k || ' kunde bli Zeus egen cell';
      exception when others then null;
      end;
    end loop;
    perform set_config('zeus.projekt_fn', '', true);
    test := 'utanför självbyggets väg: kundtext utan markörer, celluppdrag utan cellorder och Polymorphic, Mingle och Aurefold blir aldrig intern kod';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Ägarens val för Zeus egen cell: ägaren kan välja DeepSeek för cellens order; den effektiva byggaren och dispatch
    --    godtar valet. 241 (Tobias 2026-11-06): Polymorphic och en cellorder vars uppdrag är kund får DeepSeek på samma
    --    sätt (ingen cellbegränsning), med nyckeln i projekt som för övriga leverantörer.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), k, 'självtest 228 cell', gen_random_uuid(), 'cell', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
      perform zeus_testhjalp_modellbevis_279('projekt');
    if not zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek är inte anropbar för vanliga byggordrar (241)'; end if;
    if not zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') then msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar för cellen'; end if;
    if not (zeus_modell_anropbar_cell(poly, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(poly, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar och valbar för Polymorphic (241)';
    end if;
    -- Även en Polymorphic-order utan uppdrag (som cellens order innan självbyggets väg skapat uppdraget).
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
    select b.plan_id, b.project_id, 15, 'Polymorphic utan uppdrag', 'Självtest 228: Polymorphic utan uppdrag', array['a'], array['a'], 5
      from zeus_byggorder b where b.id = poly
    returning id into v_order;
    perform set_config('zeus.byggorder_fn', '', true);
    if not (zeus_modell_anropbar_cell(v_order, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(v_order, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'deepseek är inte anropbar och valbar för en Polymorphic-order utan uppdrag (241)';
    end if;
    -- Ägarens överstyrning av cellens order (o, från prov 6).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'deepseek', 'modell', 'deepseek-flash'),
                                 'Självtest 228: ägaren väljer DeepSeek för Zeus egen cell.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Dispatch: med molnet och självbygget på väljer urvalet cellens order.
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde ' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen order') || ', inte cellens';
    end if;
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if (select datakategori from agent_tasks where id = (select task_id from zeus_byggorder where id = o)) <> 'intern_kod' then
      msg := coalesce(msg || '; ', '') || 'cellens uppdrag är inte intern kod';
    end if;
    -- 241 (Tobias 2026-11-06): datakategorin styr inte leverantörsvalet. En cellorder vars uppdrag är kund behåller
    -- DeepSeek i ägarvalet, den effektiva byggaren och dispatch.
    y := (select task_id from zeus_byggorder where id = o);
    update agent_tasks set datakategori = 'kund' where id = y;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')) then
      msg := coalesce(msg || '; ', '') || 'en cellorder med ett kunduppdrag nekade DeepSeek (241)';
    end if;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren för ett kunduppdrag blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen') || ' (241)';
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    if zeus_moln_nasta_bygge() is distinct from o then
      msg := coalesce(msg || '; ', '') || 'dispatch valde inte cellordern med DeepSeek för ett kunduppdrag (241)';
    end if;
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.molnet', 'sjalvbygge.pa');
    -- Granskningen av #546 (P3): bara ett uppdrag som väntar (pending) märks; ett avbrutet eller pågående nekas.
    -- Statusbytet görs i ett eget block som rullas tillbaka (det rör även orderns status).
    foreach k in array array['cancelled', 'running'] loop
      begin
        execute format('update agent_tasks set status = %L where id = %L', k, y);
        begin
          perform zeus_markera_intern_kod(y);
          msg := coalesce(msg || '; ', '') || 'ett uppdrag med status ' || k || ' märktes som intern kod';
        exception when others then
          if sqlerrm not like 'zeus_spärr: bara ett uppdrag med status pending%' then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm; end if;
        end;
        if (select datakategori from agent_tasks where id = y) <> 'kund' then
          msg := coalesce(msg || '; ', '') || 'ett uppdrag med status ' || k || ' blev intern kod';
        end if;
        raise exception 'zeus_selftest_rollback';
      exception when others then
        if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || k || ' (status): ' || sqlerrm; end if;
      end;
    end loop;
    perform zeus_markera_intern_kod(y);
    -- Zeus val av modell (zeus_byggorder_valj_modell): cellen och Polymorphic godtar DeepSeek (241).
    begin
      perform zeus_byggorder_valj_modell(poly, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                         'Självtest 241: Polymorphic får DeepSeek som övriga leverantörer.');
      if (select bygg_leverantor from zeus_byggorder where id = poly) is distinct from 'deepseek' then
        msg := coalesce(msg || '; ', '') || 'Polymorphic fick inte DeepSeek (241)';
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'Polymorphic (241): ' || sqlerrm;
    end;
    perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'anthropic', 'claude-sonnet-5-5',
                                       'Självtest 228: Zeus väljer DeepSeek för cellen.');
    if (select bygg_leverantor from zeus_byggorder where id = o) <> 'deepseek' then msg := coalesce(msg || '; ', '') || 'cellen fick inte DeepSeek'; end if;
    -- Arbetaren får aldrig cellens intern-kod-uppdrag (bara zeus-sjalvbygge.yml).
    if position('t.datakategori <> ''intern_kod''' in pg_get_functiondef('claim_next_task_ws(uuid,text[])'::regprocedure)) = 0
       or position('t.datakategori <> ''intern_kod''' in pg_get_functiondef('claim_specific_task_ws(uuid,text[],uuid)'::regprocedure)) = 0 then
      msg := coalesce(msg || '; ', '') || 'arbetarens hämtning saknar spärren för intern kod';
    end if;
    -- Raden för Zeus egen cell ändras aldrig, och sjalv kan inte sättas på ett annat projekt.
    begin
      update zeus_projekt_infra set repo = 'Carneteg/annat' where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens repo kunde ändras';
    exception when others then null;
    end;
    begin
      update zeus_projekt_infra set slug = 'x' where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens slug kunde ändras';
    exception when others then null;
    end;
    begin
      -- Ett annat projekt kan inte bli Zeus egen cell, inte ens när cellen tillfälligt stängts av.
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus'
       where project_id = (select project_id from zeus_projekt_infra where slug = 'kopia-sjalvtest-228');
      msg := coalesce(msg || '; ', '') || 'ett annat projekt blev Zeus egen cell';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara projektet project-zeus%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    begin
      insert into board_projects (name, slug) values ('Flytt självtest 228', 'flytt-sjalvtest-228') returning id into y;
      update zeus_projekt_infra set project_id = y where project_id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens rad kunde flyttas till ett annat projekt';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: Zeus egen cell flyttas aldrig%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || sqlerrm;
      end if;
    end;
    -- En cellorder som pekas om lämnar sitt uppdrag som kund.
    y := (select task_id from zeus_byggorder where id = o);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select datakategori from agent_tasks where id = y) <> 'kund' then
      msg := coalesce(msg || '; ', '') || 'ett uppdrag som cellordern släppte förblev intern kod';
    end if;
    test := 'Zeus egen cell: ägarens val av DeepSeek godtas och når dispatch; Polymorphic och ett kunduppdrag får DeepSeek (241); arbetaren hämtar aldrig intern kod; cellens rad låst; omkopplad order ger kund';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Cellen är bunden till slugen project-zeus (granskningen av #546, P2-1). Omdöpning, en ny slug och att
    --    Polymorphic tar slugen nekas, även när cellen tillfälligt är avstängd; cellens projekt tas aldrig bort; och
    --    zeus_ar_egen_cell kräver slugen själv (med triggern avstängd ger en omdöpning ingen cell).
    msg := null;
    if not zeus_ar_egen_cell(egen) then msg := 'Zeus egen cell känns inte igen'; end if;
    y := (select project_id from zeus_byggorder where id = poly);
    begin
      update board_projects set slug = 'kundprojekt' where id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens slug kunde döpas om';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen för Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'omdöpning: ' || sqlerrm;
      end if;
    end;
    begin
      alter table board_projects disable trigger zeus_board_projects_cell_slug_guard;
      update board_projects set slug = 'kundprojekt' where id = egen;
      if zeus_ar_egen_cell(egen) then
        msg := coalesce(msg || '; ', '') || 'zeus_ar_egen_cell godtog cellen med slugen kundprojekt';
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'slugkravet: ' || sqlerrm; end if;
    end;
    begin
      insert into board_projects (name, slug) values ('Ny slug självtest 228', 'project-zeus');
      msg := coalesce(msg || '; ', '') || 'ett nytt projekt fick slugen project-zeus';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen project-zeus hör till Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'ny slug: ' || sqlerrm;
      end if;
    end;
    begin
      update board_projects set slug = 'project-zeus' where id = y;
      msg := coalesce(msg || '; ', '') || 'Polymorphic fick slugen project-zeus';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: slugen project-zeus hör till Zeus egen cell%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'Polymorphic: ' || sqlerrm;
      end if;
    end;
    begin
      delete from board_projects where id = egen;
      msg := coalesce(msg || '; ', '') || 'cellens projekt kunde tas bort';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm not like 'zeus_spärr: projektet project-zeus%' and sqlerrm <> 'zeus_selftest_rollback' then
        msg := coalesce(msg || '; ', '') || 'borttagning: ' || sqlerrm;
      end if;
    end;
    -- Med cellen avstängd (sjalv = false) kan slugen fortfarande inte döpas om, och Polymorphic blir aldrig cellen.
    begin
      update zeus_projekt_infra set sjalv = false where project_id = egen;
      begin
        update board_projects set slug = 'kundprojekt' where id = egen;
        msg := coalesce(msg || '; ', '') || 'den avstängda cellens slug kunde döpas om';
      exception when others then
        if sqlerrm not like 'zeus_spärr: slugen för Zeus egen cell%' then msg := coalesce(msg || '; ', '') || 'avstängd: ' || sqlerrm; end if;
      end;
      begin
        update board_projects set slug = 'project-zeus' where id = y;
        msg := coalesce(msg || '; ', '') || 'Polymorphic fick slugen när cellen var avstängd';
      exception when others then null;
      end;
      begin
        update zeus_projekt_infra set sjalv = true, repo = 'Carneteg/Project-Zeus', slug = 'project-zeus' where project_id = y;
        msg := coalesce(msg || '; ', '') || 'Polymorphic blev Zeus egen cell när cellen var avstängd';
      exception when others then null;
      end;
      if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'zeus_ar_egen_cell godtog Polymorphic'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || 'avstängd cell: ' || sqlerrm; end if;
    end;
    if zeus_ar_egen_cell(y) then msg := coalesce(msg || '; ', '') || 'Polymorphic räknas som Zeus egen cell'; end if;
    test := 'Zeus egen cell bunden till slugen project-zeus: omdöpning, ny slug, Polymorphic och borttagning nekas; zeus_ar_egen_cell kräver slugen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;


-- Add fresh role observations to the existing provider fixture setup.
CREATE OR REPLACE FUNCTION public.zeus_selftest_utan_sparr_241()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  beslut constant text := 'Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241).';
  r jsonb; ide uuid; p uuid; o uuid; x uuid; pws uuid; msg text; k text; v record; n int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Flaggan och anteckningen: personuppgifter_ok = true för de två och beslutsraden i deras anteckningar (bara det,
    --    så att en ägaredit inte ger rött). Anteckningsfunktionen prövas på fasta texter.
    msg := null;
    if exists (select 1 from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and not personuppgifter_ok) then
      msg := 'personuppgifter_ok är false för deepseek eller xiaomi_mimo';
    end if;
    if (select count(*) from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and position(beslut in coalesce(anteckning, '')) > 0) <> 2 then
      msg := coalesce(msg || '; ', '') || 'beslutsraden (241) saknas i en anteckning';
    end if;
    for v in select * from (values
        ('deepseek', 'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.',
         'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('xiaomi_mimo', 'Aldrig kunddata eller nycklar och aldrig las-stor. Ägarens rad.', beslut || ' Aldrig nycklar och aldrig las-stor. Ägarens rad.'),
        ('deepseek', 'Ägarens rad. Aldrig nycklar.', 'Ägarens rad. Aldrig nycklar. ' || beslut),
        ('xiaomi_mimo', 'Ägarens rad.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', null, beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.'),
        ('moonshot', 'Aldrig kunddata eller nycklar och aldrig las-stor.', 'Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('anthropic', null, null)) t(id, fore, vantat) loop
      k := zeus_kunddata_anteckning_241(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'deepseek och xiaomi_mimo: personuppgifter_ok true, beslutsraden (Tobias 2026-11-06) i anteckningen; funktionen byter bara 228:s exakta mening och behåller kravet om nycklar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Arbetsytorna: båda tillåtna i varje arbetsyta med leverantörslista, däribland projekt, mingle och aurefold;
    --    228:s check finns inte, och ingen check på zeus_workspaces nämner dem.
    msg := null;
    for v in select w.slug from zeus_workspaces w
              where cardinality(w.tillatna_leverantorer) > 0 and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) loop
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i ' || v.slug;
    end loop;
    foreach k in array array['zeus', 'projekt', 'mingle', 'aurefold'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = k and w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
        msg := coalesce(msg || '; ', '') || k || ' saknar dem';
      end if;
    end loop;
    if exists (select 1 from pg_constraint c where c.conrelid = 'zeus_workspaces'::regclass
                and (c.conname = 'zeus_workspaces_kunddata_check' or pg_get_constraintdef(c.oid) ~ 'deepseek|xiaomi_mimo')) then
      msg := coalesce(msg || '; ', '') || 'en check på zeus_workspaces spärrar dem';
    end if;
    test := 'deepseek och xiaomi_mimo tillåtna i alla arbetsytor med leverantörslista (zeus, projekt, mingle, aurefold ...), ingen kunddatacheck';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen är oförändrad: sex rader, sist i sina klasser och aldrig först (ingen ordning flyttas fram).
    msg := null;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 6 then msg := n || ' av 6 routningsrader'; end if;
    for v in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) as ovriga
               from zeus_routing x where x.provider in ('deepseek', 'xiaomi_mimo') loop
      if v.ordning = v.forst then msg := coalesce(msg || '; ', '') || v.provider || ' är först i ' || v.klass; end if;
      if v.ovriga is not null and v.ordning < v.ovriga then msg := coalesce(msg || '; ', '') || v.provider || ' står före en annan leverantör i ' || v.klass; end if;
    end loop;
    test := 'routningen oförändrad: deepseek och xiaomi_mimo sist i sina klasser, aldrig först';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 52, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. En kunduppdrag i projekt (ett vanligt projekt, inte Zeus egen cell; uppdraget är kund) med nycklar i projekt:
    --    DeepSeek och MiMo är anropbara och valbara, Zeus modellval och ägarens val godtar dem, och den effektiva
    --    byggaren (som dispatch och starten använder) blir den valda.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 241', gen_random_uuid(), 'u241', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
      perform zeus_testhjalp_modellbevis_279('projekt');
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Kunddata självtest 241', jsonb_build_object(
      'problem', 'Kunder väntar länge på svar.', 'malgrupp', 'Små företag',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/241')),
      'konkurrenter', 'Zendesk', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 241: en del med kunddata.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if zeus_ar_egen_cell(p) then msg := 'provets projekt räknas som Zeus egen cell'; end if;
    -- Uppdraget skapas som i byggets väg och är kund (datakategorin styr inte valet).
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'kund' then
      msg := coalesce(msg || '; ', '') || 'kunduppdraget är inte kund';
    end if;
    if not (zeus_modell_anropbar('deepseek', 'deepseek-flash') and zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara med nyckel i projekt';
    end if;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')
            and zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') and zeus_modell_valbar_cell(o, 'granska', 'xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara och valbara för kundens order';
    end if;
    -- Zeus modellval: DeepSeek bygger, MiMo granskar.
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: DeepSeek bygger och MiMo granskar ett kunduppdrag.');
      select * into v from zeus_byggorder where id = o;
      if v.bygg_leverantor is distinct from 'deepseek' or v.granskare_leverantor is distinct from 'xiaomi_mimo' then
        msg := coalesce(msg || '; ', '') || 'modellvalet gav ' || coalesce(v.bygg_leverantor, 'ingen') || ' och ' || coalesce(v.granskare_leverantor, 'ingen');
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'modellvalet: ' || sqlerrm;
    end;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Ägarens val: MiMo som byggare för samma kunduppdrag.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'xiaomi_mimo', 'modell', 'mimo-v2.6-pro'),
                                 'Självtest 241: ägaren väljer MiMo för ett kunduppdrag.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'xiaomi_mimo' then
      msg := coalesce(msg || '; ', '') || 'ägarens val gav ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    test := 'ett kunduppdrag i projekt (inte cellen) med nycklar: DeepSeek och MiMo anropbara och valbara; modellvalet, ägarens val och den effektiva byggaren godtar dem';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Utan nyckel i projekt gäller samma prov som för alla leverantörer: inte anropbara, och modellvalet nekar.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('deepseek', 'xiaomi_mimo');
    perform set_config('zeus.secret_fn', '', true);
      perform zeus_testhjalp_modellbevis_279('projekt');
    if zeus_modell_anropbar('deepseek', 'deepseek-flash') or zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') then
      msg := 'anropbar utan nyckel';
    end if;
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: utan nyckel.');
      msg := coalesce(msg || '; ', '') || 'modellvalet godtog DeepSeek utan nyckel';
    exception when others then
      if sqlerrm not like 'zeus_spärr: byggaren deepseek/deepseek-flash%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'utan nyckel i projekt: inte anropbara och modellvalet nekar, som för övriga leverantörer';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tobias 2026-11-06: "alla modeller kan hantera polymorphic". Arbetsytan projekt har varje leverantör som
    --    växeln kan anropa eller som är tillåten i en annan arbetsyta, även Mistral; las-stor är oförändrad (prov 4).
    msg := null;
    for v in select p.id from zeus_providers p
              where (p.id = any(zeus_vaxel_implementerade())
                     or exists (select 1 from zeus_workspaces o where o.slug <> 'projekt' and p.id = any(o.tillatna_leverantorer)))
                and not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p.id = any(w.tillatna_leverantorer))
              order by p.id loop
      msg := coalesce(msg || ', ', 'saknas i projekt: ') || v.id;
    end loop;
    foreach k in array array['mistral', 'anthropic', 'gemini_vertex_eu', 'moonshot', 'deepseek', 'xiaomi_mimo'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and k = any(w.tillatna_leverantorer)) then
        msg := coalesce(msg || '; ', '') || k || ' inte tillåten i projekt';
      end if;
    end loop;
    if exists (select 1 from zeus_workspaces w where w.slug = 'projekt'
                and cardinality(w.tillatna_leverantorer) <> (select count(distinct lev) from unnest(w.tillatna_leverantorer) lev)) then
      msg := coalesce(msg || '; ', '') || 'en leverantör står två gånger i projekt';
    end if;
    test := 'arbetsytan projekt (Polymorphic): alla leverantörer som växeln kan anropa eller som är tillåtna någon annanstans, även Mistral';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$;


do $retry_fixture$
declare d text;
begin
  d:=pg_get_functiondef('zeus_selftest_modellval_uppgift()'::regprocedure);
  d:=replace(d,'not in (v, v2, bl || ''/'' || bm)','not in (v, coalesce(v2,''''), bl || ''/'' || bm)');
  if position('199 fixture has no independent third model' in d)=0 then
  d:=replace(d,'    -- 3b. Ett modellfel därefter: Zeus byter igen, till en modell som inte prövats.',
    E'    -- A budget-exhausted selection correctly leaves no assigned builder.
'
    ||E'    -- Establish an independent, explicit fixture attempt before testing
'
    ||E'    -- a later non-budget failure; do not simulate a paid attempt with NULL model.
'
    ||E'    if v2 is null then
'
    ||E'      select k->>''leverantor'',k->>''modell'' into gl,gm from jsonb_array_elements(zeus_modell_forslag(''koda-stor'')->''kandidater'') k
'
    ||E'        where not exists(select 1 from zeus_byggorder_modellfel mf where mf.order_id=o and mf.leverantor=k->>''leverantor'' and mf.modell=k->>''modell'') limit 1;
'
    ||E'      if gm is null then raise exception ''199 fixture has no independent third model'';end if;
'
    ||E'      perform zeus_byggorder_valj_modell(o,''koda-stor'',gl,gm,null,null,''Selftest279: explicit independent third fixture attempt.'');
'
    ||E'      v2:=gl||''/''||gm;
'
    ||E'    end if;
'
    ||'    -- 3b. Ett modellfel därefter: Zeus byter igen, till en modell som inte prövats.');
  end if;
  execute d;
end $retry_fixture$;

create or replace function zeus_modellanslutning_opgate_intern_279(p_workspace uuid,p_task uuid default null,p_idempotency_key text default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare allowed boolean;k text:=nullif(btrim(p_idempotency_key),'');
begin
  if p_workspace is null or p_task is not null and not exists(select 1 from agent_tasks where id=p_task and workspace_id=p_workspace) then
    return jsonb_build_object('allowed',false);end if;
  select not exists(select 1 from zeus_vaxel_log pending where pending.workspace_id=p_workspace
    and (pending.status in ('reserverad','osaker') or pending.status in ('klar','fel') and pending.kostnad_sek is null)
    and (p_task is null and k is null or p_task is not null and pending.task_id=p_task or k is not null and pending.idempotency_key=k)) into allowed;
  return jsonb_build_object('allowed',allowed);
end $$;
revoke all on function zeus_modellanslutning_opgate_intern_279(uuid,uuid,text) from public,anon,authenticated,service_role;


-- Existing dispatch selector repeats exact role/availability proof BEFORE
-- allocating a slot; every original dependency/resource/budget predicate stays.
CREATE OR REPLACE FUNCTION public.zeus_moln_nasta_bygge()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and not i.importerad  -- 237: ett importerat repo byggs först med 240
         and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        -- 240: ett importerat repo byggs när importen är verifierad, ägaren har svarat Proceed och delen spårar till gapet
        or (i.importerad and not i.sjalv and zeus_import_bygg_hinder(o.id) is null)
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  -- 226: den effektiva byggaren (zeus_byggorder_byggare, en gång per order): ägarens val när det finns, annars
  -- orderns modellval, eller null när valet inte går att använda.
  left join lateral zeus_byggorder_byggare(o.id) as hb(b) on true
  cross join lateral (select hb.b ->> 'leverantor' as leverantor, hb.b ->> 'modell' as modell) eb
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- 237: en order byggs när baslinjen är godkänd eller när den hör till planen som var godkänd vid inskrivningen.
    and (zeus_projekt_baslinje_godkand(o.project_id) or o.plan_id = zeus_projekt_fore_plan(o.project_id))
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    -- 226: en byggare och en granskare som går att använda, ägarens val eller orderns (samma krav som starten)
    and hb.b is not null
    and zeus_modell_valbar(coalesce(hb.b->>'klass',o.klass),eb.leverantor,eb.modell)
    -- 227: en order som väntar på en ledig leverantör startas inte (ingen körning, ingen förbedömning)
    and not zeus_byggorder_vantar(o.id)
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
      -- 226: syskonets ägarval, en gång per syskon
      left join lateral (select g ->> 'leverantor' as leverantor
                           from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
       where a.project_id = o.project_id and a.id <> o.id
         -- 226: 211:s leverantörsspärr med orderns effektiva byggare. Ett syskon som bygger, granskas eller körs
         -- spärrar med den leverantör som faktiskt kör (bygg_leverantor) och med sitt ägarval för nästa försök;
         -- ägarvalet frigör aldrig ett syskon som kör.
         and (a.bygg_leverantor = eb.leverantor or ga.leverantor = eb.leverantor)
         and (a.status in ('byggs', 'granskas') or k.id is not null))
    -- 224: en order startar inte medan en annan order i projektet byggs, granskas eller har en aktiv körning och
    -- sökvägarna krockar, eller någon av de två är större än bygge.order_max_sek (212: en stor order kör ensam).
    -- Det fångar en vilande order som ägaren kör igen efter att ett syskon har startat.
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and (a.status in ('byggs', 'granskas') or k.id is not null)
         and (zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)
              or greatest(a.budget_sek, o.budget_sek) > coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100)))
    -- 224: 212:s gränser för samtidiga byggkörningar per projekt och globalt prövas redan i urvalet. En vilande
    -- order räknas inte som öppen i zeus_byggorder_nasta, så projektet kan ha fler öppna ordrar än gränsen; utan
    -- villkoret skulle insert-triggern zeus_moln_z_parallel_guard kasta och stoppa hela svepet (zeus_parallelbygge_fyll).
    and (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
          where k.status in ('begard', 'startad') and b.project_id = o.project_id)
        < coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2)
    and (select count(*) from zeus_moln_korningar k where k.status in ('begard', 'startad') and k.byggorder_id is not null)
        < coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
    and case when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
             else t.status = 'pending' and not coalesce(t.i_felko, false)
              and zeus_byggplan_kvar(o.project_id) >= 0  -- 224: ett omförsök startar inte när cellens budget är överbokad
              and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
              and not exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                               and not zeus_moln_omforsokbar(k.orsak)
                               and k.orsak is distinct from 'vantar_leverantor'  -- 227: förbedömningen väntade
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  order by o.created_at limit 1
$function$;



-- Existing hourly model re-selection is also the wake path after authoritative
-- reconciliation. No new queue, trigger, paidprobe or automatic attempt reset.
create or replace function zeus_byggorder_omval()
returns int language plpgsql security definer set search_path=public as $$
declare o zeus_byggorder;candidate_id uuid;t agent_tasks;n int:=0;r jsonb;wake boolean;
  total_cost numeric;receipt_count int;prior_flag text;
begin
  if not coalesce((zeus_installning('bygge.modellval_auto')#>>'{}')::boolean,false)
    or coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then return 0;end if;
  for candidate_id in select x.id from zeus_byggorder x where x.status='planerad'
    and (x.bygg_modell is null or not zeus_modell_valbar(x.klass,x.bygg_leverantor,x.bygg_modell))
    order by x.uppdaterad_at,x.created_at,x.id limit 20
  loop
    begin
      perform zeus_byggorder_budget_las(candidate_id);
      select * into o from zeus_byggorder where id=candidate_id and status='planerad' for update;
      if o.id is null then continue;end if;
      t:=null;
      if o.task_id is not null then select * into t from agent_tasks where id=o.task_id for update;end if;
      wake:=t.id is not null and t.status='pending' and t.nasta_forsok_at='infinity'::timestamptz
        and exists(select 1 from zeus_byggorder_forbedomning f where f.order_id=o.id and f.task_id=t.id
          and f.val->>'reason'='no_verified_capable_model' and (f.val->>'reconcile_required')::boolean
          and f.id=(select max(z.id) from zeus_byggorder_forbedomning z where z.order_id=o.id and z.task_id=t.id));
      if wake then
        if t.kostnadsvag is distinct from 'vaxel'
          or t.claimed_by is not null or t.claimed_at is not null or t.started_at is not null
          or exists(select 1 from zeus_moln_korningar km where km.task_id=t.id and km.status in ('begard','startad'))
          or not coalesce((zeus_modellanslutning_opgate_intern_279(t.workspace_id,t.id)->>'allowed')::boolean,false) then
          continue;end if;
        select count(*),sum(l.kostnad_sek) into receipt_count,total_cost from zeus_vaxel_log l
          where l.task_id=t.id and l.status in ('klar','fel');
        if receipt_count=0 or total_cost is null or total_cost<0
          or total_cost::text in ('NaN','Infinity','-Infinity')
          or exists(select 1 from zeus_vaxel_log l where l.task_id=t.id and l.status in ('klar','fel')
            and (l.kostnad_sek is null or l.kostnad_sek<0 or l.kostnad_sek::text in ('NaN','Infinity','-Infinity'))) then continue;end if;
      end if;
      r:=zeus_byggorder_valj_auto(o.id);
      if r is not null then
        n:=n+1;
        if wake then
          prior_flag:=coalesce(current_setting('zeus.uppdrag_fn',true),'');perform set_config('zeus.uppdrag_fn','1',true);
          update agent_tasks set nasta_forsok_at=now()+zeus_byggorder_vantetid(
              coalesce((zeus_byggorder_vantan(o.id)->>'antal')::int,1)),
            cost_sek=total_cost,tidigare_kostnad_sek=total_cost
            where id=t.id and status='pending' and nasta_forsok_at='infinity'::timestamptz
              and claimed_by is null and claimed_at is null and started_at is null;
          if not found then raise exception 'zeus_spärr: avstämningsväntans task ändrades';end if;
          perform set_config('zeus.uppdrag_fn',prior_flag,true);
          insert into agent_events(task_id,event_type,data) values(t.id,'modell_checkpoint_avstamd',
            jsonb_build_object('order_id',o.id,'receipt_count',receipt_count,'cost_sek',total_cost,
              'checkpoint_resumed',false,'next_step','resume_existing_scope_bound_checkpoint'));
        end if;
      end if;
    exception when others then
      perform set_config('zeus.modellval_auto','',true);
      insert into agent_events(event_type,data) values('byggorder_modellval_saknas',
        jsonb_build_object('order',candidate_id,'orsak',left(sqlerrm,300)));
      prior_flag:=coalesce(current_setting('zeus.byggorder_fn',true),'');perform set_config('zeus.byggorder_fn','1',true);
      update zeus_byggorder set uppdaterad_at=clock_timestamp() where id=candidate_id and status='planerad';
      perform set_config('zeus.byggorder_fn',prior_flag,true);
    end;
  end loop;
  return n;
end $$;
revoke all on function zeus_byggorder_omval() from public,anon,authenticated,service_role;

--227 fixture supplies new roleproof after adding test routes and expects
--objective cost rather than retired exploration. All resource/budget/lease
--and scheduler-time assertions are retained.
CREATE OR REPLACE FUNCTION public.zeus_selftest_trappan_227()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; p2 uuid; o1 uuid; o2 uuid; o3 uuid; ox uuid; tk1 uuid; tk2 uuid; tk3 uuid;
  msg text; i int; fel text; n int; n_k int; n_s int; n_f int; g_a int; a_a int;
  x record;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  fla text := 'gemini-3.5-flash-lite';
  res text[] := array[]::text[];
  w text[] := array[]::text[];
  o4 uuid; f_id bigint; av_fel text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 227: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 4, 'titel', 'Vy D', 'mal', 'Vy D i appen.', 'klart_nar', jsonb_build_array('d'),
                       'sokvagar', jsonb_build_array('web/d.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
  idedata jsonb := jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/227')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet');
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    -- Fixed comparison universe, confined to this test's rollback block.
    -- Existing live credentials must not add unrelated cheaper candidates.
    update zeus_workspaces set tillatna_leverantorer =
      array['anthropic','moonshot','gemini_vertex_eu'] where slug = 'projekt';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    update zeus_installningar set varde = '4' where nyckel = 'bygge.vanta_max_timmar';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    -- Två projekt: p med tre delar och p2 med en del.
    for i in 1..2 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_skapa('Trappan självtest 227 ' || i, idedata, null);
      ide := (r ->> 'ide_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                            1000, 0, 0, array[]::text[], null, 0);
      if i = 1 then p := (r ->> 'project_id')::uuid; else p2 := (r ->> 'project_id')::uuid; end if;
      perform set_config('request.jwt.claims', '', true);
      r := zeus_byggplan_foresla((r ->> 'project_id')::uuid, case when i = 1 then delar else jsonb_build_array(delar -> 0) end,
                                 'Selftest 227: plan ' || i || '.');
      perform set_config('request.jwt.claims', owner_claims, true);
      if i = 1 then
        o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      else
        ox := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      end if;
      perform set_config('request.jwt.claims', '', true);
    end loop;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id in (p, p2);
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null or ox is null then
      raise exception 'provet fick inte fyra ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100, bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);

    -- Sonnet har tre avslutade byggförsök fler än kimi, så kimi är minst prövad när utforskningen är på (i en tom
    -- databas: sonnet tre, kimi inga). Räkningen i förbedömningen är global per modell, så provet läser befintliga
    -- byggförsök och fyller bara på där premisserna annars inte håller: sonnet och opus har andel godkända minst
    -- 0,75 (eller okänd), så att sonnet är billigast på nivå 2 och opus på nivå 3.
    for x in select * from (values ('anthropic', son), ('anthropic', 'claude-opus-5-5')) z(prov, modell) loop
      select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
        into g_a, a_a from zeus_forsok where provider = x.prov and model = x.modell and uppgiftstyp = 'bygg';
      if a_a >= 3 and g_a < 0.75 * a_a then
        insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
        select p, 'bygg', case when x.modell = son then 2 else 3 end, x.prov, x.modell, 'godkand' from generate_series(1, 3 * a_a - 4 * g_a);
      end if;
    end loop;
    select count(*) filter (where provider = 'moonshot' and model = kim), count(*) filter (where provider = 'anthropic' and model = son)
      into n_k, n_s from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, greatest(n_k + 3 - n_s, 0));

    -- 1. Inga syskon som kör: samma val som i 226 (nivå 2: sonnet; lägsta nivå 3: opus), ingen upptagen leverantör.
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    perform zeus_testhjalp_modellbevis_279('projekt');
    r := zeus_byggorder_forbedomning_spara(tk1, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'niva')::int is distinct from 2
                        then 'nivå 2 gav inte sonnet: ' || v::text
                        when r ->> 'modell' is distinct from 'claude-opus-5-5' or (r ->> 'niva')::int is distinct from 3
                        then 'lägsta nivå 3 gav inte opus: ' || r::text
                        when v ? 'upptagna' or v ? 'upptagen_billigast' or r ? 'upptagna'
                        then 'upptagna leverantörer loggades utan syskon: ' || v::text else 'ok' end);

    -- 2. Del 3 bygger med anthropic: trappan väljer den billigaste lediga på samma nivå (kimi), inte en högre nivå.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'niva')::int is distinct from 2
                        then 'trappan valde inte kimi på nivå 2: ' || v::text
                        when v ->> 'upptagen_billigast' is distinct from 'anthropic/' || son
                          or (v ->> 'egen_modell') is distinct from 'false' or v -> 'upptagna' is distinct from '["anthropic"]'::jsonb
                        then 'valet loggade inte den upptagna leverantören: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Upptagen leverantör (227)%'
                        then 'valmotiveringen nämner inte den upptagna leverantören'
                        when (v ->> 'utforskning') is distinct from 'false' then 'trappans byte loggades som utforskning' else 'ok' end);

    -- 3. Del 2 bygger med moonshot också: ingen ledig modell på nivå 2. Ordern går inte till nivå 3 och stoppas inte;
    -- den väntar. Uppdraget är pending med nasta_forsok_at, ordern planerad, och orsaken loggas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') is distinct from 'true'
                        then 'ordern väntade inte: ' || v::text
                        when (select status from agent_tasks where id = tk1) is distinct from 'pending'
                          or coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                             not between now() + interval '1 minute' and now() + interval '3 minutes'
                          or (select claimed_by from agent_tasks where id = tk1) is not null
                        then 'uppdraget lämnades inte tillbaka som väntande'
                        when (select status from zeus_byggorder where id = o1) is distinct from 'planerad'
                          or coalesce((select utfall from zeus_byggorder where id = o1), '') not like 'Väntar på en ledig leverantör (227)%'
                        then 'ordern är inte planerad med orsaken'
                        when not exists (select 1 from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_vantar'
                                          and data -> 'upptagna' ? 'moonshot' and data -> 'upptagna' ? 'anthropic')
                        then 'händelsen byggorder_forbedomning_vantar saknas'
                        when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                          or coalesce(v ->> 'orsak', '') like '%Ingen modell%'
                        then 'ordern stoppades i stället för att vänta'
                        when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true'
                          or (select f.steg from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1) is distinct from 2
                        then 'förbedömningens rad saknar väntan eller lämnade nivå 2' else 'ok' end);

    -- Med väntan av (bygge.vanta_pa) byggs ordern som i 226 med trappans val, och urvalet väntar inte.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    begin
      perform zeus_testhjalp_modellbevis_279('projekt');
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      av_fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                       or (v ->> 'vanta_av') is distinct from 'true'
                     then 'väntan av gav inte trappans val: ' || v::text
                     when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                          is not distinct from 'true' then 'väntan av gav en väntan' end;
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_delrollback' then av_fel := coalesce(av_fel, 'undantag: ' || sqlerrm); end if;
    end;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    -- Väntetiden växer: 2, 4, 8 … minuter, högst 60. Den andra väntan ger 4 minuter.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'den andra förbedömningen väntade inte: ' || v::text
                    when (select f.val ->> 'vanta_nr' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                         is distinct from '2' then 'väntans nummer är inte 2'
                    when coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                         not between now() + interval '3 minutes' and now() + interval '5 minutes'
                    then 'den andra väntetiden är inte 4 minuter'
                    when zeus_byggorder_vantetid(1) <> interval '2 minutes' or zeus_byggorder_vantetid(3) <> interval '8 minutes'
                      or zeus_byggorder_vantetid(6) <> interval '60 minutes' or zeus_byggorder_vantetid(20) <> interval '60 minutes'
                    then 'väntetiden växer inte som 2, 4, 8 … högst 60 minuter' else 'ok' end);
    -- Taket, antal: med bygge.vanta_max_antal 2 byggs ordern vid den tredje förbedömningen som i 226, med trappans
    -- billigaste val fast dess leverantör är upptagen.
    update zeus_installningar set varde = '2' where nyckel = 'bygge.vanta_max_antal';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                      or (v ->> 'vantetak') is distinct from 'true'
                    then 'taket för antal väntor gav inte trappans val: ' || v::text
                    when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%taket för väntan är nått%'
                    then 'valmotiveringen nämner inte taket' else 'ok' end);
    -- Taket, tid: den första väntan i följden ligger 5 timmar bakåt (bygge.vanta_max_timmar 4): ordern byggs.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: en ny följd började inte med en väntan: ' || v::text end;
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '5 hours'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o1);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when not coalesce((v ->> 'bygg')::boolean, false) or (v ->> 'vantetak') is distinct from 'true'
                                 then 'taket för väntetid gav inte trappans val: ' || v::text else 'ok' end);
    -- Budget och tak (P2): den lediga modellen (kimi) ryms inte i orderns budget eller i sitt månadstak. Ordern väntar
    -- i stället för att fråga ägaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över budget gav inte väntan: ' || v::text end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över månadstaket gav inte väntan: ' || v::text end);
    delete from zeus_modell_budget;
    fel := coalesce(fel, case when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                              then 'ordern stoppades med en fråga i stället för att vänta' end);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when v ->> 'modell' is distinct from kim then 'kontroll: kimi valdes inte inom budget: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4. Orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån (flash-lite på nivå 3,
    -- routad för koda-liten). På nivå 1 behålls det inte, och ordern väntar.
    update zeus_modell_formaga set niva = 3 where provider = 'gemini_vertex_eu' and model = fla;
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'gemini_vertex_eu', fla);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from fla
                  or (v ->> 'egen_modell') is distinct from 'true'
                then 'orderns eget lediga val behölls inte: ' || v::text end;
    -- Orderns eget val ryms inte i budgeten (0,40 kr): ordern väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.4, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'orderns eget val över budget gav inte väntan: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- En utforskning på det egna valets nivå (3) byter bort det egna valet: egen_modell blir false. Kimi ligger på
    -- nivå 3 och är minst prövad: flash-lite får tre försök, och fler om det behövs för att ha fler än kimi
    -- (befintliga försök räknas, se ovan). Anthropic är upptagen, moonshot är ledig.
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    select count(*) filter (where provider = 'gemini_vertex_eu' and model = fla) into n_f from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 3, 'gemini_vertex_eu', fla, 'godkand' from generate_series(1, greatest(3, n_k - n_f + 1));
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    w := w || (case when v ->> 'modell' is distinct from fla or (v ->> 'utforskning') is distinct from 'false'
                      or (v ->> 'egen_modell') is distinct from 'true'
                    then 'procent åsidosatte det billigare verifierade egna valet: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_modell_formaga set niva = 1 where provider = 'gemini_vertex_eu' and model = fla;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true'
                              then 'orderns eget val under nivån behölls: ' || v::text end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'gemini_vertex_eu' and model = fla;
    res := res || coalesce(fel, 'ok');
    -- Ägarens val styr som förut, även när leverantören har ett syskon som kör (urvalet har redan prövat det).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 227: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or v ? 'upptagen_billigast' or (v ->> 'vanta') = 'true'
                        then 'ägarens val följdes inte: ' || v::text else 'ok' end);

    -- 5–7 med del 1 utan ägarval: del 4, som inte är ett syskon, och ordern själv. Del 1 (ny order i p) är ox:s motsvarighet.
    -- Från och med här förbedöms del 2 (o2), som inte har något ägarval.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o1, o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'pending', nasta_forsok_at = null where id in (tk1, tk2, tk3) and status <> 'pending';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    -- Kontroll: inget syskon kör, del 2 utforskar kimi.
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                then 'kontroll: del 2 utforskade inte kimi: ' || v::text end;
    -- 5. Ett syskon med en aktiv körning men status planerad (del 3, moonshot): moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk3, (select forsok from agent_tasks where id = tk3), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || coalesce(fel, case when v ->> 'leverantor' = 'moonshot' or (v ->> 'utforskning') is distinct from 'false'
                                     then 'ett syskon med en aktiv körning räknades inte: ' || v::text else 'ok' end);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where byggorder_id = o3 and status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    -- 6. En order i ett annat projekt som bygger med moonshot är inget syskon: del 2 utforskar kimi.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false' or v ? 'upptagna'
                        then 'en order i ett annat projekt räknades som syskon: ' || v::text else 'ok' end);
    -- 7. Ordern själv (del 2 bygger med moonshot) är inget syskon: kimi utforskas, och trappan väljer sonnet fast
    -- del 2:s egen bygg_leverantor är anthropic.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'ordern räknades som sitt eget syskon i utforskningen: ' || v::text
                        when r ->> 'modell' is distinct from son or r ? 'upptagen_billigast'
                        then 'ordern räknades som sitt eget syskon i trappan: ' || r::text else 'ok' end);

    -- Inget dödläge mellan två ordrar: del 2 (anthropic) och del 3 (moonshot) byggs samtidigt och förbedöms efter
    -- varandra. Båda bygger, med olika leverantörer, och ingen väntar på den andra.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    perform zeus_testhjalp_modellbevis_279('projekt');
    r := zeus_byggorder_forbedomning_spara(tk3, bed);
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or not coalesce((r ->> 'bygg')::boolean, false)
                    then 'en av två samtidiga ordrar väntade: ' || v::text || ' / ' || r::text
                    when v ->> 'leverantor' = r ->> 'leverantor' then 'två samtidiga ordrar fick samma leverantör'
                    else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 8. Låset: förbedömningen håller ett transaktionslås på projektet.
    res := res || (case when exists (select 1 from pg_locks l
                                      where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                        and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                        and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                        then 'ok' else 'förbedömningen tog inget lås på projektet' end);

    -- 9. Urvalet startar ett uppdrag igen efter en körning som väntade, men inte efter ett annat avbrott.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = fla where id = o2;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o1, o3);
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'vantar_leverantor'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startades inte igen efter en väntan' end;
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'runtime_fel'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    res := res || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                     then 'kontroll: del 2 startades igen efter ett fel'
                                     when zeus_moln_omforsokbar('vantar_leverantor')
                                     then 'väntan räknas som en utebliven start' else 'ok' end);

    -- Urvalet avgör väntan innan någon körning startas. Del 2 väntar (del 1 bygger med anthropic, del 3 med moonshot,
    -- del 2:s eget val är på nivå 1). Urvalet hoppar över del 2 så länge ingen leverantör på nivån är ledig och
    -- väntetiden inte har gått, och en väntande order tar ingen av projektets platser.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set forsok = forsok + 1 where id = tk2;  -- provets tidigare körningar gäller ett tidigare försök
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk2;
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: del 2 väntade inte: ' || v::text
                when not zeus_byggorder_vantar(o2) then 'zeus_byggorder_vantar säger att del 2 inte väntar'
                when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end;
    -- Uppdragets egen nasta_forsok_at läggs bakåt, så att bara urvalets väntan (zeus_byggorder_vantar) prövas nedan.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set nasta_forsok_at = now() - interval '1 minute' where id = tk2;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end);
    -- En väntande order tar ingen plats: del 4 skapas fast tre delar är öppna (gränsen är tre).
    o4 := zeus_byggorder_nasta(p);
    w := w || (case when o4 is null or (select del_nr from zeus_byggorder where id = o4) <> 4
                    then 'del 4 skapades inte bredvid en väntande order' else 'ok' end);
    -- Moonshot blir ledig, men väntetiden (2 min) har inte gått: del 2 startas inte än.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o3, o4);
    update zeus_byggorder set klass='koda-stor',bygg_leverantor='moonshot',bygg_modell=kim where id=o2;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startades före väntetiden' end);
    -- Taket i urvalet: med bygge.vanta_max_antal 1 väntar del 2 inte längre, och urvalet startar den direkt.
    update zeus_installningar set varde = '1' where nyckel = 'bygge.vanta_max_antal';
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2 then 'urvalet startade inte del 2 när taket var nått' end);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    -- Väntetiden har gått (väntan för 10 minuter sedan): del 2 startas.
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '10 minutes'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o2);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                              then 'del 2 startades inte när moonshot blev ledig och väntetiden hade gått' end);
    -- Den lediga modellen ryms inte i del 2:s budget (3 kr): del 2 väntar kvar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                              then 'del 2 startades fast den lediga modellen inte ryms i budgeten' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Och omvänt: väntetiden har gått men ingen leverantör på nivån är ledig: del 2 startas inte.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    w := w || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'del 2 startades fast ingen leverantör på nivån är ledig' else 'ok' end);
    -- Ägarens modellval gäller före väntan (210), och med väntan av väntar urvalet inte. Prövas i en återrullad
    -- deltransaktion, så att ägarvalet inte påverkar proven efter.
    fel := case when not zeus_byggorder_vantar(o2) then 'kontroll: del 2 väntar inte' end;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                   'Selftest 227: ägaren vill ha sonnet för del 2.');
      perform set_config('request.jwt.claims', '', true);
      fel := coalesce(fel, case when zeus_byggorder_vantar(o2) then 'del 2 väntar fast ägaren har valt modell' end);
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_delrollback' then fel := coalesce(fel, 'undantag: ' || sqlerrm); end if;
    end;
    w := w || coalesce(fel, 'ok');
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    av_fel := coalesce(av_fel, case when zeus_byggorder_vantar(o2) then 'urvalet väntar fast väntan är av' end);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';

    -- 10. Utan syskon och utan anropbar modell på nivån stoppar Zeus som förut med "Ingen modell".
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-fable-5-1');
    perform zeus_testhjalp_modellbevis_279('projekt');
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') is distinct from 'true'
                          or coalesce(v ->> 'orsak', '') not like 'Teknisk väntan:%'
                          or not (v ? 'checkpoint')
                        then 'stoppet Ingen modell ändrades: ' || v::text else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'utan syskon som kör: samma nivå och val som i 226'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'upptagen leverantör: trappan väljer den billigaste lediga på samma nivå och loggar det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'ingen ledig modell på nivån: ordern väntar (pending, planerad, orsak), stoppas inte och går inte till en högre nivå'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån, annars väntar ordern'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'ägarens val styr som förut'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'ett syskon med en aktiv körning men status planerad räknas som upptaget (226:202)'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'en order i ett annat projekt är inget syskon'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'ordern själv är inget syskon, varken i utforskningen eller i trappan'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'urvalet startar uppdraget igen efter en väntan men inte efter ett annat avbrott'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := '279: utan verifierad kapabel modell väntar tekniskt med checkpoint, utan affärsfråga'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'väntetiden växer (2, 4, 8 … högst 60 min) och väntans nummer sparas'; ok := w[1] = 'ok'; detalj := w[1]; return next;
  test := 'taket: efter bygge.vanta_max_antal väntor byggs ordern med trappans val (som i 226)'; ok := w[2] = 'ok'; detalj := w[2]; return next;
  test := 'taket: efter bygge.vanta_max_timmar sedan första väntan byggs ordern med trappans val'; ok := w[3] = 'ok'; detalj := w[3]; return next;
  test := 'budget: en ledig modell över budget eller månadstak ger väntan, ingen fråga'; ok := w[4] = 'ok'; detalj := w[4]; return next;
  test := 'budget: orderns eget val över budget ger väntan'; ok := w[5] = 'ok'; detalj := w[5]; return next;
  test := '279: gammal utforskningsprocent får inte byta bort ett billigare verifierat eget val'; ok := w[6] = 'ok'; detalj := w[6]; return next;
  test := 'inget dödläge: två samtidiga ordrar bygger med olika leverantörer'; ok := w[7] = 'ok'; detalj := w[7]; return next;
  test := 'platser: en väntande order tar ingen av projektets platser'; ok := w[8] = 'ok'; detalj := w[8]; return next;
  test := 'urvalet avgör väntan: ingen körning under väntan, start först när en leverantör är ledig och väntetiden gått'; ok := w[9] = 'ok'; detalj := w[9]; return next;
  test := 'ägarens modellval gäller före väntan i urvalet (210)'; ok := w[10] = 'ok'; detalj := w[10]; return next;
  test := 'bygge.vanta_pa av: trappans val som i 226 och ingen väntan i urvalet'; ok := av_fel is null; detalj := av_fel; return next;
  test := 'rättigheter: förbedömningen bara för service_role, självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_nasta_bygge()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_upptagna(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_trappan_227()', 'execute');
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $function$;


revoke all on function zeus_selftest_trappan_227() from public,anon,authenticated,service_role;

-- Bounded routing reads must not repeatedly scan unrelated model history.
create index if not exists zeus_vaxel_rollbevis_279 on zeus_vaxel_log
  (workspace_id,klass,provider,model,created_at desc,id desc) where status in ('klar','fel');
create index if not exists zeus_vaxel_aktiv_modell_279 on zeus_vaxel_log
  (provider,model) where status='reserverad';

-- Atomic credential read at the verified metadata epoch. Old read auth and
-- audit stay authoritative; no value is logged or returned to a browser.
create or replace function zeus_edge_read_secret_bunden(p_workspace text,p_kind text,p_secret uuid,p_set_at timestamptz)
returns text language plpgsql security definer set search_path=public as $$
declare key_now zeus_secrets;workspace uuid;key_value text;
begin
  if zeus_request_role()<>'service_role' then
    raise exception 'zeus_spärr: bara växelns Edge Function läser nycklar';end if;
  if p_secret is null or p_set_at is null or p_workspace is null or p_kind is null then
    raise exception 'zeus_spärr: nyckelläsning kräver verifierad identitet och version';end if;
  -- Key creation is a phantom insert; a metadata row lock alone cannot prevent
  -- a newer activekey appearing. SHARE reads coexist and last only this RPC.
  -- NOWAIT avoids waiting/deadlock against the different historical writer
  -- lockorders (some updateVault before metadata, some lock the group first).
  lock table public.zeus_secrets in share mode nowait;
  select w.id into workspace from zeus_workspaces w where w.slug=p_workspace and w.status='aktiv';
  select * into key_now from zeus_secrets sk where sk.workspace_id=workspace and sk.kind=p_kind and sk.aktiv
    order by sk.nyckel_satt_den desc,sk.id limit 1 for share nowait;
  if key_now.id is null or key_now.id is distinct from p_secret or key_now.nyckel_satt_den is distinct from p_set_at
    or exists(select 1 from zeus_secrets duplicate where duplicate.workspace_id=workspace and duplicate.kind=p_kind
      and duplicate.aktiv and duplicate.id<>key_now.id and duplicate.nyckel_satt_den=key_now.nyckel_satt_den) then
    raise exception 'zeus_spärr: nyckelversionen ändrades eller är tvetydig';end if;
  -- Supported key writers change Vault and metadata in one transaction.
  -- The metadata SHARE lock prevents that transaction committing a new value
  -- or epoch while this reader runs; MVCC reads the previous committed value.
  -- Direct Vault row locks require UPDATE rights unavailable on managed Vault.
  key_value:=zeus_edge_read_secret(p_workspace,p_kind);
  if key_value is null then raise exception 'zeus_spärr: verifierad nyckel saknas i Vault';end if;
  return key_value;
end $$;
revoke all on function zeus_edge_read_secret_bunden(text,text,uuid,timestamptz) from public,anon,authenticated;
grant execute on function zeus_edge_read_secret_bunden(text,text,uuid,timestamptz) to service_role;
