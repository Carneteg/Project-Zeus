-- 470. Utöka 167:s råd. Ingen ny kö, inget externt start-RPC.
-- Ägaren behöver godkänna både inställningarna och arbetsytorna innan drift.
create table public.zeus_panel_fore_470 (
  nyckel text primary key, fore jsonb not null, efter text
);
alter table public.zeus_panel_fore_470 enable row level security;
revoke all on public.zeus_panel_fore_470 from public,anon,authenticated,service_role;
insert into public.zeus_panel_fore_470
  select nyckel,to_jsonb(i),null from public.zeus_installningar i where nyckel='rad.max_skills'
  union all select id,to_jsonb(tillatna_arbetsytor),null from public.zeus_rad_skills where roll in ('domare','board');

update public.zeus_installningar set max=9,varde='9',standard='9',
  beskrivning='Högst nio skills inklusive Domaren. The board är separat.'
  where nyckel='rad.max_skills';
insert into public.zeus_installningar(nyckel,varde,standard,typ,min,max,enhet,beskrivning) values
  ('panel.pa','false','false','bool',null,null,null,'Tobias aktiverar specialistpanelen i idérådet.'),
  ('panel.tak_kr_per_runda','10','10','heltal',0,10,'kr','Högsta sammanlagda kostnad för en panelrunda.');
-- Frys listan över tillåtna arbetsytor vid installation. Framtida ytor behöver eget godkännande.
update public.zeus_rad_skills s set tillatna_arbetsytor=array(
  select unnest(s.tillatna_arbetsytor) union
  select w.slug from public.zeus_workspaces w where w.status='aktiv'
    and exists(select from public.board_projects p where p.workspace_id=w.id) order by 1
) where s.panel_version_469 is not null or s.roll in ('domare','board');

alter table public.zeus_rad
  add column panel_470 boolean not null default false,
  add column panel_projekt_470 uuid,
  add column panel_start_470 text check(panel_start_470 in ('schema','grind','människa')),
  add column panel_head_470 text check(panel_head_470 ~ '^[0-9a-f]{40}$'),
  add column panel_paus_470 boolean not null default false,
  add column panel_utfall_470 text check(panel_utfall_470 in ('KÖR','ÄNDRA','VÄNTA')),
  add column panel_rapport_470 jsonb;
create index zeus_panel_dygn_470 on public.zeus_rad(panel_projekt_470,created_at) where panel_470;

-- Lås källorna före byte och spara de faktiska definitionerna för återställning.
do $kallor$
declare r record;
begin
  for r in select * from (values
    ('zeus_ide_rad_starta','9b864dc49b279b73a98bcc2fd6b3afd5'),
    ('zeus_rad_dygnsgrind','49d2d4366cdc53ee15bbf33590d6b563'),
    ('zeus_rad_skapa','e656f1a7c3befd3833edea9c14c62a4b')
  ) v(namn,sha) loop
    insert into public.zeus_panel_fore_470(nyckel,fore)
      select r.namn,to_jsonb(pg_get_functiondef(oid)) from pg_proc
      where pronamespace='public'::regnamespace and proname=r.namn and md5(prosrc)=r.sha;
    if not found then raise exception '470: okänd definition för %',r.namn; end if;
  end loop;
end $kallor$;

-- Separera projektets dygnstak från övriga projekt i samma arbetsyta.
-- Behåll 167:s lås och räknare för Zeus och vanliga råd.
do $grind$
declare d text; ny text;
begin
  d:=pg_get_functiondef('public.zeus_rad_dygnsgrind(uuid)'::regprocedure);
  ny:=replace(d,'  -- Installerade självtester', $del$
  if nullif(current_setting('zeus.panel_projekt',true),'') is not null then
    perform pg_advisory_xact_lock(hashtextextended(current_setting('zeus.panel_projekt')||':'||v_dag::text,167));
    if (select count(*) from public.zeus_rad where panel_470
          and panel_projekt_470=current_setting('zeus.panel_projekt')::uuid
          and (created_at at time zone 'Europe/Stockholm')::date=v_dag)>=per_dygn then
      raise exception 'zeus_spärr: projektets tak för råd är nått (rad.per_dygn)';
    end if;
    return;
  end if;
  -- Installerade självtester$del$);
  if ny=d then raise exception '470: dygnsgrinden saknas'; end if;
  execute replace(ny,'where workspace_id = p_ws','where workspace_id = p_ws and panel_projekt_470 is null');

  -- Panelens experter är inaktiva i det fria skillvalet även när panelen är på.
  d:=pg_get_functiondef('public.zeus_rad_skapa(uuid,text,text[],uuid)'::regprocedure);
  ny:=replace(d,$s$and roll = 'expert' and aktiv$s$,
    $s$and roll = 'expert' and (aktiv or (panel_version_469=1 and current_setting('zeus.panel_start',true)='1'))$s$);
  if ny=d then raise exception '470: skillkontrollen saknas'; end if;
  execute ny;
