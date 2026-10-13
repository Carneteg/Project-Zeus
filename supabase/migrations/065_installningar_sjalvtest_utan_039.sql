-- 065: Självtestet för inställningarna utan 039.
--
-- zeus_selftest_installningar (038) anropar zeus_installning_angra, som ligger
-- i 039. 039 är inte i drift (Supabase-kopplingen kör inte dess dynamiska
-- ångring; den körs i SQL-editorn när Tobias väljer det). Utan 039 kraschade
-- hela självtestet i drift varje natt, och då fälldes grind 0 och
-- leveransrapportens driftsiffror (063), fast inget annat var fel.
--
-- Nu prövas ångra bara när funktionen finns; annars står fallet som hoppat
-- med en förklaring. Alla andra fall är oförändrade. Lokalt och i CI, där 039
-- körs, prövas ångra som förut. Bara självtestet byts; inga data ändras.

create or replace function zeus_selftest_installningar()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; lid uuid; n int; t timestamptz; v numeric; m text;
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

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_routing_satt_forst('klassa', 'anthropic', 'claude-haiku-5-5');
    select model into m from zeus_routing where klass = 'klassa' and ordning = 1;
    if m <> 'claude-haiku-5-5' then msg := 'flyttades inte först'; end if;
    if har_angra then
      select id into lid from zeus_installning_logg where tabell = 'zeus_routing' and transaktion = txid_current() order by nr limit 1;
      perform zeus_installning_angra(lid);
      select model into m from zeus_routing where klass = 'klassa' and ordning = 1;
      if msg is null and m <> 'gemini-3.8-flash-lite' then msg := 'ångra återställde inte ordningen'; end if;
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
    perform zeus_save_workspace_secret('moonshot', 'selftest', array[(select id from zeus_workspaces where slug = 'mingle')],
                                       'sk-selftest-hemlig-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'nyckel för otillåten leverantör stoppas på servern'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('gemini_vertex_eu', 'selftest', array[ws_zeus], 'inte-json-alls-1234', gen_random_uuid());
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
end $$;

revoke execute on function zeus_selftest_installningar() from public, anon, authenticated;
