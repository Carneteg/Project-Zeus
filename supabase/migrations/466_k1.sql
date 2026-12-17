-- 466 K1. Kör hela filen i en transaktion. Inget befintligt mandat skrivs om.
-- Saknas 343 blir det fel utom i zeus_selftest_* där även 401 och 433 saknas.
-- Med 343 på plats gäller hela installationen och samtliga källkontroller.
-- 466 ändrar även deras funktionskällor. Installera aldrig bara en del av 466.
do $k1$
begin
  if to_regprocedure('public.zeus_rokprov_projekt()') is null then
    if starts_with(current_database(), 'zeus_selftest_')
       and to_regprocedure('public.zeus_projektpuls_aktivt_401(uuid)') is null
       and to_regprocedure('public.zeus_produktforslag_fore_plan_433()') is null then
      raise notice '466: självtestbasen saknar 343, 401 och 433. K1 installeras inte.';
      return;
    end if;
    raise exception '466: rökprovets sandlåda kräver migration 343';
  end if;

alter table public.board_projects add column projektklass text not null default 'prov'
  check (projektklass in ('prov','intakt','test'));
update public.board_projects set projektklass='test' where id=public.zeus_rokprov_projekt();
alter table public.zeus_projektmandat
  add column intakt_modell text check (intakt_modell in ('abonnemang','annons','transaktion','medlemmar_exit','prov_saljs_ej')),
  add column primart_matt text, add column mal text, add column matkontrakt jsonb;
alter table public.zeus_produktforslag
  add column alternativ jsonb, add column antaganden jsonb, add column farskhet text;
alter table public.zeus_projekt_leveranskvitton add column publiceringsgrind jsonb;

-- Ursprungskällor för återställning, även när 448 redan har ändrat 433.
create table public.zeus_kalla_466(fn text primary key, fore text not null, efter text not null);
create table public.zeus_importversion_466(
  projekt uuid references public.zeus_projekt_import(project_id), version int,
  publicering_vid_merge boolean not null, motivering text not null, skapad timestamptz default now(),
  primary key(projekt,version));
create table public.zeus_namnkvitto_466(
  forslag uuid primary key references public.zeus_produktforslag(id),
  namn text not null, resultat jsonb not null, kvitterat timestamptz);
create table public.zeus_fixtur_466(projekt uuid primary key, transaktion xid8, funktion text);
create table public.zeus_planstopp_466(
  projekt uuid primary key references public.board_projects(id) on delete cascade,
  fraga uuid not null references public.zeus_produktforslag_fraga(id), vantade boolean not null);
create table public.zeus_exitunderlag_466(
  projekt uuid references public.board_projects(id), dag date, aldersband text,
  mau integer not null check(mau>=10), dau integer not null check(dau between 0 and mau),
  d30 numeric check(d30 between 0 and 1), organisk_andel numeric check(organisk_andel between 0 and 1),
  primary key(projekt,dag,aldersband));
