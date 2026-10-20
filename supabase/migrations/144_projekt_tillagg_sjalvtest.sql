-- 144: isolated acceptance tests for project additions. Every fixture is rolled back.
create or replace function zeus_selftest_projekt_tillagg()
returns table(test text,ok boolean,detalj text)
language plpgsql set search_path=public as $$
declare
 owner_claims text:='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
 other_claims text:='{"role":"authenticated","email":"annan@example.invalid","sub":"11111111-1111-1111-1111-111111111111"}';
 agent_claims text:='{"role":"service_role"}';
 kort jsonb:=jsonb_build_object('problem','Lokala nyheter saknas i poddform.','malgrupp','Ortsbor och lokala annonsörer',
  'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Frågor i forum','kalla','forum','url','https://example.com/a')),
  'konkurrenter','Få lokala poddar','intaktsmodell','Annonser','kostnad','Låg','risker','Få annonsörer','stoppvillkor','Ingen annonsör efter 300 kr');
 kriterier jsonb:='["Avsnittet publiceras med verifierat kvitto","Kund A kan aldrig läsa kund B:s material","Granskaren kan återremittera inskickat material"]';
 svar jsonb; ide uuid; rad uuid; sha text; pa uuid; pb uuid; ta uuid; tn uuid;
 req uuid:=gen_random_uuid(); req2 uuid:=gen_random_uuid();
 krav jsonb; mandat_fore text; budget_fore numeric; n int; cnt int; fore text; efter text;
 moln uuid; preview_old uuid; preview_new uuid; bevis jsonb;
 m text[]:=array_fill(null::text,array[10]);
