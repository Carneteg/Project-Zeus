-- 298: ta bort deepinfra, nebius, glasser och composio helt ur Zeus (#516).
-- Ägarbeslut Tobias 2026-11-05: "ta bort deepinfra, nebius, glasser och composio — jag ser inget värde med dem".
-- DeepInfra och Nebius är redan avstängda i drift (aktiv=false sedan 2026-11-05); detta är själva borttagandet.
-- Kräver ingenting. Varje borttagen rad kopieras först till återställningstabellen
-- zeus_leverantorsborttag_298, så att rollbacken kan sätta tillbaka exakt det som togs bort —
-- inklusive nyckelradernas vault-referenser (själva hemligheterna i vault rörs aldrig).
-- Växelns anrops- och kostnadshistorik (zeus_vaxel_log) rörs inte. Inställningarna marknadsdata.*
-- (glasser) lämnas vilande enligt ärendets bedömning. Omkörning är säker: kopian skrivs bara
-- om tabellen är tom (första körningens före-tillstånd bevaras).

-- ================================================================ 1. återställningskopian
create table if not exists zeus_leverantorsborttag_298 (
  tabell text primary key,
  rader jsonb not null
);
revoke all on zeus_leverantorsborttag_298 from public, anon, authenticated, service_role;

do $kopia298$
begin
  if (select count(*) from zeus_leverantorsborttag_298) > 0 then
    return; -- omkörning: första körningens före-tillstånd gäller
  end if;
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_routing', coalesce(jsonb_agg(to_jsonb(r) order by r.klass, r.ordning), '[]'::jsonb)
    from zeus_routing r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_model_prices', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_model_prices r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_model_price_schedule', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_model_price_schedule r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_modell_budget', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_modell_budget r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_modellanslutningar', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_modellanslutningar r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_secrets', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_secrets r where r.kind in ('deepinfra', 'nebius', 'composio', 'glasser');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_providers', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_providers r where r.id in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_workspaces', coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'tillatna_leverantorer', w.tillatna_leverantorer)), '[]'::jsonb)
    from zeus_workspaces w where w.tillatna_leverantorer && array['deepinfra', 'nebius']::text[];
  -- Hela ordningsläget (borttaget tätar stegen; rollbacken ska kunna återställa även
  -- de rader som blev kvar, så kopian räcker inte till bara de borttagna).
  insert into zeus_leverantorsborttag_298 (tabell, rader)
  select 'zeus_routing_ordning', coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'ordning', r.ordning)), '[]'::jsonb)
    from zeus_routing r;
end $kopia298$;

-- ================================================================ 2. borttaget (barn före föräldrar)
delete from zeus_routing where provider in ('deepinfra', 'nebius');
-- Ordningen täts per klass så att första valet alltid är 1 och stegen är hela.
-- Först en skjuv förbi unikvillkoret (klass, ordning), sedan 1..N per klass.
update zeus_routing set ordning = ordning + 10000;
with n as (select id, row_number() over (partition by klass order by ordning, provider, model) as ny
             from zeus_routing)
update zeus_routing r set ordning = n.ny from n where r.id = n.id and r.ordning is distinct from n.ny;
delete from zeus_model_price_schedule where provider in ('deepinfra', 'nebius');
delete from zeus_model_prices where provider in ('deepinfra', 'nebius');
delete from zeus_modell_budget where provider in ('deepinfra', 'nebius');
delete from zeus_modellanslutningar where provider in ('deepinfra', 'nebius');
delete from zeus_secrets where kind in ('deepinfra', 'nebius', 'composio', 'glasser');
update zeus_workspaces
   set tillatna_leverantorer = array_remove(array_remove(tillatna_leverantorer, 'deepinfra'), 'nebius')
 where tillatna_leverantorer && array['deepinfra', 'nebius']::text[];
delete from zeus_providers where id in ('deepinfra', 'nebius');

-- ================================================================ 3. spärrarna dras åt
alter table zeus_providers drop constraint if exists zeus_providers_id_check;
alter table zeus_providers add constraint zeus_providers_id_check
  check (id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot',
                'mistral', 'jev', 'deepseek', 'xiaomi_mimo'));

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev',
                  'deepseek', 'xiaomi_mimo',
                  'stripe', 'github', 'supabase', 'instantly', 'vercel', 'qodo', 'annan'));

-- 276:s självtest zeus_selftest_modellval_anropbar använde deepinfra som "leverantören utan
-- anropsväg" och satte en deepinfra-nyckel i provet — det bryter mot den nya kind-spärren.
-- Scenariot flyttas till den syntetiska nyckeltypen qodo (aldrig en modellväg): samma
-- nekanden ("kan inte anropas av växeln"), samma utfall. Kroppen är 276:s, bara namnet bytt.
do $anropbar298$
declare d text;
begin
  if to_regprocedure('public.zeus_selftest_modellval_anropbar()') is null then
    raise exception '298: 276:s zeus_selftest_modellval_anropbar saknas';
  end if;
  d := pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
  if position('deepinfra' in d) > 0 then
    execute replace(d, 'deepinfra', 'qodo');
    d := pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
  end if;
  -- Omkörning: redan lappad (qodo, ingen deepinfra) är ok; något annat är en oväntad version.
  if position('deepinfra' in d) > 0 or position('qodo' in d) = 0 then
    raise exception '298: oväntad version av zeus_selftest_modellval_anropbar';
  end if;
