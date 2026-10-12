-- 047: Molnexekverarens sparade filer (steg 2 i vägen till takeover,
-- docs/granskning/2026-10-12-molnexekveraren.md; PR #1 README punkt 2).
--
-- Molnexekveraren kör på en ny maskin varje gång. Filer den skriver under
-- products/ och docs/{board,drafts,research,styrelsemote,cloud}/ sparas här
-- efter ett uppdrag och läggs tillbaka före nästa. GitHub main är kodens
-- sanning; tabellen är körningsdata. Bara arbetsytan zeus: claim_next_task
-- ger bara zeus-uppdrag.
--
-- Databasen kontrollerar själv, oavsett vad adaptern gör:
--   sökväg (bara de godkända mapparna och textfiler), kontrollsumma
--   (content_sha = sha256 över UTF-8), storlek per fil och totalt
--   (inställningarna moln.checkpoint_*), och att innehållet inte liknar en
--   hemlighet. Bara molnexekveraren (service_role) skriver. Ägaren ser
--   metadata och kan ta bort en rad för att lösa en konflikt, men varken
--   ägarens webbläsare eller någon annan läser innehållet (bara servern).
-- konflikt_at/konflikt (granskningen V2): en konflikt mot GitHub markeras
-- per fil i stället för att stoppa alla körningar.
--
-- Självtestet zeus_selftest_moln ligger i 048: Supabase-kopplingen kör inte
-- en migration vars självtest innehåller riktiga ändringar utan en bekräftelse
-- som inte når fram (samma mönster som 039).

-- ================================================================ inställningar (0.10)

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('moln.checkpoint_fil_max_kb', '200', '200', 'heltal', 1, 2000, null, 'kB',
   'Största fil som molnexekveraren sparar mellan körningar.'),
  ('moln.checkpoint_totalt_max_kb', '5000', '5000', 'heltal', 100, 50000, null, 'kB',
   'Största sammanlagda storlek på molnexekverarens sparade filer.');

-- ================================================================ tabellen

create table zeus_cloud_files (
  path text primary key
    check (length(path) <= 300
           and path ~ '^(products|docs/(board|drafts|research|styrelsemote|cloud))/([A-Za-z0-9_-][A-Za-z0-9_.-]*/)*[A-Za-z0-9_-][A-Za-z0-9_.-]*\.(md|txt|json|csv|html|css|js|mjs|ts|tsx|py|svg|yaml|yml|toml|sql)$'
           and path !~* '(\.env|secret|credential|password|token|private_key|id_rsa|node_modules|__pycache__|\.git)'),
  content text not null,
  content_sha text not null,
  base_sha text check (base_sha ~ '^[0-9a-f]{64}$'),
  source_commit text not null check (source_commit ~ '^[0-9a-f]{7,40}$'),
  updated_at timestamptz not null default now(),
  konflikt_at timestamptz,
  konflikt text check (konflikt is null or length(konflikt) <= 500),
  check (content_sha = encode(sha256(convert_to(content, 'UTF8')), 'hex')),
  check ((konflikt_at is null) = (konflikt is null))
);

comment on table zeus_cloud_files is
  'Molnexekverarens sparade filer mellan körningar (arbetsytan zeus). GitHub main är kodens sanning. Bara service_role skriver; ägaren ser metadata (vyn zeus_moln_filer) och kan ta bort en rad. Innehållet läses bara av servern.';

create or replace function zeus_cloud_files_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  fil_max int := (zeus_installning('moln.checkpoint_fil_max_kb') #>> '{}')::int * 1000;
  tot_max bigint := (zeus_installning('moln.checkpoint_totalt_max_kb') #>> '{}')::bigint * 1000;
  totalt bigint;
begin
  if tg_op = 'DELETE' then
    if not zeus_is_owner_or_sql() and zeus_request_role() <> 'service_role' then
      raise exception 'zeus_spärr: bara ägaren eller molnexekveraren tar bort sparade filer';
    end if;
    return old;
  end if;
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: bara molnexekveraren sparar filer';
  end if;
  if octet_length(new.content) > fil_max then
    raise exception 'zeus_spärr: % är större än % kB (moln.checkpoint_fil_max_kb)', new.path, fil_max / 1000;
  end if;
  if new.content ~ '(sk-ant-[A-Za-z0-9_-]{20,}|sb_secret_[A-Za-z0-9_-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY|eyJhbGciOi[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]*cm9sZSI6InNlcnZpY2Vfcm9sZS)' then
    raise exception 'zeus_spärr: % liknar en hemlighet och sparas inte', new.path;
  end if;
  select coalesce(sum(octet_length(content)), 0) into totalt from zeus_cloud_files where path <> new.path;
  if totalt + octet_length(new.content) > tot_max then
    raise exception 'zeus_spärr: de sparade filerna skulle bli större än % kB (moln.checkpoint_totalt_max_kb)', tot_max / 1000;
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger zeus_cloud_files_guard before insert or update or delete on zeus_cloud_files
  for each row execute function zeus_cloud_files_guard();

-- Metadata för Kommandobryggan; innehållet ingår inte.
create view zeus_moln_filer with (security_invoker = true) as
select path, octet_length(content) as byte, content_sha, base_sha, source_commit, updated_at, konflikt_at, konflikt
from zeus_cloud_files;

-- ================================================================ RLS och rättigheter

alter table zeus_cloud_files enable row level security;
create policy zeus_cloud_files_owner_read on zeus_cloud_files for select to authenticated using (is_admin());
create policy zeus_cloud_files_owner_delete on zeus_cloud_files for delete to authenticated using (is_admin());

revoke all on zeus_cloud_files, zeus_moln_filer from anon;
revoke all on zeus_cloud_files from authenticated;
-- Ägaren ser metadata och tar bort rader; content är inte med.
grant select (path, content_sha, base_sha, source_commit, updated_at, konflikt_at, konflikt) on zeus_cloud_files to authenticated;
grant delete on zeus_cloud_files to authenticated;
grant select on zeus_moln_filer to authenticated;

revoke execute on function zeus_cloud_files_guard() from public, anon, authenticated;
