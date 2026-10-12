-- 046: Mistral som leverantör i växeln (spec 0.11, docs/PLAN.md B7 del 2).
-- Villkoren är kontrollerade i ADR-001 (2026-10-11). Tobias beslut 2026-10-12:
--   1. Mistral läggs in men tillåts inte i någon arbetsyta. Tobias tillåter den
--      i Kommandobryggan när kontot är klart: betald plan, träningsreglaget
--      ("Anonymous improvement data") avslaget och Zero Data Retention begärt.
--   2. Mistral Small läggs sist i klassa, sammanfatta och skriva som billigt
--      alternativ. Att göra den till standardval i mingle (routning per
--      arbetsyta) byggs när villkoren för personuppgifter är uppfyllda.
--
-- personuppgifter_ok är falskt tills Tobias bekräftar att träningen är avslagen
-- och att Zero Data Retention är beviljat (ADR-001, punkt 3 och 4).
-- Växeln anropar Mistral i OpenAI-format på EU-endpointen
-- (inställningen leverantor.mistral.bas_url) och översätter fram och tillbaka.

-- ================================================================ leverantören

alter table zeus_providers drop constraint if exists zeus_providers_id_check;
alter table zeus_providers add constraint zeus_providers_id_check
  check (id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra',
                'nebius', 'mistral', 'jev'));

insert into zeus_providers (id, namn, api, region, nyckelformat, personuppgifter_ok, anteckning) values
  ('mistral', 'Mistral (EU)', 'openai_chat', 'eu', 'api_nyckel', false,
   'OpenAI-format på EU-endpointen https://api.eu.mistral.ai/v1 (leverantor.mistral.bas_url), 1,1 gånger listpriset. Anrop sparas i 30 dagar tills Zero Data Retention är beviljat, och träning är på tills "Anonymous improvement data" slås av (ADR-001). Inga Preview- eller Labs-modeller. personuppgifter_ok sätts av Tobias när villkoren är uppfyllda.');

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'mistral', 'jev',
                  'composio', 'stripe', 'github', 'supabase', 'annan'));

-- ================================================================ inställningen (0.10)

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('leverantor.mistral.bas_url', '"https://api.eu.mistral.ai/v1"', '"https://api.eu.mistral.ai/v1"', 'text', null, null,
   '^https://api(\.eu)?\.mistral\.ai/v1$', null,
   'Adressen växeln och nyckelkontrollen anropar Mistral på. EU-endpointen krävs för personuppgifter (ADR-001); bara Mistrals egna adresser godtas.');

-- ================================================================ priser (ADR-001, EU-endpointen)

-- Mistrals listpris i USD × 1,1 (EU-endpointen) × 11 kr/USD (antagen kurs,
-- hellre för hög än för låg). Daterade id:n i stället för -latest.
insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, aktiv, kalla, kontrollerad_den) values
  ('mistral', 'ministral-3b-2512', 'billig', 1.21, 1.21, 0.12, true,
   'Mistral 0,10/0,10 USD, cache 0,01 USD × 1,1 (EU) × 11 kr/USD (docs.mistral.ai, 2026-10-11)', '2026-10-11'),
  ('mistral', 'ministral-8b-2512', 'billig', 1.82, 1.82, 0.18, true,
   'Mistral 0,15/0,15 USD, cache 0,015 USD × 1,1 (EU) × 11 kr/USD (docs.mistral.ai, 2026-10-11)', '2026-10-11'),
  ('mistral', 'ministral-14b-2512', 'billig', 2.42, 2.42, 0.24, true,
   'Mistral 0,20/0,20 USD, cache 0,02 USD × 1,1 (EU) × 11 kr/USD (docs.mistral.ai, 2026-10-11)', '2026-10-11'),
  ('mistral', 'mistral-small-2603', 'billig', 1.82, 7.26, 0.18, true,
   'Mistral 0,15/0,60 USD, cache 0,015 USD × 1,1 (EU) × 11 kr/USD (docs.mistral.ai, 2026-10-11)', '2026-10-11'),
  ('mistral', 'mistral-large-2512', 'mellan', 6.05, 18.15, 0.61, true,
   'Mistral 0,50/1,50 USD, cache 0,05 USD × 1,1 (EU) × 11 kr/USD (docs.mistral.ai, 2026-10-11)', '2026-10-11'),
  ('mistral', 'mistral-medium-3-5', 'mellan', 18.15, 90.75, 1.82, true,
   'Mistral 1,50/7,50 USD, cache 0,15 USD × 1,1 (EU) × 11 kr/USD (docs.mistral.ai, 2026-10-11)', '2026-10-11');

