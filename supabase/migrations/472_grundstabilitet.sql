-- 472 G1, klass C. Kör före G1-workern. Inga ändrade mandat eller tak.
create table public.zeus_fordelning_bild (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null,
  worker_id uuid not null,
  claim_at timestamptz not null,
  skapad_at timestamptz not null default clock_timestamp(),
  data jsonb not null,
  sha256 text not null check (sha256 = encode(sha256(convert_to(data::text,'UTF8')), 'hex')),
  unique(task_id, worker_id, claim_at)
);
create table public.zeus_boardutkast (
  bild_id uuid references public.zeus_fordelning_bild,
  typ text check (typ in ('beslut','begaran')),
  id uuid not null default gen_random_uuid(),
  data jsonb not null,
  primary key (bild_id, typ)
);
alter table public.zeus_fordelning_bild enable row level security;
alter table public.zeus_boardutkast enable row level security;
revoke all on public.zeus_fordelning_bild, public.zeus_boardutkast from public, anon, authenticated, service_role;

create function public.zeus_bild_skrivskydd_472() returns trigger
language plpgsql set search_path = public, pg_temp as $$
begin
  raise exception '472: ögonblicksbilden är låst';
end $$;
create trigger bild_skrivskydd before update or delete on public.zeus_fordelning_bild
for each row execute function public.zeus_bild_skrivskydd_472();

alter table public.agent_tasks add column verifierad_bild uuid references public.zeus_fordelning_bild;
alter table public.zeus_fordelning_forslag
  add column bild_id uuid unique references public.zeus_fordelning_bild,
  add column status text not null default 'bekraftad'
    check (status in ('utkast','bekraftad') and (status = 'bekraftad' or bild_id is not null));
alter policy zeus_fordelning_forslag_agare on public.zeus_fordelning_forslag
  using (public.is_admin() and status = 'bekraftad');

-- Spara endast direkta rättigheter som återkallas. Driftens ACL kan vara
-- snävare än standardprivilegierna på en ny testbas.
create table public.zeus_acl_472 (
  objekt oid, typ text, ratt text, delegerbar boolean,
  primary key(objekt,typ,ratt)
);
alter table public.zeus_acl_472 enable row level security;
revoke all on public.zeus_acl_472 from public,anon,authenticated,service_role;
insert into public.zeus_acl_472
select c.oid,'table',a.privilege_type,a.is_grantable
  from pg_class c cross join lateral aclexplode(c.relacl) a
 where c.oid in ('public.zeus_fordelning_forslag'::regclass,'public.zeus_fordelning_beslut'::regclass,
                 'public.zeus_budgetbegaran'::regclass)
   and a.grantee='service_role'::regrole and a.privilege_type in ('INSERT','UPDATE','DELETE','TRUNCATE')
union all
select p.oid,'function',a.privilege_type,a.is_grantable
  from pg_proc p cross join lateral aclexplode(p.proacl) a
 where p.oid in ('public.zeus_fordelning_spara_forslag(jsonb,text,text)'::regprocedure,
                 'public.zeus_fordelning_besluta(uuid,text,jsonb,text)'::regprocedure,
                 'public.zeus_budget_begar(numeric,text,uuid)'::regprocedure)
   and a.grantee='service_role'::regrole and a.privilege_type='EXECUTE';

-- Endast 472 och äldre självtester får anropa 180:s direkta skrivare.
revoke execute on function public.zeus_fordelning_spara_forslag(jsonb,text,text),
  public.zeus_fordelning_besluta(uuid,text,jsonb,text), public.zeus_budget_begar(numeric,text,uuid)
  from service_role;

revoke insert,update,delete,truncate on public.zeus_fordelning_forslag, public.zeus_fordelning_beslut,
  public.zeus_budgetbegaran from service_role;

-- Även 180:s utfalls-RPC måste neka ett känt utkast-id.
create function public.zeus_endast_bekraftat_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.forslag_id is not null and not exists
    (select from zeus_fordelning_forslag where id=new.forslag_id and status='bekraftad') then
    raise exception '472: obekräftat förslag';
  end if;
  return new;
