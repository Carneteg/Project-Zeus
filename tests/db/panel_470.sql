create or replace function pg_temp.prova_budget(p_rad uuid)
returns void language plpgsql as $$
declare
  t public.agent_tasks; i int; svar jsonb; uppdrag jsonb; pris numeric;
begin
  select * into strict t from public.agent_tasks where rad_id=p_rad and rad_roll='expert'
    order by rad_skill limit 1;
  update public.agent_tasks set status='running' where id=t.id;
  for i in 1..4 loop
    if not public.zeus_panel_sok_470(t.id,1) then raise exception 'Sökning % nekad',i; end if;
  end loop;
  if public.zeus_panel_sok_470(t.id,1) or public.zeus_panel_sok_470(t.id,0)
     or public.zeus_panel_sok_470(t.id,null)
     or public.zeus_panel_sok_470((select id from public.agent_tasks where rad_id=p_rad and rad_roll='domare'),1)
     or (select antal from public.zeus_panel_soktal_470 where rad_id=p_rad and skill=t.rad_skill) is distinct from 4
  then raise exception 'Sökgränsen eller expertbindningen föll'; end if;

  uppdrag:=jsonb_build_object('workspace_id',t.workspace_id,'task_id',t.id,
    'klass','skriva','provider','anthropic','model','claude-haiku-4-5','steg',1,
    'kritisk',false,'topp',false,'kostnad_sek',0.1);
  svar:=public.zeus_vaxel_reservera_324(uppdrag,gen_random_uuid()::text,repeat('a',64),1,gen_random_uuid());
  if svar#>>'{rad,id}' is null then raise exception 'Ingen växelreservation %',svar; end if;
  select kostnad_sek into strict pris from public.zeus_panel_kostnad_470
    where rad_id=p_rad and log_id=(svar#>>'{rad,id}')::uuid and status='reserverad';
  if pris<>0.1 then raise exception 'Fel reserverad kostnad'; end if;
  update public.zeus_vaxel_log set kostnad_sek=0.08,status='klar',web_search_requests=1
    where id=(svar#>>'{rad,id}')::uuid;
  select kostnad_sek into strict pris from public.zeus_panel_kostnad_470
    where rad_id=p_rad and log_id=(svar#>>'{rad,id}')::uuid and status='klar'
    and projekt_id is not distinct from (select panel_projekt_470 from public.zeus_rad where id=p_rad);
  if pris<>0.08 then raise exception 'Fel avräkning'; end if;

  -- Den andra reservationen ryms ensam, men inte tillsammans med de 8 örena.
  svar:=public.zeus_vaxel_reservera_324(uppdrag||'{"kostnad_sek":9.93}'::jsonb,
    gen_random_uuid()::text,repeat('b',64),1,gen_random_uuid());
  if svar is distinct from '{"panel_stop":true}'::jsonb
    or not exists(select from public.zeus_rad where id=p_rad and panel_paus_470 and panel_utfall_470='VÄNTA')
    or (select count(*) from public.zeus_panel_kort_470 where rad_id=p_rad and utlosare='kostnad')<>1
    or (select sum(kostnad_sek) from public.zeus_panel_kostnad_470 where rad_id=p_rad)<>0.08
  then raise exception 'Taket, pausen, bokföringen eller kortet föll %',svar; end if;
end $$;

do $$
declare ide uuid; rid uuid; t uuid;
begin
  if (select count(*) from public.zeus_selftest_panel_470() where ok)<>4
     or public.zeus_installning('panel.pa') is distinct from 'false'::jsonb then
    raise exception 'Självtest eller standardläge föll';
  end if;
  update zeus_installningar set varde='true' where nyckel='panel.pa';
  insert into zeus_ideer(workspace_id,titel,kort,kalla)
    select id,'Kontrollråd','{}','tobias' from zeus_workspaces where slug='zeus' returning id into ide;
  rid:=zeus_ide_rad_starta(ide);
  update agent_tasks set status='running' where rad_id=rid and rad_roll='expert';
  select id into strict t from agent_tasks where rad_id=rid and rad_skill='qa';
  if not zeus_panel_head_470(t,repeat('b',40)) or zeus_panel_head_470(t,repeat('c',40)) then
    raise exception 'Fel revisionslås';
  end if;
  perform pg_temp.prova_budget(rid);
  perform zeus_panel_kort_470(rid,'kostnad');
  if (select count(*) from zeus_panel_kort_470 where rad_id=rid)<>1 then
    raise exception 'Dubbelt kostnadskort';
  end if;
end $$;
update zeus_installningar set varde='1' where nyckel='rad.per_dygn';
do $$
declare p uuid; ide uuid; rid uuid; i int;
begin
  for i in 1..2 loop
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into board_projects(name,thesis,status,slug)
      values('Panelprov '||i,'Kontrollråd','aktiv','panelprov-'||i) returning id into p;
    insert into zeus_ideer(workspace_id,titel,kort,kalla,project_id)
      select id,'Kontrollråd','{}','tobias',p from zeus_workspaces where slug='zeus' returning id into ide;
    rid:=zeus_ide_rad_starta(ide);
    if not exists(select from zeus_rad where id=rid and panel_projekt_470=p) then
      raise exception 'Projektreferens saknas';
    end if;
    begin
      perform zeus_ide_rad_starta(ide);
      raise exception 'Dubbelt råd';
    exception when raise_exception then
      if sqlerrm not like '%projektets tak för råd%' then raise; end if;
    end;
  end loop;
end $$;

do $$
begin
  update zeus_model_prices set sek_per_mtok_in=11,sek_per_mtok_out=55,kontext_tak_tokens=200000,
    lang_kontext_troskel=100000,lang_kontext_faktor=5 where provider='anthropic' and model='claude-haiku-4-5';
  update zeus_installningar set varde='"0.1"' where nyckel='vaxel.websok_sek_per_sokning';
  if zeus_panel_maxpris_470('claude-haiku-4-5',3000,3) is distinct from 12.125 then
    raise exception 'Fel maxpris för sökresultat och lång kontext';
  end if;
end $$;
