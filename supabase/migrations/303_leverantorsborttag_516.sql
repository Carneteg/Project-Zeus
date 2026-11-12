-- 303: ta bort deepinfra, nebius, glasser, composio och qodo ur Zeus (#516).
-- Ägarbeslut Tobias 2026-11-05: "ta bort deepinfra, nebius, glasser och composio — jag ser inget värde med dem",
-- och 2026-11-12: "Qodo skall tas bort" (docs/zeus/LAGE.md: nyckeltypen qodo tas bort tillsammans med de andra, #516).
-- Numret 303 (byggd som 298 i #745): 299, 300 och 301 är i drift och 302 byggs separat. I drift körs den här
-- efter 301, som delade zeus deepinfra- och nebius-nycklar med provbank; CI prövar den i samma ordning.
-- Läst i drift 2026-11-12 (select): deepinfra och nebius är aktiva i zeus_providers, har en prisrad, en
-- budgetrad och två routningsrader var (koda-liten, koda-stor), och 16 aktiva nyckelrader av typerna
-- deepinfra, nebius och composio (arbetsytorna zeus, projekt, refraim, aurefold och provbank) med 238 rader
-- i zeus_secret_audit. Inga glasser- eller qodo-nycklar, och inga modellås.
--
-- Nyckelraderna raderas inte: zeus_secret_audit pekar på dem (FK utan ON DELETE) och loggen raderas aldrig.
-- De inaktiveras i stället, en loggrad per nyckel ('inaktiverad', 'migration 303 (#516)'), och spärren för
-- nyckeltyper läggs NOT VALID: nya eller ändrade rader med de fem typerna nekas, historiken står kvar.
-- Själva hemligheterna i Vault rörs inte (en nyckelrad i provbank delar Vault-post med zeus, 301).
-- Leverantörernas styrrader (routing, modellås, godkännanden, priser, prisschema, modellbudget, anslutningar,
-- providers) raderas. Modellås och godkännanden har FK mot priserna utan ON DELETE (provbänken, 293, kan lämna
-- ett lås för en kandidat), så de kopieras och tas bort före priserna. Historiken rörs inte:
-- zeus_vaxel_log, zeus_provbank_resultat och zeus_modell_formaga behåller sina rader (inga FK).
-- Inställningarna marknadsdata.* (glasser) lämnas vilande enligt ärendets bedömning.
--
-- Varje ändrad rad kopieras först till återställningstabellen zeus_leverantorsborttag_303 (tabellen är stängd
-- för API-rollerna), så att rollbacken kan sätta tillbaka exakt det som ändrades. Omkörning är säker: kopian
-- skrivs bara om tabellen är tom (första körningens före-tillstånd bevaras).
-- Återställning: supabase/rollback/303_leverantorsborttag_516.sql.

do $ordning303$ begin
  if to_regprocedure('public.zeus_selftest_modellval_anropbar()') is null
     or to_regprocedure('public.zeus_selftest_nya_leverantorer_225()') is null
     or to_regprocedure('public.zeus_secret_tables_guard()') is null then
    raise exception '303 kräver 034, 241 och 276';
  end if;
end $ordning303$;

-- ================================================================ 1. återställningskopian
create table if not exists zeus_leverantorsborttag_303 (
  tabell text primary key,
  rader jsonb not null
);
comment on table zeus_leverantorsborttag_303 is
  'Före-tillståndet för 303 (#516), för supabase/rollback/303_leverantorsborttag_516.sql. Bär nyckelmetadata, aldrig värden.';
alter table zeus_leverantorsborttag_303 enable row level security;
drop policy if exists zeus_leverantorsborttag_303_owner_read on zeus_leverantorsborttag_303;
create policy zeus_leverantorsborttag_303_owner_read on zeus_leverantorsborttag_303 for select to authenticated
  using (public.is_admin());
revoke all on zeus_leverantorsborttag_303 from public, anon, authenticated, service_role;

do $kopia303$
begin
  if (select count(*) from zeus_leverantorsborttag_303) > 0 then
    return; -- omkörning: första körningens före-tillstånd gäller
  end if;
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_routing', coalesce(jsonb_agg(to_jsonb(r) order by r.klass, r.ordning), '[]'::jsonb)
    from zeus_routing r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_model_locks', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_model_locks r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_modell_godkannande', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_modell_godkannande r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_model_prices', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_model_prices r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_model_price_schedule', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_model_price_schedule r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_modell_budget', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_modell_budget r where r.provider in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_modellanslutningar', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_modellanslutningar r where r.provider in ('deepinfra', 'nebius');
  -- Bara de nycklar som är aktiva nu; det är dem migrationen inaktiverar och rollbacken återaktiverar.
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_secrets', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_secrets r where r.kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo') and r.aktiv;
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_providers', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
    from zeus_providers r where r.id in ('deepinfra', 'nebius');
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_workspaces', coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'tillatna_leverantorer', w.tillatna_leverantorer)), '[]'::jsonb)
    from zeus_workspaces w where w.tillatna_leverantorer && array['deepinfra', 'nebius']::text[];
  -- Hela ordningsläget (borttaget tätar stegen; rollbacken ska kunna återställa även
  -- de rader som blev kvar, så kopian räcker inte till bara de borttagna).
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'zeus_routing_ordning', coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'ordning', r.ordning, 'updated_at', r.updated_at)), '[]'::jsonb)
    from zeus_routing r;
  -- De två självtester som 303 lappar (avsnitt 4), ordagrant, så att rollbacken lägger tillbaka dem exakt.
  insert into zeus_leverantorsborttag_303 (tabell, rader)
  select 'funktioner', jsonb_build_object(
    'zeus_selftest_modellval_anropbar', pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure),
    'zeus_selftest_nya_leverantorer_225', pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure));