end $$;
revoke all on function public.zeus_endast_bekraftat_472() from public,anon,authenticated,service_role;
create trigger endast_bekraftat_472 before insert or update of forslag_id on public.zeus_fordelning_utfall
for each row execute function public.zeus_endast_bekraftat_472();
create trigger endast_bekraftat_472 before insert or update of forslag_id on public.zeus_fordelning_beslut
for each row execute function public.zeus_endast_bekraftat_472();
create trigger endast_bekraftat_472 before insert or update of forslag_id on public.zeus_budgetbegaran
for each row execute function public.zeus_endast_bekraftat_472();

create function public.zeus_fordelning_bild_472(p_task uuid, p_worker uuid, p_data jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  b zeus_fordelning_bild;
begin
  select * into strict t from agent_tasks where id=p_task and claimed_by=p_worker
    and status in ('claimed','running') and goal ~ '\[FORDELNING(-BESLUT)?\]' for update;
  select * into b from zeus_fordelning_bild where task_id=t.id and worker_id=p_worker and claim_at=t.claimed_at;
  if not found then
    p_data := p_data || jsonb_build_object('lage',zeus_fordelning_lage(),
      'tak_sek',zeus_boardos_tal('boardos.manadstak_sek'));
    if p_data->>'lage' = 'av' then raise exception '472: fördelaren är avstängd'; end if;
    insert into zeus_fordelning_bild(task_id,worker_id,claim_at,data,sha256)
    values(t.id,p_worker,t.claimed_at,p_data,encode(sha256(convert_to(p_data::text,'UTF8')),'hex'))
    returning * into b;
  end if;
  return b.data || jsonb_build_object('bild_id',b.id,'bild_sha256',b.sha256,'bild_tid',b.skapad_at);
end $$;

create function public.zeus_fordelning_utkast_472(p_bild uuid, p_typ text, p_data jsonb)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  b zeus_fordelning_bild;
  v_id uuid;
  v_goal text;
begin
  select * into strict b from zeus_fordelning_bild where id=p_bild;
  select goal into strict v_goal from agent_tasks where id=b.task_id and claimed_by=b.worker_id
    and claimed_at=b.claim_at and status='running' for update;
  if p_typ='forslag' and v_goal like '%[FORDELNING]%' then
    select id into v_id from zeus_fordelning_forslag where bild_id=b.id;
    if found then
      if not exists (select from zeus_fordelning_forslag where id=v_id and poster=p_data->'p_poster'
        and risk_beslut=p_data->>'p_risk_beslut' and sammanfattning=p_data->>'p_sammanfattning') then
        raise exception '472: annat förslag redan sparat';
      end if;
      return v_id;
    end if;
    -- Återanvänd validering, versionslås och aktuellt tak. Ingen annan transaktion ser mellanläget.
    v_id := zeus_fordelning_spara_forslag(p_data->'p_poster',p_data->>'p_risk_beslut',p_data->>'p_sammanfattning');
    update zeus_fordelning_forslag set bild_id=b.id,status='utkast'
      where id=v_id and lage=b.data->>'lage' and summa_sek <= (b.data->>'tak_sek')::numeric;
    if not found then raise exception '472: förslaget strider mot bilden'; end if;
  elsif v_goal like '%[FORDELNING-BESLUT]%' and p_data->>'p_forslag'=b.data#>>'{forslag,id}' then
    insert into zeus_boardutkast(bild_id,typ,data) values(b.id,p_typ,p_data)
      on conflict (bild_id,typ) do nothing;
    select id into strict v_id from zeus_boardutkast where bild_id=b.id and typ=p_typ and data=p_data;
  else
    raise exception '472: fel uppdrag eller förslag';
  end if;
  return v_id;
end $$;

create function public.zeus_bekrafta_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  b zeus_fordelning_bild;
  d jsonb;
  f uuid;
begin
  if old.status='completed' or new.status<>'completed' then return new; end if;
  select * into b from zeus_fordelning_bild where task_id=old.id
    and worker_id=old.claimed_by and claim_at=old.claimed_at;
  if not found and new.verifierad_bild is null then return new; end if;
  if old.status<>'running' or b.id is null or new.verifierad_bild is distinct from b.id then
    raise exception '472: verifierad bild saknas eller fel körning';
  end if;
  if old.goal like '%[FORDELNING-BESLUT]%' then
    f := (b.data#>>'{forslag,id}')::uuid;
    perform 1 from zeus_fordelning_forslag where id=f and status='bekraftad' for update;
    if not found then raise exception '472: obekräftat förslag'; end if;
    select data into strict d from zeus_boardutkast where bild_id=b.id and typ='beslut';
    perform zeus_fordelning_besluta(f,d->>'p_beslut',nullif(d->'p_poster','null'),d->>'p_motivering');
    select data into d from zeus_boardutkast where bild_id=b.id and typ='begaran';
    if found then perform zeus_budget_begar((d->>'p_belopp')::numeric,d->>'p_motivering',f); end if;
  else
    update zeus_fordelning_forslag set status='bekraftad' where bild_id=b.id and status='utkast'
      and lage=zeus_fordelning_lage() and summa_sek<=zeus_boardos_tal('boardos.manadstak_sek');
    if not found then raise exception '472: giltigt utkast saknas'; end if;
  end if;
  return new;
end $$;
create trigger zeus_bekrafta_472 after update of status on public.agent_tasks
for each row when (new.status='completed' and old.status is distinct from new.status)
execute function public.zeus_bekrafta_472();

revoke all on function public.zeus_bild_skrivskydd_472(),public.zeus_bekrafta_472(),
  public.zeus_fordelning_bild_472(uuid,uuid,jsonb),public.zeus_fordelning_utkast_472(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
grant execute on function public.zeus_fordelning_bild_472(uuid,uuid,jsonb),
  public.zeus_fordelning_utkast_472(uuid,text,jsonb) to service_role;

-- Endast ägarvärdet 3 → 2. Ingen höjning och ingen ändring av standard eller max.
-- 163 har normalt redan satt både värdet och max till 1. Spara kvitto bara vid faktisk ändring.
create table public.zeus_installningskvitto_472 (andrad_at timestamptz not null);
alter table public.zeus_installningskvitto_472 enable row level security;
revoke all on public.zeus_installningskvitto_472 from public,anon,authenticated,service_role;
with andrad as (
  update public.zeus_installningar set varde='2'::jsonb,updated_at=clock_timestamp()
    where nyckel='exekverare.omforsok' and varde='3'::jsonb and max>=3 returning updated_at
)
insert into public.zeus_installningskvitto_472 select updated_at from andrad;

create function public.zeus_felklass_472(f text) returns text
language sql immutable set search_path = public, pg_temp as $$
  select case
    when f ~* 'max_tokens' then 'max_tokens'
    when f ~* 'verifiering|verification_failed|verification failed' then 'verifiering'
    when f ~* 'governance_escalation|\[GOVERNANCE_FLAG\]' then 'styrflagga'
    when f ~* '409[ :]+ingen_modell' then 'ingen_modell'
    else 'ovrigt' end
$$;


create or replace function public.zeus_utredning_tillfalligt_fel(p_fel text) returns boolean
language sql stable set search_path = public as $$
  select case when zeus_felklass_472(p_fel) in ('verifiering','max_tokens','styrflagga') then false
    when zeus_felklass_472(p_fel)='ingen_modell' then zeus_tillfalligt_fel(p_fel)
    else coalesce(p_fel, '') ~* '(HTTP 5[0-9][0-9]|växeln HTTP 5|leverantor_fel|leverantorssvar_osakert|leverantören svarade inte|växeln svarade inte|overloaded|rate.?limit|HTTP 429)'
      or (coalesce(p_fel, '') ~* 'budget_sp(ä|a)rr' and coalesce(p_fel, '') !~* 'gemensamt månadstak') end
$$;

-- Bevara 042:s spärrar och konfigurerbara mönster samt 261:s separata budgetregler.
do $patch$
declare
  r record;
  d text;
begin
  for r in select * from (values
    ('zeus_tillfalligt_fel(text)', 'return p_fel ~*',
     $ny$if zeus_felklass_472(p_fel) in ('verifiering','max_tokens','styrflagga') then return false; end if;
  return zeus_felklass_472(p_fel)='ingen_modell' or p_fel ~*$ny$),
    -- 261:s reservväg får förbruka högst två omtag och aldrig lägga dem ovanpå 042.
    ('zeus_utredning_tillfalligt_svep()', $g$'tillfalligt_omforsok_261') < v_max$g$,
     $ny$'tillfalligt_omforsok_261') < least(v_max,2)$ny$),
    ('zeus_utredning_tillfalligt_svep()', 'and zeus_utredning_tillfalligt_fel(x.error)',
     $ny$and zeus_utredning_tillfalligt_fel(x.error)
       and not exists (select from agent_events e where e.task_id=x.id and e.event_type='task_retry_scheduled')
       and not (zeus_tillfalligt_fel(x.error) and x.forsok>0)$ny$),
    ('zeus_utredning_felko(uuid,boolean)', 'if p_kor_igen then',
     $ny$if p_kor_igen and exists (select from agent_tasks x where x.id=s.task_id and
        (zeus_felklass_472(x.error) in ('verifiering','max_tokens','styrflagga')
         or zeus_tillfalligt_fel(x.error) or zeus_utredning_tillfalligt_fel(x.error))) then
      perform set_config('zeus.uppdrag_fn', '', true);
      continue;
    end if;
    if p_kor_igen then$ny$)
  ) v(fn,fore,efter) loop
    d := pg_get_functiondef(('public.'||r.fn)::regprocedure);
    if strpos(d,r.fore)=0 then raise exception '472: oväntad källa %', r.fn; end if;
    execute replace(d,r.fore,r.efter);
  end loop;
end $patch$;

-- NOT VALID skonar historiken vid installation. Äldre rader som senare skrivs
-- får källa vid första skrivningen. Ett uttryckligt null på nya rader nekas.
alter table public.agent_tasks alter column source set default 'agent_tasks',
  add constraint agent_tasks_kalla_472 check (source is not null and source ~ '[^[:space:]]') not valid,
  add column felklass text, add column felsignatur text;
create index agent_tasks_felsignatur_472 on public.agent_tasks(felsignatur) where felsignatur is not null;

create function public.zeus_uppdragstyp_472(g text, s text) returns text
language sql immutable set search_path = public, pg_temp as $$
  select upper(left(coalesce((select m[1] from regexp_matches(g,'\[([[:alpha:]_-]+)', 'g') m
    where m[1] not in ('TEXTLÄGE','KLASS','FAMILJ') limit 1),nullif(btrim(s),''),'agent_tasks'),48))
$$;
create function public.zeus_signatur_472(typ text, klass text, fel text) returns text
language sql immutable set search_path = public, pg_temp as $$
  with normal as (select btrim(regexp_replace(regexp_replace(lower(coalesce(fel,'okänd')),
    '\m[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\M|\m[0-9a-f]{8}\M|\m[0-9]+\M','#','g'),
    '[[:space:]]+',' ','g')) as orsak)
  select typ||':'||klass||':'||case when length(orsak)<=120 then orsak
    else left(orsak,80)||':'||md5(orsak) end from normal
$$;

create function public.zeus_felko_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  typ text := zeus_uppdragstyp_472(new.goal,new.source);
  fel text;
  tidigare boolean;
  a uuid;
begin
  if tg_op='INSERT' and new.source='agent_tasks' then new.source:='agent:'||lower(typ); end if;
  if tg_op='UPDATE' and coalesce(old.source,'') !~ '[^[:space:]]' and new.source is not distinct from old.source then
    new.source:='agent:'||lower(typ);
  end if;
  new.felsignatur:=old.felsignatur;
  new.felklass:=old.felklass;
  if not new.i_felko or (old.i_felko and old.felko_at is not distinct from new.felko_at) then return new; end if;
  new.felklass:=zeus_felklass_472(new.error);
  if new.felklass='verifiering' then
    select nullif(e.data->>'feedback','') into fel from agent_events e
      where e.task_id=new.id and e.event_type in ('agent_verification_exhausted','agent_verification_failed','agent_verification_unavailable')
        and e.created_at>=coalesce(new.claimed_at,new.created_at)
      order by e.created_at desc,e.id desc limit 1;
  end if;
  fel:=coalesce(fel,new.error,new.felko_orsak,'okänd orsak');
  new.felsignatur:=zeus_signatur_472(typ,new.felklass,fel);
  perform pg_advisory_xact_lock(hashtext('felko'),hashtext(new.felsignatur));
  select exists(select from zeus_arende where kalla='felko' and signatur=new.felsignatur) into tidigare;
  if not tidigare and not exists(select from agent_tasks where felsignatur=new.felsignatur and id<>new.id)
    then return new; end if;
  a:=zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','felko','signatur',new.felsignatur,
    'rubrik','Felkön: '||new.felsignatur,'task_id',case when tg_op='UPDATE' then new.id end,'migration','472',
    'beskrivning','Fel i '||new.source||': '||coalesce(new.error,new.felko_orsak,'okänd orsak'),
    'underlag',jsonb_build_object('task_id',new.id,'felklass',new.felklass,'signatur',new.felsignatur)));
  if not tidigare then update zeus_arende set antal=2 where id=a and antal=1; end if;
  return new;
