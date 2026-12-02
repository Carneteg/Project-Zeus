-- Fas B. En annan session håller A:s arbetsrad låst genom hela svepet och verifieringen.
begin;
set local statement_timeout = '8s';
select set_config('zeus.prov390_agare', :'agare', true) as satt \gset
do $b$
declare
  a constant uuid := '39000000-0000-4000-8000-000000000001';
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  x6 constant boolean := to_regclass('public.zeus_planrepo_383') is not null;
  vantat_lage constant text := case when x6 then 'klar' else 'vantar_slutbevis' end;
  adress constant text := 'https://zeus-prov-pl390-b.vercel.app';
  adress_a constant text := 'https://zeus-prov-pl390-a.vercel.app';
  bas_sha constant text := repeat('b2', 20);
  merge_sha constant text := repeat('c3', 20);
  order_head constant text := repeat('a1', 20);
  order_b uuid := (select id from zeus_byggorder where project_id = b);
  plan_b uuid := (select plan_id from zeus_byggorder where id = order_b);
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  krav zeus_projekt_produktkrav := zeus_projekt_krav_senaste(b);
  w_a uuid;
  w_b uuid;
  uppdrag uuid;
  granskning uuid;
  bindning bigint;
  kallbevis jsonb;
  nyckel text;
  svar jsonb;
  prov jsonb;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  if not zeus_projekt_mandat_tillater(b, 'publicera') or zeus_projekt_mandat_tillater(a, 'publicera')
     or has_function_privilege('authenticated', 'public.zeus_projektledare_steg_390(uuid)', 'execute')
     or has_function_privilege('anon', 'public.zeus_projektledare_steg_390(uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_projektledare_svep_390()', 'execute')
     or has_function_privilege('anon', 'public.zeus_projektledare_svep_390()', 'execute')
     or not has_function_privilege('service_role', 'public.zeus_projektledare_svep_390()', 'execute') then
    raise exception 'acceptansprov 3: publiceringsmandat eller arbets-RPC har fel räckvidd';
  end if;
  -- Projektbygget och dess mål kommer från den ordinarie provisioneringen.
  if not exists (select 1 from zeus_projektbyggen p
    join zeus_projekt_infra i on i.project_id = p.project_id
    join zeus_moln_deployment_mal m on m.projekt_id = p.project_id and m.scope_key = p.project_id::text
    where p.project_id = b and p.slug = 'prov-pl390-b' and p.url is null
      and p.vercel_projekt = 'prj_ProvPL390B' and i.vercel_project = p.vercel_projekt
      and m.project_id = p.vercel_projekt and m.repo_id = '9003902'
      and i.repo_id = m.repo_id and i.repo = 'zeus-projekt/prov-pl390-b' and i.status = 'klar') then
    raise exception 'acceptansprov 3: B saknar sitt ordinarie registrerade projektbygge';
  end if;
  -- Granskarens godkända PR och rapporterade kostnad är externa fixtures här.
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder o set status = 'godkand', pr_nummer = 390, head_sha = order_head,
    verifierad_sha = order_head, kostnad_sek = 7.25 where o.id = order_b;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_byggplan_markera_klar(plan_b);
  begin
    perform zeus_projekt_publicerad_moln(order_b, bas_sha, merge_sha, 'klar', adress_a);
    raise exception 'acceptansprov 3: A:s adress accepterades på B:s order';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: adressen ska vara projektets egen%' then raise; end if;
  end;
  svar := zeus_projekt_publicerad_moln(order_b, bas_sha, merge_sha, 'klar', adress);
  nyckel := svar->>'nyckel';
  svar := zeus_projekt_webblasarprov_moln(order_b, adress, true, 1, array['31,5 öre']);
  if svar->>'status' is distinct from 'ofullstandig' or not (svar->'saknas' ? 'besoksrad') then
    raise exception 'acceptansprov 3: B fick kvitto innan testbesöket: %', svar;
  end if;
  perform set_config('request.jwt.claims', '', true);
  svar := zeus_besok_registrera('prov-pl390-b', 'sidvisning',
    adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel, null,
    jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), null, '198.51.100.7', 'Chrome');
  if (svar->>'sparad')::boolean is not true then raise exception 'acceptansprov 3: B:s testbesök sparades inte'; end if;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  svar := zeus_projekt_leveranskvitto_prova(order_b);
  if svar->>'status' is distinct from 'klar' or (svar->>'project_id')::uuid is distinct from b
     or svar#>>'{varden,mergad_sha}' is distinct from merge_sha then
    raise exception 'acceptansprov 3: orderkvittot hör inte till B:s release: %', svar;
  end if;
  if zeus_projektledare_svep_390() <> 1 then
    raise exception 'acceptansprov 3: svepet ska hoppa över låsta A och ta B';
  end if;
  select to_jsonb(p) into strict svar from zeus_projektledare_arbete_390 p where p.project_id = b;
  if svar->>'lage' is distinct from 'vantar_slutbevis'
     or not exists (select 1 from zeus_arende where id = (svar->>'arende_id')::uuid
       and project_id = b and kalla = 'projektslut_verifiering')
     or exists (select 1 from zeus_projektbyggen where project_id = b and levererad_kravbindning is not null) then
    raise exception 'acceptansprov 3: B likställde orderkvittot med verifierad produkt: %', svar;
  end if;

  -- Modellens granskning och workerns claim är fixtures. 143:s bindning,
  -- kvittering och beslut om verifierad leverans anropas i ordinarie RPC.
  insert into agent_workers (name) values ('acceptansprov-3-a') returning id into w_a;
  insert into agent_workers (name) values ('acceptansprov-3-b') returning id into w_b;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, status, claimed_by, projekt_id, projekt_typ, source)
  values ('[TEXTLÄGE] [PROJEKT] Testa B:s beslutade krav på publicerad release.', ws, 'running', w_b, b, 'bygg', 'projekt')
  returning id into uppdrag;
  perform set_config('zeus.projekt_fn', '', true);
  select jsonb_agg(jsonb_build_object('kriterium', k, 'uppfyllt', true,
      'belagg', 'Godkänt resultat från den syntetiska B-artefakten.')) into prov
  from (select distinct value as k from jsonb_array_elements_text(krav.bestallda || krav.acceptans)) d;
  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, sammanfattning,
    granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion, kravhash)
  values (uppdrag, 'projekt', merge_sha, 'godkann', prov, '[]', 'Fryst granskarutfall för B i kastbar provdatabas.',
    'openai', 'prov', array['anthropic'], true, true, krav.version, krav.sha256)
  returning id into granskning;
  perform set_config('zeus.granskning_fn', '', true);

  begin
    perform zeus_projekt_frys_kravbindning(uppdrag, w_a, merge_sha, granskning);
    raise exception 'acceptansprov 3: A:s worker kunde använda B:s claim';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: frysningen kräver aktuell claim%' then raise; end if;
  end;
  bindning := (zeus_projekt_frys_kravbindning(uppdrag, w_b, merge_sha, granskning)->>'kravbindning_id')::bigint;
  begin
    perform zeus_projekt_kvitto(uppdrag, merge_sha, array['prov-pl390-a/index.html'], bindning);
    raise exception 'acceptansprov 3: B:s skrivkvitto kunde knytas till A:s projektmapp';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr:%ligger utanför projektets mapp%' then raise; end if;
  end;
  perform zeus_projekt_kvitto(uppdrag, merge_sha, array['prov-pl390-b/index.html'], bindning);
  svar := zeus_projekt_leverans_verifierad(uppdrag, w_b, bindning, merge_sha, adress);
  if (svar->>'levererad')::boolean is not true or (svar->>'projekt_id')::uuid is distinct from b then
    raise exception 'acceptansprov 3: 143 gav inget verifierat B-kvitto: %', svar;
  end if;
  perform zeus_projekt_klar(uppdrag, w_b, 'Provprodukt B är verifierad på sin egen frysta release.', bindning);
  update zeus_projektledare_arbete_390 set nasta_at = now() - interval '1 second' where project_id = b;
  if zeus_projektledare_svep_390() <> 1 then
    raise exception 'acceptansprov 3: svepet tog inte B:s färdiga slutunderlag förbi låsta A';
  end if;
  select to_jsonb(p) into strict svar from zeus_projektledare_arbete_390 p where p.project_id = b;
  select jsonb_build_object('repo_lasning_id', p.repo_lasning_id, 'repo_orsak', p.repo_orsak,
    'last_repo', l.repo, 'last_sha', l.sha, 'kallrepo', zeus_projekt_kallrepo(b))
  into strict kallbevis from zeus_byggplaner p
  left join zeus_repo_lasningar l on l.id = p.repo_lasning_id and l.project_id = b and l.status = 'ok'
  where p.id = plan_b;
  raise notice 'Acceptansprov 3: B:s beständiga källbindning vid 390:s slutgrind: %', kallbevis;
  if svar->>'lage' is distinct from vantat_lage
     or kallbevis->>'kallrepo' is distinct from 'zeus-projekt/prov-pl390-b'
     or kallbevis->>'last_repo' is distinct from kallbevis->>'kallrepo'
     or kallbevis->>'last_sha' is distinct from bas_sha
     or kallbevis->>'repo_orsak' is distinct from (case when not x6 then 'repo_saknas' end)
     or not exists (select 1 from zeus_projektbyggen where project_id = b and levererad_kravbindning = bindning
       and senaste_commit = merge_sha and status = 'klar') then
    raise exception 'acceptansprov 3: B fick fel utfall på 390:s slutgrind: %, källa: %', svar, kallbevis;
  end if;

  perform set_config('request.jwt.claims', current_setting('zeus.prov390_agare'), true);
  if not exists (select 1 from jsonb_array_elements(zeus_byggplan_lage(b)->'ordrar') o
    where (o->>'id')::uuid = order_b and (o->>'kostnad_sek')::numeric = 7.25)
    or exists (select 1 from jsonb_array_elements(zeus_byggplan_lage(a)->'ordrar') o
      where (o->>'id')::uuid = order_b or coalesce((o->>'kostnad_sek')::numeric, 0) <> 0) then
    raise exception 'acceptansprov 3: B:s registrerade provkostnad hamnade i fel projekt';
  end if;
  raise notice 'Acceptansprov 3: 390-svepet hoppade över låsta A. B fick 376/143-kvittenser och pilotstatus %, kostnad 7,25 kr enbart i B.', vantat_lage;
end $b$;
commit;
