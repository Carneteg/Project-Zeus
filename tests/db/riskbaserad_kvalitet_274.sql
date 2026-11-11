-- 274: nätverksfria regressionsprov i isolerad CI-databas. Inga produktionsanrop.
-- Alla fixture-rader, händelser och tillfälliga funktioner rullas tillbaka.
begin;
select set_config('zeus.moln_dispatch_av','1',true);

create function pg_temp.kvalitet_274(p_risk text,p_head text)
returns jsonb language sql immutable as $$
  select jsonb_build_object('version',1,'policy_version','681-v1','head_sha',p_head,
    'riskklass',p_risk,'kontroller',jsonb_build_object(
      'ci',true,'relevanta_tester',true,'funktionstester',true,'kodanalys',true,
      'sakerhetstester',true,'negativa_tester',true,'isolerad_provning',true,'rollback',true),
    'riskdokumentation','Syntetiskt riskunderlag: isolerade prov och verifierad återställning.',
    'blockerande_fynd',false)
$$;

do $prov$
declare
  h text:=repeat('d',40); q jsonb; bad jsonb; risk text; k text; r record;
  payload jsonb; result jsonb; v_report bigint; first_id bigint; decision uuid;
  pr int:=990274; n int:=0; tasks_before bigint; auto_ok boolean;
  msha text; expected text;