end $$;
create trigger zzz_felko_472 before insert or update on public.agent_tasks
for each row execute function public.zeus_felko_472();

-- 253/261 ser kopplingen före nästa svep och ska inte skapa parallella frågor
-- för samma poster. Behåll äldre kopplingar om stoppvakten redan hunnit agera.
create function public.zeus_koppla_felko_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a uuid;
begin
  if old.i_felko and old.felko_at is not distinct from new.felko_at then return new; end if;
  select id into a from zeus_arende where kalla='felko' and signatur=new.felsignatur and status in ('oppen','pagar');
  if a is not null then
    insert into zeus_stoppvakt(typ,task_id,felko_at,arende_id,project_id)
      select 'felko',t.id,t.felko_at,a,t.projekt_id from agent_tasks t
       where t.felsignatur=new.felsignatur and t.i_felko and t.felko_at is not null
       order by t.id
      on conflict (task_id,felko_at) where typ='felko' do nothing;
  end if;
  return new;
end $$;
revoke all on function public.zeus_koppla_felko_472() from public,anon,authenticated,service_role;
create trigger zzz_koppla_felko_472 after insert or update on public.agent_tasks
for each row when (new.i_felko and new.felsignatur is not null) execute function public.zeus_koppla_felko_472();

create function public.zeus_styrflagga_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  typ text;
begin
  if new.fel is not distinct from old.fel then return new; end if;
  select zeus_uppdragstyp_472(goal,source) into typ from agent_tasks where id=new.task_id;
  perform zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','styrflagga',
    'signatur',zeus_signatur_472(coalesce(typ,'VÄXEL'),'styrflagga',new.fel),
    'rubrik','Styrningsflagga i Växeln','beskrivning',new.fel,'task_id',new.task_id,'migration','472',
    'underlag',jsonb_build_object('anrop_id',new.id,'flagga',new.fel)));
  return new;