end $grind$;

create or replace function public.zeus_ide_rad_starta(p_ide uuid,p_tillagg text default null)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare
  i public.zeus_ideer;
  ws public.zeus_workspaces;
  experter text[];
  board public.zeus_rad_skills;
  rad jsonb;
  v_rad uuid;
  panel boolean := public.zeus_installning('panel.pa')='true'::jsonb;
  startare text;
  anrop text;
begin
  select * into strict i from public.zeus_ideer where id=p_ide;
  select * into strict ws from public.zeus_workspaces where id=i.workspace_id;
  select array_agg(id order by id) into experter from public.zeus_rad_skills
    where roll='expert' and ws.slug=any(tillatna_arbetsytor)
      and case when panel then panel_version_469=1 else aktiv end;
  if experter is null then raise exception 'zeus_spärr: inga aktiva skills att analysera idén med'; end if;
  select * into board from public.zeus_rad_skills
    where roll='board' and aktiv and ws.slug=any(tillatna_arbetsytor);
  if not found then raise exception 'zeus_spärr: The board saknas i katalogen'; end if;
  if panel then
    if cardinality(experter)<>8 or cardinality(experter)+1 >
       (public.zeus_installning('rad.max_skills')#>>'{}')::int then
      raise exception 'zeus_spärr: panelen kräver åtta experter och Domaren';
    end if;
    get diagnostics anrop=pg_context;
    startare:=case when anrop like '%zeus_ide_auto_rond(%' then 'grind'
                   when public.zeus_request_role()='authenticated' then 'människa'
                   when i.bevakning_task_id is not null then 'schema' else 'grind' end;
    perform set_config('zeus.panel_projekt',coalesce(i.project_id::text,''),true);
    perform set_config('zeus.panel_start','1',true);
  end if;
  perform public.zeus_rad_dygnsgrind(ws.id);
  rad:=public.zeus_rad_skapa(ws.id,public.zeus_ide_fraga(p_ide,p_tillagg),experter,null);
  perform set_config('zeus.panel_projekt','',true);
  perform set_config('zeus.panel_start','',true);
  v_rad:=(rad->>'rad_id')::uuid;
  perform set_config('zeus.rad_fn','1',true);
  update public.zeus_rad set ide_id=p_ide,panel_470=panel,panel_start_470=startare,
    panel_projekt_470=case when panel then i.project_id end where id=v_rad;
  insert into public.agent_tasks(goal,workspace_id,source,rad_id,rad_roll,rad_skill)
    values('[RÅD-BOARD] '||left(i.titel,300),ws.id,'rad',v_rad,'board',board.id);
  perform set_config('zeus.rad_fn','',true);
  return v_rad;
end $$;

-- Behåll 073:s interna startväg även vid ominstallation.
revoke execute on function public.zeus_ide_rad_starta(uuid,text) from public,anon,authenticated,service_role;

update public.zeus_panel_fore_470 s set efter=md5(pg_get_functiondef(p.oid))
  from pg_proc p where p.pronamespace='public'::regnamespace and p.proname=s.nyckel;

-- Rådets id är körnings-id. Första arbetaren låser revisionen före första anrop.
create function public.zeus_panel_head_470(p_task uuid,p_head text)
returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
declare
  fore text:=coalesce(current_setting('zeus.rad_fn',true),'');
  ok boolean;
begin
  if p_head is null or p_head !~ '^[a-f0-9]{40}$'
     or public.zeus_installning('panel.pa') is distinct from 'true'::jsonb then return false; end if;
  perform set_config('zeus.rad_fn','1',true);
  update public.zeus_rad r set panel_head_470=p_head from public.agent_tasks t
    where t.id=p_task and t.status in ('running','claimed') and t.rad_id=r.id
      and r.panel_470 and not r.panel_paus_470 and t.workspace_id=r.workspace_id
      and (r.panel_head_470 is null or r.panel_head_470=p_head);
  ok:=found;
  perform set_config('zeus.rad_fn',fore,true);
  return ok;
end $$;
revoke all on function public.zeus_panel_head_470(uuid,text) from public,anon,authenticated;
grant execute on function public.zeus_panel_head_470(uuid,text) to service_role;

-- Projekt före idé. Även mellan samtidiga rundor kan bara en fråga skapas per utlösare.
create table public.zeus_panel_kort_470 (
  scope_id uuid not null, utlosare text not null, rad_id uuid not null references public.zeus_rad(id),
  kort_id uuid references public.zeus_agarbeslut(id), primary key(scope_id,utlosare)
);
alter table public.zeus_panel_kort_470 enable row level security;
revoke all on public.zeus_panel_kort_470 from public,anon,authenticated,service_role;
grant select on public.zeus_panel_kort_470 to service_role;

create function public.zeus_panel_kort_470(p_rad uuid,p_utlosare text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare
  r public.zeus_rad;
  scope uuid;
  kort uuid;
  kat text;
begin
  select * into strict r from public.zeus_rad where id=p_rad and panel_470;
  scope:=coalesce(r.panel_projekt_470,r.ide_id);
  kat:=case p_utlosare when 'kostnad' then 'budget_over_mandat' when 'bk_b_3' then 'pengar_in'
        when 'bk_b_5' then 'avtal' when 'bk_b_6' then 'personuppgifter' else 'juridik' end;
  if p_utlosare in ('bk_b_3','bk_b_5','bk_b_6') and exists(
    select from public.zeus_agarbeslut where project_id=r.panel_projekt_470
      and kategori=kat and status in ('ja','verkstalld')) then return; end if;
  insert into public.zeus_panel_kort_470(scope_id,utlosare,rad_id)
    values(scope,p_utlosare,p_rad) on conflict do nothing;
  if not found then return; end if;
  insert into public.zeus_agarbeslut(typ,fragat_av,project_id,kategori,rubrik,forklaring,vid_ja,vid_nej,detaljer)
    values('ovrigt','panel',r.panel_projekt_470,kat,
      case when p_utlosare='kostnad' then 'Panelen pausades vid kostnadstaket'
           else 'Panelen behöver ägarens beslut om '||replace(p_utlosare,'_',' ') end,
      'Granska rundan '||p_rad||'. '||case
       when p_utlosare like 'individuell_%' or p_utlosare='tillstandsplikt' then 'Kräver jurist: ja. Inhämta juridisk granskning.'
       when p_utlosare='kostnad' then 'Kontrollera kostnaden och besluta om ett nytt försök inom budget.'
       else 'Kräver jurist: nej. Kontrollera beläggen och ange villkor för fortsatt arbete.' end
      ||' Utan beslut väntar arbetet. Rekommendation: avvakta tills bristen är utredd.',
      'Pröva frågan igen inom gällande mandat. Ingen automatisk publicering.',
      'Låt arbetet vänta.',left((select jsonb_agg(f)::text from jsonb_array_elements(r.panel_rapport_470->'raknade') f
        where f->>'kategori'=p_utlosare),20000))
    returning id into kort;
  if kort is null then raise exception '470: ägarkortet routades inte till ägaren'; end if;
  update public.zeus_panel_kort_470 set kort_id=kort where scope_id=scope and utlosare=p_utlosare;
end $$;
revoke all on function public.zeus_panel_kort_470(uuid,text) from public,anon,authenticated,service_role;

-- Körs före 061 och 073:s frysning. Fel i en expert får inte dölja övrigas fynd.
create function public.zeus_panel_frys_470()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare
  r public.zeus_rad;
  expert record;
  lista jsonb;
  fynd jsonb:='[]';
  rapport jsonb;
  fel text[]:='{}';
  kod text;
  u text;
  fore text:=coalesce(current_setting('zeus.rad_fn',true),'');
begin
  if old.rad_id is null then return new; end if;
  select * into r from public.zeus_rad where id=old.rad_id and panel_470 for update;
  if not found then return new; end if;
  if old.status='completed' and (new.result,new.status) is distinct from (old.result,old.status) then
    raise exception 'zeus_spärr: låst panelsvar';
  end if;
  if new.rad_roll='expert' then
    if r.panel_rapport_470 is not null and (new.result,new.status) is distinct from (old.result,old.status) then
      raise exception 'zeus_spärr: panelrapporten är redan fryst';
    end if;
    return new;
  end if;
  if new.status not in ('completed','failed','cancelled','done_test') or old.status=new.status then return new; end if;
  if new.rad_roll='domare' and r.panel_rapport_470 is null then
    for expert in
      select s,t.status,t.result from unnest(r.skills) s
      left join public.agent_tasks t on t.rad_id=r.id and t.rad_roll='expert' and t.rad_skill=s
    loop
      if expert.status is distinct from 'completed' then
        fel:=array_append(fel,'Ofullständigt svar från '||expert.s);
        continue;
      end if;
      begin
        lista:=expert.result::jsonb;
      exception when data_exception then lista:=null;
      end;
      if jsonb_typeof(lista) is distinct from 'array' then
        fel:=array_append(fel,'Ogiltig fyndlista från '||expert.s);
      elsif exists(select from jsonb_array_elements(lista) f where f->>'roll' is distinct from expert.s) then
        fel:=array_append(fel,'Fel avsändarroll från '||expert.s);
      else
        fynd:=fynd||lista;
      end if;
    end loop;
    if new.status<>'completed' or r.panel_head_470 is null or r.panel_paus_470
       or public.zeus_installning('panel.pa') is distinct from 'true'::jsonb then
      fel:=array_append(fel,'Rundan är pausad eller ofullständig');
    end if;
    rapport:=public.zeus_panel_bedom_469(fynd);
    if cardinality(fel)>0 then
      rapport:=rapport||jsonb_build_object('utfall','VÄNTA','fel',(rapport->'fel')||to_jsonb(fel));
    end if;
    perform set_config('zeus.rad_fn','1',true);
    update public.zeus_rad set panel_rapport_470=rapport,panel_utfall_470=rapport->>'utfall'
      where id=r.id returning * into r;
    perform set_config('zeus.rad_fn',fore,true);
    for u in select jsonb_array_elements_text(rapport->'utlosare') loop
      perform public.zeus_panel_kort_470(r.id,u);
    end loop;
  end if;
  if new.status='completed' then
    kod:=case when r.panel_paus_470 or r.panel_rapport_470 is null
              or public.zeus_installning('panel.pa') is distinct from 'true'::jsonb
              then 'VÄNTA' else coalesce(r.panel_utfall_470,'VÄNTA') end;
    -- zeus_utlatande_kod läser första koden ur texten. Modellens prosa är bara underlag.
    new.result:=left(kod||E' (databasens panelutfall)\n'||coalesce(new.result,''),20000);
  end if;
  return new;
end $$;
revoke all on function public.zeus_panel_frys_470() from public,anon,authenticated,service_role;
create trigger panel_frys_470 before update of status,result on public.agent_tasks
  for each row when (old.rad_id is not null) execute function public.zeus_panel_frys_470();
-- Räkna beviljade sökningar före transport. Även tappade svar förbrukar plats.
create table public.zeus_panel_soktal_470 (
  rad_id uuid not null references public.zeus_rad(id),
  skill text not null,
  antal int not null check (antal between 1 and 4),
  primary key (rad_id,skill)
);
-- En rad per anrop. Avräkningen ersätter reservationen, även vid omförsök.
-- Globaltaket debiteras som tidigare via växelloggen, aldrig en andra gång.
create table public.zeus_panel_kostnad_470 (
  log_id uuid primary key references public.zeus_vaxel_log(id),
  rad_id uuid not null references public.zeus_rad(id),
  projekt_id uuid,
  kostnad_sek numeric(12,4) not null check(kostnad_sek >= 0),
  status text not null
);
create index zeus_panel_kostnad_rad_470 on public.zeus_panel_kostnad_470(rad_id);
create index zeus_panel_kostnad_projekt_470 on public.zeus_panel_kostnad_470(projekt_id);
alter table public.zeus_panel_soktal_470 enable row level security;
alter table public.zeus_panel_kostnad_470 enable row level security;
revoke all on public.zeus_panel_soktal_470,public.zeus_panel_kostnad_470 from public,anon,authenticated,service_role;
grant select on public.zeus_panel_soktal_470,public.zeus_panel_kostnad_470 to service_role;

create function public.zeus_panel_sok_470(p_task uuid,p_antal int)
returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
declare v_rad uuid; v_skill text;
begin
  if p_antal is null or p_antal not between 1 and 4 or
     public.zeus_installning('panel.pa') is distinct from 'true'::jsonb then return false; end if;
  select r.id,t.rad_skill into v_rad,v_skill
  from public.agent_tasks t join public.zeus_rad r on r.id=t.rad_id
  where t.id=p_task and t.rad_roll='expert' and t.rad_skill=any(r.skills)
    and t.status in ('running','claimed') and t.workspace_id=r.workspace_id
    and r.panel_470 and r.panel_head_470 is not null and not r.panel_paus_470
  for update of r;
  if not found then return false; end if;
  insert into public.zeus_panel_soktal_470 as s values(v_rad,v_skill,p_antal)
    on conflict (rad_id,skill) do update set antal=s.antal+excluded.antal
    where s.antal+excluded.antal <= 4;
  return found;
end $$;
revoke all on function public.zeus_panel_sok_470(uuid,int) from public,anon,authenticated;
grant execute on function public.zeus_panel_sok_470(uuid,int) to service_role;

create function public.zeus_panel_paus_470(p_rad uuid)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare fore text:=coalesce(current_setting('zeus.rad_fn',true),'');
begin
  perform set_config('zeus.rad_fn','1',true);
  update public.zeus_rad set panel_paus_470=true,panel_utfall_470='VÄNTA'
    where id=p_rad and panel_470 and not panel_paus_470;
  if found then perform public.zeus_panel_kort_470(p_rad,'kostnad'); end if;
  perform set_config('zeus.rad_fn',fore,true);
end $$;
revoke all on function public.zeus_panel_paus_470(uuid) from public,anon,authenticated,service_role;

create function public.zeus_panel_budget_470()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare
  v_rad uuid; v_projekt uuid; v_tak numeric; v_budget numeric; v_startad boolean;
  v_roll text; v_status text; v_paus boolean; v_summa numeric;
begin
  if new.task_id is null or new.status='hoppad' then return new; end if;
  select r.id,t.rad_roll,t.status into v_rad,v_roll,v_status from public.agent_tasks t
    join public.zeus_rad r on r.id=t.rad_id where t.id=new.task_id and r.panel_470;
  if not found then return new; end if;
  -- Samma delade lås som 324 och ordinarie reservgrind, även vid direkt INSERT.
  perform public.zeus_budget_globalt_lasa();
  select panel_projekt_470,panel_head_470 is not null,panel_paus_470
    into strict v_projekt,v_startad,v_paus from public.zeus_rad where id=v_rad for update;
  if tg_op='INSERT' and (not v_startad or v_paus or v_status not in ('running','claimed')
    or public.zeus_installning('panel.pa') is distinct from 'true'::jsonb
    or (v_roll='expert' and new.klass is distinct from 'skriva')) then
    raise exception 'zeus_spärr: panelen är inte körbar';
  end if;
  v_tak := coalesce((public.zeus_installning('panel.tak_kr_per_runda')#>>'{}')::numeric,0);
  if v_projekt is not null then
    select budget_verktyg_sek into v_budget from public.zeus_projektmandat
      where project_id=v_projekt for share;
  end if;
  -- Behåll kostnaden vid osäkerhet. Vid UPDATE jämförs hela den nya summan
  -- utan att den tidigare reservationen för samma logg räknas en gång till.
  select coalesce(sum(kostnad_sek),0)+new.kostnad_sek into v_summa
    from public.zeus_panel_kostnad_470 where rad_id=v_rad and log_id<>new.id;
  if v_summa>least(v_tak,10) or (v_projekt is not null and
     (v_budget is null or new.kostnad_sek+(select coalesce(sum(kostnad_sek),0)
       from public.zeus_panel_kostnad_470 where projekt_id=v_projekt and log_id<>new.id)>v_budget)) then
    if tg_op='INSERT' then raise exception 'budget_spärr: panelens rundtak eller projektets verktygsbudget'; end if;
    -- En redan uppkommen kostnad bokförs även om den blev högre än reserverat.
    perform public.zeus_panel_paus_470(v_rad);
  end if;
  return new;
end $$;
revoke all on function public.zeus_panel_budget_470() from public,anon,authenticated,service_role;
create trigger panel_budget_470 before insert or update of kostnad_sek,status on public.zeus_vaxel_log
  for each row execute function public.zeus_panel_budget_470();

create function public.zeus_panel_bokfor_470()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if new.task_id is null or new.status='hoppad' then return new; end if;
  insert into public.zeus_panel_kostnad_470(log_id,rad_id,projekt_id,kostnad_sek,status)
    select new.id,r.id,r.panel_projekt_470,new.kostnad_sek,new.status from public.agent_tasks t
    join public.zeus_rad r on r.id=t.rad_id where t.id=new.task_id and r.panel_470
    on conflict (log_id) do update set kostnad_sek=excluded.kostnad_sek,status=excluded.status;
  return new;
end $$;
revoke all on function public.zeus_panel_bokfor_470() from public,anon,authenticated,service_role;
create trigger panel_bokfor_470 after insert or update of kostnad_sek,status on public.zeus_vaxel_log
  for each row execute function public.zeus_panel_bokfor_470();

-- Ett undantag över RPC-gränsen skulle också rulla tillbaka pausen och kortet.
-- 324:s ordinarie reservering rullas därför tillbaka i ett delblock före pausen.
do $adapter$
declare
  fn regprocedure := 'public.zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)'::regprocedure;
  src text; ny text;
begin
  select prosrc into strict src from pg_proc where oid=fn;
  if md5(src)<>'e518ab3eecaab6adecabdebc39fa4fff' then raise exception '470: okänd betaladapter 324'; end if;
  ny:=left(src,-4)||$t$exception when raise_exception then
  if sqlerrm not like 'budget_spärr:%' or not exists(
    select 1 from public.agent_tasks t join public.zeus_rad z on z.id=t.rad_id
    where t.id=r.task_id and z.panel_470 and z.workspace_id=r.workspace_id
  ) then raise; end if;
  perform public.zeus_panel_paus_470((select t.rad_id from public.agent_tasks t where t.id=r.task_id));
  return jsonb_build_object('panel_stop',true);
end $t$;
  execute replace(pg_get_functiondef(fn),src,ny);
  if (select md5(prosrc) from pg_proc where oid=fn)<>'6578fc43cfbf13f1ba33eb7434bd202c' then raise exception '470: oväntad adapter'; end if;
end $adapter$;
create function public.zeus_selftest_panel_470()
returns table(test text,ok boolean,detalj text) language plpgsql security definer
set search_path=public,pg_temp as $$
declare f jsonb:='[{"roll":"qa","kategori":"kvalitet","objekt":"mall","allvar":"stoppar","påstående":"Ofullständig vy","belägg":"vy.html:4","beläggtyp":"fil_rad","verifieringsgrad":"verifierat","åtgärd":"Rätta vyn","prov":"Läs vyn"}]';
begin
  test:='Åtta versionsbundna experter';
  ok:=(select count(*)=8 and bool_and(sha=encode(sha256(convert_to(text,'UTF8')),'hex'))
       from public.zeus_rad_skills where panel_version_469=1);
  return next;
  test:='Ett styrkt stopp kan inte röstas bort';
  ok:=public.zeus_panel_bedom_469(f)->>'utfall'='ÄNDRA'; return next;
  test:='Inga fynd eller fel';
  ok:=public.zeus_panel_bedom_469('[]')->>'utfall'='KÖR'; return next;
  test:='Ingen publik skrivväg till panelkvitton';
  ok:=not has_function_privilege('authenticated','public.zeus_panel_head_470(uuid,text)','execute')
      and not has_table_privilege('service_role','public.zeus_panel_kostnad_470','insert')
      and not has_function_privilege('anon','public.zeus_panel_sok_470(uuid,int)','execute');
  return next;
end $$;
revoke all on function public.zeus_selftest_panel_470() from public,anon,authenticated,service_role;

-- Sökresultaten tillför fakturerad indata efter att frågan skickats.
-- Återanvänd kontexttak, långkontextpris och avrundning i 146 före reservationen.
create function public.zeus_panel_maxpris_470(p_model text,p_tokens int,p_antal int)
returns numeric language sql stable security definer set search_path=public,pg_temp as $$
  select (public.zeus_vaxel_research_worst('anthropic',p_model,p_tokens,p_antal)->>'worst_sek')::numeric
    where p_antal between 1 and 4 and public.zeus_installning('panel.pa')='true'::jsonb
$$;
revoke all on function public.zeus_panel_maxpris_470(text,int,int) from public,anon,authenticated;
grant execute on function public.zeus_panel_maxpris_470(text,int,int) to service_role;