end $kopia303$;

-- ================================================================ 2. nycklarna inaktiveras (raderas inte)
-- Nyckelsidans spärr (034) släpper bara igenom ändringar med zeus.secret_fn satt, och den gäller bara i den
-- här satsens transaktion.
do $nycklar303$
begin
  perform set_config('zeus.secret_fn', '1', true);
  with av as (
    update zeus_secrets s set aktiv = false, updated_at = now()
     where s.kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo') and s.aktiv
    returning s.id, s.kind, s.last4, s.workspace_id
  )
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  select av.id, 'inaktiverad', 'migration 303 (#516)',
         format('%s i %s, slutade på %s; leverantören borttagen (Tobias 2026-11-05), Vault-posten rörs inte',
                av.kind, w.slug, av.last4)
    from av join zeus_workspaces w on w.id = av.workspace_id;
  perform set_config('zeus.secret_fn', '', true);
end $nycklar303$;

-- ================================================================ 3. styrraderna tas bort (barn före föräldrar)
delete from zeus_routing where provider in ('deepinfra', 'nebius');
-- Ordningen täts per klass så att första valet alltid är 1 och stegen är hela.
-- Först en skjuv förbi unikvillkoret (klass, ordning), sedan 1..N per klass. Bara klasser med hål rörs.
with hal as (select klass from (select klass, ordning, row_number() over (partition by klass order by ordning, provider, model) as ny
                                  from zeus_routing) x where x.ordning <> x.ny group by klass)
update zeus_routing set ordning = ordning + 10000 where klass in (select klass from hal);
with n as (select id, row_number() over (partition by klass order by ordning, provider, model) as ny
             from zeus_routing)
update zeus_routing r set ordning = n.ny from n where r.id = n.id and r.ordning is distinct from n.ny;
delete from zeus_model_locks where provider in ('deepinfra', 'nebius');
delete from zeus_modell_godkannande where provider in ('deepinfra', 'nebius');
delete from zeus_model_price_schedule where provider in ('deepinfra', 'nebius');
delete from zeus_model_prices where provider in ('deepinfra', 'nebius');
delete from zeus_modell_budget where provider in ('deepinfra', 'nebius');
delete from zeus_modellanslutningar where provider in ('deepinfra', 'nebius');
update zeus_workspaces
   set tillatna_leverantorer = array_remove(array_remove(tillatna_leverantorer, 'deepinfra'), 'nebius')
 where tillatna_leverantorer && array['deepinfra', 'nebius']::text[];
delete from zeus_providers where id in ('deepinfra', 'nebius');

-- ================================================================ 4. spärrarna dras åt
alter table zeus_providers drop constraint if exists zeus_providers_id_check;
alter table zeus_providers add constraint zeus_providers_id_check
  check (id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot',
                'mistral', 'jev', 'deepseek', 'xiaomi_mimo'));