end $$;
create trigger zeus_styrflagga_472 after insert or update of fel on public.zeus_vaxel_log
for each row when (new.fel like '%[GOVERNANCE_FLAG]%' or new.fel like '%governance_escalation%')
execute function public.zeus_styrflagga_472();
revoke all on function public.zeus_felko_472(),public.zeus_styrflagga_472(),
  public.zeus_signatur_472(text,text,text),public.zeus_uppdragstyp_472(text,text) from public,anon,authenticated,service_role;
revoke all on function public.zeus_felklass_472(text) from public,anon,authenticated;
grant execute on function public.zeus_felklass_472(text) to service_role;

-- 390:s svep väljer bara förfallna, icke inaktiva rader. Direktsteget
-- returnerar före allt arbete för inaktiv. Avsluta därför i samma transaktion
-- som projektet stängs, även om nästa kontroll ligger långt fram i tiden.
alter table public.zeus_projektledare_arbete_390
  alter column nasta_at drop not null,
  add constraint projektledare_tid_472 check (nasta_at is not null or lage='inaktiv');

create function public.zeus_avsluta_projektledare_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  -- Som stopp_390, utan ny agenthändelse. De två pekarna till pågående
  -- arbete måste vara null för inaktiv enligt 390:s CHECK.
  update public.zeus_projektledare_arbete_390
     set lage='inaktiv', nasta_at=null, uppfoljning_at=null, task_id=null, agarbeslut_id=null,
         orsak='projekt_dodat', updated_at=now()
   where project_id=new.id and nasta_at is not null;
  return new;
