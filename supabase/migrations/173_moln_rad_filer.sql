-- 173: molnets sparade filer får även Rådets mapp docs/rad/.
--
-- cloud_runtime.py sparar sedan 3604b72 (2026-10-26) filer under docs/cloud/ och docs/rad/
-- (PREFIXES), men sökvägsregeln i zeus_cloud_files (047) godtog bara products/ och
-- docs/{board,drafts,research,styrelsemote,cloud}/. Varje molnkörning där Rådet skrev en analys
-- nekades därför av zeus_cloud_files_path_check, och hela sparningen föll (cloud_checkpoint_failed,
-- 2026-10-28 13:46 och 13:55 UTC). Domaren hittade sedan inte experternas analyser.
--
-- Regeln är i övrigt oförändrad: samma filändelser, samma förbjudna namn och samma längd.
-- Vakten (storlek per fil och totalt, innehåll som liknar en hemlighet, bara service_role)
-- ligger i triggern från 047 och ändras inte. Inga data tas bort eller skrivs över; alla
-- befintliga rader uppfyller den nya regeln eftersom den bara lägger till en mapp.

alter table zeus_cloud_files drop constraint zeus_cloud_files_path_check;
alter table zeus_cloud_files add constraint zeus_cloud_files_path_check
  check (length(path) <= 300
         and path ~ '^(products|docs/(board|drafts|research|styrelsemote|cloud|rad))/([A-Za-z0-9_-][A-Za-z0-9_.-]*/)*[A-Za-z0-9_-][A-Za-z0-9_.-]*\.(md|txt|json|csv|html|css|js|mjs|ts|tsx|py|svg|yaml|yml|toml|sql)$'
         and path !~* '(\.env|secret|credential|password|token|private_key|id_rsa|node_modules|__pycache__|\.git)');

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_moln_rad_filer();  Allt rullas tillbaka.
create or replace function zeus_selftest_moln_rad_filer()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  p text;
  msg text;
begin
  -- 1. Rådets analys i docs/rad/<råd>/<fil>.md sparas, som molnet skriver den.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_cloud_files (path, content, content_sha, source_commit)
    values ('docs/rad/2026-10-28-ea78ff14/refraim-trust-transparency.md', 'analys',
            encode(sha256(convert_to('analys', 'UTF8')), 'hex'), 'abc1234');
    if not exists (select 1 from zeus_cloud_files where path = 'docs/rad/2026-10-28-ea78ff14/refraim-trust-transparency.md') then
      msg := 'raden sparades inte';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Rådets analys i docs/rad/ sparas'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Regeln är lika snäv som förut i den nya mappen och utanför den.
  msg := null;
  foreach p in array array['docs/rad/../worker_v1_2.py', 'docs/rad/.env', 'docs/rad/x/api-secret.md',
                           'docs/rad/x/bild.png', 'docs/rad', 'docs/radx/a.md', 'docs/annat/a.md',
                           'worker_v1_2.py', 'supabase/migrations/x.sql'] loop
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      insert into zeus_cloud_files (path, content, content_sha, source_commit)
      values (p, 'x', encode(sha256(convert_to('x', 'UTF8')), 'hex'), 'abc1234');
      if msg is null then msg := 'sökvägen ' || p || ' godtogs'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm = 'zeus_selftest_rollback' then null;
      elsif sqlerrm not like '%zeus_cloud_files_path_check%' and msg is null then msg := p || ': ' || sqlerrm; end if;
    end;
  end loop;
  test := 'sökvägar utanför de godkända mapparna, dolda filer, hemlighetsnamn och fel filtyp nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. De mappar som redan var godkända är det fortfarande.
  msg := null;
  foreach p in array array['products/demo/a.md', 'docs/board/a.md', 'docs/drafts/a.md', 'docs/research/a.md',
                           'docs/styrelsemote/a.md', 'docs/cloud/a.md'] loop
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      insert into zeus_cloud_files (path, content, content_sha, source_commit)
      values (p, 'x', encode(sha256(convert_to('x', 'UTF8')), 'hex'), 'abc1234');
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' and msg is null then msg := p || ': ' || sqlerrm; end if;
    end;
  end loop;
  test := 'de tidigare godkända mapparna sparas som förut'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  perform set_config('request.jwt.claims', '', true);
end $$;
revoke all on function zeus_selftest_moln_rad_filer() from public, anon, authenticated, service_role;
