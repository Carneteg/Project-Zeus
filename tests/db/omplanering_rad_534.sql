-- X7 efter 518, 519 och 532. Inga ersatta produktionsfunktioner.
\set ON_ERROR_STOP on
begin;
do $$
begin
  if current_database() !~ '^zeus_selftest_' then raise exception '534 kräver testdatabas'; end if;
end $$;
set local zeus.moln_dispatch_av = '1';
-- X7 har installerat beroendena utanför deras återställda provtransaktioner.
do $$
begin
  if (select count(*) from public.zeus_selftest_farre_fragor_532() where ok) <> 4 then
    raise exception '534: 532 saknas eller är inte grön';
  end if;
end $$;
-- Spara måltexten efter alla BEFORE INSERT-triggrar, före 367:s omskrivning.
create temp table insatt534(id uuid primary key, mal text) on commit drop;
create function pg_temp.las534() returns trigger language plpgsql as $$
begin
  insert into pg_temp.insatt534 values (new.id,new.goal);
  return new;
end $$;
create trigger las534 after insert on public.agent_tasks
  for each row when (new.goal like '[TEXTLÄGE] [BYGGPLAN %')
  execute function pg_temp.las534();

create function pg_temp.mutera534() returns trigger language plpgsql as $$
begin
  if new.event_type='byggplan_planering' and new.data ? 'planeringsrad_516' then
    case current_setting('prov534.fall',true)
      when 'felkod' then new.data := jsonb_set(new.data,'{planeringsrad_516}','["orderkrav"]');
      when 'feltext' then update agent_tasks set goal=goal || ' extra' where id=new.task_id;
      else null;
    end case;
  end if;
  return new;
end $$;
create trigger mutera534 before insert on public.agent_events
  for each row execute function pg_temp.mutera534();

create function pg_temp.prova534(fall text) returns void language plpgsql as $$
declare
  p uuid; pl uuid; o uuid; tk uuid; t uuid; k uuid; a uuid; b uuid;
  ao uuid; bo uuid; atask uuid; btask uuid; ide uuid; markor text;
  svar jsonb; mal text; kvitto jsonb; uppdrag uuid;
  vantat text; stycke text; langd int; ws uuid; gammal uuid;
  koder jsonb := '["ci_verifiering"]';
  gammalt constant text := 'Prov534KommentarTillPlanEtt';
  regler constant text := E'\n\nRegler: 1–20 delar i ordning.';
  rad text := E'\n\nBekräftade tekniska råd för planen:\n- Verifiera obligatorisk CI på den exakta kodversionen före leverans.';