begin
  select count(*) into tasks_before from agent_tasks;
  -- Alla fyra riskklasser använder samma exakta head och kräver inget AI-ACK.
  foreach risk in array array['lag','medel','hog','kritisk'] loop
    q:=pg_temp.kvalitet_274(risk,h);
    if not zeus_kvalitet_giltig(q,h) then
      raise exception '274: giltig klass % nekades',risk;end if;
    n:=n+1;
    -- Varje obligatoriskt kontrollbevis prövas separat; strängar är inte boolean.
    foreach k in array array['ci','relevanta_tester','funktionstester','kodanalys',
      'sakerhetstester','negativa_tester','isolerad_provning','rollback'] loop
      if k in ('ci','relevanta_tester')
        or (risk in ('medel','hog','kritisk') and k in ('funktionstester','kodanalys'))
        or (risk in ('hog','kritisk') and k in ('sakerhetstester','negativa_tester'))
        or (risk='kritisk' and k in ('isolerad_provning','rollback')) then
        foreach expected in array array['false','"true"','null'] loop
          bad:=jsonb_set(q,array['kontroller',k],expected::jsonb);
          if zeus_kvalitet_giltig(bad,h) then
            raise exception '274: % godtog %=%',risk,k,expected;end if;
          n:=n+1;
        end loop;
        bad:=q #- array['kontroller',k];
        if zeus_kvalitet_giltig(bad,h) then
          raise exception '274: % godtog saknad %',risk,k;end if;
        n:=n+1;
      end if;
    end loop;
    if risk in ('hog','kritisk') then
      if zeus_kvalitet_giltig(q-'riskdokumentation',h)
        or zeus_kvalitet_giltig(q||'{"riskdokumentation":" "}',h)
        or zeus_kvalitet_giltig(q||'{"riskdokumentation":true}',h)
        or zeus_kvalitet_giltig(q||'{"riskdokumentation":"123456789"}',h)
        or zeus_kvalitet_giltig(q||jsonb_build_object('riskdokumentation',E'\t123456789\t'),h)
        or zeus_kvalitet_giltig(q||jsonb_build_object('riskdokumentation',repeat('x',4001)),h) then
        raise exception '274: % saknade verklig riskdokumentation',risk;end if;
      n:=n+6;
    end if;
  end loop;
  q:=pg_temp.kvalitet_274('lag',h);
  foreach k in array array['version','policy_version','head_sha','riskklass','kontroller','blockerande_fynd'] loop
    if zeus_kvalitet_giltig(q-k,h) then raise exception '274: saknad % godtogs',k;end if;
    n:=n+1;
  end loop;
  foreach bad in array array[
    'null'::jsonb,'[]'::jsonb,'true'::jsonb,
    q||'{"version":"1"}',q||'{"version":1.0}',q||'{"version":2}',q||'{"policy_version":"annan"}',
    q||'{"riskklass":"okand"}',q||'{"blockerande_fynd":true}',
    q||'{"blockerande_fynd":"false"}',q||'{"kontroller":[]}',
    jsonb_set(q,'{head_sha}',to_jsonb(repeat('f',40)))
  ] loop
    if zeus_kvalitet_giltig(bad,h) then raise exception '274: ogiltigt kvalitetskvitto godtogs';end if;
    n:=n+1;
  end loop;
  if zeus_kvalitet_giltig(q,null) or zeus_kvalitet_giltig(q,'kort') then
    raise exception '274: ogiltig aktuell head godtogs';end if;
  n:=n+2;

  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  -- Enbart en utebliven ACK får aldrig underkänna en giltig låg/medel/hög bedömning.
  -- Kritisk risk ger däremot inte automatisk BK-A, även med kompletta testbevis.
  foreach risk in array array['lag','medel','hog','kritisk'] loop
    msha:=md5('274-merge-'||risk)||left(md5('274-head-'||risk),8);
    payload:=jsonb_build_object('version',1,'auto',true,'pr',pr,'sha',msha,
      'head_sha',h,'squash',true,'ci','gron','c_lista','[]'::jsonb,'skal','[]'::jsonb,
      'kvalitet',pg_temp.kvalitet_274(risk,h));
    v_report:=zeus_merge_rapportera(msha,pr,'Syntetiskt prov',payload);
    select auto_godkand into auto_ok from zeus_merge_rapport where zeus_merge_rapport.id=v_report;
    if auto_ok is distinct from (risk<>'kritisk') then
      raise exception '274: fel autoresultat för %',risk;end if;
    n:=n+1;pr:=pr+1;
  end loop;
  -- Rött CI, C-lista och felaktig head får inte döljas av ett positivt kvalitetskvitto.
  foreach k in array array['ci','c_lista','kvalitet','critical','fynd'] loop
    msha:=md5('274-negativ-'||k)||left(md5('274-n-'||k),8);
    payload:=jsonb_build_object('version',1,'auto',true,'pr',pr,'sha',msha,
      'head_sha',h,'squash',true,'ci','gron','c_lista','[]'::jsonb,'skal','[]'::jsonb,
      'kvalitet',q);
    bad:=case k
      when 'ci' then payload||'{"ci":"rod"}'
      when 'c_lista' then payload||'{"c_lista":["AGENTS.md: C-listan"]}'
      when 'kvalitet' then jsonb_set(payload,'{kvalitet,head_sha}',to_jsonb(repeat('e',40)))
      when 'critical' then payload||jsonb_build_object('kvalitet',pg_temp.kvalitet_274('kritisk',h))
      else jsonb_set(payload,'{kvalitet,blockerande_fynd}','true'::jsonb) end;
    v_report:=zeus_merge_rapportera(msha,pr,'Syntetiskt prov',bad);
    if (select auto_godkand from zeus_merge_rapport where zeus_merge_rapport.id=v_report) is not false then
      raise exception '274: blockerande % gav auto',k;end if;
    -- Senare positiv rapport för samma merge får inte skriva om det första utfallet.
    first_id:=zeus_merge_rapportera(msha,pr,'Syntetiskt prov',payload);
    if first_id<>v_report or (select auto_godkand from zeus_merge_rapport where zeus_merge_rapport.id=v_report) is not false then
      raise exception '274: replay upphöjde ett negativt kvitto';end if;
    n:=n+2;pr:=pr+1;
  end loop;

  -- Kritisk beredskap ska nå ett svarbart ägarbeslut, men aldrig skapa ett ja.
  -- Producentens agare_kravs=false får inte sänka den kritiska ägargrinden.
  payload:=jsonb_build_object('version',1,'pr',pr,'head_sha',h,'rubrik','Syntetiskt kritiskt prov274',
    'kontrollerad_at',now(),'lank','https://github.com/Carneteg/Project-Zeus/pull/'||pr,
    'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||h||'/checks',
    'ci','gron','granskning','saknas','granskning_url',null,'agare_kravs',false,
    'kallor_ok',true,'redo',true,'pr_lage','oppen','merge_sha',null,'merge_ci','okand',
    'kvalitet',pg_temp.kvalitet_274('kritisk',h));
  result:=zeus_cockpit_rapportera_272(payload);
  decision:=(result->>'beslut_id')::uuid;
  if result->>'grupp'<>'nu' or decision is null or (result->>'giltigt_ja')::boolean
    or not exists(select 1 from zeus_agarbeslut where zeus_agarbeslut.id=decision
      and status='vantar' and svar is null and besvarad_at is null)
    or not exists(select 1 from zeus_beslutsko where zeus_beslutsko.id=decision) then
    raise exception '274: kritisk risk tappade ägarbeslutet eller hittade på ett ja';end if;
  n:=n+1;
  result:=zeus_cockpit_rapportera_272(payload);
  if (result->>'beslut_id')::uuid<>decision or (result->>'koarende_skapat')::boolean
    or (select count(*) from zeus_agarbeslut where pr_nummer=pr)<>1 then
    raise exception '274: kritisk fråga dubblerades';end if;
  n:=n+1;
  foreach k in array array['ci','fynd','kvalitet','rollback','kallor','freshness'] loop
    bad:=case k
      when 'ci' then payload||'{"ci":"rod"}'
      when 'fynd' then payload||'{"granskning":"fynd"}'
      when 'kvalitet' then payload-'kvalitet'
      when 'rollback' then jsonb_set(payload,'{kvalitet,kontroller,rollback}','false'::jsonb)
      when 'kallor' then payload||'{"kallor_ok":false}'
      else payload||jsonb_build_object('kontrollerad_at',now()-interval '11 minutes') end;
    if k='freshness' then
      begin
        perform zeus_cockpit_rapportera_272(bad);
        raise exception '274: gammalt underlag godtogs';
      exception when others then
        if sqlerrm not like '272: underlaget saknar giltig version%' then raise;end if;
      end;
    else
      result:=zeus_cockpit_rapportera_272(bad);
      if result->>'grupp'='nu' or (result->>'giltigt_ja')::boolean then
        raise exception '274: % blev redo för ägaren',k;end if;
    end if;
    n:=n+1;
  end loop;
  -- De ursprungliga självtesternas kontrollfall finns kvar; inga tester hoppas över.
  for r in select * from zeus_selftest_merge_auto_246() loop
    if r.ok is distinct from true then raise exception '274:246:%:%',r.test,r.detalj;end if;
    n:=n+1;
  end loop;
  for r in select * from zeus_selftest_cockpit_atgarder_272() loop
    if r.ok is distinct from true then raise exception '274:272:%:%',r.test,r.detalj;end if;
    n:=n+1;
  end loop;
  for r in select * from zeus_selftest_riskbaserad_kvalitet_274() loop
    if r.ok is distinct from true then raise exception '274:kvalitet:%:%',r.test,r.detalj;end if;
    n:=n+1;
  end loop;
  if (select count(*) from agent_tasks)<>tasks_before then raise exception '274: provet skapade modelluppdrag';end if;
  if has_function_privilege('anon','zeus_kvalitet_giltig(jsonb,text)','execute')
    or has_function_privilege('authenticated','zeus_kvalitet_giltig(jsonb,text)','execute')
    or not has_function_privilege('service_role','zeus_kvalitet_giltig(jsonb,text)','execute') then
    raise exception '274: kvalitetsvalidatorns rättigheter är fel';end if;
  raise notice '274: % positiva och negativa kontroller godkända; inga modelluppdrag eller ägarsvar skapade',n;
end $prov$;
rollback;
