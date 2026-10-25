-- 162: Projektfiler som samma, frysta AI-kontext oavsett modellväg.
-- Filerna ligger privat. Databasen verifierar objekt, typ, storlek, projekt och
-- tak innan metadata registreras. Högst fem filer kan vara aktiva för AI.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('zeus-projektfiler', 'zeus-projektfiler', false, 10485760,
        array['text/plain', 'text/markdown', 'application/pdf',
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document'])
on conflict (id) do update set public = false, file_size_limit = 10485760,
  allowed_mime_types = excluded.allowed_mime_types;

create policy zeus_projektfiler_agare_laddar_upp on storage.objects for insert to authenticated
  with check (bucket_id = 'zeus-projektfiler' and public.is_admin());
create policy zeus_projektfiler_agare_laser on storage.objects for select to authenticated
  using (bucket_id = 'zeus-projektfiler' and public.is_admin());
create policy zeus_projektfiler_agare_tar_bort_objekt on storage.objects for delete to authenticated
  using (bucket_id = 'zeus-projektfiler' and public.is_admin());

create table zeus_projektfiler (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  storage_sokvag text not null unique,
  filnamn text not null check (length(filnamn) between 1 and 200),
  typ text not null check (typ in ('txt', 'md', 'pdf', 'docx')),
  storlek bigint not null check (storlek between 1 and 10485760),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  anteckning text check (length(anteckning) <= 500),
  anvand_i_ai boolean not null default true,
  radering_begard boolean not null default false,
  skapad timestamptz not null default now(),
  uppdaterad timestamptz not null default now(),
  check (storage_sokvag ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$')
);
create index zeus_projektfiler_projekt on zeus_projektfiler (project_id, skapad);

create or replace function zeus_projektfil_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(current_setting('zeus.projektfil_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: projektfiler ändras bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if (new.id, new.project_id, new.storage_sokvag, new.filnamn, new.typ, new.storlek, new.sha256, new.skapad)
       is distinct from
       (old.id, old.project_id, old.storage_sokvag, old.filnamn, old.typ, old.storlek, old.sha256, old.skapad) then
      raise exception 'zeus_spärr: en registrerad projektfil är oföränderlig';
    end if;
    new.uppdaterad := now();
  end if;
  return coalesce(new, old);
end $$;
create trigger zeus_projektfil_guard before insert or update or delete on zeus_projektfiler
  for each row execute function zeus_projektfil_guard();

alter table zeus_projektfiler enable row level security;
create policy zeus_projektfiler_agare on zeus_projektfiler for select to authenticated
  using (public.is_admin());
revoke all on zeus_projektfiler from public, anon, authenticated, service_role;
grant select on zeus_projektfiler to authenticated, service_role;

create view zeus_projektfil_status with (security_invoker = true) as
select f.id, f.project_id, f.storage_sokvag, f.filnamn, f.typ, f.storlek, f.sha256, f.anteckning, f.anvand_i_ai, f.radering_begard,
       f.skapad, f.uppdaterad,
       'zeus://projekt/' || f.project_id || '/fil/' || f.id as referens,
       b.slug as bygge_slug, b.senaste_commit as bygge_commit, b.url as bygge_url
from zeus_projektfiler f
left join zeus_projektbyggen b on b.project_id = f.project_id;
revoke all on zeus_projektfil_status from public, anon;
grant select on zeus_projektfil_status to authenticated;

create view zeus_projektbygge_referens with (security_invoker = true) as
select b.project_id, b.slug, b.senaste_commit, b.url,
       'zeus://projekt/' || b.project_id || '/bygge/' || coalesce(b.senaste_commit, 'ej-pushat') as referens
from zeus_projektbyggen b;
revoke all on zeus_projektbygge_referens from public, anon;
grant select on zeus_projektbygge_referens to authenticated;

create or replace function zeus_projektfil_registrera(
  p_project uuid, p_sokvag text, p_sha256 text, p_anteckning text default null, p_anvand_i_ai boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o record; befintlig zeus_projektfiler; v_id uuid; v_filnamn text; v_typ text; v_mime text; v_vantad text; v_storlek bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren registrerar projektfiler';
  end if;
  perform 1 from board_projects where id = p_project for update;
  if not found then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if length(coalesce(p_anteckning, '')) > 500 then
    raise exception 'zeus_spärr: anteckningen är högst 500 tecken';
  end if;
  if coalesce(p_sha256, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'zeus_spärr: filens sha256 saknas eller är ogiltig';
  end if;
  if coalesce(p_sokvag, '') !~ ('^' || p_project::text || '/[0-9a-f-]{36}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$') then
    raise exception 'zeus_spärr: filens sökväg tillhör inte projektet';
  end if;
  select name, metadata into o from storage.objects
   where bucket_id = 'zeus-projektfiler' and name = p_sokvag;
  if not found then raise exception 'zeus_spärr: filen finns inte i zeus-projektfiler'; end if;
  v_filnamn := split_part(p_sokvag, '/', 3);
  v_typ := lower(substring(v_filnamn from '\.([A-Za-z0-9]+)$'));
  v_mime := lower(split_part(coalesce(o.metadata ->> 'mimetype', ''), ';', 1));
  v_storlek := coalesce((o.metadata ->> 'size')::bigint, 0);
  if v_typ not in ('txt', 'md', 'pdf', 'docx') then
    raise exception 'zeus_spärr: bara txt, md, pdf och docx';
  end if;
  v_vantad := case v_typ when 'txt' then 'text/plain' when 'md' then 'text/markdown'
    when 'pdf' then 'application/pdf'
    else 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' end;
  if v_mime <> v_vantad and not (v_typ = 'md' and v_mime = 'text/plain') then
    raise exception 'zeus_spärr: filtypen stämmer inte med filändelsen';
  end if;
  if v_storlek < 1 or v_storlek > 10485760 then
    raise exception 'zeus_spärr: filen ska vara 1 byte till 10 MB';
  end if;
  select * into befintlig from zeus_projektfiler where storage_sokvag = p_sokvag;
  if found then
    if befintlig.project_id = p_project and befintlig.sha256 = p_sha256 then
      return jsonb_build_object('id', befintlig.id, 'project_id', p_project,
        'referens', 'zeus://projekt/' || p_project || '/fil/' || befintlig.id,
        'anvand_i_ai', befintlig.anvand_i_ai, 'idempotent', true);
    end if;
    raise exception 'zeus_spärr: sökvägen är redan bunden till en annan filversion';
  end if;
  if p_anvand_i_ai and (select count(*) from zeus_projektfiler where project_id = p_project and anvand_i_ai and not radering_begard) >= 5 then
    raise exception 'zeus_spärr: högst fem filer används av AI per projekt';
  end if;
  perform set_config('zeus.projektfil_fn', '1', true);
  insert into zeus_projektfiler(project_id, storage_sokvag, filnamn, typ, storlek, sha256, anteckning, anvand_i_ai)
  values (p_project, p_sokvag, v_filnamn, v_typ, v_storlek, p_sha256, nullif(btrim(p_anteckning), ''), p_anvand_i_ai)
  returning id into v_id;
  perform set_config('zeus.projektfil_fn', '', true);
  return jsonb_build_object('id', v_id, 'project_id', p_project,
    'referens', 'zeus://projekt/' || p_project || '/fil/' || v_id, 'anvand_i_ai', p_anvand_i_ai);
end $$;

create or replace function zeus_projektfil_anvand(p_fil uuid, p_anvand_i_ai boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_project uuid;
begin
  if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren ändrar AI-underlag'; end if;
  select project_id into v_project from zeus_projektfiler where id = p_fil for update;
  if not found then raise exception 'zeus_spärr: projektfilen finns inte'; end if;
  if (select radering_begard from zeus_projektfiler where id=p_fil) then
    raise exception 'zeus_spärr: filens borttagning är redan påbörjad';
  end if;
  perform 1 from board_projects where id = v_project for update;
  if p_anvand_i_ai and (select count(*) from zeus_projektfiler
      where project_id = v_project and anvand_i_ai and id <> p_fil) >= 5 then
    raise exception 'zeus_spärr: högst fem filer används av AI per projekt';
  end if;
  perform set_config('zeus.projektfil_fn', '1', true);
  update zeus_projektfiler set anvand_i_ai = p_anvand_i_ai where id = p_fil;
  perform set_config('zeus.projektfil_fn', '', true);
  return jsonb_build_object('id', p_fil, 'anvand_i_ai', p_anvand_i_ai);
end $$;

revoke execute on function zeus_projektfil_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_projektfil_registrera(uuid,text,text,text,boolean) from public, anon, service_role;
grant execute on function zeus_projektfil_registrera(uuid,text,text,text,boolean) to authenticated;
revoke execute on function zeus_projektfil_anvand(uuid,boolean) from public, anon, service_role;
grant execute on function zeus_projektfil_anvand(uuid,boolean) to authenticated;

create or replace function zeus_projektfil_borttagning_borja(p_fil uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare f zeus_projektfiler;
begin
  if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren tar bort projektfiler'; end if;
  select * into f from zeus_projektfiler where id=p_fil for update;
  if not found then return jsonb_build_object('id',p_fil,'redan_borta',true); end if;
  perform 1 from board_projects where id=f.project_id for update;
  perform set_config('zeus.projektfil_fn','1',true);
  update zeus_projektfiler set anvand_i_ai=false,radering_begard=true where id=p_fil;
  perform set_config('zeus.projektfil_fn','',true);
  return jsonb_build_object('id',p_fil,'project_id',f.project_id,'storage_sokvag',f.storage_sokvag,
    'sha256',f.sha256,'radering_begard',true);
end $$;

create or replace function zeus_projektfil_borttagning_slutfor(p_fil uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare f zeus_projektfiler;
begin
  if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren tar bort projektfiler'; end if;
  select * into f from zeus_projektfiler where id=p_fil for update;
  if not found then return jsonb_build_object('id',p_fil,'redan_borta',true); end if;
  if not f.radering_begard then raise exception 'zeus_spärr: borttagningen är inte påbörjad'; end if;
  if exists(select 1 from storage.objects where bucket_id='zeus-projektfiler' and name=f.storage_sokvag) then
    raise exception 'zeus_spärr: Storage-objektet finns kvar; metadata behålls';
  end if;
  perform set_config('zeus.projektfil_fn','1',true);
  delete from zeus_projektfiler where id=p_fil;
  perform set_config('zeus.projektfil_fn','',true);
  return jsonb_build_object('id',p_fil,'borttagen',true);
end $$;

revoke execute on function zeus_projektfil_borttagning_borja(uuid) from public,anon,service_role;
grant execute on function zeus_projektfil_borttagning_borja(uuid) to authenticated;
revoke execute on function zeus_projektfil_borttagning_slutfor(uuid) from public,anon,service_role;
grant execute on function zeus_projektfil_borttagning_slutfor(uuid) to authenticated;

-- Körs av CI och rullar tillbaka all testdata.
create or replace function zeus_selftest_projektfiler()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  pid uuid; fid uuid; first_id uuid; again_id uuid; i int; path text; msg text; frow record;
  limit_blocked boolean := false; restrict_blocked boolean := false;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects(name, thesis, status) values ('selftest-162', 'projektfiler', 'aktiv') returning id into pid;
    for i in 1..6 loop
      fid := gen_random_uuid(); path := pid || '/' || fid || '/fil' || i || '.txt';
      insert into storage.objects(bucket_id, name, metadata)
      values ('zeus-projektfiler', path, jsonb_build_object('mimetype','text/plain','size',100));
      perform set_config('request.jwt.claims', owner_claims, true);
      if i <= 5 then
        if i = 1 then
          first_id := (zeus_projektfil_registrera(pid,path,repeat('a',64),'test',true)->>'id')::uuid;
          again_id := (zeus_projektfil_registrera(pid,path,repeat('a',64),'test',true)->>'id')::uuid;
          if first_id is distinct from again_id then msg := 'idempotent registrering gav nytt id'; end if;
        else
          perform zeus_projektfil_registrera(pid,path,repeat(i::text,64),'test',true);
        end if;
      else
        begin
          perform zeus_projektfil_registrera(pid,path,repeat('f',64),'test',true);
          msg := coalesce(msg,'sex aktiva filer godtogs');
        exception when others then limit_blocked := position('högst fem' in sqlerrm)>0;
        end;
      end if;
      perform set_config('request.jwt.claims', '', true);
    end loop;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projektfil_anvand(first_id,false);
    if (select count(*) from zeus_projektfiler where project_id=pid and anvand_i_ai) <> 4 then
      msg := coalesce(msg,'toggle ändrade inte aktivt antal');
    end if;
    if not limit_blocked then msg := coalesce(msg,'femfilsgränsen gav inte rätt fel'); end if;
    begin
      insert into zeus_projektfiler(project_id,storage_sokvag,filnamn,typ,storlek,sha256)
      values(pid,pid||'/'||gen_random_uuid()||'/direkt.txt','direkt.txt','txt',10,repeat('a',64));
      msg := coalesce(msg,'direkt insert godtogs');
    exception when others then null;
    end;
    perform zeus_projektfil_borttagning_borja(first_id);
    begin
      perform zeus_projektfil_borttagning_slutfor(first_id);
      msg := coalesce(msg,'metadata togs bort medan Storage-objektet fanns kvar');
    exception when others then
      if position('Storage-objektet finns kvar' in sqlerrm)=0 then msg := coalesce(msg,'fel borttagningsspärr'); end if;
    end;
    perform set_config('request.jwt.claims','',true);
    delete from storage.objects where bucket_id='zeus-projektfiler' and name=(select storage_sokvag from zeus_projektfiler where id=first_id);
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_projektfil_borttagning_slutfor(first_id);
    if exists(select 1 from zeus_projektfiler where id=first_id) then msg:=coalesce(msg,'metadata slutfördes inte'); end if;
    perform set_config('request.jwt.claims','',true);
    begin
      delete from board_projects where id=pid;
      msg:=coalesce(msg,'projekt med kvarvarande filer kunde raderas');
    exception when foreign_key_violation then restrict_blocked:=true;
      when others then msg:=coalesce(msg,'projekt-radering gav fel spärr');
    end;
    if not restrict_blocked then msg:=coalesce(msg,'projektfiler gav inte avsiktlig RESTRICT'); end if;
    for frow in select id,storage_sokvag from zeus_projektfiler where project_id=pid loop
      perform set_config('request.jwt.claims',owner_claims,true);
      perform zeus_projektfil_borttagning_borja(frow.id);
      perform set_config('request.jwt.claims','',true);
      delete from storage.objects where bucket_id='zeus-projektfiler' and name=frow.storage_sokvag;
      perform set_config('request.jwt.claims',owner_claims,true);
      perform zeus_projektfil_borttagning_slutfor(frow.id);
    end loop;
    perform set_config('request.jwt.claims','',true);
    delete from storage.objects where bucket_id='zeus-projektfiler' and name like pid::text||'/%';
    delete from board_projects where id=pid;
    if exists(select 1 from board_projects where id=pid) then msg:=coalesce(msg,'tomt projekt kunde inte raderas'); end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projektfiler: idempotent registrering, sha256, femfilsgräns, toggle och guard';
  ok := msg is null; detalj := coalesce(msg,'ok'); return next;

  test := 'projektfiler: ACL och privata vyer';
  ok := has_table_privilege('service_role','zeus_projektfiler','select')
    and not has_table_privilege('service_role','zeus_projektfiler','insert')
    and has_function_privilege('authenticated','zeus_projektfil_registrera(uuid,text,text,text,boolean)','execute')
    and not has_function_privilege('service_role','zeus_projektfil_registrera(uuid,text,text,text,boolean)','execute')
    and has_function_privilege('authenticated','zeus_projektfil_borttagning_borja(uuid)','execute')
    and has_function_privilege('authenticated','zeus_projektfil_borttagning_slutfor(uuid)','execute')
    and not (select public from storage.buckets where id='zeus-projektfiler');
  detalj := case when ok then 'ok' else 'fel ACL eller publik bucket' end; return next;
end $$;
revoke execute on function zeus_selftest_projektfiler() from public, anon, authenticated, service_role;