begin
  update zeus_installningar set varde='0' where nyckel='bygge.utredning_max';
  update zeus_installningar set varde=to_jsonb(nyckel='bygge.planera_auto')
    where nyckel in ('bygge.planera_auto','nodstopp','flodesprov.aktiv','produktforslag.aktiv');
  perform set_config('zeus.byggorder_fn','1',true);
  foreach markor in array array['privat-510-alfa-https://example.invalid','privat-510-beta-kundnamn'] loop
    insert into board_projects (name, thesis, status, phase)
      values ('Prov 510 ' || gen_random_uuid(), markor, 'aktiv', 'Validering') returning id into p;
    -- Samma startunderlag som i 456:s tvåprojektsprov, även om 481 är installerad.
    if to_regclass('public.zeus_kartbeslut_481') is not null then
      insert into agent_tasks(goal,status,workspace_id) select 'Prov karta 510','completed',id
        from zeus_workspaces where slug='zeus' returning id into strict t;
      perform set_config('zeus.systemkarta_fn','1',true);
      insert into zeus_systemkartor(project_id,task_id,version,karta) values(p,t,1,
        '{"sammanfattning":"Prov av systemkarta","komponenter":[{"id":"sida","namn":"Startsida","lager":"gransnitt","status":"finns","kalla":"plattform.publicering","utforande":"automatiskt"}]}')
        returning id into k;
      perform set_config('zeus.systemkarta_fn','',true);
      insert into zeus_kartbeslut_481(karta_id) values(k);
      perform set_config('zeus.forstaelse_fn','1',true);
      insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat)
        values(p,1,1,1,'godkand','{}','{}','[]','{}',1);
      perform set_config('zeus.forstaelse_fn','',true);
      update board_projects set goal_target=5,goal_unit='besokare',goal_source='besok' where id=p;
    end if;
    insert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)
      select id,'Prov 516','{}','tobias','godkand',p from zeus_workspaces where slug='zeus' returning id into strict ide;
    insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,mandat,kommentar,kalla)
      values(p,ide,600,0,0,'{}','Prov 516','import');
    if fall='kommentar' then
      insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
        values(p,1,'[{"nr":1}]',1,repeat('4',64),'avslagen','Tidigare plan 534.',now()-interval '40 days')
        returning id into gammal;
      insert into zeus_agarbeslut(typ,rubrik,forklaring,vid_ja,vid_nej,project_id,byggplan_id,status,svar,svar_av,besvarad_at,kommentar,fragat_av)
        values('ovrigt','Prov 534','Tidigare plan.','Ja.','Nej.',p,gammal,'verkstalld','nej','agaren@prov.invalid',
               now()-interval '40 days',gammalt,'zeus');
    end if;
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at,klar_at)
      values(p,case when fall='kommentar' then 2 else 1 end,'[{"nr":1}]',10,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'godkand','Prov av generell lärdom 510.',now()-interval '31 days',null)
      returning id into pl;
    insert into zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,utfall)
      values(pl,p,1,'Del 1','Prov av generell lärdom 510.',array['klart'],array['test.txt'],10,'stoppad',markor)
      returning id into o;
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status)
      values ('[BYGGORDER ' || o || '] ' || markor,
        (select id from zeus_workspaces where slug='projekt'),'projekt',10,p,'bygg','pending') returning id into tk;
    perform set_config('zeus.projekt_fn','',true);
    update zeus_byggorder set task_id=tk where id=o;
    if a is null then a:=p; ao:=o; atask:=tk; elsif b is null then b:=p; bo:=o; btask:=tk; end if;
  end loop;
  perform set_config('zeus.byggorder_fn','',true);

  perform zeus_forsok_logga(atask,'{"resultat":"fel","fel":"CI är röd"}');
  if fall <> 'utan' then
    perform zeus_forsok_logga(btask,'{"resultat":"fel","fel":"CI är röd"}');
  end if;
  if exists(select from zeus_lardom_gemensamma_510() where kod='ci_verifiering') <> (fall <> 'utan') then
    raise exception '534: fel stöd för %',fall;
  end if;
  if fall='flera' then
    foreach tk in array array[atask,btask] loop
      perform zeus_forsok_logga(tk,'{"resultat":"fel","fel":"Ordern går inte att bygga"}');
    end loop;
    koder := '["ci_verifiering","orderkrav"]';
    rad := rad || E'\n- ' || public.zeus_lardom_regel_510('orderkrav');
  elsif fall='baslinje' then
    -- Historisk import som i 427. Triggrarna körs som vanligt vid själva omplaneringen.
    set local session_replication_role = replica;
    insert into zeus_projekt_forstaelse(project_id,kalla) values(a,'import');
    insert into zeus_malprofil(project_id,version,profil,gap,intakt_3m_sek,intakt_12m_sek,analys_id,kalla)
      select a,1,'{"karaktar":"Prov 534"}','[]',0,0,id,'agare' from zeus_projektanalys where project_id=a;
    set local session_replication_role = origin;
  elsif fall='omforsok' then
    select id into strict ws from zeus_workspaces where slug='zeus';
    insert into agent_tasks(goal,status,workspace_id) values('[TEXTLÄGE] [BYGGPLAN '||a||'] Prov 534','completed',ws)
      returning id into t;
    insert into agent_tasks(goal,status,workspace_id) values('Godtaget planförslag 534','completed',ws) returning id into tk;
    insert into agent_events(task_id,event_type,data) values
      (t,'byggplan_forslag_nekat','{"orsak":"Prov 534"}'),(tk,'byggplan_foreslagen','{}');
    insert into agent_events(event_type,data,created_at) values('modellval',
      jsonb_build_object('phase','ranking','klass','skriva','workspace_id',ws,'locked',false,
        'selected',jsonb_build_object('provider','openai','model','gpt-6-luna')),clock_timestamp());
    insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,kostnad_sek,exekverare)
      values(ws,t,'skriva','anthropic','claude-sonnet-5-5','reserverad',0.5,'selftest'),
            (ws,tk,'skriva','openai','gpt-6-luna','reserverad',0.5,'selftest');
    update zeus_vaxel_log set status='klar',tokens_in=10,tokens_out=10 where task_id in (t,tk);
  elsif fall in ('grans','over') then
    -- 425/524 kortar byggstoppen stegvis när målet växer. Mät om efter varje steg.
    for steg in 1..8 loop
      langd := length(zeus_byggplan_planeringsmal(a))+length(rad);
      exit when langd=8000+(fall='over')::int;
      update board_projects set name=repeat('x',length(name)+8000+(fall='over')::int-langd) where id=a;
    end loop;
    if length(zeus_byggplan_planeringsmal(a))+length(rad) is distinct from 8000+(fall='over')::int then
      raise exception '534: felaktig gränsfixtur';
    end if;
  end if;
  if fall='kommentar' and coalesce(strpos(zeus_byggplan_planeringsmal(a),gammalt),0)=0 then
    raise exception '534: äldre kommentar saknas före insert';
  end if;
  perform set_config('prov534.fall',fall,true);
  stycke := public.zeus_stopp_omplaneringsnot_367(a);
  svar := public.zeus_stopp_omplanera_367(ao);
  if fall in ('fore','feltext','felkod') then
    if svar->>'orsak' is distinct from (case when fall='fore'
         then 'planeringsmålet har okänd text efter 363:s svarsformat'
         else '534: råd, plan eller kvitto stämmer inte' end)
       or exists(select from agent_events where event_type='byggplan_planering' and data->>'project_id'=a::text) then
      raise exception '534: oväntat utfall för % %',fall,svar;
    end if;
  else
    if svar->>'atgard' is distinct from 'omplanering' then raise exception '534: % %',fall,svar; end if;
    uppdrag := (svar->>'uppdrag')::uuid;
    select t1.goal,e.data->'planeringsrad_516' into strict mal,kvitto
      from agent_tasks t1 join agent_events e on e.task_id=t1.id
     where e.event_type='byggplan_planering' and e.data->>'project_id'=a::text
       and t1.id=uppdrag and coalesce(e.data->>'via_fran',e.data->>'via')='stoppad_367';
    -- 427 placerar baslinjeblocket omedelbart före reglerna.
    select i.mal into strict vantat from pg_temp.insatt534 i where i.id=uppdrag;
    if stycke is null or strpos(vantat,regler)=0
       or strpos(vantat, '"uppskattad_sek": 50, "klass": "koda-liten"}]}')=0
       or mal is distinct from replace(vantat,regler,stycke || regler) then
      raise exception '534: hela målet efter 532 och 367 stämmer inte (%)',fall;
    end if;
    if (select count(*) from agent_events where event_type='byggplan_planering' and data->>'project_id'=a::text) <> 1
       or exists(select from agent_events where event_type='stopp367_fel' and data->>'project_id'=a::text)
       or strpos(mal,'Omplanering (367)')=0 or strpos(mal,'privat-510-beta')>0
       or (fall='kommentar' and (strpos(vantat,gammalt)>0 or strpos(mal,'Ägarens kommentar till förra förslaget:')>0))
       or (fall='baslinje' and (strpos(mal,'PROJEKTETS BASLINJE')=0 or strpos(mal,'Baslinjen: motiveringen')<strpos(mal,rad)))
       or (fall='omforsok' and (strpos(mal,'Omförsök (356)')=0 or strpos(mal,'Omförsök (356)')>strpos(mal,rad)))
       or (fall in ('utan','over') and (kvitto is not null or strpos(mal,'Bekräftade tekniska råd')>0))
       or (fall not in ('utan','over') and (kvitto is distinct from koder
         or length(mal)-length(replace(mal,rad,'')) <> length(rad))) then
      raise exception '534: fel omplanering eller rådsblock (%)',fall;
    end if;
  end if;
  raise exception using errcode='ZX534';
exception when sqlstate 'ZX534' then null;
end $$;
do $$
begin
  if to_regprocedure('public.zeus_selftest_omplanering_rad_534()') is not null then
    raise exception '534: eget självtest kvar före installation';
  end if;
end $$;
select pg_temp.prova534('fore');
\ir ../../supabase/migrations/534_omplanering_rad.sql
select pg_temp.prova534('utan');
select pg_temp.prova534('kommentar');
select pg_temp.prova534('flera');
select pg_temp.prova534('grans');
select pg_temp.prova534('over');
select pg_temp.prova534('baslinje');
select pg_temp.prova534('omforsok');
select pg_temp.prova534('feltext');
select pg_temp.prova534('felkod');
select pg_temp.prova534('med');
\ir ../../supabase/rollback/534_omplanering_rad.sql
do $$
begin
  if to_regprocedure('public.zeus_selftest_omplanering_rad_534()') is not null then
    raise exception '534: eget självtest kvar före installation';
  end if;
end $$;
select pg_temp.prova534('fore');
\ir ../../supabase/migrations/534_omplanering_rad.sql
select pg_temp.prova534('med');
rollback;
