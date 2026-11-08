-- 266: incidentutredaren får bara verktygskompatibla modeller [C-listad: ändrar modellvalet för betalda utredningar;
-- Tobias mergar och driften kräver hans ja]. Ingen befintlig utredning körs om och inga rader ändras.
--
-- Växeln v20 använder OpenAI Chat Completions. gpt-6.1-sol, gpt-6-astra och gpt-6.1-terra kräver Responses API
-- för verktyg, medan varje agentkörning bär verktyg. 261 räknade dem ändå som anropbara och låste försök 2 till en
-- modell som Växeln korrekt hoppade över med 409 ingen_modell. Den här migrationen gör databasens val lika strikt
-- som den driftsatta adaptern: OpenAI är tillåtet för verktygsutredningar bara när modellen finns i den uttryckliga
-- Chat Completions-listan (nu gpt-6-luna). Andra leverantörer prövas som förut.
--
-- Avgränsad till rotorsak 1 i Tobias uppdrag 2026-11-08. Repo-läsning, reservkedja och adapterutbyggnad
-- hanteras separat; inga moln-, worker- eller UI-ändringar ingår här. Listan kontraktsprövas mot core.ts.
-- Driftgrindar: Supabase-gren, torrkörning, Claude ACK på exakt head, grön CI och Tobias uttryckliga ja.
-- Ingen automatisk omkörning av historiska 2/2-utredningar.

do $ordning$
begin
  if to_regprocedure('public.zeus_utredning_anropbar(text,text)') is null
     or to_regprocedure('public.zeus_utredning_valj_modell(jsonb)') is null
     or to_regclass('public.zeus_utredning') is null then
    raise exception '266 kräver 261 (incidentutredningen): kör 261 först';
  end if;
end $ordning$;

create or replace function zeus_utredning_verktygskompatibel(p_provider text, p_model text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(case when p_provider is null or p_model is null then null
    else p_provider <> 'openai' or p_model = any(array['gpt-6-luna']::text[]) end, false)
$$;
revoke all on function zeus_utredning_verktygskompatibel(text, text)
  from public, anon, authenticated, service_role;

create or replace function zeus_utredning_anropbar(p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_utredning_verktygskompatibel(p_provider, p_model)
     and coalesce(p_provider = any(zeus_vaxel_implementerade()), false)
     and exists (select 1 from zeus_providers pr where pr.id = p_provider and pr.aktiv)
     and exists (select 1 from zeus_model_prices_idag m
                  where m.provider = p_provider and m.model = p_model and m.aktiv is not false
                    and coalesce(m.tier, '') <> 'abonnemang'
                    and m.sek_per_mtok_in is not null and m.sek_per_mtok_out is not null)
     and exists (select 1 from zeus_workspaces w
                  where w.slug = 'zeus' and w.status = 'aktiv' and w.vaxel_pa
                    and p_provider = any(w.tillatna_leverantorer))
     and exists (select 1 from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
                  where w.slug = 'zeus' and s.kind = p_provider and s.aktiv
                    and s.status not in ('fel_nyckel', 'saldo_slut'))
$$;
revoke all on function zeus_utredning_anropbar(text, text)
  from public, anon, authenticated, service_role;

-- 261:s fixtur krävde en andra leverantör just i skriva. Det är för snävt:
-- utredaren väljer även granska/sammanfatta/klassa, där gpt-6-luna finns.
-- Anpassa bara fixturens kandidatklass till det riktiga urvalet. Inga assertioner,
-- modeller, prisrader, nycklar eller routningsrader ändras av migrationen.
do $selftest$
declare
  v_def text := pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure);
  v_fore text := 'q.klass = ''skriva'' and q.provider <> ''anthropic'' and zeus_utredning_anropbar(q.provider, q.model)';
  v_efter text := 'q.klass in (''skriva'', ''granska'', ''sammanfatta'', ''klassa'') and q.provider <> ''anthropic'' and zeus_utredning_anropbar(q.provider, q.model)';
begin
  if position(v_fore in v_def) > 0 then
    execute replace(v_def, v_fore, v_efter);
  elsif position(v_efter in v_def) = 0 then
    raise exception '266: okänd version av 261:s självtestfixtur';
  end if;
end $selftest$;

create or replace function zeus_selftest_incidentverktyg_266()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public as $$
  values
    ('gpt-6.1-sol väljs inte för ett verktygsuppdrag',
      not zeus_utredning_verktygskompatibel('openai', 'gpt-6.1-sol'), null::text),
    ('gpt-6-astra väljs inte för ett verktygsuppdrag',
      not zeus_utredning_verktygskompatibel('openai', 'gpt-6-astra'), null::text),
    ('gpt-6.1-terra väljs inte för ett verktygsuppdrag',
      not zeus_utredning_verktygskompatibel('openai', 'gpt-6.1-terra'), null::text),
    ('gpt-6-luna är uttryckligen kompatibel',
      zeus_utredning_verktygskompatibel('openai', 'gpt-6-luna'), null::text),
    ('andra leverantörer ändras inte',
      zeus_utredning_verktygskompatibel('anthropic', 'claude-sonnet-5-5')
      and zeus_utredning_verktygskompatibel('mistral', 'mistral-large-latest'), null::text),
    ('anropbarhetsgrinden använder kompatibilitetskontrollen',
      pg_get_functiondef('zeus_utredning_anropbar(text,text)'::regprocedure)
        like '%zeus_utredning_verktygskompatibel(p_provider, p_model)%', null::text),
    ('ingen API-roll får köra kompatibilitetskontrollen',
      not has_function_privilege('anon', 'zeus_utredning_verktygskompatibel(text,text)', 'execute')
      and not has_function_privilege('authenticated', 'zeus_utredning_verktygskompatibel(text,text)', 'execute')
      and not has_function_privilege('service_role', 'zeus_utredning_verktygskompatibel(text,text)', 'execute'),
      null::text),
    ('saknad leverantör eller modell nekas',
      not zeus_utredning_verktygskompatibel(null, 'gpt-6-luna')
      and not zeus_utredning_verktygskompatibel('openai', null)
      and not zeus_utredning_verktygskompatibel('anthropic', null)
      and not zeus_utredning_verktygskompatibel(null, null), null::text)
$$;
revoke all on function zeus_selftest_incidentverktyg_266()
  from public, anon, authenticated, service_role;
