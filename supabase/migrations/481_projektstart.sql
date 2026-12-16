-- 481 G-S. 123 och 127 lagrar versioner, men inget godkännande.
-- Bara ägaren får kvittera en specifik färdig projektkarta.
create table public.zeus_kartbeslut_481 (
  karta_id uuid primary key references public.zeus_systemkartor(id),
  status text not null default 'godkand' check (status='godkand'),
  beslutad_at timestamptz not null default now()
);
alter table public.zeus_kartbeslut_481 enable row level security;
revoke all on public.zeus_kartbeslut_481 from public,anon,authenticated,service_role;
grant select,insert(karta_id) on public.zeus_kartbeslut_481 to authenticated;
create policy agare_las_481 on public.zeus_kartbeslut_481 for select to authenticated using (public.is_admin());
create policy agare_karta_481 on public.zeus_kartbeslut_481 for insert to authenticated
with check (public.is_admin() and exists (
  select from public.zeus_systemkartor k join public.agent_tasks t on t.id=k.task_id
  where k.id=karta_id and k.project_id is not null and t.status='completed'));

-- Fryst undantag. En publicering efter installation ger inget frikort.
create table public.zeus_redan_i_drift_481 (project_id uuid primary key);
alter table public.zeus_redan_i_drift_481 enable row level security;
revoke all on public.zeus_redan_i_drift_481 from public,anon,authenticated,service_role;
grant select on public.zeus_redan_i_drift_481 to authenticated;
create policy agare_drift_481 on public.zeus_redan_i_drift_481 for select to authenticated using (public.is_admin());
insert into public.zeus_redan_i_drift_481
select project_id from public.zeus_projektbyggen where publicerad_at is not null
union select project_id from public.zeus_projekt_infra where sjalv and status='klar';

-- Samma underlag för synligt hinder och beslut. Läsningen överlever en nekad transaktion.
create view public.zeus_projektstart_481 with (security_invoker=true) as
select p.id project_id,p.name projekt,k.id karta_id,
       coalesce(k.status='completed' and d.status='godkand',false) karta,
       coalesce(a.status='godkand',false) baslinje,
       coalesce(p.goal_target>0 and p.goal_unit is not null and p.goal_source is not null,false)
         or m.project_id is not null as matpunkt,
       m.project_id is not null as matkontrakt,
       r.project_id is not null as redan_i_drift
from public.board_projects p
left join lateral (select s.id,t.status from public.zeus_systemkartor s
  left join public.agent_tasks t on t.id=s.task_id where s.project_id=p.id
  order by s.version desc limit 1) k on true
left join public.zeus_kartbeslut_481 d on d.karta_id=k.id
left join lateral (select status from public.zeus_projektanalys where project_id=p.id
  order by version desc limit 1) a on true
left join public.zeus_projektmandat m on m.project_id=p.id
  and btrim(m.primart_matt)<>'' and btrim(m.mal)<>''
  and jsonb_typeof(m.matkontrakt)='object' and btrim(m.matkontrakt->>'kalla')<>''
left join public.zeus_redan_i_drift_481 r on r.project_id=p.id;

create view public.zeus_projektstarthinder_481 with (security_invoker=true) as
select s.*, 'agaren'::text as ansvarig,
  concat_ws('. ',case when not karta then 'Färdigställ och godkänn senaste systemkartan' end,
    case when not baslinje then 'Granska och godkänn baslinjen' end,
    case when not matpunkt then 'Ange mål, enhet och mätkälla' end) as nasta_steg
from public.zeus_projektstart_481 s join public.board_projects p on p.id=s.project_id
where p.closed_at is null and p.status<>'dödad' and not (karta and baslinje and matpunkt);
revoke all on public.zeus_projektstart_481,public.zeus_projektstarthinder_481 from public,anon,authenticated,service_role;
grant select on public.zeus_projektstart_481,public.zeus_projektstarthinder_481 to authenticated;

create function public.zeus_projektstart_grind_481() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
declare p uuid; s zeus_projektstart_481; matt boolean; kontext text;
begin
  if tg_table_name='board_projects' then
    if new.phase is distinct from 'Bygge' or (tg_op='UPDATE' and old.phase='Bygge') then return new; end if;
    p:=new.id;
    matt:=new.goal_target>0 and new.goal_unit is not null and new.goal_source is not null;
  elsif tg_table_name='zeus_byggorder' then
    if tg_op='UPDATE' and new.project_id=old.project_id and new.task_id is not distinct from old.task_id
       and (new.status=old.status or new.status not in ('planerad','byggs')) then return new; end if;
    p:=new.project_id;
  else
    if new.projekt_typ is distinct from 'bygg' and (new.bygg_godkannande_id is null or new.board_project_id is null)
       and not exists
      (select from zeus_byggorder where task_id=new.id) then return new; end if;
    if tg_op='UPDATE' and new.status not in ('pending','claimed','running')
       and new.claimed_by is not distinct from old.claimed_by then return new; end if;
    select project_id into p from zeus_byggorder where task_id=new.id;
    if p is not null and coalesce(new.projekt_id,new.board_project_id,p)<>p then raise exception '481: fel projekt'; end if;
    p:=coalesce(p,new.projekt_id,new.board_project_id);
  end if;
  -- Samma isolerade sandlåda som 350 och transaktionsbundna provprojekt som 466.
  -- Ingen undantagsflagga, inget namn eller slug. Det egna provet passerar alltid grinden.
  get diagnostics kontext=pg_context;
  if kontext not like '%zeus_selftest_projektstart_481(%'
     and (zeus_fixtur_agd_466(p,kontext) or zeus_rokprov_utan_baslinje_350(p)) then return new; end if;
  select * into s from zeus_projektstart_481 where project_id=p;
  if s.redan_i_drift or (s.karta and s.baslinje and (s.matkontrakt or coalesce(matt,s.matpunkt))) then return new; end if;
  raise exception '481: byggstart nekad för %. Ansvarig agaren. Kontrollera systemkarta, baslinje och mätpunkt i zeus_projektstarthinder_481.',p;