-- ================================================================ routning

-- Sist i varje klass: billigast först gäller (0.9), och Haiku 5.5 är billigare.
-- Valregeln och provuppgifterna (0.4) kan flytta den när det finns underlag.
insert into zeus_routing (klass, ordning, provider, model, verktyg)
select k, (select coalesce(max(r.ordning), 0) + 1 from zeus_routing r where r.klass = k), 'mistral', 'mistral-small-2603', '{}'
from unnest(array['klassa', 'sammanfatta', 'skriva']) k;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_mistral();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_mistral()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  test := 'leverantören finns: OpenAI-format, EU, API-nyckel';
  ok := exists (select 1 from zeus_providers where id = 'mistral' and api = 'openai_chat' and region = 'eu'
                and nyckelformat = 'api_nyckel');
  detalj := case when ok then 'ok' else 'mistral saknas eller har fel uppgifter' end; return next;

  test := 'modellerna i routningen har aktiva priser med cachepris';
  ok := exists (select 1 from zeus_routing where provider = 'mistral')
    and not exists (select 1 from zeus_routing r left join zeus_model_prices p using (provider, model)
                    where r.provider = 'mistral'
                      and (p.aktiv is not true or p.sek_per_mtok_in is null or p.sek_per_mtok_out is null
                           or p.sek_per_mtok_cache_las is null));
  detalj := case when ok then 'ok' else 'en Mistral-modell i routningen saknar pris' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    if (select standard #>> '{}' from zeus_installningar where nyckel = 'leverantor.mistral.bas_url') <> 'https://api.eu.mistral.ai/v1' then
      msg := 'standardvärdet är inte EU-endpointen';
    end if;
    update zeus_installningar set varde = '"https://api.mistral.ai/v1"' where nyckel = 'leverantor.mistral.bas_url';
    begin
      update zeus_installningar set varde = '"https://evil.example/v1"' where nyckel = 'leverantor.mistral.bas_url';
      if msg is null then msg := 'en adress utanför Mistral godtogs'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%otillåtet värde%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'adressen är EU-endpointen från start och bara Mistrals egna adresser godtas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
    values (gen_random_uuid(), ws, 'mistral', 'selftest', gen_random_uuid(), 'xxxx');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en Mistral-nyckel kan sparas i Vault-tabellen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'mistral') where id = ws;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, steg, status, kostnad_sek, exekverare, prompt_version, trace_id)
      values (ws, 'klassa', 'mistral', 'mistral-small-2603', 1, 'reserverad', 0.01, 'selftest', 'selftest', 'selftest-mistral');
      msg := 'ett anrop till Mistral släpptes igenom i en arbetsyta där den inte är tillåten';
    exception when others then
      if sqlerrm not like '%inte tillåten%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_save_workspace_secret('mistral', 'selftest', array[ws], 'x', gen_random_uuid());
      if msg is null then msg := 'en Mistral-nyckel sparades i en arbetsyta där Mistral inte är tillåten'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%inte tillåten%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utan att Mistral är tillåten i arbetsytan nekas både anrop och nyckel';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke execute on function zeus_selftest_mistral() from public, anon, authenticated;
