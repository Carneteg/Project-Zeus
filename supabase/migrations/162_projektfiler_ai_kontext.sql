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
  project_id uuid not null references board_projects (id) on delete cascade,
  storage_sokvag text not null unique,
  filnamn text not null check (length(filnamn) between 1 and 200),
  typ text not null check (typ in ('txt', 'md', 'pdf', 'docx')),
  storlek bigint not null check (storlek between 1 and 10485760),
  anteckning text check (length(anteckning) <= 500),
  anvand_i_ai boolean not null default true,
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
    if (new.id, new.project_id, new.storage_sokvag, new.filnamn, new.typ, new.storlek, new.skapad)
       is distinct from
       (old.id, old.project_id, old.storage_sokvag, old.filnamn, old.typ, old.storlek, old.skapad) then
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
select f.id, f.project_id, f.filnamn, f.typ, f.storlek, f.anteckning, f.anvand_i_ai,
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
  p_project uuid, p_sokvag text, p_anteckning text default null, p_anvand_i_ai boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o record; v_id uuid; v_filnamn text; v_typ text; v_mime text; v_vantad text; v_storlek bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren registrerar projektfiler';
  end if;
  if not exists (select 1 from board_projects where id = p_project) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if length(coalesce(p_anteckning, '')) > 500 then
    raise exception 'zeus_spärr: anteckningen är högst 500 tecken';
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
  if exists (select 1 from zeus_projektfiler where storage_sokvag = p_sokvag) then
    raise exception 'zeus_spärr: filen är redan registrerad';
  end if;
  if p_anvand_i_ai and (select count(*) from zeus_projektfiler where project_id = p_project and anvand_i_ai) >= 5 then
    raise exception 'zeus_spärr: högst fem filer används av AI per projekt';
  end if;
  perform set_config('zeus.projektfil_fn', '1', true);
  insert into zeus_projektfiler(project_id, storage_sokvag, filnamn, typ, storlek, anteckning, anvand_i_ai)
  values (p_project, p_sokvag, v_filnamn, v_typ, v_storlek, nullif(btrim(p_anteckning), ''), p_anvand_i_ai)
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
revoke execute on function zeus_projektfil_registrera(uuid,text,text,boolean) from public, anon, service_role;
grant execute on function zeus_projektfil_registrera(uuid,text,text,boolean) to authenticated;
revoke execute on function zeus_projektfil_anvand(uuid,boolean) from public, anon, service_role;
grant execute on function zeus_projektfil_anvand(uuid,boolean) to authenticated;
