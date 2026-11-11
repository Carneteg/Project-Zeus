-- Isolerad CI-regression: ett historiskt riktigt253-format får inte dölja aktuell681-motsägelse.
-- Inga produktionsanrop, modeller, ägarsvar eller bestående ändringar.
begin;
select set_config('zeus.moln_dispatch_av','1',true);
-- Andra väntande rapporter får inte påverka det isolerade provet. Återställs vid rollback.
update zeus_merge_rapport set kontrollerad_at=now() where kontrollerad_at is null;

create function pg_temp.kvittofall274(p_fall text,p_pr int)
returns void language plpgsql as $$
declare
  h text:=md5('head-'||p_pr)||left(md5('h-'||p_pr),8);
  m text:=md5('merge-'||p_pr)||left(md5('m-'||p_pr),8);
  annat text:=repeat('f',40); mandat bigint; kv bigint; rid bigint; n0 bigint;
  q jsonb; b jsonb; r zeus_merge_rapport; resultat jsonb; agare_fore text; tasks_fore bigint;
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  mandat:=zeus_mandat_aktivt('merge');
  if mandat is null or not zeus_mandat_giltigt(mandat,'merge',null) then
    raise exception 'kvitto274: giltigt befintligt merge-mandat saknas';end if;
  select count(*),md5(coalesce(jsonb_agg(to_jsonb(a) order by a.id)::text,'')) into n0,agare_fore from zeus_agarbeslut a;
  select count(*) into tasks_fore from agent_tasks;
  -- Verkligt legacyformat med två faktiska leverantörsnamn: ingen fabricerad internAIetikett.
  kv:=zeus_leveranskvitto_registrera(jsonb_build_object(
    'repo','Carneteg/Project-Zeus','pr_nummer',p_pr,'head_sha',h,'merge_sha',m,'atgard','merge',
    'byggare_leverantor','anthropic','byggare_modell','claude-sonnet-5-5',
    'granskare_leverantor','moonshot','granskare_modell','kimi-k3',
    'ci_slutsats','gron','ci_sha',h,'granskning_sha',h,
    'policy_version','Syntetiskt historiskt253-kvitto','mandat_id',mandat,
    'filer',jsonb_build_array('docs/prov.md'),'c_lista','[]'::jsonb));
  q:=jsonb_build_object('version',1,'policy_version','681-v1','head_sha',h,'riskklass','lag',
    'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true),
    'riskdokumentation','','blockerande_fynd',false);
  -- Ingen ACK finns i denna nya positiva bedömning.
  b:=jsonb_build_object('version',1,'auto',true,'pr',p_pr,'sha',m,'head_sha',h,
    'squash',true,'ci','gron','c_lista','[]'::jsonb,'skal','[]'::jsonb,'kvalitet',q);
  b:=case p_fall
    when 'ci' then b||'{"ci":"rod"}'
    when 'fynd' then jsonb_set(b,'{kvalitet,blockerande_fynd}','true'::jsonb)
    when 'sha' then b||jsonb_build_object('sha',annat)
    when 'head' then b||jsonb_build_object('head_sha',annat)
    when 'squash' then b||'{"squash":false}'
    when 'kvalitet' then b-'kvalitet'
    when 'skal' then b||'{"skal":["Konkret blockerande underlag"]}'
    when 'c_lista' then b||'{"c_lista":["AGENTS.md: C-listan"]}'
    else b end;
  if p_fall='historik' then rid:=zeus_merge_rapportera(m,p_pr,'Syntetiskt prov');
  else rid:=zeus_merge_rapportera(m,p_pr,'Syntetiskt prov',b);end if;
  update zeus_merge_rapport set rapporterad_at=now()-interval '6 minutes' where id=rid;
  resultat:=zeus_merge_vakt();
  perform zeus_merge_vakt(); -- replay får inga nya sidoeffekter
  select * into r from zeus_merge_rapport where id=rid;
  if p_fall in ('positiv','historik') then
    if r.kvitto_id is distinct from kv or r.sjalvandring_id is null or r.arende_id is not null
      or r.fraga_id is not null or r.kontrollerad_at is null
      or (select count(*) from zeus_sjalvandring where nyckel='merge:pr:'||p_pr)<>1
      or not exists(select 1 from zeus_sjalvandring s where s.id=r.sjalvandring_id
        and (s.bevis->>'kvitto')::bigint=kv) then
      raise exception 'kvitto274: giltigt kvitto loggades inte:%',p_fall;end if;
    if (p_fall='positiv' and r.auto_godkand is distinct from true)
      or (p_fall='historik' and (r.auto_bevis is not null or r.auto_godkand is not null)) then
      raise exception 'kvitto274: positiv eller äldre rapport ändrade form:%',p_fall;end if;
  else
    if r.kvitto_id is not null or r.sjalvandring_id is not null or r.arende_id is null
      or r.fraga_id is not null or r.auto_godkand is distinct from false or r.kontrollerad_at is null
      or not exists(select 1 from zeus_arende a where a.id=r.arende_id and a.klass='incident'
        and a.signatur='merge:pr:'||p_pr and a.underlag->'kvitto_motsagt'='true'::jsonb) then
      raise exception 'kvitto274: motsagt kvitto godtogs:%',p_fall;end if;
  end if;
  if (select count(*) from zeus_agarbeslut)<>n0
    or (select md5(coalesce(jsonb_agg(to_jsonb(a) order by a.id)::text,'')) from zeus_agarbeslut a)<>agare_fore then
    raise exception 'kvitto274: provet skapade eller besvarade ett ägarbeslut';end if;
  if (select count(*) from agent_tasks)<>tasks_fore or resultat->>'bk_a'<>'0'
    or resultat->>'fragor'<>'0' or resultat->>'provade'<>'1' then
    raise exception 'kvitto274: provet skapade uppdrag, auto eller fråga';end if;
end $$;

do $prov$
declare f text; i int:=0; fore text; muterad text; fangad boolean:=false;
begin
  foreach f in array array['positiv','historik','ci','fynd','sha','head','squash','kvalitet','skal','c_lista'] loop
    perform pg_temp.kvittofall274(f,991274+i);i:=i+1;
  end loop;
  fore:=pg_get_functiondef('zeus_merge_vakt()'::regprocedure);
  muterad:=regexp_replace(fore,'or[[:space:]]+r\.auto_godkand[[:space:]]+is[[:space:]]+distinct[[:space:]]+from[[:space:]]+true',
    '', 'i');
  if muterad=fore then raise exception 'kvitto274: mutationsankaret saknas';end if;
  begin
    execute muterad;
    begin
      perform pg_temp.kvittofall274('ci',991299);
    exception when others then
      if sqlerrm='kvitto274: motsagt kvitto godtogs:ci' then fangad:=true;else raise;end if;
    end;
    raise exception 'kvitto274_mutation_rollback';
  exception when others then
    if sqlerrm<>'kvitto274_mutation_rollback' then raise;end if;
  end;
  if not fangad or pg_get_functiondef('zeus_merge_vakt()'::regprocedure)<>fore then
    raise exception 'kvitto274: mutation fångades inte eller originalet återställdes inte';end if;
  raise notice 'kvitto274: 10 verkliga kvitto-/rapportfall + 1 återställd mutation godkända';
end $prov$;
rollback;