-- NOT VALID: de inaktiverade nyckelraderna (och deras logg) står kvar; varje ny eller ändrad rad prövas.
alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev',
                  'deepseek', 'xiaomi_mimo',
                  'stripe', 'github', 'supabase', 'instantly', 'vercel', 'annan')) not valid;

-- Två självtester lägger nycklar av de borttagna typerna och skulle falla mot den nya spärren. De lappas; de
-- ursprungliga kropparna står i kopian (ovan), och rollbacken lägger tillbaka dem ordagrant.
-- (1) 276:s zeus_selftest_modellval_anropbar (i drift 279:s version, md5 d8ae163f… 2026-11-12) använde deepinfra
--     som "leverantören utan anropsväg" och satte en deepinfra-nyckel i provet. Scenariot flyttas till nyckeltypen
--     instantly (ett verktyg, aldrig en modellväg): samma nekanden ("kan inte anropas av växeln"), samma utfall.
--     Provet inaktiverar dessutom alla nycklar i arbetsytan projekt; det rör nu bara de aktiva, eftersom en ändrad
--     rad prövas mot spärren och projekt har inaktiverade deepinfra- och nebius-rader (samma utfall: en inaktiv rad
--     förblir inaktiv).
-- (2) 225:s zeus_selftest_nya_leverantorer_225 (241:s version) lade en qodo-nyckel bredvid deepseek och xiaomi_mimo.
--     Den lägger nu bara de två; att qodo aldrig går genom växeln prövas som förut.
do $anropbar303$
declare d text;
begin
  d := pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
  if position('deepinfra' in d) > 0 or position('set aktiv = false where workspace_id = ws;' in d) > 0 then
    execute replace(replace(d, 'deepinfra', 'instantly'),
                    'set aktiv = false where workspace_id = ws;', 'set aktiv = false where workspace_id = ws and aktiv;');
    d := pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
  end if;
  -- Omkörning: redan lappad är ok; något annat är en oväntad version.
  if position('deepinfra' in d) > 0 or position('''instantly'', ''selftest 190''' in d) = 0
     or position('set aktiv = false where workspace_id = ws and aktiv;' in d) = 0 then
    raise exception '303: oväntad version av zeus_selftest_modellval_anropbar';
  end if;

  d := pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure);
  if position('array[''deepseek'', ''xiaomi_mimo'', ''qodo'']' in d) > 0 then
    execute replace(replace(d, 'array[''deepseek'', ''xiaomi_mimo'', ''qodo'']', 'array[''deepseek'', ''xiaomi_mimo'']'),
                    'nycklar för deepseek, xiaomi_mimo och qodo kan sparas', 'nycklar för deepseek och xiaomi_mimo kan sparas');
    d := pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure);
  end if;
  if position('''xiaomi_mimo'', ''qodo''' in d) > 0 or position('array[''deepseek'', ''xiaomi_mimo''] loop' in d) = 0 then
    raise exception '303: oväntad version av zeus_selftest_nya_leverantorer_225';
  end if;
end $anropbar303$;