end $anropbar298$;

-- ================================================================ 4. självtest
create or replace function zeus_selftest_leverantorsborttag_298()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  k text;
  n int;
begin
  -- 1. Leverantörerna är borta överallt i styrningen.
  test := 'deepinfra och nebius finns inte kvar i providers, routing, priser, budget eller anslutningar';
  ok := not exists (select 1 from zeus_providers where id in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_routing where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_model_prices where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_model_price_schedule where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_modell_budget where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_modellanslutningar where provider in ('deepinfra', 'nebius'));
  detalj := case when ok then 'ok' else 'en rad finns kvar' end; return next;

  -- 2. Nycklarna är borta; alla fyra nyckeltyperna.
  test := 'inga nycklar kvar av typerna deepinfra, nebius, composio eller glasser';
  ok := not exists (select 1 from zeus_secrets where kind in ('deepinfra', 'nebius', 'composio', 'glasser'));
  detalj := case when ok then 'ok' else 'en nyckelrad finns kvar' end; return next;

  -- 3. Arbetsytorna tillåter dem inte längre.
  test := 'ingen arbetsyta tillåter deepinfra eller nebius';
  ok := not exists (select 1 from zeus_workspaces where tillatna_leverantorer && array['deepinfra', 'nebius']::text[]);
  detalj := case when ok then 'ok' else 'en arbetsyta tillåter fortfarande dem' end; return next;

  -- 4. Spärrarna håller: varken leverantören eller nyckeltypen kan läggas tillbaka av misstag,
  --    men en kvarvarande nyckeltyp (stripe) går fortfarande att lägga. Samtliga NOT NULL-kolumner
  --    fylls, så att det enda möjliga felet är spärren.
  msg := null;
  begin
    begin
      insert into zeus_providers (id, namn, api, region, nyckelformat) values ('deepinfra', 'x', 'openai_chat', 'us', 'api_nyckel');
      msg := 'deepinfra kunde läggas tillbaka i zeus_providers';
    exception when check_violation then null;
    end;
    if msg is null then
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), 'glasser', 'x', gen_random_uuid(), 'xxxx');
        msg := 'glasser kunde läggas tillbaka i zeus_secrets';
      exception when check_violation then null;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), 'stripe', 'x', gen_random_uuid(), 'xxxx');
      exception when others then msg := 'en kvarvarande nyckeltyp (stripe) gick inte att lägga: ' || sqlerrm;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrarna nekar återinförande, kvarvarande nyckeltyper kan läggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Ordningen i routingen är tät per klass (första valet är 1, inga hål).
  test := 'routningens ordning är tät per klass efter borttaget';
  ok := not exists (
    select 1 from (
      select klass, ordning, row_number() over (partition by klass order by ordning, provider, model) as forvantat
        from zeus_routing) r
    where r.ordning <> r.forvantat);
  detalj := case when ok then 'ok' else 'det finns hål i ordningsföljden' end; return next;

  -- 6. De övriga leverantörerna är orörda. (Nycklar finns bara i drift, inte i en ren
  --    replay; att en kvarvarande nyckeltyp kan läggas prövas i kontroll 4.)
  test := 'övriga leverantörer, routing och priser finns kvar';
  ok := (select count(*) from zeus_providers where id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu',
                                                          'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo')) = 9
    and exists (select 1 from zeus_routing where provider = 'anthropic')
    and exists (select 1 from zeus_model_prices where provider = 'anthropic');
  detalj := case when ok then 'ok' else 'något annat saknas' end; return next;

  -- 7. Återställningskopian har allt som togs bort plus hela ordningsläget (krävs av rollbacken).
  test := 'återställningskopian innehåller de borttagna raderna och ordningsläget';
  ok := (select count(*) from zeus_leverantorsborttag_298 where tabell in
           ('zeus_routing', 'zeus_routing_ordning', 'zeus_model_prices', 'zeus_model_price_schedule', 'zeus_modell_budget',
            'zeus_modellanslutningar', 'zeus_secrets', 'zeus_providers', 'zeus_workspaces')) = 9
    and (select jsonb_array_length(rader) from zeus_leverantorsborttag_298 where tabell = 'zeus_providers') = 2;
  detalj := case when ok then 'ok' else 'kopian är ofullständig' end; return next;

  -- 8. Kopian är inte läsbar för approllerna (den bär nyckelmetadata).
  test := 'återställningskopian är stängd för approller';
  ok := not has_table_privilege('anon', 'zeus_leverantorsborttag_298', 'select')
    and not has_table_privilege('authenticated', 'zeus_leverantorsborttag_298', 'select')
    and not has_table_privilege('service_role', 'zeus_leverantorsborttag_298', 'select');
  detalj := case when ok then 'ok' else 'en approll kan läsa kopian' end; return next;
end $$;
revoke all on function zeus_selftest_leverantorsborttag_298() from public, anon, authenticated, service_role;