end $$;
revoke all on function public.zeus_avsluta_projektledare_472() from public,anon,authenticated,service_role;
create trigger avsluta_projektledare_472 after update of status on public.board_projects
  for each row when (new.status='dödad' and old.status is distinct from new.status)
  execute function public.zeus_avsluta_projektledare_472();

-- Ett sent anslutnings- eller väckningsförsök får inte skapa eller återaktivera
-- en rad efter stängningen. Liksom 390:s projektlås väntar vi inte på en stängare.
create function public.zeus_projektledare_startvakt_472() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op='INSERT' or (old.lage='inaktiv' and (new.lage<>'inaktiv' or new.nasta_at is not null)) then
    if (select status from public.board_projects where id=new.project_id for share nowait)='dödad' then
      return null;
    end if;
  end if;
  return new;
end $$;
revoke all on function public.zeus_projektledare_startvakt_472() from public,anon,authenticated,service_role;
create trigger projektledare_startvakt_472 before insert or update of lage,nasta_at
  on public.zeus_projektledare_arbete_390 for each row
  execute function public.zeus_projektledare_startvakt_472();

-- Även redan stängda projekt. Lämna uppdrag, beslut, ärenden och episoder i fred.
update public.zeus_projektledare_arbete_390 a
   set lage='inaktiv', nasta_at=null, uppfoljning_at=null, task_id=null, agarbeslut_id=null,
       orsak='projekt_dodat', updated_at=now()
  from public.board_projects p where p.id=a.project_id and p.status='dödad';

