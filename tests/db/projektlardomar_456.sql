-- Kör både med 456 och efter säker återställning, i en kastbar PG16-bas.
\set ON_ERROR_STOP on
begin;
do $prov$
declare
  p uuid;
  pl uuid;
  o uuid;
  t uuid;
  k uuid;
  a uuid;
  b uuid;
  markor text;
  mal text;
  lar text;
begin
  if current_database() !~ '^zeus_selftest_' then raise exception 'Kräver testdatabas'; end if;
  perform set_config('zeus.byggorder_fn','1',true);
  foreach markor in array array['test456-alfa','test456-beta'] loop
    insert into board_projects (name, thesis, status, phase)
      values ('Prov 456 ' || gen_random_uuid(), 'Syntetisk tes.', 'aktiv', 'Validering') returning id into p;
    -- I den sena kedjan gäller 481 även för underkända ordrar. Ge varje
    -- provprojekt eget underlag enligt 481:s självtest, med grinden kvar.
    if to_regclass('public.zeus_kartbeslut_481') is not null then
      insert into agent_tasks(goal,status,workspace_id) select 'Prov karta 456','completed',id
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
      if not exists (select from zeus_projektstart_481 where project_id=p
                     and karta and baslinje and matpunkt and not redan_i_drift) then
        raise exception '456: provprojektet saknar giltigt startunderlag för 481';
      end if;
    end if;
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
      values(p,1,'[{"nr":1}]',10,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'godkand','Prov av isolering 456.',now())
      returning id into pl;
    insert into zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,utfall)
      values(pl,p,1,'Del 1','Prov av isolering 456.',array['klart'],array['test.txt'],10,'underkand',markor)
      returning id into o;
    if zeus_bygg_lardomar(p,5,o) is not null then raise exception '456: undantagen order'; end if;
    if a is null then a := p; else b := p; end if;
  end loop;
  perform set_config('zeus.byggorder_fn','',true);
  perform set_config('zeus.prov456',b::text,true);
  if zeus_bygg_lardomar(null,5) is not null or zeus_bygg_lardomar(gen_random_uuid(),5) is not null
     or zeus_byggplan_planeringsmal(null) is not null then raise exception '456: urval utan projekt'; end if;
  foreach p in array array[a,b] loop
    markor := case when p=a then 'test456-alfa' else 'test456-beta' end;
    lar := zeus_bygg_lardomar(p,5);
    mal := zeus_byggplan_planeringsmal(p);
    if lar is distinct from '- ' || markor or mal is null or length(mal)>8000
       or strpos(mal, E'Lärdomar från tidigare byggordrar (detta projekt):\n- ' || markor)=0
       or strpos(mal,case when p=a then 'test456-beta' else 'test456-alfa' end)>0 then
      raise exception '456: fel lärdom i planeringsmålet';
    end if;
  end loop;
end $prov$;
-- Även en giltig UUID från ett annat projekt ska stoppas före SQL-anropet.
set local role service_role;
do $nekad$
begin
  begin
    perform public.zeus_bygg_lardomar(current_setting('zeus.prov456')::uuid,5);
    raise exception '456: direktläsning tillåten';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_byggplan_planeringsmal(current_setting('zeus.prov456')::uuid);
    raise exception '456: direkt planmål tillåtet';
  exception when insufficient_privilege then null; end;
end $nekad$;
rollback;
