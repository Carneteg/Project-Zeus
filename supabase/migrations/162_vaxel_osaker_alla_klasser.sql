-- 162: Ett okänt utfall hos leverantören blir osaker i alla klasser, inte bara research (#226).
-- Före 162 fick bara research status osaker. Växeln behöll då andra klassers okända utfall som
-- reserverad, och den raden kunde ägaren inte stämma av: zeus_vaxel_avstam tar bara osaker.
-- 162 ändrar tre saker och inget annat:
--   1. zeus_vaxel_update_guard (senast 146): reserverad → osaker tillåts i alla klasser, med oförändrad
--      kostnad. Allt annat i grinden är som i 146.
--   2. zeus_vaxel_avstam (146): over_worst och spärren av research gäller bara research. I andra
--      klasser är reservationen en uppskattning, inte ett värsta fall. Allt annat är som i 146.
--   3. zeus_vaxel_log_idempotency (036) omfattar även osaker, så samma nyckel inte körs igen medan
--      utfallet är okänt.
-- Installeras före en växel som skriver osaker för andra klasser än research (#226).

create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'vaxel_spärr: loggen raderas inte';
  end if;
  if (new.workspace_id, new.task_id, new.klass, new.provider, new.model, new.steg, new.created_at,
      new.max_tokens, new.max_uses, new.pris_snapshot, new.idempotency_key)
     is distinct from
     (old.workspace_id, old.task_id, old.klass, old.provider, old.model, old.steg, old.created_at,
      old.max_tokens, old.max_uses, old.pris_snapshot, old.idempotency_key) then
    raise exception 'vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om';
  end if;
  if old.status = 'osaker' then
    -- 146/162: ett osäkert anrop avslutas bara av ägarens avstämning.
    if coalesce(current_setting('zeus.vaxel_avstam_fn', true), '') <> '1' then
      if (new.status, new.kostnad_sek) is distinct from (old.status, old.kostnad_sek) then
        raise exception 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam';
      end if;
    end if;
  elsif old.status <> 'reserverad' then
    if (new.status, new.kostnad_sek, new.tokens_in, new.tokens_out, new.latency_ms, new.fel,
        new.cache_las_tokens, new.cache_skriv_tokens, new.web_search_requests, new.avvikelse)
       is distinct from
       (old.status, old.kostnad_sek, old.tokens_in, old.tokens_out, old.latency_ms, old.fel,
        old.cache_las_tokens, old.cache_skriv_tokens, old.web_search_requests, old.avvikelse) then
      raise exception 'vaxel_spärr: ett avslutat anrop ändras inte';
    end if;
    if old.godkand is not null and new.godkand is distinct from old.godkand then
      raise exception 'vaxel_spärr: omdömet är redan satt';
    end if;
  elsif new.status = 'reserverad' and new.kostnad_sek < old.kostnad_sek then
    raise exception 'vaxel_spärr: en reservation sänks inte innan anropet är klart';
  elsif new.status = 'osaker' then
    -- 162: alla klasser; ett okänt utfall behåller hela reservationen tills ägaren stämmer av.
    if new.kostnad_sek is distinct from old.kostnad_sek then
      raise exception 'vaxel_spärr: ett osäkert anrop behåller hela reservationen';
    end if;
  elsif old.klass = 'research' and new.status = 'klar' then
    if new.web_search_requests is null then
      raise exception 'vaxel_spärr: ett klart researchanrop anger web_search_requests';
    end if;
    -- Verklig kostnad över värsta fallet är ett fel i katalogen: den bokförs, och research spärras.
    if new.kostnad_sek > old.kostnad_sek then
      new.avvikelse := 'over_worst';
      perform zeus_vaxel_research_sparra();
    else
      new.avvikelse := null;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

-- Ägarens avstämning av ett osäkert anrop (§7.2d, §8.4; 162: alla klasser). 0 kr eller null: ingen
-- effekt, reservationen frisläpps. Över 0 kr: effekten skedde och kostnaden bokas.
create or replace function zeus_vaxel_avstam(p_anrop_id uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l zeus_vaxel_log;
begin
  -- Växelns funktioner är aldrig öppna för webbläsarens roller (037); ägaren stämmer av i SQL-läge.
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop';
  end if;
  select * into l from zeus_vaxel_log where id = p_anrop_id for update;
  if not found or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert';
  end if;
  if p_kostnad_sek is not null and p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden är 0 eller mer';
  end if;
  perform set_config('zeus.vaxel_avstam_fn', '1', true);
  update zeus_vaxel_log
     set status = case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end,
         kostnad_sek = coalesce(p_kostnad_sek, 0),
         avvikelse = case when l.klass = 'research' and coalesce(p_kostnad_sek, 0) > l.kostnad_sek
                          then 'over_worst' end,
         fel = left(coalesce(l.fel || '; ', '') || 'avstämd av ägaren ' || now()::date, 500)
   where id = p_anrop_id;
  perform set_config('zeus.vaxel_avstam_fn', '', true);
  -- Samma regel som vid avräkningen (§7.2d): kostnad över värsta fallet spärrar research.
  -- 162: bara i research; andra klasser reserverar en uppskattning, inget värsta fall.
  if l.klass = 'research' and coalesce(p_kostnad_sek, 0) > l.kostnad_sek then
    perform zeus_vaxel_research_sparra();
  end if;
  insert into agent_events (task_id, event_type, data)
  values (l.task_id, 'vaxel_avstamd', jsonb_build_object('anrop_id', p_anrop_id, 'kostnad_sek', coalesce(p_kostnad_sek, 0),
                                                         'reservation_sek', l.kostnad_sek));
  return jsonb_build_object('anrop_id', p_anrop_id, 'status', case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end,
                            'kostnad_sek', coalesce(p_kostnad_sek, 0));
end $$;

drop index if exists zeus_vaxel_log_idempotency;
create unique index zeus_vaxel_log_idempotency on zeus_vaxel_log (idempotency_key)
  where idempotency_key is not null and status in ('reserverad', 'klar', 'osaker');

-- Kör: select * from zeus_selftest_vaxel_osaker();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_vaxel_osaker()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  pr zeus_model_prices;
  lid uuid;
  n int;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 500 where id = ws;
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 100)
     where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'vaxel.research_sparrad';
    select * into pr from zeus_model_prices p
     where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;
    if pr.model is null then raise exception 'inget aktivt Anthropic-pris i katalogen'; end if;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                prompt_version, trace_id, idempotency_key)
    values (ws, 'granska', pr.provider, pr.model, 1, 'reserverad', 0.5, 'selftest', 'selftest', 'selftest-162',
            'selftest-162:granska:1')
    returning id into lid;
    -- En annan klass än research får osaker, men bara med hela reservationen kvar.
    begin
      update zeus_vaxel_log set status = 'osaker', kostnad_sek = 0.1 where id = lid;
      msg := 'osaker sänkte reservationen';
    exception when others then
      if sqlerrm not like '%behåller hela reservationen%' then msg := 'fel nej för sänkt osaker: ' || sqlerrm; end if;
    end;
    if msg is null then
      update zeus_vaxel_log set status = 'osaker', fel = 'provider_outcome_unknown' where id = lid;
    end if;
    -- Samma nyckel körs inte igen medan utfallet är okänt.
    if msg is null then
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                    prompt_version, trace_id, idempotency_key)
        values (ws, 'granska', pr.provider, pr.model, 2, 'reserverad', 0.5, 'selftest', 'selftest', 'selftest-162',
                'selftest-162:granska:1');
        msg := 'samma nyckel kördes igen medan utfallet var okänt';
      exception when others then
        if sqlerrm not like '%zeus_vaxel_log_idempotency%' then msg := 'fel nej för samma nyckel: ' || sqlerrm; end if;
      end;
    end if;
    -- Växeln själv kan inte avsluta raden; bara ägarens avstämning.
    if msg is null then
      begin
        update zeus_vaxel_log set status = 'fel', kostnad_sek = 0 where id = lid;
        msg := 'ett osäkert anrop avslutades utan ägaren';
      exception when others then
        if sqlerrm not like '%avslutas bara av zeus_vaxel_avstam%' then msg := 'fel nej för avslut: ' || sqlerrm; end if;
      end;
    end if;
    -- Ägaren stämmer av över reservationen: kostnaden bokas, utan over_worst och utan researchspärr.
    if msg is null then
      perform zeus_vaxel_avstam(lid, 0.75);
      if (select (status, kostnad_sek, avvikelse) from zeus_vaxel_log where id = lid)
           is distinct from ('klar'::text, 0.7500::numeric(12,4), null::text) then
        msg := 'avstämningen bokade inte kostnaden som klar utan avvikelse';
      elsif coalesce((zeus_installning('vaxel.research_sparrad') #>> '{}')::boolean, false) then
        msg := 'avstämning i en annan klass spärrade research';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'okänt utfall i en annan klass: osaker behåller reservationen, nyckeln är låst, bara ägaren stämmer av';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'idempotensindexet omfattar reserverad, klar och osaker';
  select count(*) into n from pg_indexes
   where indexname = 'zeus_vaxel_log_idempotency'
     and indexdef like '%reserverad%' and indexdef like '%klar%' and indexdef like '%osaker%';
  ok := n = 1; detalj := case when ok then 'ok' else 'indexet saknar osaker' end; return next;

  test := 'avstämningen och självtestet kan inte anropas från webbläsaren eller växeln';
  ok := not has_function_privilege('anon', 'zeus_vaxel_avstam(uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_avstam(uuid,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_avstam(uuid,numeric)', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_vaxel_osaker()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_vaxel_osaker()', 'execute');
  detalj := case when ok then 'ok' else 'rättigheterna är fel' end; return next;
end $$;

revoke all on function zeus_vaxel_update_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_avstam(uuid, numeric) from public, anon, authenticated, service_role;
revoke execute on function zeus_selftest_vaxel_osaker() from public, anon, authenticated;
