-- Endast rollbackbundna driftprov. Originalets fulla ägar-/svepflöde finns kvar i tests/db/baslinjehinder_270.sql.
-- Ingen session authorization, rättighetsändring, global svepning eller ändring av runtimefunktioner i detta prov.
create function public.zeus_selftest_drift_baslinje_270()
returns table(test text,ok boolean,detalj text) language plpgsql security invoker set search_path=public,pg_temp as $probe270$
declare ws uuid;p uuid;q uuid;b uuid;old_b uuid;rid uuid;raw jsonb:='[]';r jsonb;n int;blocked boolean;
  claims text:=current_setting('request.jwt.claims',true); dispatch text:=current_setting('zeus.moln_dispatch_av',true);
begin
 begin
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('zeus.moln_dispatch_av','1',true);
  insert into zeus_workspaces(slug,name,mandate,monthly_budget_sek,is_test)
   values('selftest270-'||substr(replace(gen_random_uuid()::text,'-',''),1,16),'Selftest 270','forslag',100,true) returning id into ws;
  insert into board_projects(name,thesis,status,workspace_id)
   values('Selftest 270','Syntetiskt baslinjeprov','aktiv',ws) returning id into p;
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
  insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
  perform set_config('zeus.forstaelse_fn','',true);
  raw:=raw||jsonb_build_array(jsonb_build_object('test','1. ingen fråga före avslutat analysförsök','ok',zeus_baslinjehinder_fraga_270(p) is null));
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into agent_tasks(goal,workspace_id,status,error)
   values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 mall 1 syntetiskt test',ws,'cancelled','max_tokens');
  perform set_config('zeus.forstaelse_fn','',true);
  b:=zeus_baslinjehinder_fraga_270(p);
  raw:=raw||jsonb_build_array(jsonb_build_object('test','2. saknad rapport ger en fråga utan dubblett','ok',b is not null and zeus_baslinjehinder_fraga_270(p) is not distinct from b));
  raw:=raw||jsonb_build_array(jsonb_build_object('test','3. frågan är synlig med konkret rekommendation','ok',exists(select 1 from zeus_beslutsko where id=b and project_id=p) and exists(select 1 from zeus_agarbeslut where id=b and rekommendation like 'Beställ en ny baslinje%')));
  raw:=raw||jsonb_build_array(jsonb_build_object('test','4. inget läsarbete eller Proceed före ägarsvar','ok',not (select behovs from zeus_projekt_underlag_ko where project_id=p) and not zeus_projekt_baslinje_godkand(p)));
  -- Postgres-session med ägarliknande claims är fortfarande inte ägarens PostgREST-session.
  if session_user::text='authenticator' then raise exception '270-driftprov kräver postgres-session, inte ägarens session';end if;
  blocked:=false;
  perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
  begin perform zeus_agarbeslut_svara(b,'ja',null);
  exception when others then
   if sqlerrm not like '%bara ägaren%' then raise;end if;blocked:=true;
  end;
  perform set_config('request.jwt.claims','{}',true);
  raw:=raw||jsonb_build_array(jsonb_build_object('test','5. falsk ägarsession kan inte beställa läsning','ok',blocked and not (select behovs from zeus_projekt_underlag_ko where project_id=p)));
  old_b:=b;
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_underlag_ko set begaran=2,omgang=2 where project_id=p;
  insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat)
   values(p,1,1,1,'justeras','{}','{}','[]','{}',1) returning id into rid;
  perform set_config('zeus.forstaelse_fn','',true);
  b:=zeus_baslinjehinder_fraga_270(p);
  raw:=raw||jsonb_build_array(jsonb_build_object('test','6. Adjust utan aktuell rapport ger svarbar ny generationsfråga','ok',b is not null and b is distinct from old_b and exists(select 1 from zeus_beslutsko where id=b)));
  raw:=raw||jsonb_build_array(jsonb_build_object('test','7. gammal generationsfråga inaktiveras','ok',exists(select 1 from zeus_agarbeslut where id=old_b and status='inaktuell')));
  old_b:=b;
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_underlag_ko set begaran=3,behovs=true where project_id=p;
  perform set_config('zeus.forstaelse_fn','',true);
  b:=zeus_baslinjehinder_fraga_270(p);
  raw:=raw||jsonb_build_array(jsonb_build_object('test','8. beställd läsning tar bort överspelad fråga','ok',b is null and not exists(select 1 from zeus_beslutsko where id=old_b) and exists(select 1 from zeus_agarbeslut where id=old_b and status='inaktuell')));
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_underlag_ko set begaran=4,behovs=false where project_id=p;
  perform set_config('zeus.forstaelse_fn','',true);
  b:=zeus_baslinjehinder_fraga_270(p);
  update board_projects set phase='Pausat' where id=p;
  q:=zeus_baslinjehinder_fraga_270(p);
  raw:=raw||jsonb_build_array(jsonb_build_object('test','9. pausat projekt får ingen svarbar baslinjefråga','ok',b is not null and q is null and not exists(select 1 from zeus_beslutsko where id=b)));
  raw:=raw||jsonb_build_array(jsonb_build_object('test','10. interna funktioner är stängda för approller','ok',not exists(select 1 from unnest(array['zeus_baslinjehinder_fraga_270(uuid)','zeus_baslinjehinder_svep_270()','zeus_baslinjehinder_svar_270()']) f cross join unnest(array['anon','authenticated','service_role']) role_name where has_function_privilege(role_name,f,'execute'))));
  raw:=raw||jsonb_build_array(jsonb_build_object('test','11. ägarsvarstriggern sitter på beslutskön','ok',exists(select 1 from pg_trigger where tgrelid='public.zeus_agarbeslut'::regclass and tgname='zeus_baslinjehinder_svar_270' and tgfoid='public.zeus_baslinjehinder_svar_270()'::regprocedure and tgenabled='O')));
  raise exception using errcode='P0270',message='270_probe_expected_rollback';
 exception when sqlstate 'P0270' then
  if sqlerrm<>'270_probe_expected_rollback' then raise;end if;
 end;
 raw:=raw||jsonb_build_array(jsonb_build_object('test','12. syntetiska projekt och arbetsytor återställda','ok',not exists(select 1 from board_projects where id=p) and not exists(select 1 from zeus_workspaces where id=ws)));
 for r in select value from jsonb_array_elements(raw) loop
  test:=r->>'test';ok:=coalesce((r->>'ok')::boolean,false);detalj:=case when ok then null else '270: kontrollvillkoret uppfylldes inte' end;return next;
 end loop;
 if coalesce(current_setting('request.jwt.claims',true),'') is distinct from coalesce(claims,'')
  or coalesce(current_setting('zeus.moln_dispatch_av',true),'') is distinct from coalesce(dispatch,'') then
  raise exception '270: sessionsinställning läckte efter provets rollback';end if;
end $probe270$;
revoke all on function public.zeus_selftest_drift_baslinje_270() from public,anon,authenticated,service_role;