-- ================================================================ 5. självtest
create or replace function zeus_selftest_leverantorsborttag_303()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  n int;
begin
  -- 1. Leverantörerna är borta överallt i styrningen.
  test := 'deepinfra och nebius finns inte kvar i providers, routing, lås, godkännanden, priser, budget eller anslutningar';
  ok := not exists (select 1 from zeus_providers where id in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_routing where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_model_prices where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_model_locks where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_modell_godkannande where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_model_price_schedule where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_modell_budget where provider in ('deepinfra', 'nebius'))
    and not exists (select 1 from zeus_modellanslutningar where provider in ('deepinfra', 'nebius'));
  detalj := case when ok then 'ok' else 'en rad finns kvar' end; return next;

  -- 2. Ingen aktiv nyckel av de fem typerna (de inaktiverade raderna står kvar för loggens skull).
  select count(*) into n from zeus_secrets where kind in ('deepinfra', 'nebius', 'composio', 'glasser', 'qodo') and aktiv;
  test := 'ingen aktiv nyckel av typerna deepinfra, nebius, composio, glasser eller qodo';
  ok := n = 0; detalj := n || ' aktiva'; return next;

  -- 3. Varje nyckel som migrationen inaktiverade har sin loggrad.
  select count(*) into n
    from jsonb_array_elements((select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_secrets')) k
   where not exists (select 1 from zeus_secret_audit a
                      where a.secret_id = (k ->> 'id')::uuid and a.handling = 'inaktiverad' and a.aktor = 'migration 303 (#516)');
  test := 'varje inaktiverad nyckel har en loggrad';
  ok := n = 0; detalj := n || ' utan loggrad'; return next;

  -- 4. Arbetsytorna tillåter dem inte längre.
  test := 'ingen arbetsyta tillåter deepinfra eller nebius';
  ok := not exists (select 1 from zeus_workspaces where tillatna_leverantorer && array['deepinfra', 'nebius']::text[]);
  detalj := case when ok then 'ok' else 'en arbetsyta tillåter fortfarande dem' end; return next;

  -- 5. Spärrarna håller: varken leverantören eller nyckeltypen kan läggas tillbaka av misstag,
  --    men en kvarvarande nyckeltyp (stripe) går fortfarande att lägga. Samtliga NOT NULL-kolumner
  --    fylls och nyckelsidans spärr släpps i underblocket (som rullas tillbaka), så att det enda möjliga
  --    felet är spärren.
  msg := null;
  begin
    perform set_config('zeus.secret_fn', '1', true);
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
        values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), 'qodo', 'x', gen_random_uuid(), 'xxxx');
        msg := 'qodo kunde läggas i zeus_secrets';
      exception when check_violation then null;
      end;
    end if;
    if msg is null then
      begin
        update zeus_secrets set aktiv = true where id = (select id from zeus_secrets where kind = 'deepinfra' limit 1);
      exception when check_violation then null;
      end;
      if exists (select 1 from zeus_secrets where kind = 'deepinfra' and aktiv) then
        msg := 'en inaktiverad deepinfra-nyckel kunde aktiveras igen';
      end if;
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

  -- 6. Ordningen i routingen är tät per klass (första valet är 1, inga hål).
  test := 'routningens ordning är tät per klass efter borttaget';
  ok := not exists (
    select 1 from (
      select klass, ordning, row_number() over (partition by klass order by ordning, provider, model) as forvantat
        from zeus_routing) r
    where r.ordning <> r.forvantat);
  detalj := case when ok then 'ok' else 'det finns hål i ordningsföljden' end; return next;

  -- 7. De övriga leverantörerna är orörda.
  test := 'övriga leverantörer, routing och priser finns kvar';
  ok := (select count(*) from zeus_providers where id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu',
                                                          'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo')) = 9
    and exists (select 1 from zeus_routing where provider = 'anthropic')
    and exists (select 1 from zeus_model_prices where provider = 'anthropic');
  detalj := case when ok then 'ok' else 'något annat saknas' end; return next;

  -- 8. Återställningskopian har allt som ändrades plus hela ordningsläget (krävs av rollbacken).
  test := 'återställningskopian innehåller de ändrade raderna och ordningsläget';
  ok := (select count(*) from zeus_leverantorsborttag_303 where tabell in
           ('zeus_routing', 'zeus_routing_ordning', 'zeus_model_locks', 'zeus_modell_godkannande', 'zeus_model_prices',
            'zeus_model_price_schedule', 'zeus_modell_budget', 'zeus_modellanslutningar', 'zeus_secrets', 'zeus_providers',
            'zeus_workspaces', 'funktioner')) = 12;
  detalj := case when ok then 'ok' else 'kopian är ofullständig' end; return next;

  -- 9. Kopian är inte läsbar för approllerna (den bär nyckelmetadata).
  test := 'återställningskopian är stängd för approller';
  ok := not has_table_privilege('anon', 'zeus_leverantorsborttag_303', 'select')
    and not has_table_privilege('authenticated', 'zeus_leverantorsborttag_303', 'select')
    and not has_table_privilege('service_role', 'zeus_leverantorsborttag_303', 'select');
  detalj := case when ok then 'ok' else 'en approll kan läsa kopian' end; return next;
end $$;
revoke all on function zeus_selftest_leverantorsborttag_303() from public, anon, authenticated, service_role;