-- Skydda också direktdiagnosen. Svepet håller projektets status stabil fram
-- till episodens commit och hoppar över rader som håller på att stängas.
do $projekt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    ('public.zeus_stillestand_diagnos_434(uuid,timestamptz)',
     '239428e13cc4f92066f901fb9be1f276','c1ceee4463b29d8ed500003c790a26f4',
     $g$if p.id is null or a.project_id is null then$g$,
     $n$if p.id is null or p.status = 'dödad' or a.project_id is null then$n$),
    ('public.zeus_stillestand_svep_434(timestamptz)',
     'e8934749eee7d5196f53b859c5c42b8f','d5deee046ebbde29c74df8207616357f',
     $g$where a.lage not in ('inaktiv', 'klar') order by a.project_id$g$,
     $n$where p.status <> 'dödad' and a.lage not in ('inaktiv', 'klar') order by a.project_id for share of p skip locked$n$)
  ) v(fn,fore,efter,gammal,ny) loop
    d:=pg_get_functiondef(r.fn::regprocedure);
    if md5(d) is distinct from r.fore then raise exception '472: oväntad källa %',r.fn; end if;
    execute replace(d,r.gammal,r.ny);
    if md5(pg_get_functiondef(r.fn::regprocedure)) is distinct from r.efter then
      raise exception '472: fel slutkälla %',r.fn;
    end if;
  end loop;
end $projekt$;

create function public.zeus_selftest_grundstabilitet_472()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  ws uuid;
  pid uuid;
  w uuid;
  t uuid;
  b uuid;
  f uuid;
  a uuid;
  tag text := 'g1'||md5(gen_random_uuid()::text);
  sig text := 'IDÉBEVAKNING:verifiering:verifiering '||tag||' rad #';
  data jsonb := '{"p_poster":[],"p_risk_beslut":"godkand","p_sammanfattning":"Prov 472 utan tilldelning."}';
  bild jsonb;
  n int;
  prov boolean[] := '{}';