begin
 select md5(coalesce((select string_agg(x::text,'|' order by id) from board_projects x),'')
   ||coalesce((select string_agg(x::text,'|' order by id) from zeus_projekt_produktkrav x),'')
   ||coalesce((select string_agg(x::text,'|' order by id) from zeus_projekt_tillagg x),'')
   ||coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by nyckel) from zeus_installningar x),''))
 into fore;
 begin
  perform set_config('request.jwt.claims','',true);
  update zeus_installningar set varde='30' where nyckel in('boardos.platser_max','boardos.platser_fran_start');
  update zeus_installningar set varde='false' where nyckel in('granskning.projekt','granskning.bygge');
  update agent_workers set enabled=false where name not like 'selftest%';
  select id into moln from agent_workers where name='zeus-cloud';
  if moln is null then insert into agent_workers(name) values('zeus-cloud') returning id into moln;end if;
  update agent_workers set enabled=true where id=moln;
  -- No new builder is affordable in this fixture. Addition must still be durable.
  for n in 1..2 loop
   perform set_config('request.jwt.claims',owner_claims,true);
   svar:=zeus_ide_skapa('Tilläggstest 144 '||n,kort,null);
   ide:=(svar->>'ide_id')::uuid;rad:=(svar->>'rad_id')::uuid;
   perform set_config('request.jwt.claims','',true);
   update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=rad;
   select x.sha into sha from zeus_ide_bedomningar x where x.ide_id=ide order by version desc limit 1;
   perform set_config('request.jwt.claims',owner_claims,true);
   svar:=zeus_ide_godkann_kriterier(ide,sha,0.5,0,0,0,array['publicera'],kriterier,null,null);
   if n=1 then pa:=(svar->>'project_id')::uuid;else pb:=(svar->>'project_id')::uuid;end if;
  end loop;
  select to_jsonb(x)::text into mandat_fore from zeus_projektmandat x where project_id=pa;
  budget_fore:=zeus_projekt_bygg_budget(pa);
  -- 1: anonymous/other owner denial.
  perform set_config('request.jwt.claims',other_claims,true);
  begin
   perform zeus_projekt_lagg_till(pa,req,0,'Lägg till en sponsorsida med kontaktformulär');
   m[1]:='annan användare beställde tillägg';
  exception when others then if sqlerrm <> 'zeus_spärr: bara ägaren lägger till i projekt' then raise;end if;end;
  perform set_config('request.jwt.claims','',true);
  perform set_config('zeus.projekt_fn','1',true);
  insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status,claimed_by)
   values('[TEXTLÄGE] [PROJEKT] äldre bygge 144',(select id from zeus_workspaces where slug='projekt'),'projekt',0.1,pa,'bygg','running',moln) returning id into ta;
  perform set_config('zeus.projekt_fn','',true);
  -- Prepare a genuine pending preview before the owner changes the requirements.
  perform set_config('request.jwt.claims',agent_claims,true);
  perform zeus_moln_bygge_parkera(ta,moln,14401,1,repeat('a',64),repeat('1',40),repeat('2',40));
  perform zeus_moln_bygge_hamta(ta,moln,14401,1);
  perform zeus_moln_bygge_kontrollera(ta,moln,14401,1,
   jsonb_build_object('schema',1,'ok',true,'commit',repeat('2',40),'kommando','pytest','antal',3,'misslyckade',0),'zeus/p-selftest-144');
  perform zeus_moln_bygge_avsluta(ta,moln,14401,1,'publicerad',jsonb_build_object('commit',repeat('2',40),'ref','zeus/p-selftest-144'));
  svar:=zeus_moln_preview_registrera(ta,moln,14401,1,'https://tillagg-144.vercel.app/');
  preview_old:=(svar->>'id')::uuid;
  perform set_config('request.jwt.claims',owner_claims,true);
  -- 2: durable append and exact replay after the version advanced.
  svar:=zeus_projekt_lagg_till(pa,req,0,'Lägg till en sponsorsida med kontaktformulär');
  if (svar->>'version')::int<>1 or not(svar->>'ny')::boolean then m[2]:='första tillägget fick fel kvitto';end if;
  svar:=zeus_projekt_lagg_till(pa,req,0,'Lägg till en sponsorsida med kontaktformulär');
  if (svar->>'version')::int<>1 or (svar->>'ny')::boolean or (select count(*) from zeus_projekt_tillagg where project_id=pa)<>1 then
   m[2]:='återspelat id skapade dubblett';end if;
  -- 3: request identity and CAS conflicts do not overwrite or cross projects.
  begin
   perform zeus_projekt_lagg_till(pb,req,0,'Lägg till en sponsorsida med kontaktformulär');
   m[3]:='samma request flyttades till annat projekt';
  exception when others then if sqlerrm not like 'zeus_spärr: request-id används redan%' then raise;end if;end;
  begin
   perform zeus_projekt_lagg_till(pa,gen_random_uuid(),0,'Lägg till ett nytt svenskt nyhetsbrev');
   m[3]:=coalesce(m[3],'gammal version skrevs över');
  exception when others then if sqlerrm not like 'zeus_spärr: kraven har ändrats%' then raise;end if;end;
  if exists(select 1 from zeus_projekt_produktkrav where project_id=pb) then m[3]:='projekt B fick krav';end if;
  -- 4: all old arrays, locked mandate and budget remain.
  perform zeus_projekt_satt_produktkrav(pa,'["Lägg till en sponsorsida med kontaktformulär"]',
    '["Kontaktformuläret ska visa ett mottagningskvitto"]','["Automatiska sponsorbrev är inte beställda"]','agaren');
  svar:=zeus_projekt_lagg_till(pa,req2,2,'Lägg till ett nytt svenskt nyhetsbrev');
  select to_jsonb(x) into krav from zeus_projekt_produktkrav x where project_id=pa order by version desc limit 1;
  if jsonb_array_length(krav->'bestallda')<>2 or krav->'acceptans'<>'["Kontaktformuläret ska visa ett mottagningskvitto"]'::jsonb
     or krav->'forslag'<>'["Automatiska sponsorbrev är inte beställda"]'::jsonb
     or (select to_jsonb(x)::text from zeus_projektmandat x where project_id=pa)<>mandat_fore
     or zeus_projekt_bygg_budget(pa)<>budget_fore then m[4]:='tidigare krav/mandat/budget ändrades';end if;
  -- 5: an old in-flight task is rejected both before publication and at completion.
  perform set_config('request.jwt.claims',agent_claims,true);
  if zeus_projekt_tillagg_aktuellt(ta) is not false
     or zeus_moln_bygge_hinder(ta,gen_random_uuid(),repeat('a',40)) not like '%kravversion har ändrats%' then
   m[5]:='äldre bygge släpptes fram till publicering';end if;
  begin
   perform zeus_projekt_klar(ta,'Det gamla bygget får inte slutkvittera de nya kraven.');
   m[5]:=coalesce(m[5],'äldre projekt_klar godkändes');
  exception when others then if sqlerrm not like '%kravversion har ändrats%' then raise;end if;end;
  perform set_config('request.jwt.claims','',true);
  perform set_config('zeus.moln_preview_fn','1',true);
  update zeus_moln_preview set lease_worker=moln,lease_run_id=14403,lease_until=now()+interval '5 minutes' where id=preview_old;
  perform set_config('zeus.moln_preview_fn','',true);
  perform set_config('request.jwt.claims',agent_claims,true);
  bevis:=jsonb_build_object('http_status',200,'commit',repeat('2',40),'url','https://tillagg-144.vercel.app/');
  svar:=zeus_moln_preview_resultat(preview_old,moln,14403,true,bevis);
  if svar->>'status'<>'avbruten' or (select status from agent_tasks where id=ta)<>'failed'
    or (zeus_moln_preview_resultat(preview_old,moln,14403,true,bevis)->>'ny')::boolean then
   m[5]:=coalesce(m[5],'gammal preview blev klar eller var inte idempotent');end if;
  begin
   perform set_config('request.jwt.claims','',true);
   update agent_tasks set status='completed' where id=ta;
   m[5]:=coalesce(m[5],'äldre uppdrag blev completed');
  exception when others then if sqlerrm not like '%kravversion har ändrats%' then raise;end if;end;
  -- 6: a new task takes the new version; current completion is possible.
  perform set_config('request.jwt.claims','',true);
  perform set_config('zeus.projekt_fn','1',true);
  insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status,claimed_by)
   values('[TEXTLÄGE] [PROJEKT] nytt bygge 144',(select id from zeus_workspaces where slug='projekt'),'projekt',0.1,pa,'bygg','running',moln) returning id into tn;
  perform set_config('zeus.projekt_fn','',true);
  if zeus_projekt_tillagg_aktuellt(tn) is not true
     or (select version from zeus_projekt_kravbindning where task_id=tn)<>3 then m[6]:='ny körning fick fel version';end if;
  perform set_config('request.jwt.claims',agent_claims,true);
  perform zeus_moln_bygge_parkera(tn,moln,14402,1,repeat('a',64),repeat('1',40),repeat('2',40));
  perform zeus_moln_bygge_hamta(tn,moln,14402,1);
  perform zeus_moln_bygge_kontrollera(tn,moln,14402,1,
   jsonb_build_object('schema',1,'ok',true,'commit',repeat('2',40),'kommando','pytest','antal',3,'misslyckade',0),'zeus/p-selftest-144');
  perform zeus_moln_bygge_avsluta(tn,moln,14402,1,'publicerad',jsonb_build_object('commit',repeat('2',40),'ref','zeus/p-selftest-144'));
  svar:=zeus_moln_preview_registrera(tn,moln,14402,1,'https://tillagg-144.vercel.app/');
  preview_new:=(svar->>'id')::uuid;
  perform set_config('request.jwt.claims','',true);
  perform set_config('zeus.moln_preview_fn','1',true);
  update zeus_moln_preview set lease_worker=moln,lease_run_id=14404,lease_until=now()+interval '5 minutes' where id=preview_new;
  perform set_config('zeus.moln_preview_fn','',true);
  perform set_config('request.jwt.claims',agent_claims,true);
  svar:=zeus_moln_preview_resultat(preview_new,moln,14404,true,bevis);
  if svar->>'status'<>'verifierad' then m[6]:='aktuell preview verifierades inte';end if;
  if (select status from agent_tasks where id=tn)<>'completed' then m[6]:='aktuell körning blockerades';end if;
  -- 7: reopening preserves the delivery URL; lack of budget loses no addition.
  perform set_config('zeus.projekt_fn','1',true);
  update zeus_projektbyggen set status='klar',url='https://example.com/previous-delivery',klar_at=now() where project_id=pa;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('request.jwt.claims',owner_claims,true);
  svar:=zeus_projekt_lagg_till(pa,gen_random_uuid(),3,'Lägg till sökning bland tidigare nyhetsavsnitt');
  if (select status from zeus_projektbyggen where project_id=pa)<>'vantar'
     or (select url from zeus_projektbyggen where project_id=pa)<>'https://example.com/previous-delivery'
     or svar->>'status'<>'vantar' then m[7]:='leverans förlorad eller budgetspärr kringgicks';end if;
  -- 8: duplicate text and a reused request with changed payload.
  svar:=zeus_projekt_lagg_till(pa,gen_random_uuid(),4,'Lägg till sökning bland tidigare nyhetsavsnitt');
  if (svar->>'version')::int<>4 or (svar->>'ny')::boolean then m[8]:='samma text gav en ny kravversion';end if;
  begin
   perform zeus_projekt_lagg_till(pa,req,0,'Byt tidigare request till en helt annan beställning');
   m[8]:=coalesce(m[8],'ändrat requestinnehåll godkändes');
  exception when others then if sqlerrm not like 'zeus_spärr: request-id används redan%' then raise;end if;end;
  -- A later full replacement can remove an addition. Version order is not proof.
  perform zeus_projekt_satt_produktkrav(pa,
    '["Lägg till ett nytt svenskt nyhetsbrev","Lägg till sökning bland tidigare nyhetsavsnitt"]',
    '["Kontaktformuläret ska visa ett mottagningskvitto"]','["Automatiska sponsorbrev är inte beställda"]','agaren');
  if (select status from zeus_projekt_tillagg_status where id=req)<>'ersatt' then
   m[8]:=coalesce(m[8],'borttaget tillägg verifierades genom versionsordning');end if;
  -- 9: owner-only rows and no direct write/RPC access for service_role.
  if has_table_privilege('service_role','zeus_projekt_tillagg','select')
    or has_table_privilege('authenticated','zeus_projekt_tillagg','insert')
    or has_function_privilege('service_role','zeus_projekt_lagg_till(uuid,uuid,integer,text)','execute')
    or has_function_privilege('anon','zeus_projekt_lagg_till(uuid,uuid,integer,text)','execute')
    or has_function_privilege('authenticated','zeus_projekt_tillagg_aktuellt(uuid)','execute') then m[9]:='för vida rättigheter';end if;
  perform set_config('request.jwt.claims',other_claims,true);
  set local role authenticated;
  if exists(select 1 from zeus_projekt_tillagg_status) then m[9]:='annan användare läste tillägg';end if;
  reset role;
  perform set_config('request.jwt.claims',owner_claims,true);
  set local role authenticated;
  if (select count(*) from zeus_projekt_tillagg_status where project_id=pa)<>4 then m[9]:='ägaren saknar tilläggshistorik';end if;
  reset role;
  raise exception 'zeus_selftest_rollback';
 exception when others then
  if sqlerrm<>'zeus_selftest_rollback' then for n in 1..10 loop m[n]:=coalesce(m[n],sqlerrm);end loop;end if;
 end;
 perform set_config('request.jwt.claims','',true);
 select md5(coalesce((select string_agg(x::text,'|' order by id) from board_projects x),'')
   ||coalesce((select string_agg(x::text,'|' order by id) from zeus_projekt_produktkrav x),'')
   ||coalesce((select string_agg(x::text,'|' order by id) from zeus_projekt_tillagg x),'')
   ||coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by nyckel) from zeus_installningar x),''))
 into efter;
 if fore<>efter then m[10]:='befintlig data ändrades efter rollback';end if;
 for n in 1..10 loop
  test:=(array['ägarkontroll','idempotent replay','konflikt och projektisolering','gamla krav, mandat och budget',
   'gammal kravversion nekas','ny version kan slutföras','leverans bevaras och budget hålls',
   'dubblett och ändrat request','RLS och rättigheter','rollback bevarar befintlig data'])[n];
  ok:=m[n] is null;detalj:=coalesce(m[n],'ok');return next;
 end loop;
end $$;
revoke all on function zeus_selftest_projekt_tillagg() from public,anon,authenticated,service_role;
