\set ON_ERROR_STOP 1
begin;
select set_config('zeus.moln_dispatch_av','1',true);
create temp table fall337(p uuid,b uuid,t uuid) on commit drop;
do $setup$
declare p uuid;b uuid;ws uuid;ide uuid;
begin
 select id into ws from zeus_workspaces where slug='projekt';
 insert into board_projects(name,thesis,status,workspace_id) values('Prov337','Ingen modelltrafik','aktiv',ws) returning id into p;
 perform set_config('zeus.ide_fn','1',true);
 insert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)
 values(ws,'Prov337','{"problem":"Prov av projektläget"}','import','godkand',p) returning id into ide;
 insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,
                               budget_utskick_sek,mandat,kommentar,kalla)
 values(p,ide,100,0,0,0,'{}','Prov337','import');
 perform set_config('zeus.ide_fn','',true);
 perform set_config('zeus.forstaelse_fn','1',true);
 insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
 insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
 insert into agent_tasks(goal,workspace_id,status) values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 mall 3 Prov337',ws,'cancelled');
 perform set_config('zeus.forstaelse_fn','',true);
 b:=zeus_baslinjehinder_fraga_270(p);
 if b is null then raise exception '337 missing first question';end if;
 insert into fall337 values(p,b,null);
end $setup$;
grant select on fall337 to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid,text,text) to authenticator;
set local session authorization authenticator;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
select zeus_agarbeslut_svara(b,'ja',null) from fall337;
reset session authorization;
select set_config('request.jwt.claims','',true);
do $checks$
declare p uuid;b uuid;t uuid;ws uuid;n int;stamp timestamptz;a uuid;v int;tx uuid;
begin
 select f.p,f.b into p,b from fall337 f;
 if zeus_baslinjehinder_fraga_270(p) is not null then raise exception '337 question during requested reading';end if;
 if exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p) then raise exception '337 premature issue';end if;
 perform set_config('zeus.forstaelse_fn','1',true);
 update zeus_projekt_underlag_ko set behovs=false,omgang=2,pagaende_omgang=null where project_id=p;
 select id into ws from zeus_workspaces where slug='projekt';
 insert into agent_tasks(goal,workspace_id) values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 2 mall 3 Prov337',ws) returning id into t;
 perform set_config('zeus.forstaelse_fn','',true);
 if zeus_baslinjehinder_fraga_270(p) is not null then raise exception '337 question during pending analysis';end if;
 update agent_tasks set status='completed',result='Ingen rapport, verklig grind skall neka.',completed_at=clock_timestamp() where id=t;
 if not exists(select 1 from agent_events where task_id=t and event_type='projektanalys_nekad') then raise exception '337 fixture not rejected by actual trigger';end if;
 -- A waiting duplicate left by the previous implementation must leave the queue, with history intact.
 tx:=zeus_agarbeslut_skapa_v2(jsonb_build_object('typ','ovrigt','fragat_av','zeus','project_id',p,'kategori','riktning',
 'bunt','baslinjehinder270:'||p||':2','rubrik','Baslinjerapport saknas: Prov337','forklaring','En tidigare väntande fråga i provet.',
 'rekommendation','Hantera tekniska felet.','risk','Ingen analys startas i provet.','alternativ',jsonb_build_array('Utred','Avvakta'),
 'vid_ja','En ny läsning beställs.','vid_nej','Behåll stoppet.'));
 if zeus_baslinjehinder_fraga_270(p) is not null then raise exception '337 repeated question after yes and rejection';end if;
 if not exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and task_id=t and ansvarig='codex' and status='oppen'
 and agarsvar_id=b and event_id is not null and length(orsak)>0) then raise exception '337 missing traceable issue';end if;
 if not exists(select 1 from zeus_agarbeslut where id=tx and status='inaktuell') then raise exception '337 duplicate left waiting';end if;
 if not exists(select 1 from zeus_arende where project_id=p and task_id=t and ansvarig='codex'
   and kalla='baslinjehinder' and klass='info' and status='oppen') then
   raise exception '337 information case missing from the ordinary case list';
 end if;
 if not exists(select 1 from jsonb_array_elements(zeus_projektens_lage()) l
   where l->>'project_id'=p::text and l->>'station'='baslinje' and l->>'lage'='blockerad'
     and l->>'vem'='zeus' and l->>'nasta_steg'='Tekniskt ärende hos Codex') then
   raise exception '337 open technical issue is not visible in project status';
 end if;
 perform set_config('zeus.forstaelse_fn','1',true);
 update zeus_projekt_underlag_ko set behovs=true where project_id=p;
 if not exists(select 1 from jsonb_array_elements(zeus_projektens_lage()) l
   where l->>'project_id'=p::text and l->>'lage'='zeus_arbetar') then
   raise exception '337 technical issue hid a requested analysis';
 end if;
 update zeus_projekt_underlag_ko set behovs=false where project_id=p;
 perform set_config('zeus.forstaelse_fn','',true);
 begin
  perform set_config('role','authenticated',true);
  if exists(select 1 from zeus_baslinjehinder_arenden_337) then raise exception '337 nonowner read issue';end if;
  raise exception using errcode='Z0337',message='reset_test_role';
 exception when sqlstate 'Z0337' then null;
 end;
 select uppdaterad_at into stamp from zeus_baslinjehinder_arenden_337 where project_id=p;
 select count(*) into n from zeus_agarbeslut where project_id=p;
 perform zeus_baslinjehinder_fraga_270(p);perform zeus_baslinjehinder_fraga_270(p);
 if (select count(*) from zeus_arende where kalla='baslinjehinder' and project_id=p and antal=1)<>1 then
   raise exception '337 repeated sweep duplicated or counted an unchanged information case';
 end if;
 if (select count(*) from zeus_agarbeslut where project_id=p)<>n or
 (select count(*) from zeus_baslinjehinder_arenden_337 where project_id=p)<>1 or
 (select uppdaterad_at from zeus_baslinjehinder_arenden_337 where project_id=p)<>stamp then raise exception '337 non-idempotent sweep';end if;
 if (select behovs from zeus_projekt_underlag_ko where project_id=p) or zeus_projekt_baslinje_godkand(p) then raise exception '337 automatic reading or Proceed';end if;
 -- Untrusted event text cannot be copied into the technical issue.
 insert into agent_events(task_id,event_type,data,created_at) values(t,'projektanalys_nekad',
 jsonb_build_object('project_id',p,'kod','P0001','orsak','private337value secret=not-for-the-issue'),clock_timestamp());
 perform zeus_baslinjehinder_fraga_270(p);
 if exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and orsak like '%private337value%') then raise exception '337 unsanitized reason';end if;
 -- Exercise the consumer's fallback if the sanitizer contract changes.
 foreach v in array array[0,1] loop
  begin
   execute format(
    'create or replace function zeus_projektanalys_nekad_orsak_319(p uuid, p_omgang int, p_kod text, p_meddelande text)
     returns text language sql stable set search_path = public as %L',
    case when v=0 then 'select null::text' else 'select left(''x'',0)' end
   );
   insert into agent_events(task_id,event_type,data,created_at) values(t,'projektanalys_nekad',
    jsonb_build_object('project_id',p,'kod','P0001'),clock_timestamp());
   perform zeus_baslinjehinder_fraga_270(p);
   if not exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p
    and orsak='Analysen avslutades med okänd felorsak.') then raise exception '337 missing fallback reason';end if;
   raise exception using errcode='Z0337',message='restore_sanitizer';
  exception when sqlstate 'Z0337' then null;
  end;
 end loop;
 select max(version)+1 into v from zeus_promptmallar where namn='projekt_baseline';
 insert into zeus_promptmallar(namn,version,text,sha256,kalla)
 select namn,v,text||E'\nProv337 ändrad mall',encode(sha256(convert_to(text||E'\nProv337 ändrad mall','UTF8')),'hex'),'Prov337 rollback'
 from zeus_promptmall('projekt_baseline');
 perform zeus_baslinjehinder_fraga_270(p);
 if not exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and status='redo_for_omprov') then raise exception '337 changed template not distinguished';end if;
 if (select count(*) from zeus_agarbeslut where project_id=p)<>n then raise exception '337 template change silently asked again';end if;
 -- An actual saved report must receive its ordinary Proceed question, never a missing-report question.
 perform set_config('zeus.forstaelse_fn','1',true);
 insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat,skapad_at)
 values(p,1,2,v,'vantar_svar','{}','{}','[]','{}',1,clock_timestamp()) returning id into a;
 perform set_config('zeus.forstaelse_fn','',true);
 b:=zeus_baslinjehinder_fraga_270(p);
 if b is null or not exists(select 1 from zeus_projektanalys where id=a and agarbeslut_id=b) then raise exception '337 saved report blocked';end if;
 if not exists(select 1 from jsonb_array_elements(zeus_projektens_lage()) l
   where l->>'project_id'=p::text and l->>'lage'='vantar_dig' and l->>'vem'='tobias') then
   raise exception '337 saved report did not preserve Proceed/Adjust status';
 end if;
 if not exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and status='lost') then raise exception '337 issue not closed after saved report';end if;
 if not exists(select 1 from zeus_arende where project_id=p and kalla='baslinjehinder' and status='lost') then
   raise exception '337 ordinary information case not resolved after a saved report';
 end if;
 -- A later failed replacement must prompt the owner after the earlier report used up the yes.
 perform set_config('zeus.forstaelse_fn','1',true);
 update zeus_projektanalys set status='justeras' where id=a;
 -- Adjust preserves the request number. Simulate its terminal replacement on that same request.
 update zeus_projekt_underlag_ko set omgang=3 where project_id=p;
 insert into agent_tasks(goal,workspace_id,status,created_at,completed_at)
 values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 3 mall '||v||' Prov337',ws,'failed',clock_timestamp(),clock_timestamp());
 perform set_config('zeus.forstaelse_fn','',true);
 b:=zeus_baslinjehinder_fraga_270(p);
 if not exists(select 1 from zeus_agarbeslut where id=b and status='vantar' and bunt='baslinjehinder270:'||p||':'||(select begaran from zeus_projekt_underlag_ko where project_id=p))
 then raise exception '337 inactive question suppressed the next baseline question';end if;
 if exists(select 1 from pg_proc x cross join(values('anon'),('authenticated'),('service_role'))r(n)
 where x.proname in('zeus_baslinjehinder_arende_337','zeus_baslinjehinder_signatur_337') and has_function_privilege(r.n,x.oid,'execute')) then raise exception '337 exposed helper';end if;
 if has_table_privilege('anon','zeus_baslinjehinder_arenden_337','select') or has_table_privilege('service_role','zeus_baslinjehinder_arenden_337','insert') then raise exception '337 exposed write';end if;
end $checks$;
rollback;
select '337: owner yes, real rejection, duplicate retirement, idempotence, safe reason, changed template, report and ACL passed' result;
