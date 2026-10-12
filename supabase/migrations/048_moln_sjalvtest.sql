-- 048: Självtestet för molnexekverarens sparade filer (047).
-- Utbrutet ur 047: Supabase-kopplingen (MCP) hängde på apply_migration när
-- självtestet låg i samma fil. Testet ändrar inget som blir kvar: varje fall
-- rullas tillbaka, och ägarens rätt att ta bort en rad prövas som rättighet
-- och policy i stället för med en riktig borttagning.

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_moln();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_moln()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text; p text;
  sha text := encode(sha256(convert_to('hej å', 'UTF8')), 'hex');
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_cloud_files (path, content, content_sha, source_commit)
    values ('products/demo/resultat.md', 'hej å', sha, 'abc1234');
    if not exists (select 1 from zeus_moln_filer where path = 'products/demo/resultat.md' and byte = 6) then
      msg := 'raden syns inte i vyn med rätt storlek';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'molnexekveraren sparar en giltig fil och vyn visar metadata';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_cloud_files (path, content, content_sha, source_commit)
    values ('products/demo/resultat.md', 'hej å', repeat('0', 64), 'abc1234');
    msg := 'en fel kontrollsumma godtogs';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%check%' then msg := sqlerrm; end if;
  end;
  test := 'fel kontrollsumma nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  foreach p in array array['products/../worker_v1_2.py', 'products/.env', 'worker_v1_2.py', 'supabase/migrations/x.sql',
                           'products/a\b.py', 'products/api-secret.md', '/tmp/resultat.md', 'products/demo/bild.png'] loop
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      insert into zeus_cloud_files (path, content, content_sha, source_commit) values (p, 'x', encode(sha256(convert_to('x', 'UTF8')), 'hex'), 'abc1234');
      if msg is null then msg := 'sökvägen ' || p || ' godtogs'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%check%' and msg is null then msg := sqlerrm; end if;
    end;
  end loop;
  test := 'sökvägar utanför de godkända mapparna, dolda filer och hemlighetsnamn nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_cloud_files (path, content, content_sha, source_commit)
    values ('products/demo/nyckel.md', 'nyckel sk-ant-' || repeat('a', 30), encode(sha256(convert_to('nyckel sk-ant-' || repeat('a', 30), 'UTF8')), 'hex'), 'abc1234');
    msg := 'innehåll som liknar en nyckel sparades';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%liknar en hemlighet%' then msg := sqlerrm; end if;
  end;
  test := 'innehåll som liknar en hemlighet nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    update zeus_installningar set varde = '1' where nyckel = 'moln.checkpoint_fil_max_kb';
    update zeus_installningar set varde = '100' where nyckel = 'moln.checkpoint_totalt_max_kb';
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      insert into zeus_cloud_files (path, content, content_sha, source_commit)
      values ('products/demo/stor.md', repeat('x', 1500), encode(sha256(convert_to(repeat('x', 1500), 'UTF8')), 'hex'), 'abc1234');
      msg := 'en fil över gränsen sparades';
    exception when others then if sqlerrm not like '%moln.checkpoint_fil_max_kb%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '60' where nyckel = 'moln.checkpoint_fil_max_kb';
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_cloud_files (path, content, content_sha, source_commit)
    values ('products/demo/a.md', repeat('x', 55000), encode(sha256(convert_to(repeat('x', 55000), 'UTF8')), 'hex'), 'abc1234');
    begin
      insert into zeus_cloud_files (path, content, content_sha, source_commit)
      values ('products/demo/b.md', repeat('y', 55000), encode(sha256(convert_to(repeat('y', 55000), 'UTF8')), 'hex'), 'abc1234');
      if msg is null then msg := 'totalen över gränsen godtogs'; end if;
    exception when others then if msg is null and sqlerrm not like '%moln.checkpoint_totalt_max_kb%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'storlek per fil och totalt följer inställningarna';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_cloud_files (path, content, content_sha, source_commit)
    values ('products/demo/resultat.md', 'hej å', sha, 'abc1234');
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      update zeus_cloud_files set konflikt_at = now(), konflikt = 'x' where path = 'products/demo/resultat.md';
      msg := 'ägaren kunde ändra en sparad fil';
    exception when others then null;
    end;
    if msg is null and not (has_table_privilege('authenticated', 'zeus_cloud_files', 'delete')
                            and exists (select 1 from pg_policies where tablename = 'zeus_cloud_files'
                                        and policyname = 'zeus_cloud_files_owner_delete' and cmd = 'DELETE')) then
      msg := 'ägaren saknar rätt eller policy för att ta bort en rad';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren skriver inte men kan ta bort en rad för att lösa en konflikt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'innehållet når inte webbläsaren; anon har inget; spärren är stängd';
  ok := not has_column_privilege('authenticated', 'zeus_cloud_files', 'content', 'select')
    and has_column_privilege('authenticated', 'zeus_cloud_files', 'path', 'select')
    and not has_table_privilege('authenticated', 'zeus_cloud_files', 'insert')
    and not has_table_privilege('authenticated', 'zeus_cloud_files', 'update')
    and not has_table_privilege('anon', 'zeus_cloud_files', 'select')
    and not has_table_privilege('anon', 'zeus_moln_filer', 'select')
    and not has_function_privilege('authenticated', 'zeus_cloud_files_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_moln() from public, anon, authenticated;
