-- 129: cachetokens i växelns logg (växelplanen del 3a, "mät först").
--
-- Växeln läser redan cache_read_input_tokens och cache_creation_input_tokens från
-- leverantören (Anthropic direkt, och cached_tokens på OpenAI-vägen) och prissätter dem,
-- men sparade bara summan i tokens_in. Nu sparas de för sig, så att andelen indata som
-- läses från cachen kan följas per klass och modell innan fler ändringar görs.
--
--   zeus_vaxel_log.cache_las_tokens     indatatokens som lästes från cachen
--   zeus_vaxel_log.cache_skriv_tokens   indatatokens som skrevs till cachen
--   zeus_vaxel_update_guard             en avslutad rad låser också de nya kolumnerna
--   zeus_vaxel_cache                    vyn: cacheandel per dag, klass och modell
--
-- Bara nya kolumner och en ersatt spärr; inga data tas bort eller skrivs över.

alter table zeus_vaxel_log add column cache_las_tokens integer check (cache_las_tokens is null or cache_las_tokens >= 0);
alter table zeus_vaxel_log add column cache_skriv_tokens integer check (cache_skriv_tokens is null or cache_skriv_tokens >= 0);
comment on column zeus_vaxel_log.cache_las_tokens is 'Indatatokens som lästes från leverantörens cache (129). Ingår i tokens_in.';
comment on column zeus_vaxel_log.cache_skriv_tokens is 'Indatatokens som skrevs till leverantörens cache (129). Ingår i tokens_in.';

create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'vaxel_spärr: loggen raderas inte';
  end if;
  if (new.workspace_id, new.task_id, new.klass, new.provider, new.model, new.steg, new.created_at)
     is distinct from
     (old.workspace_id, old.task_id, old.klass, old.provider, old.model, old.steg, old.created_at) then
    raise exception 'vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om';
  end if;
  if old.status <> 'reserverad' then
    -- Avslutad rad: bara omdömet får sättas, och bara en gång. 129: cachetokens låses också.
    if (new.status, new.kostnad_sek, new.tokens_in, new.tokens_out, new.latency_ms, new.fel,
        new.cache_las_tokens, new.cache_skriv_tokens)
       is distinct from
       (old.status, old.kostnad_sek, old.tokens_in, old.tokens_out, old.latency_ms, old.fel,
        old.cache_las_tokens, old.cache_skriv_tokens) then
      raise exception 'vaxel_spärr: ett avslutat anrop ändras inte';
    end if;
    if old.godkand is not null and new.godkand is distinct from old.godkand then
      raise exception 'vaxel_spärr: omdömet är redan satt';
    end if;
  elsif new.status = 'reserverad' and new.kostnad_sek < old.kostnad_sek then
    raise exception 'vaxel_spärr: en reservation sänks inte innan anropet är klart';
  end if;
  new.updated_at := now();
  return new;
end $$;

-- Cacheandel per dag (Stockholm), klass och modell. Bara ägaren (RLS på loggen).
create or replace view zeus_vaxel_cache with (security_invoker = true) as
select (l.created_at at time zone 'Europe/Stockholm')::date as dag, l.klass, l.provider, l.model,
       count(*) as anrop,
       coalesce(sum(l.tokens_in), 0) as tokens_in,
       coalesce(sum(l.cache_las_tokens), 0) as cache_las_tokens,
       coalesce(sum(l.cache_skriv_tokens), 0) as cache_skriv_tokens,
       round(coalesce(sum(l.cache_las_tokens), 0)::numeric / nullif(sum(l.tokens_in), 0), 3) as andel_fran_cache,
       round(coalesce(sum(l.kostnad_sek), 0), 4) as kostnad_sek
from zeus_vaxel_log l
where l.status = 'klar'
group by 1, 2, 3, 4;

revoke all on zeus_vaxel_cache from anon, service_role;
grant select on zeus_vaxel_cache to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_vaxel_cache();  Allt rullas tillbaka.
create or replace function zeus_selftest_vaxel_cache()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  pr zeus_model_prices;
  tid uuid;
  m1 text; m2 text; m3 text;
  fore record; efter record;
begin
  select * into pr from zeus_model_prices p
  where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-129', ws, 'cancelled', 5)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = ws;
    -- Vyn jämförs före och efter, så att verkliga anrop samma dag inte stör provet i drift.
    perform set_config('request.jwt.claims', owner_claims, true);
    select coalesce(sum(anrop), 0) as anrop, coalesce(sum(tokens_in), 0) as tokens_in,
           coalesce(sum(cache_las_tokens), 0) as las, coalesce(sum(cache_skriv_tokens), 0) as skriv into fore
      from zeus_vaxel_cache where dag = (now() at time zone 'Europe/Stockholm')::date and klass = 'klassa'
       and provider = pr.provider and model = pr.model;
    perform set_config('request.jwt.claims', '', true);

    -- 1. Växeln avslutar raden med cachetokens; de sparas för sig.
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.9, 'selftest-129:1');
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.2, tokens_in = 1000, tokens_out = 50,
           cache_las_tokens = 800, cache_skriv_tokens = 100 where trace_id = 'selftest-129:1';
    if (select (cache_las_tokens, cache_skriv_tokens) from zeus_vaxel_log where trace_id = 'selftest-129:1')
       is distinct from (800, 100) then
      m1 := 'cachetokens sparades inte';
    end if;
    begin
      update zeus_vaxel_log set cache_las_tokens = -1 where trace_id = 'selftest-129:1';
      m1 := coalesce(m1, 'ett negativt värde godtogs');
    exception when others then null;
    end;

    -- 2. En avslutad rad kan inte få nya cachetokens i efterhand.
    begin
      update zeus_vaxel_log set cache_las_tokens = 999 where trace_id = 'selftest-129:1';
      m2 := 'cachetokens på en avslutad rad skrevs om';
    exception when others then
      if sqlerrm not like 'vaxel_spärr: ett avslutat anrop ändras inte%' then m2 := 'fel nej: ' || sqlerrm; end if;
    end;

    -- 3. Ägaren ser andelen från cachen i vyn.
    perform set_config('request.jwt.claims', owner_claims, true);
    select coalesce(sum(anrop), 0) as anrop, coalesce(sum(tokens_in), 0) as tokens_in,
           coalesce(sum(cache_las_tokens), 0) as las, coalesce(sum(cache_skriv_tokens), 0) as skriv into efter
      from zeus_vaxel_cache where dag = (now() at time zone 'Europe/Stockholm')::date and klass = 'klassa'
       and provider = pr.provider and model = pr.model;
    if (efter.anrop - fore.anrop, efter.tokens_in - fore.tokens_in, efter.las - fore.las, efter.skriv - fore.skriv)
       is distinct from (1::bigint, 1000::bigint, 800::bigint, 100::bigint) then
      m3 := 'vyn räknar inte anropet: före ' || row_to_json(fore)::text || ', efter ' || row_to_json(efter)::text;
    elsif not exists (select 1 from zeus_vaxel_cache where andel_fran_cache is not null) then
      m3 := 'vyn räknar ingen andel från cachen';
    end if;
    perform set_config('request.jwt.claims', '', true);

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'växeln sparar cachetokens för sig, aldrig negativa';
  ok := m1 is null and pr.model is not null; detalj := coalesce(m1, case when pr.model is null then 'inget pris' else 'ok' end); return next;
  test := 'en avslutad rad kan inte få nya cachetokens i efterhand';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'ägaren ser andelen indata från cachen per dag, klass och modell';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_vaxel_cache() from public, anon, authenticated, service_role;
