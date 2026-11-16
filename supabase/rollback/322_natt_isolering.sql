-- Återställning av 322 (nattkörningens isolering). Körs bara på ägarens beslut, genom det vanliga flödet.
--   1. Cronjobbet zeus-sjalvtester får tillbaka exakt det kommando det hade före bytet (select
--      public.zeus_kor_sjalvtester_natt()). Jobbets id, schema, aktivering, databas och användare ska vara oförändrade
--      sedan bytet, kommandot ska vara 322:s, den gamla nattfunktionen ska ha md5 73347d9a394fb224628ca28965f41eab och
--      ingen körning får pågå; annars stannar återställningen innan något ändras. Utan pg_cron (testkedjan) hoppas
--      steget över.
--   2. zeus_selftest_installningar blir den version som var i drift före 322 ordagrant (md5 aaaca1c1…), med samma
--      ägare, rättigheter och inställningar.
--   3. Självtestet zeus_selftest_natt_isolering_322 och schemat zeus_natt tas bort.
-- DESTRUKTIVT i steg 3: schemat zeus_natt tas bort med sina tabeller, alltså passjournalen (zeus_natt.pass),
-- svitkvittona (zeus_natt.result) och bytets kvitto (zeus_natt.installation). Raderna i zeus_selftest_logg
-- (svitraderna och passkontrollerna zeus_natt_pass) står kvar. Läs ut tabellerna före återställningen om de ska sparas.

do $ater322$ begin
  if to_regnamespace('zeus_natt') is null or to_regprocedure('public.zeus_selftest_natt_isolering_322()') is null then
    raise exception '322 är inte installerad; ingenting ändrat';
  end if;
end $ater322$;

-- ===== rollback.sql =====
do $rollback$
declare i zeus_natt.installation; j record;
begin
  if to_regclass('cron.job') is null then
    if exists(select 1 from pg_extension where extname='pg_cron') then
      raise exception 'nightly_rollback_cron_job_table_missing';
    end if;
    raise notice 'nightly_rollback_skipped_without_pg_cron';
    return;
  end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_kor_sjalvtester_natt()')
      and md5(prosrc)='73347d9a394fb224628ca28965f41eab' and not prosecdef) then
    raise exception 'nightly_rollback_legacy_source_changed';
  end if;
  select * into strict i from zeus_natt.installation;
  select * into strict j from cron.job where jobid=i.jobid for update;
  if to_jsonb(j)-'command' is distinct from i.before_job-'command'
     or j.command<>i.after_command then
    raise exception 'nightly_rollback_job_changed';
  end if;
  if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then
    raise exception 'nightly_rollback_active_run';
  end if;
  perform cron.alter_job(j.jobid,command=>i.before_job->>'command');
end $rollback$;
-- Then run settings-rollback.sql. No run history or legacy log rows are deleted.