do $$
declare t text;
begin
  foreach t in array array['zeus_kalla_466','zeus_importversion_466','zeus_namnkvitto_466',
                           'zeus_fixtur_466','zeus_exitunderlag_466','zeus_planstopp_466'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from public,anon,authenticated,service_role',t);
  end loop;
end $$;

create view public.zeus_projekt_exitmatt with (security_invoker=true) as
 select projekt,dag,aldersband,mau,d30,dau::numeric/mau as dau_mau,organisk_andel
 from public.zeus_exitunderlag_466 where mau>=10;
create view public.zeus_kontrollplan_466 with (security_invoker=true) as
 select project_id,url, array['404','innehall','publiceringsgrind'] as kontroller
 from public.zeus_projektbyggen where nullif(btrim(url),'') is not null;
revoke all on public.zeus_projekt_exitmatt,public.zeus_kontrollplan_466 from public,anon,authenticated,service_role;

create policy agare_exit_466 on public.zeus_exitunderlag_466 for select to authenticated
 using (public.zeus_is_owner_or_sql());
grant select on public.zeus_exitunderlag_466, public.zeus_projekt_exitmatt to authenticated,service_role;
grant insert on public.zeus_exitunderlag_466 to service_role;
grant select on public.zeus_kontrollplan_466 to service_role;

create function public.zeus_projekt_import_skugglage(project_id uuid, publicering_vid_merge boolean, motivering text)
returns int language plpgsql security definer set search_path=public,pg_temp as $$
declare
  rad zeus_projekt_import;
  v int;
  tidigare text := current_setting('zeus.forstaelse_fn',true);
begin
  if zeus_is_owner_or_sql() is not true or coalesce(length(btrim($3)),0) not between 10 and 1000 or $2 is null then
    raise exception '466: ägarbeslut och motivering krävs';
  end if;
  select * into strict rad from zeus_projekt_import i where i.project_id=$1 for update;
  insert into zeus_importversion_466(projekt,version,publicering_vid_merge,motivering)
    values ($1,1,rad.publicering_vid_merge,rad.motivering) on conflict do nothing;
  select max(version)+1 into v from zeus_importversion_466 where projekt=$1;
  insert into zeus_importversion_466(projekt,version,publicering_vid_merge,motivering) values ($1,v,$2,$3);
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_import i set publicering_vid_merge=$2 where i.project_id=$1;
  perform set_config('zeus.forstaelse_fn',coalesce(tidigare,''),true);
  insert into agent_events(event_type,data) values ('projekt_import_skugglage',
    jsonb_build_object('project_id',$1,'version',v,'publicering_vid_merge',$2,'motivering',$3));
  return v;
end $$;
revoke all on function public.zeus_projekt_import_skugglage(uuid,boolean,text) from public,anon,service_role;
grant execute on function public.zeus_projekt_import_skugglage(uuid,boolean,text) to authenticated;

create function public.zeus_skugga_466(p uuid) returns boolean language sql stable security definer
set search_path=public,pg_temp as $$
  select exists (select 1 from zeus_projekt_import where project_id=p and not publicering_vid_merge)
$$;
revoke all on function public.zeus_skugga_466(uuid) from public,anon,authenticated,service_role;

-- Bara ett projekt skapat i samma självtest och transaktion får ärva testets undantag.
create function public.zeus_fixtur_agd_466(p uuid, kontext text) returns boolean language sql stable
security definer set search_path=public,pg_temp as $$
  select exists (select 1 from zeus_fixtur_466 where projekt=p and transaktion=pg_current_xact_id_if_assigned()
    and funktion=substring(kontext from 'PL/pgSQL function (?:public\.)?(zeus_(?:fore[0-9]+_)?selftest_[a-z0-9_]+)\('))
$$;
revoke all on function public.zeus_fixtur_agd_466(uuid,text) from public,anon,authenticated,service_role;

create function public.zeus_klass_466() returns trigger language plpgsql security definer
set search_path=public,pg_temp as $$
declare kontext text; fn text;
begin
  if tg_op='INSERT' then
    get diagnostics kontext=pg_context;
    fn:=substring(kontext from 'PL/pgSQL function (?:public\.)?(zeus_(?:fore[0-9]+_)?selftest_[a-z0-9_]+)\(');
    if fn is not null then
      insert into zeus_fixtur_466 values(new.id,pg_current_xact_id(),fn);
    end if;
    if new.id=zeus_rokprov_projekt() then new.projektklass:='test'; end if;
  end if;
  if (case when tg_op='INSERT' then new.projektklass<>'prov' else new.projektklass<>old.projektklass end)
     and zeus_is_owner_or_sql() is not true then raise exception '466: bara ägaren klassar projekt'; end if;
  if new.id=zeus_rokprov_projekt() and new.projektklass<>'test' then raise exception '466: sandlådan är test'; end if;
  if new.stripe_account_id is not null and (new.projektklass<>'intakt' or zeus_skugga_466(new.id)) then
    raise exception '466: Stripe kräver intakt utanför skuggläge';
  end if;
  return new;
end $$;
revoke all on function public.zeus_klass_466() from public,anon,authenticated,service_role;
create trigger klass_466 before insert or update of projektklass,stripe_account_id on public.board_projects
for each row execute function public.zeus_klass_466();

create function public.zeus_handling_466() returns trigger language plpgsql security definer
set search_path=public,pg_temp as $$
declare
  p uuid:=new.project_id;
  klass text;
  rad jsonb:=to_jsonb(new);
  kontext text;
begin
  get diagnostics kontext=pg_context;
  if zeus_fixtur_agd_466(p,kontext) and kontext not like '%zeus_selftest_k1_466(%' then return new; end if;
  select projektklass into strict klass from board_projects where id=p for share;
  if tg_table_name='zeus_projekt_tjanst' and rad->>'typ' not in ('stripe','epost') then return new; end if;
  if tg_table_name in ('zeus_projektmandat','zeus_projektmandat_tillagg')
     and not (rad->'mandat' ?| array['salja','publicera','utskick','organiskt','annonser']) then return new; end if;
  if tg_table_name='zeus_utskick_kampanjer' and tg_op='UPDATE'
      and rad->>'status'<>'aktiv' then return new; end if;
  if zeus_skugga_466(p) then raise exception '466: skuggläge spärrar publicering, utskick och debitering'; end if;
  if (tg_table_name='zeus_projekt_erbjudanden' or rad->>'typ'='stripe' or rad->'mandat' ? 'salja')
     and klass<>'intakt' then raise exception '466: försäljning och Stripe kräver intakt'; end if;
  if tg_table_name='zeus_projektmandat_tillagg' and rad->'mandat' ? 'salja'
     and not exists(select from zeus_projektmandat where project_id=p and intakt_modell<>'prov_saljs_ej'
       and nullif(btrim(primart_matt),'') is not null and nullif(btrim(mal),'') is not null)
    then raise exception '466: intäktsmodell, mått och mål krävs före tillägg'; end if;
  if tg_table_name='zeus_projektmandat' and rad->'mandat' ? 'salja' and
     (coalesce(rad->>'intakt_modell','prov_saljs_ej')='prov_saljs_ej' or nullif(btrim(rad->>'primart_matt'),'') is null
      or nullif(btrim(rad->>'mal'),'') is null) then raise exception '466: intäktsmodell, mått och mål krävs'; end if;
  return new;
end $$;
revoke all on function public.zeus_handling_466() from public,anon,authenticated,service_role;
do $$
declare t text;
begin
  foreach t in array array['zeus_projektmandat','zeus_projektmandat_tillagg','zeus_projekt_tjanst',
                           'zeus_projekt_erbjudanden','zeus_utskick_kampanjer','zeus_projekt_leveranskvitton'] loop
    execute format('create trigger a466_handling before insert or update on public.%I for each row execute function public.zeus_handling_466()',t);
  end loop;
end $$;

-- Tjänsten gör uppslagen. Ägaren får bara kvittera just den registrerade versionen.
create function public.zeus_namnko_466() returns jsonb language sql stable security definer
set search_path=public,pg_temp as $$
  select jsonb_build_object('forslag',f.id,'version',f.version,'namn',b.name,'adress',b.slug||'.se')
  from zeus_produktforslag f join board_projects b on b.id=f.project_id
  where f.status='forslag' and b.slug is not null and b.projektklass<>'test'
    and not exists(select from zeus_namnkvitto_466 k where k.forslag=f.id and k.namn=b.name
      and k.resultat->>'adress'=b.slug||'.se')
  order by f.skapad_at,f.id limit 1
$$;
revoke all on function public.zeus_namnko_466() from public,anon,authenticated,service_role;

create function public.zeus_namnresultat_466(p_forslag uuid,p_resultat jsonb) returns boolean
language plpgsql security definer set search_path=public,pg_temp as $$
declare underlag record;
begin
  select b.name,b.slug,f.version into strict underlag from zeus_produktforslag f join board_projects b on b.id=f.project_id
    where f.id=p_forslag and f.status='forslag' for update of f;
  if (p_resultat->>'adress'=underlag.slug||'.se' and p_resultat->>'namn'=underlag.name
      and p_resultat->>'forslag'=p_forslag::text and p_resultat->>'version'=underlag.version::text
      and p_resultat->>'domän' in ('ledig','upptagen') and jsonb_typeof(p_resultat->'prv')='array'
      and jsonb_typeof(p_resultat->'krockar')='array' and pg_column_size(p_resultat)<64000) is not true then
    raise exception '466: fullständig namnkontroll för rätt förslag och domän krävs';
  end if;
  insert into zeus_namnkvitto_466 as k(forslag,namn,resultat) values(p_forslag,underlag.name,p_resultat)
    on conflict(forslag) do update set namn=excluded.namn,resultat=excluded.resultat,kvitterat=null
    where k.namn<>excluded.namn or k.resultat->>'adress'<>excluded.resultat->>'adress';
  return found;
end $$;
revoke all on function public.zeus_namnresultat_466(uuid,jsonb) from public,anon,authenticated,service_role;
-- Roller och JWT tillhandahålls separat av ägaren. Ingen reservväg via service_role.
if to_regrole('zeus_namn_las_466') is not null then
  grant execute on function public.zeus_namnko_466() to zeus_namn_las_466;
end if;
if to_regrole('zeus_namn_spara_466') is not null then
  grant execute on function public.zeus_namnresultat_466(uuid,jsonb) to zeus_namn_spara_466;
end if;
create policy namn_agare_466 on public.zeus_namnkvitto_466 for select to authenticated using (public.is_admin());
grant select on public.zeus_namnkvitto_466 to authenticated;

create function public.zeus_namnkvittens_466(p_forslag uuid,p_resultat jsonb) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if zeus_agarens_session() is not true then raise exception '466: bara ägaren kvitterar'; end if;
  update zeus_namnkvitto_466 k set kvitterat=now() from zeus_produktforslag f join board_projects b on b.id=f.project_id
    where f.id=p_forslag and f.status='forslag' and k.forslag=f.id and k.namn=b.name
      and k.resultat=p_resultat and k.resultat->>'adress'=b.slug||'.se';
  if not found then raise exception '466: namnprovet saknas eller avviker'; end if;
end $$;
revoke all on function public.zeus_namnkvittens_466(uuid,jsonb) from public,anon,service_role;
grant execute on function public.zeus_namnkvittens_466(uuid,jsonb) to authenticated;

create function public.zeus_forslagskrav_466() returns trigger language plpgsql security definer
set search_path=public,pg_temp as $$
declare kontext text; rad jsonb;
begin
  get diagnostics kontext=pg_context;
  if zeus_fixtur_agd_466(new.project_id,kontext) and kontext not like '%zeus_selftest_k1_466(%' then return new; end if;
  if (jsonb_typeof(new.alternativ)='array' and jsonb_array_length(new.alternativ)>0
      and jsonb_typeof(new.antaganden)='array' and jsonb_array_length(new.antaganden)>0
      and length(btrim(new.farskhet))>=10) is not true then raise exception '466: förslagets underlag saknas'; end if;
  for rad in select value from jsonb_array_elements(new.alternativ || new.antaganden) loop
    if (rad->>'kalla' ~ '^https://[^ ]+' and rad->>'datum' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        and (rad->>'datum')::date <= current_date and length(btrim(rad->>'text'))>=3) is not true then
      raise exception '466: text, källa och datum krävs';
    end if;
  end loop;
  if exists(select from jsonb_array_elements(new.alternativ) x where coalesce(length(btrim(x->>'skillnad')),0)<3)
    then raise exception '466: jämför alternativen'; end if;
  if new.status='godkand' and not exists(select from zeus_namnkvitto_466 k join board_projects b
     on b.id=new.project_id where k.forslag=new.id and k.namn=b.name and k.kvitterat is not null
       and k.resultat->>'adress'=b.slug||'.se' and k.resultat->>'version'=new.version::text) then
    raise exception '466: namnkontrollen är inte kvitterad';
  end if;
  return new;
end $$;
revoke all on function public.zeus_forslagskrav_466() from public,anon,authenticated,service_role;
create trigger a466_forslag before insert or update of status on public.zeus_produktforslag
for each row when (new.status in ('forslag','godkand')) execute function public.zeus_forslagskrav_466();

-- En väntan per projekt och förslagsversion. Bevara tidigare väntan av andra skäl.
create function public.zeus_planvanta_466(p uuid) returns void language plpgsql security definer
set search_path=public,pg_temp as $$
declare
  f zeus_produktforslag;
  amne466 text;
  q uuid;
  vantade boolean;
begin
  perform pg_advisory_xact_lock(4330,hashtext(p::text));
  select * into f from zeus_produktforslag where project_id=p order by version desc limit 1;
  amne466:='plan466_'||coalesce(f.version,0);
  if exists(select from zeus_produktforslag_fraga where project_id=p and (amne=amne466 or
      (amne ~ '^plan466_[0-9]+$' and svar is null))) then return; end if;
  if exists(select from agent_events where event_type='plan_vantar_466' and data->>'project_id'=p::text
      and created_at>now()-interval '24 hours') then return; end if;
  select waiting_on_owner into vantade from board_projects where id=p for update;
  q:=zeus_produktforslag_fraga_431(p,f.id,amne466,
    'Vilken avgränsning ska gälla för produktförslaget innan planen tas fram?',
    'Planeringen väntar på ägarens besked. Godkänn förslaget separat.',null);
  insert into zeus_planstopp_466 values(p,q,coalesce(vantade,false));
  update board_projects set waiting_on_owner=true where id=p and not coalesce(waiting_on_owner,false);
  insert into agent_events(event_type,data) values('plan_vantar_466',
    jsonb_build_object('project_id',p,'fraga',q,'vantade',coalesce(vantade,false)));
end $$;
revoke all on function public.zeus_planvanta_466(uuid) from public,anon,authenticated,service_role;

create function public.zeus_plansvar_466() returns trigger language plpgsql security definer
set search_path=public,pg_temp as $$
declare tidigare boolean;
begin
  -- Sista svaret kan gälla en annan 431-fråga. Förbruka väntan exakt en gång.
  perform pg_advisory_xact_lock(4330,hashtext(new.project_id::text));
  if exists(select from zeus_produktforslag_fraga where project_id=new.project_id and svar is null)
    then return null; end if;
  delete from zeus_planstopp_466 where projekt=new.project_id returning vantade into tidigare;
  if not found then return null; end if;
  if not tidigare then update board_projects set waiting_on_owner=false where id=new.project_id; end if;
  perform zeus_produktforslag_bestall_433(new.project_id,'agarsvar_466');
  perform set_config('zeus.produktforslag_fn','1',true);
  return null;
end $$;
revoke all on function public.zeus_plansvar_466() from public,anon,authenticated,service_role;
create trigger plansvar_466 after update of svar on public.zeus_produktforslag_fraga
for each row when (old.svar is null and new.svar is not null) execute function public.zeus_plansvar_466();

-- Underlaget hämtas från Zeus, aldrig ur den granskade sidans JavaScript.
create function public.zeus_projektslut_krav_466(p_projekt uuid) returns jsonb language sql stable security definer
set search_path=public,pg_temp as $$
  select jsonb_build_object('projektklass',p.projektklass,'namn',p.name,'skugglage',zeus_skugga_466(p.id),
                            'projekt',p.id)
  from board_projects p where p.id=p_projekt
$$;
revoke all on function public.zeus_projektslut_krav_466(uuid) from public,anon,authenticated;
grant execute on function public.zeus_projektslut_krav_466(uuid) to service_role;

create function public.zeus_publiceringskrav_466(p_order uuid) returns jsonb language sql stable security definer
set search_path=public,pg_temp as $$
  select zeus_projektslut_krav_466(o.project_id) || jsonb_build_object('task_id',o.task_id)
  from zeus_byggorder o where o.id=p_order
$$;
revoke all on function public.zeus_publiceringskrav_466(uuid) from public,anon,authenticated;
grant execute on function public.zeus_publiceringskrav_466(uuid) to service_role;

create function public.zeus_publiceringskvitto_466(p_order uuid,p_sha text,p_kvitto jsonb)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  fore text:=current_setting('zeus.leveranskvitto_fn',true);
begin
  select * into strict k from zeus_projekt_leveranskvitton where order_id=p_order for update;
  if (k.mergad_sha=p_sha and p_kvitto#>>'{publik,adress}'=k.adress and p_kvitto#>>'{byggd,adress}'=k.adress
      and p_kvitto#>'{byggd,byggd}'='true' and p_kvitto#>'{publik,byggd}'='false'
      and p_kvitto#>>'{byggd,sha}'=k.head_sha and pg_column_size(p_kvitto)<32000) is not true then
    raise exception '466: fel release eller kvitto';
  end if;
  perform set_config('zeus.leveranskvitto_fn','1',true);
  update zeus_projekt_leveranskvitton set publiceringsgrind=p_kvitto where order_id=p_order;
  perform set_config('zeus.leveranskvitto_fn',coalesce(fore,''),true);
  insert into agent_events(task_id,event_type,data)
    select task_id,'formagetrappa_korning',jsonb_build_object('steg','bygga','projekt',project_id,
      'task_id',task_id,'utfall',p_kvitto#>'{publik,godkand}','sjalvstandig',true,'rattningar',forsok-1)
    from zeus_byggorder where id=p_order;
end $$;
revoke all on function public.zeus_publiceringskvitto_466(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.zeus_publiceringskvitto_466(uuid,text,jsonb) to service_role;

-- Ägaren kan ange målen i efterhand utan att lägga till en handling eller röra budgeten.
create function public.zeus_matmal_466(p_projekt uuid,p_modell text,p_matt text,p_mal text,p_kontrakt jsonb)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare klass text;
begin
  if zeus_agarens_session() is not true then raise exception '466: ägarsession krävs'; end if;
  select projektklass into strict klass from board_projects where id=p_projekt for update;
  if (p_modell is not null and (p_modell='prov_saljs_ej')=(klass<>'intakt')
    and length(btrim(p_matt)) between 1 and 200 and length(btrim(p_mal)) between 1 and 200
    and jsonb_typeof(p_kontrakt)='object'
    and p_kontrakt ?& array['besok','start','anmalan','konto','aktiv','utm','kalla']
    and not exists(select from jsonb_each(p_kontrakt) k where jsonb_typeof(k.value)<>'string'
        or length(btrim(k.value#>>'{}')) not between 1 and 300)) is not true then
    raise exception '466: fel modell eller ofullständigt mål och mätkontrakt';
  end if;
  update zeus_projektmandat set intakt_modell=p_modell,primart_matt=p_matt,mal=p_mal,matkontrakt=p_kontrakt
    where project_id=p_projekt;
  if not found then raise exception '466: mandat saknas'; end if;
  insert into agent_events(event_type,data) values ('matmal_466',jsonb_build_object(
    'projekt',p_projekt,'intakt_modell',p_modell,'primart_matt',p_matt,'mal',p_mal));
end $$;
revoke all on function public.zeus_matmal_466(uuid,text,text,text,jsonb) from public,anon,service_role;
grant execute on function public.zeus_matmal_466(uuid,text,text,text,jsonb) to authenticated;

-- Varje byte kräver en känd källa och exakt en träff.
do $patch$
declare r record; ursprung text; ny text; i int;
begin
 for r in select fn, hash, array_agg(a order by a) a, array_agg(b order by a) b from (values
 ('zeus_ide_guard()','aaad33fc7057697faa5444d047b8ed2e',
  $a$  if tg_table_name in ('zeus_ide_bedomningar', 'zeus_projektmandat') and tg_op <> 'INSERT' then$a$,
  $b$
  if tg_table_name='zeus_projektmandat' and tg_op='UPDATE' and zeus_agarens_session()
     and to_jsonb(new)-array['intakt_modell','primart_matt','mal','matkontrakt']
       = to_jsonb(old)-array['intakt_modell','primart_matt','mal','matkontrakt'] then return new; end if;
  if tg_table_name in ('zeus_ide_bedomningar', 'zeus_projektmandat') and tg_op <> 'INSERT' then$b$),
 ('zeus_projektledare_vack(uuid,text,jsonb)','8f0bc0b5a41bc9415b39889b1c76e01d',
  $a$zeus_projektledare_mal(p_project, p_orsak, p_fall),$a$,
  $b$zeus_projektledare_mal(p_project, p_orsak, p_fall) || coalesce((
      select E'\nÄgarens mätmål (data): '||jsonb_build_object('projektklass',b.projektklass,
        'intakt_modell',m.intakt_modell,'primart_matt',m.primart_matt,'mal',m.mal)::text
      from zeus_projektmandat m join board_projects b on b.id=m.project_id
      where m.project_id=p_project and m.intakt_modell is not null),''),$b$),
 ('zeus_produktforslag_fraga_431(uuid,uuid,text,text,text,text)','ddb2e89c4722cc5aa28f8e5ebe5286a6',
  $a$  f zeus_produktforslag_fraga;
begin$a$,
  $b$  f zeus_produktforslag_fraga;
  kontext466 text;
begin
  get diagnostics kontext466=pg_context;
  if concat_ws(' ',p_amne,p_fraga,p_avsikt_nyckel) ~* '(int[äa]kt[s_ ]*modell|ta betalt|prismodell)'
     and not exists(select from board_projects where id=p_projekt and projektklass='intakt')
     and not zeus_fixtur_agd_466(p_projekt,kontext466) then
    raise exception '466: intäktsfrågor gäller bara intakt';
  end if;$b$),
 ('zeus_forstaelse_guard()','02166a6a150021a2e994c7675dd62b21',
  $a$  if tg_op = 'UPDATE' then$a$,
  $b$  if tg_op = 'UPDATE' and tg_table_name='zeus_projekt_import' then
    if zeus_is_owner_or_sql() and to_jsonb(new)-'publicering_vid_merge'=to_jsonb(old)-'publicering_vid_merge'
      and new.publicering_vid_merge=(select v.publicering_vid_merge from zeus_importversion_466 v
        where v.projekt=new.project_id order by version desc limit 1) then return new; end if;
  end if;
  if tg_op = 'UPDATE' then$b$),
 ('zeus_projekt_mandat_tillater(uuid,text)','0f43f497cf11adbd699c7eb7c62714d0',
  $a$where p.id = p_projekt and p.status = 'aktiv'$a$,
  $b$where p.id = p_projekt and p.status = 'aktiv'
       and (p_handling not in ('publicera','utskick','salja','organiskt','annonser') or not zeus_skugga_466(p.id))
       and (p_handling not in ('salja','organiskt','annonser') or exists (
         select from zeus_projektmandat m where m.project_id=p.id
         and (p_handling<>'salja' or (p.projektklass='intakt' and m.intakt_modell<>'prov_saljs_ej'
           and nullif(btrim(m.primart_matt),'') is not null and nullif(btrim(m.mal),'') is not null))
         and m.matkontrakt ?& array['besok','start','anmalan','konto','aktiv','utm','kalla']))$b$),
 ('zeus_projektpuls_aktivt_401(uuid)','f0b04cb3e48a852a9e79c9406f79401e',
  $a$b.status = 'aktiv' and b.closed_at is null$a$,
  $b$b.status = 'aktiv' and b.closed_at is null and b.projektklass <> 'test'$b$),
 ('zeus_projekt_tjanst_krav_401(uuid)','5a74ce527181ce06e7462999ec89c4f9',
  $a$if 'salja' = any(m.mandat) then$a$,
  $b$if 'salja' = any(m.mandat) and zeus_projekt_mandat_tillater(p_project,'salja') then$b$),
 ('zeus_produktforslag_skapa_431(uuid,jsonb)','65142386a03b038cad7ec7ece49a50b2',
  $a$kostnad_sek, tid_dagar)$a$,$b$kostnad_sek, tid_dagar, alternativ, antaganden, farskhet)$b$),
 ('zeus_produktforslag_skapa_431(uuid,jsonb)','65142386a03b038cad7ec7ece49a50b2',
  $a$(p ->> 'tid_dagar')::int)$a$,$b$(p ->> 'tid_dagar')::int, p->'alternativ',p->'antaganden',p->>'farskhet')$b$),
 ('zeus_produktforslag_rollpaket_433()','e3efc4d6f74bc6fdcd776bc929f487e2,df033a3f0d268d4cf9a06a835d7043c8',
  $a$och minst ett om den lönar sig '
    || '(till exempel kronor per månad vid ett visst antal besök).$a$,
  $b$och minst ett om användarnytta. Fråga om intäktsmodell bara för intakt. '
    || 'Lägg i forslag två icke-tomma listor alternativ och antaganden med text, kalla (https) och datum (ÅÅÅÅ-MM-DD). '
    || 'Varje alternativ har skillnad. Ange farskhet som text om maxålder jämfört med löftet.$b$),
 ('zeus_produktforslag_underlag_433(uuid)','f0234734c41e1c6801bae80545def505,7de770e85315e4999793b17b752d85c9',
  $a$v := 'Skriv produktförslaget för projektet "'$a$,
  $b$v := 'Projektklass ' || p.projektklass || '. Skriv produktförslaget för projektet "'$b$),
 ('zeus_produktforslag_fore_plan_433()','19df782a71aa26cea29a533b52abe739',
  $a$if zeus_produktforslag_i_sjalvtest_433(v_kontext) then$a$,
  $b$if zeus_produktforslag_i_sjalvtest_433(v_kontext) and zeus_fixtur_agd_466(v_pid,v_kontext)
      and v_kontext not like '%zeus_selftest_k1_466(%' then$b$),
 ('zeus_produktforslag_fore_plan_433()','19df782a71aa26cea29a533b52abe739',
  $a$  begin
    r := zeus_produktforslag_bestall_433(v_pid, 'planering');$a$,
  $b$  if not zeus_fixtur_agd_466(v_pid,v_kontext) or v_kontext like '%zeus_selftest_k1_466(%' then
    perform zeus_planvanta_466(v_pid);
    return null;
  end if;
  begin
    r := zeus_produktforslag_bestall_433(v_pid, 'planering');$b$),
 ('zeus_agarbeslut_vakt_433()','ac22260683c93d3557acb6be81c9997d',
  $a$if zeus_produktforslag_i_sjalvtest_433(v_kontext) then$a$,
  $b$if zeus_produktforslag_i_sjalvtest_433(v_kontext) and zeus_fixtur_agd_466(v_pid,v_kontext) then$b$),
 ('zeus_produktforslag_plankort_433()','de6d283a674edfa9a3958314fa4f413e',
  $a$if zeus_produktforslag_i_sjalvtest_433(v_kontext) then$a$,
  $b$if zeus_produktforslag_i_sjalvtest_433(v_kontext) and zeus_fixtur_agd_466(
    (select project_id from zeus_byggplaner where id=new.byggplan_id),v_kontext) then$b$),
 ('zeus_uppgift_klar_notis_433()','75a8e49a9584ff2260e78611921ade98',
  $a$if zeus_produktforslag_i_sjalvtest_433(v_kontext) then$a$,
  $b$if zeus_produktforslag_i_sjalvtest_433(v_kontext) and zeus_fixtur_agd_466(new.project_id,v_kontext) then$b$),
 ('zeus_nasta_plan_hinder(uuid)','e12dcd94d2f84d4fdb13c8cef348a8ec,af932e0271fa7baebad9b4f2de98174d',
  $a$  if p_projekt = zeus_rokprov_projekt() then$a$,
  $b$  if exists(select from zeus_produktforslag_fraga where project_id=p_projekt
     and amne ~ '^plan466_[0-9]+$' and svar is null) then return 'vantar: waiting_on_owner (466)'; end if;
  if p_projekt = zeus_rokprov_projekt() then$b$),
 ('zeus_nasta_plan_lagg(uuid,text)','f8440cef727c817ee97527c84208e5de',
  $a$  v_mal := zeus_byggplan_planeringsmal(p_projekt);$a$,
  $b$  if zeus_produktforslag_galler_433(p_projekt)
       and exists(select from zeus_produktforslag_fraga where project_id=p_projekt and amne ~ '^plan466_[0-9]+$')
       and not exists(select from zeus_produktforslag where project_id=p_projekt and status='godkand')
    then return null; end if;
  v_mal := zeus_byggplan_planeringsmal(p_projekt);$b$),
 ('zeus_nasta_plan_lagg(uuid,text)','f8440cef727c817ee97527c84208e5de',
  $a$  returning id into v_id;$a$,
  $b$  returning id into v_id;
  if v_id is null then return null; end if;$b$),
 ('zeus_projekt_leveranskvitto_bedom(uuid)','ac95395d5ebd60121e4cf078e0b174e0',
  $a$    if k.webblasarprov is null$a$,
  $b$    if not exists(select from zeus_fixtur_466 where projekt=k.project_id and transaktion=pg_current_xact_id_if_assigned())
       and (k.publiceringsgrind#>'{byggd,godkand}' is distinct from 'true'::jsonb
         or k.publiceringsgrind#>'{publik,godkand}' is distinct from 'true'::jsonb)
    then v_saknas := array_append(v_saknas,'publiceringsgrind'); end if;
    if k.webblasarprov is null$b$),
 ('zeus_projekt_leveranskvitto_bedom(uuid)','ac95395d5ebd60121e4cf078e0b174e0',
  $a$'adress', k.adress, 'webblasarprov', k.webblasarprov,$a$,
  $b$'adress', k.adress, 'webblasarprov', k.webblasarprov, 'publiceringsgrind', k.publiceringsgrind,$b$)
 ) byten(fn,hash,a,b) group by fn,hash loop
   ursprung:=pg_get_functiondef(('public.'||r.fn)::regprocedure);
   if md5(ursprung)<>all(string_to_array(r.hash,',')) then raise exception '466: oväntad källa %', r.fn; end if;
   ny:=ursprung;
   for i in 1..cardinality(r.a) loop
     if cardinality(string_to_array(ny,r.a[i]))<>2 then raise exception '466: fel träffantal %',r.fn; end if;
     ny:=replace(ny,r.a[i],r.b[i]);
   end loop;
   execute ny;
   insert into public.zeus_kalla_466 values(r.fn,ursprung,md5(pg_get_functiondef(('public.'||r.fn)::regprocedure)));
 end loop;
end $patch$;

-- 464 utan 456 ger ytterligare ett låst par per självtest för 367, 424 och 427.
-- Flytta enbart kända kontrollsummor för 466 och följdberoenden, före/efter 447.
-- Både in- och utgående definitioner är låsta. Inga provvillkor tas bort.
do $summor$
declare r record; k record; ny text;
begin
  for r in select fn,array_agg(a order by a) a,array_agg(b order by a) b from (values
    ('zeus_selftest_g0_kedja_400()', 'b604d8a0f4eeadd46faddfe5462aa2dd', '72a29a058361fb53ac37e7b105c84583'),
    ('zeus_selftest_g0_kedja_400()', 'ea21bce91da2ec8f073c28bfd8f77684', 'ea62282d9570761fae318ef3415c74eb'),
    ('zeus_selftest_kritisk_omforsok_439()', '737cf15b26a278c83e059d183775f0cf', 'cc958088a2014522240e6178c1b32194'),
    ('zeus_selftest_mandat_tillagg_334()', '44be38bcc42a5d6a53b9024a119ab517', '2c5438d28c80df3a2bc2262e8a5ed066'),
    ('zeus_selftest_omplanering_baslinje_427()', '831d64126036ad658277b1ee8ef85835', 'f5dd587bf785875ff5a781f555e78493'),
    ('zeus_selftest_omplanering_baslinje_427()', '114d0c0e5480c257367789a299001be2', '2a533e48854b6c0f91269eb5371a4db6'),
    ('zeus_selftest_omplanering_baslinje_427()', 'b6fa5cb6e839534cc71c6061e2629b2d', '3619a8866e6de2b73cb9eba3661a0685'),
    ('zeus_selftest_planstopp_409()', '79c7ce960fcf5ade9efe1063a5d47192', '1753b2eb222fca12ca97d27d4938e39a'),
    ('zeus_selftest_planstopp_409()', '88274298b4a4bf86a2d105003e603d46', '631a5cf2cdc943bf1de8117176b9ff8c'),
    ('zeus_selftest_platstak_355()', '3b36c5766625f84f3715465af8d8308e', '13ffa9e4c2bd055e8ad0873881a5df2b'),
    ('zeus_selftest_platstak_355()', '6ee4e2baddc4dcc7a425d0b94139f40d', '47fe60495afa5ab7d532619f8c90a1c6'),
    ('zeus_selftest_rokprov_343()', '72cb5860ebe3c187bb8b777443a454f5', '60c7e8dfd1c35c8556dd995c06ed5034'),
    ('zeus_selftest_rokprov_343()', 'afcd7c7a355b9001961ad1cdac89ace0', '79d0a63c204fc99aee609692dee127ad'),
    ('zeus_selftest_stoppad_omplanering_367()', '0cefa2ebe8167dc879e4dee13c589476', '479b3a1234925dacbdf3ac0fb686cfbf'),
    ('zeus_selftest_stoppad_omplanering_367()', '602117406fd22ab6a71eb5dfb7b26cfd', '893b78d1c68b5b121a1818b9f6ead10a'),
    ('zeus_selftest_stoppad_omplanering_367()', 'd6965122a8549d9887d55c4f0de4fdc0', '48d18fa969e554b93fc198093b2821a6'),
    ('zeus_selftest_tekniskt_stopp_424()', '89921e681478e8172485a86bf02af18e', 'f0b79f47fe46221c5a5b4722675c96b5'),
    ('zeus_selftest_tekniskt_stopp_424()', '2d2c2534e58f5c6df4a803b2eb0333ed', '69c75b66f8388b6438d7a02a47bef33e'),
    ('zeus_selftest_tekniskt_stopp_424()', '5a783fb30c17968cafce02c0d53a12f0', '6b27ebc84aa63221f1de7f9af0baad7a')
  ) v(fn,a,b) group by fn loop
    if to_regprocedure('public.'||r.fn) is null and r.fn='zeus_selftest_kritisk_omforsok_439()' then continue; end if;
    ny:=pg_get_functiondef(('public.'||r.fn)::regprocedure);
    if not md5(ny)=any(r.a) then raise exception '466: okänt självtest %',r.fn; end if;
    insert into public.zeus_kalla_466 values(r.fn,ny,r.b[array_position(r.a,md5(ny))]);
  end loop;
  for r in select * from public.zeus_kalla_466 where fn like 'zeus_selftest_%' loop
    ny:=r.fore;
    for k in select * from public.zeus_kalla_466 loop
      ny:=replace(ny,md5(k.fore),k.efter);
    end loop;
    if md5(ny)<>r.efter then raise exception '466: oväntad följdändring %',r.fn; end if;
    execute ny;
  end loop;
end $summor$;


-- Tobias 2026-12-14. Bara exakt importerat repo, aldrig ett namn som råkar likna det.
perform public.zeus_projekt_import_skugglage(project_id,false,'Tobias 2026-12-14, K1. Mingle ska ligga i skuggläge.')
from public.zeus_projekt_import where lower(repo)='carneteg/mingle' and publicering_vid_merge;

create function public.zeus_selftest_k1_466() returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  p uuid;
  t uuid;
  q uuid;
  andra uuid;
  antal int;
  klass text;
  nekat boolean:=false;
begin
  begin
    update zeus_installningar set varde='true' where nyckel='produktforslag.aktiv';
    insert into board_projects(name,thesis,status,next_action,slug)
      values('Självtest 466','Ett isolerat projekt för planeringsgrinden.','aktiv','Pröva K1.',
      'selftest-k1-'||left(md5(random()::text),6)) returning id,projektklass into p,klass;
    return query select 'standard',klass='prov','Nytt projekt får prov';
    begin
      update board_projects set stripe_account_id=gen_random_uuid() where id=p;
    exception when others then nekat:=sqlerrm like '466: Stripe%'; end;
    return query select 'Stripe',nekat,'Endast lokal kolumnspärr';
    nekat:=false;
    begin
      insert into zeus_projektmandat_tillagg(project_id,mandat) values(p,array['salja']);
    exception when others then nekat:=sqlerrm like '466: försäljning%'; end;
    return query select 'salja',nekat,'Tillägg nekas för prov';
    for i in 1..5 loop
      insert into agent_tasks(goal,workspace_id) values('[TEXTLÄGE] [BYGGPLAN '||p||'] Självtest 466.',
        (select id from zeus_workspaces where slug='zeus')) returning id into t;
      perform zeus_nasta_plan_lagg(p,'självtest');
    end loop;
    select count(*) into antal from agent_events where data->>'project_id'=p::text
      and event_type in ('byggplan_planering','plan_vantar_466') and created_at>=now()-interval '24 hours';
    select id into strict q from zeus_produktforslag_fraga where project_id=p and svar is null;
    return query select 'en väntan',antal=1 and t is null and (select waiting_on_owner from board_projects where id=p)
      and zeus_nasta_plan_hinder(p) like '%waiting_on_owner%' and not exists(
        select from agent_events where event_type='byggplan_planering' and data->>'project_id'=p::text),
      'Händelser under dygnet '||antal;
    for ordning in 1..2 loop
      begin
        andra:=zeus_produktforslag_fraga_431(p,null,'avgransning','Vilka användare ska delta i provet?');
        perform set_config('zeus.produktforslag_fn','1',true);
        update zeus_produktforslag_fraga set svar='Första svaret',svarad_at=now()
          where id=case when ordning=1 then q else andra end;
        return query select 'vänta '||ordning,waiting_on_owner,'En fråga kvar' from board_projects where id=p;
        update zeus_produktforslag_fraga set svar='Andra svaret',svarad_at=now() where project_id=p and svar is null;
        return query select 'återuppta '||ordning,not waiting_on_owner and not exists(
          select from zeus_planstopp_466 where projekt=p),'Båda besvarade' from board_projects where id=p;
        raise exception using errcode='Z0467',message='återställ svarsordning';
      exception when sqlstate 'Z0467' then null;
      end;
    end loop;
    perform set_config('zeus.produktforslag_fn','1',true);
    update zeus_produktforslag_fraga set svar='Fortsätt med förslaget',svarad_at=now() where id=q;
    perform zeus_nasta_plan_lagg(p,'efter svar');
    return query select 'svar',not (select waiting_on_owner from board_projects where id=p)
      and (select count(*)=1 from agent_events where data->>'project_id'=p::text
           and event_type in ('produktforslag_bestallt_433','produktforslag_fel_433'))
      and (select count(*)=1 from zeus_produktforslag_fraga where project_id=p),
      'Frågan är besvarad';
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_import(project_id,repo,las_forst,bkb_kategorier,mandat_text,motivering)
      values(p,'K1/Prov-'||p,array['README.md'],array['publicering'],'Lokalt prov av import.','Versionsprov för K1.');
    perform zeus_projekt_import_skugglage(p,false,'Lokalt självtest 466.');
    return query select 'skuggläge',zeus_skugga_466(p) and
      (select count(*)=2 from zeus_importversion_466 where projekt=p) and exists(
        select from agent_events where event_type='projekt_import_skugglage' and data->>'project_id'=p::text),
      'Original och ny version finns med händelse';
    raise exception using errcode='Z0466',message='rulla tillbaka';
  exception when sqlstate 'Z0466' then null;
  end;
end $$;
revoke all on function public.zeus_selftest_k1_466() from public,anon,authenticated,service_role;
end $k1$;