end $$;
revoke all on function public.zeus_projektstart_grind_481() from public,anon,authenticated,service_role;
create trigger start_481 before insert or update of phase on public.board_projects
for each row execute function public.zeus_projektstart_grind_481();
create trigger a001_start_481 before insert or update of project_id,status,task_id on public.zeus_byggorder
for each row execute function public.zeus_projektstart_grind_481();
create trigger zeus_e_start_481 before insert or update of projekt_id,board_project_id,projekt_typ,bygg_godkannande_id,status,claimed_by on public.agent_tasks
for each row execute function public.zeus_projektstart_grind_481();

create function public.zeus_selftest_projektstart_481()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  p uuid:=gen_random_uuid(); q uuid:=gen_random_uuid(); t uuid; k uuid;
  prov boolean[]:='{}';
  namn text[]:=array['synliga hinder','byggfas','order','uppdrag','befintlig drift',
    'utan kartbeslut','utan baslinje','utan mätpunkt','komplett','ny karta'];
begin
  begin
    perform set_config('request.jwt.claims','',true);
    insert into board_projects(id,name,slug,status,phase) values
      (p,'Pant','pant-'||left(p::text,8),'aktiv','Idé'),
      (q,'Polymorphic','poly-'||left(q::text,8),'aktiv','Idé');
    insert into zeus_redan_i_drift_481 values(q);
    prov:=array_append(prov,(select count(*)=2 from zeus_projektstarthinder_481 where project_id in(p,q)
      and ansvarig='agaren' and nasta_steg<>'' and redan_i_drift=(project_id=q)));
    begin
      update board_projects set phase='Bygge' where id=p;
      prov:=array_append(prov,false);
    exception when others then prov:=array_append(prov,sqlerrm like '481: byggstart nekad%'); end;
    begin
      insert into zeus_byggorder(project_id) values(p);
      prov:=array_append(prov,false);
    exception when others then prov:=array_append(prov,sqlerrm like '481: byggstart nekad%'); end;
    begin
      insert into agent_tasks(goal,projekt_typ,projekt_id) values('Prov 481','bygg',p);
      prov:=array_append(prov,false);
    exception when others then prov:=array_append(prov,sqlerrm like '481: byggstart nekad%'); end;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    update board_projects set phase='Bygge' where id=q;
    prov:=array_append(prov,exists(select from board_projects where id=q and phase='Bygge'));
    perform set_config('request.jwt.claims','',true);
    insert into agent_tasks(goal,status,workspace_id) select 'Prov karta 481','completed',id
      from zeus_workspaces where slug='zeus' returning id into t;
    perform set_config('zeus.systemkarta_fn','1',true);
    insert into zeus_systemkartor(project_id,task_id,version,karta) values(p,t,1,
      '{"sammanfattning":"Prov av systemkarta","komponenter":[{"id":"sida","namn":"Startsida","lager":"gransnitt","status":"finns","kalla":"plattform.publicering","utforande":"automatiskt"}]}')
      returning id into k;
    prov:=array_append(prov,exists(select from zeus_projektstarthinder_481 where project_id=p and not karta));
    insert into zeus_kartbeslut_481(karta_id) values(k);
    begin
      insert into agent_tasks(goal,projekt_typ,projekt_id) values('Prov 481','bygg',p);
      prov:=array_append(prov,false);
    exception when others then
      prov:=array_append(prov,sqlerrm like '481: byggstart nekad%' and exists(select from zeus_projektstarthinder_481 where project_id=p and karta and not baslinje));
    end;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat)
      values(p,1,1,1,'godkand','{}','{}','[]','{}',1);
    begin
      insert into agent_tasks(goal,projekt_typ,projekt_id) values('Prov 481','bygg',p);
      prov:=array_append(prov,false);
    exception when others then
      prov:=array_append(prov,sqlerrm like '481: byggstart nekad%' and exists(select from zeus_projektstarthinder_481 where project_id=p and baslinje and not matpunkt));
    end;
    update board_projects set goal_target=5,goal_unit='besokare',goal_source='besok' where id=p;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    update board_projects set phase='Bygge' where id=p;
    prov:=array_append(prov,exists(select from board_projects where id=p and phase='Bygge')
       and not exists(select from zeus_projektstarthinder_481 where project_id=p));
    perform set_config('request.jwt.claims','',true);
    insert into agent_tasks(goal,status,workspace_id) select 'Ny karta 481','completed',id
      from zeus_workspaces where slug='zeus' returning id into t;
    insert into zeus_systemkartor(project_id,task_id,version,karta)
      select p,t,2,karta from zeus_systemkartor where id=k;
    begin
      insert into agent_tasks(goal,projekt_typ,projekt_id) values('Ny order 481','bygg',p);
      prov:=array_append(prov,false);
    exception when others then prov:=array_append(prov,sqlerrm like '481: byggstart nekad%'); end;
    raise exception 'rollback 481';
  exception when raise_exception then
    if sqlerrm<>'rollback 481' then raise; end if;
  end;
  return query select namn[i],coalesce(prov[i],false),format('481 fall %s',i) from generate_subscripts(namn,1) i;
end $$;
revoke all on function public.zeus_selftest_projektstart_481() from public,anon,authenticated,service_role;