-- ===== settings-rollback.sql =====
do $version$ begin
 if not exists(select 1 from pg_proc p where p.oid='public.zeus_selftest_installningar()'::regprocedure
   and md5(p.prosrc) in ('aaaca1c16a374ade5a82d0802f488652','c0c1057407068866b6b9fb58eea6bb21') and p.prosecdef
   and pg_get_userbyid(p.proowner)='postgres' and p.proconfig=array['search_path=public']
   and p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') then
   raise exception 'nightly_settings_unknown_source_or_metadata';
 end if;
end $version$;
CREATE OR REPLACE FUNCTION public.zeus_selftest_installningar()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; lid uuid; n int; t timestamptz; v numeric; m text;
  fixture_ws uuid; fixture_slug text;
  p text; p_forst text; m_forst text; ordning_fore text; ordning_efter text;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  har_angra boolean := to_regprocedure('public.zeus_installning_angra(uuid)') is not null;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_routing set model = 'claude-opus-5-5' where klass = 'klassa' and ordning = 3;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent (service_role) kan inte ändra routningen'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_workspaces set tillatna_leverantorer = array['moonshot'] where slug = 'mingle';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte ändra tillåtna leverantörer'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_workspaces set tillatna_leverantorer = array['openai', 'finns-inte'] where slug = 'mingle';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'okänd leverantör stoppas'; ok := msg like '%okänd leverantör%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '4' where nyckel = 'kaskad.underkannanden_fore_topp';
    select id into lid from zeus_installning_logg where tabell = 'zeus_installningar' and transaktion = txid_current() limit 1;
    if lid is null then msg := 'ändringen loggades inte';
    else
      select count(*) into n from zeus_installning_logg where id = lid and aktor = 'Tobias'
        and fore ->> 'varde' = '2' and efter ->> 'varde' = '4' and andrade_falt = array['varde'];
      if n <> 1 then msg := 'loggen saknar vem, gammalt eller nytt värde'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ändring loggas med vem, gammalt och nytt värde'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Ångra kräver att ändringen och ångringen ligger i olika transaktioner;
  -- i självtestet simuleras det genom att ångra en loggrad direkt.
  -- Utan 039 i drift finns ingen ångra att pröva (065): fallet hoppas över.
  msg := null;
  if not har_angra then
    test := 'ångra återställer det gamla värdet genom triggrarna'; ok := true;
    detalj := 'hoppad: ångra (039) är inte i drift'; return next;
  else
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '5' where nyckel = 'kaskad.underkannanden_fore_topp';
    select id into lid from zeus_installning_logg where tabell = 'zeus_installningar' and transaktion = txid_current()
      order by nr desc limit 1;
    perform zeus_installning_angra(lid);
    select (varde #>> '{}')::numeric into v from zeus_installningar where nyckel = 'kaskad.underkannanden_fore_topp';
    if v <> 2 then msg := 'värdet återställdes inte (' || v || ')'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ångra återställer det gamla värdet genom triggrarna'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  end if;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '0' where nyckel = 'kaskad.underkannanden_fore_topp';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en inställning utanför sina gränser stoppas'; ok := msg like '%mellan%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 234: modellen som sätts först väljs bland klassens modeller som inte redan
  -- står först (claude-haiku-5-5 när den finns där, som förut), och ångra
  -- jämförs med hela ordningen före klicket i stället för ett modellnamn.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select provider, model into p_forst, m_forst from zeus_routing where klass = 'klassa' and ordning <> 1
      order by (provider = 'anthropic' and model = 'claude-haiku-5-5') desc, ordning limit 1;
    if m_forst is null then
      msg := 'klassen klassa har ingen modell att sätta först';
    else
      select string_agg(ordning || ':' || provider || ':' || model, ',' order by ordning) into ordning_fore
        from zeus_routing where klass = 'klassa';
      perform zeus_routing_satt_forst('klassa', p_forst, m_forst);
      select provider, model into p, m from zeus_routing where klass = 'klassa' and ordning = 1;
      if p is distinct from p_forst or m is distinct from m_forst then msg := 'flyttades inte först'; end if;
      if har_angra then
        select id into lid from zeus_installning_logg where tabell = 'zeus_routing' and transaktion = txid_current() order by nr limit 1;
        perform zeus_installning_angra(lid);
        select string_agg(ordning || ':' || provider || ':' || model, ',' order by ordning) into ordning_efter
          from zeus_routing where klass = 'klassa';
        if msg is null and ordning_efter is distinct from ordning_fore then msg := 'ångra återställde inte ordningen'; end if;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'rekommendationens klick (sätt först) och ångra med ett klick'; ok := msg is null;
  detalj := coalesce(msg, case when har_angra then 'ok' else 'ok; ångra hoppad (039 är inte i drift)' end); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
    values (ws_zeus, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'test av lås', now() + interval '400 days')
    returning giltig_till into t;
    if t > now() + interval '30 days 1 minute' then msg := 'låset gäller längre än 30 dagar'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'modellås upphör senast efter 30 dagar'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
    values (ws_zeus, 'skriva', 'anthropic', 'claude-sonnet-5-5', '');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'modellås kräver orsak'; ok := msg like '%orsak%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
    values (ws_zeus, 'klassa', 'gemini_aistudio', 'gemini-3.8-flash-lite', 0, 'hoppad', 'saknar pris');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'överhoppad modell loggas trots budget 0'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
    values (ws_zeus, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5, 'hoppad', 'försök att smita');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en överhoppad rad kan inte bära kostnad'; ok := msg like '%0 kr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where slug = 'mingle';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values ((select id from zeus_workspaces where slug = 'mingle'), 'koda-liten', 'moonshot', 'kimi-k3', 0.1);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en leverantör som inte är tillåten i arbetsytan spärras i databasen'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    fixture_slug := 'selftest-disallowed-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, is_test, tillatna_leverantorer)
    values (fixture_slug, 'Selftest disallowed provider', 'forslag', 0, true, array['openai']) returning id into fixture_ws;
    perform zeus_save_workspace_secret('moonshot', 'selftest', array[fixture_ws],
                                       'sk-selftest-hemlig-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'nyckel för otillåten leverantör stoppas på servern'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    fixture_slug := 'selftest-vertex-json-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, is_test, tillatna_leverantorer)
    values (fixture_slug, 'Selftest vertex-json', 'forslag', 0, true, array['gemini_vertex_eu']::text[])
    returning id into fixture_ws;
    perform zeus_save_workspace_secret('gemini_vertex_eu', 'selftest', array[fixture_ws], 'inte-json-alls-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'Vertex-nyckel måste vara servicekontots JSON'; ok := msg like '%JSON%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    select sek_per_mtok_in into v from zeus_model_prices_pa('2026-12-31') where model = 'gemini-3.8-flash' and provider = 'gemini_aistudio';
    if v <> 8.25 then msg := 'fel pris 2026: ' || v; end if;
    select sek_per_mtok_in into v from zeus_model_prices_pa('2027-01-01') where model = 'gemini-3.8-flash' and provider = 'gemini_aistudio';
    if msg is null and v <> 16.50 then msg := 'fel pris 2027: ' || v; end if;
  exception when others then msg := sqlerrm;
  end;
  test := 'priskatalogen byter pris på rätt datum'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_schedules set enabled = not enabled where id = (select id from agent_schedules limit 1);
    if not found then msg := 'inget schema att pröva med'; else msg := null; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then msg := coalesce(msg, nullif(sqlerrm, 'zeus_selftest_rollback'));
  end;
  test := 'en agent kan inte ändra ett schema'; ok := msg like '%bara ägaren ändrar scheman%' or msg = 'inget schema att pröva med';
  detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform dispatch_due_schedules();
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskicket av scheman fungerar fortfarande'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_schedules set last_run_at = now(), last_run_on = current_date where id = (select id from agent_schedules limit 1);
    select count(*) into n from zeus_installning_logg where tabell = 'agent_schedules' and transaktion = txid_current();
    if n <> 0 then msg := 'senaste körning loggades som en ändring'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskicket får skriva senaste körning, och det loggas inte'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'nya funktioner är stängda för webbläsarens roller där det krävs';
  ok := (not har_angra or not has_function_privilege('anon', 'zeus_installning_angra(uuid)', 'execute'))
    and not has_function_privilege('anon', 'zeus_routing_satt_forst(text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_installning_logga()', 'execute')
    and not exists (select 1 from zeus_selftest_rattigheter() r where not r.ok);
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $function$;

-- 322: självtestet och schemat (med passjournal, svitkvitton och bytets kvitto) tas bort. zeus_selftest_logg står kvar.
drop function public.zeus_selftest_natt_isolering_322();
drop schema zeus_natt cascade;

do $efter_ater322$ begin
  if to_regnamespace('zeus_natt') is not null
     or not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_installningar()')
                     and md5(p.prosrc) = 'aaaca1c16a374ade5a82d0802f488652') then
    raise exception '322: återställningen blev inte fullständig';
  end if;
end $efter_ater322$;