begin
  begin
    perform set_config('request.jwt.claims','',true);
    select id into strict ws from zeus_workspaces where slug='zeus';
    insert into agent_workers(name) values(tag) returning id into w;
    update zeus_installningar set varde='"skugga"' where nyckel='fordelning.lage';
    for i in 1..2 loop
      insert into agent_tasks(goal,workspace_id,status,claimed_at,claimed_by)
      values('[TEXTLÄGE] [FORDELNING] '||tag,ws,'running',now(),w) returning id into t;
      bild:=zeus_fordelning_bild_472(t,w,'{"leveranser":13}');
      b:=(bild->>'bild_id')::uuid;
      f:=zeus_fordelning_utkast_472(b,'forslag',data);
      prov:=array_append(prov,zeus_fordelning_utkast_472(b,'forslag',data)=f);
      if i=1 then
        update agent_tasks set status='failed',error='Verifiering '||tag where id=t;
        prov:=array_append(prov,exists(select from zeus_fordelning_forslag where id=f and status='utkast')
          and not exists(select from zeus_fordelning_forslag where bild_id=b and status='bekraftad'));
      else
        update zeus_installningar set varde='"av"' where nyckel='fordelning.lage';
        prov:=array_append(prov,zeus_fordelning_lage()='av' and bild=zeus_fordelning_bild_472(t,w,'{"leveranser":0}')
          and bild->>'leveranser'='13' and bild->>'lage'='skugga' and length(bild->>'bild_sha256')=64);
        update zeus_installningar set varde='"skugga"' where nyckel='fordelning.lage';
        begin
          update agent_tasks set status='completed',verifierad_bild=b where id=t;
          if not exists(select from zeus_fordelning_forslag where id=f and status='bekraftad') then
            raise exception 'ingen bekräftelse';
          end if;
          raise exception '472_atomic';
        exception when raise_exception then
          if sqlerrm<>'472_atomic' then raise; end if;
        end;
        prov:=array_append(prov,exists(select from zeus_fordelning_forslag where id=f and status='utkast'));
        update agent_tasks set status='completed',verifierad_bild=b where id=t;
        update agent_tasks set status='completed' where id=t;
        prov:=array_append(prov,(select count(*)=1 from zeus_fordelning_forslag where bild_id=b and status='bekraftad'));
      end if;
    end loop;

    insert into agent_tasks(goal,workspace_id,status,error,i_felko,felko_at)
      values('[TEXTLÄGE] [IDÉBEVAKNING] '||tag,ws,'failed','Verifiering '||tag||' rad 1',true,now());
    prov:=array_append(prov,not exists(select from zeus_arende where kalla='felko' and signatur=sig));
    insert into agent_tasks(goal,workspace_id,status,error,i_felko,felko_at)
      values('[IDÉBEVAKNING] '||tag,ws,'failed','Verifiering '||tag||' rad 2',true,now());
    select id into a from zeus_arende where kalla='felko' and signatur=sig and antal=2;
    prov:=array_append(prov,a is not null);
    insert into agent_tasks(goal,workspace_id,status,error,i_felko,felko_at)
      select '[IDÉBEVAKNING] '||tag,ws,'failed','Verifiering '||tag||' rad '||i,true,now() from generate_series(3,22) i;
    prov:=array_append(prov,(select count(*)=1 and max(antal)=22 from zeus_arende where kalla='felko' and signatur=sig)
      and (select count(*)=22 from zeus_stoppvakt where arende_id=a));
    insert into agent_tasks(goal,workspace_id,status,error,i_felko,felko_at)
      select '[IDÉBEVAKNING] '||tag,ws,'failed','Verifiering '||tag||' annat',true,now() from generate_series(1,2);
    prov:=array_append(prov,(select count(*)=2 from zeus_arende where kalla='felko' and signatur like '%'||tag||'%'));
    update zeus_arende set status='stangd',stangd_at=now() where id=a;
    insert into agent_tasks(goal,workspace_id,status,error,i_felko,felko_at)
      values('[IDÉBEVAKNING] '||tag,ws,'failed','Verifiering '||tag||' rad 23',true,now());
    prov:=array_append(prov,exists(select from zeus_arende where kalla='felko' and signatur=sig and id<>a and antal=1));

    insert into agent_tasks(goal,workspace_id,status)
      values('[IDÉBEVAKNING] '||tag,ws,'cancelled') returning id into t;
    insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,steg,status,kostnad_sek,exekverare,fel)
      values(ws,t,'klassa','anthropic','g1',1,'hoppad',0,'selftest',
             'governance_escalation: [GOVERNANCE_FLAG] '||tag||repeat('x',4500));
    prov:=array_append(prov,exists(select from zeus_arende where task_id=t and kalla='styrflagga'
      and underlag->>'flagga'='governance_escalation: [GOVERNANCE_FLAG] '||tag||repeat('x',4500)));
    begin
      insert into agent_tasks(goal,workspace_id,source) values(tag,ws,null);
      prov:=array_append(prov,false);
    exception when check_violation then
      prov:=array_append(prov,exists(select from agent_tasks where id=t and source='agent:idébevakning'));
    end;
    insert into agent_tasks(goal,workspace_id,status,claimed_at,claimed_by)
      values('[TEXTLÄGE] [FORDELNING-BESLUT] '||tag,ws,'running',now(),w) returning id into t;
    b:=(zeus_fordelning_bild_472(t,w,jsonb_build_object('forslag',jsonb_build_object('id',f)))->>'bild_id')::uuid;
    perform zeus_fordelning_utkast_472(b,'beslut',jsonb_build_object(
      'p_forslag',f,'p_beslut','godkand','p_motivering','Boarden godkänner G1-provet.'));
    prov:=array_append(prov,not exists(select from zeus_fordelning_beslut where forslag_id=f));
    update agent_tasks set status='completed',verifierad_bild=b where id=t;
    prov:=array_append(prov,(select count(*)=1 from zeus_fordelning_beslut where forslag_id=f));
    foreach tag in array array['växeln HTTP 409 ingen_modell','max_tokens timeout','Verifiering HTTP 502'] loop
      insert into agent_tasks(goal,workspace_id,status,claimed_at,claimed_by)
        values('G1 självtest '||w,ws,'running',now(),w) returning id into t;
      n:=0;
      loop
        update agent_tasks set status='failed',error=tag where id=t;
        exit when not exists(select from agent_tasks where id=t and status='pending') or n>2;
        n:=n+1;
        update agent_tasks set status='running',claimed_by=w,claimed_at=now() where id=t;
      end loop;
      prov:=array_append(prov,exists(select from agent_tasks where id=t and i_felko and felklass=zeus_felklass_472(tag))
        and case when tag like '%409%' then n=(zeus_installning('exekverare.omforsok') #>> '{}')::int and n<=2
          and zeus_utredning_tillfalligt_fel(tag)
        else n=0 and not zeus_utredning_tillfalligt_fel(tag) end);
    end loop;
    -- Endast egna rader i nattprovet. Hela svepen körs i X7:s kastbara bas.
    insert into board_projects(name,slug,status,phase,created_at)
      values('G1 avslut','g1-'||left(md5(w::text),20),'aktiv','Idé',now()-interval '2 days') returning id into pid;
    insert into zeus_projektledare_arbete_390(project_id,lage) values(pid,'vantar_slutbevis');
    update board_projects set status='dödad',closed_at=now() where id=pid;
    perform zeus_projektledare_steg_390(pid);
    prov:=array_append(prov,exists(select from zeus_projektledare_arbete_390
      where project_id=pid and lage='inaktiv' and nasta_at is null and uppfoljning_at is null)
      and not exists(select from agent_events e where e.data->>'project_id'=pid::text and event_type='projektledare_steg_390'));
    prov:=array_append(prov,zeus_stillestand_diagnos_434(pid) @> '{"ansluten":false,"still":false}');
    raise exception 'zeus_selftest_rollback';
  exception when raise_exception then
    if sqlerrm<>'zeus_selftest_rollback' then raise; end if;
  end;
  return query select v.namn,coalesce(prov[v.i],false),'472'::text from unnest(array[
    'utkast idempotent','underkänt bara utkast','nytt uppdrag idempotent','datadrift','atomär återgång',
    'exakt en bekräftelse','första felet','andra felet','22 i ett ärende','två orsaker','nytt efter stängt',
    'hela styrflaggan','källa','inget beslut före verifiering','ett beslut', '409 enligt ägarvärde','max_tokens utan omtag','verifiering utan omtag',
    '390 avslutad utan steg','434 hoppar över dödad']) with ordinality v(namn,i);
end $$;
revoke all on function public.zeus_selftest_grundstabilitet_472() from public,anon,authenticated,service_role;
