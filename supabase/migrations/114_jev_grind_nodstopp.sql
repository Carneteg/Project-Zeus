-- 114: nödstoppet och Jev-provets dygnstak i växelns reservationsgrind
-- (granskning av PR #12, punkt B2 och B3, 2026-10-18).
--
--   1. Nödstoppet prövas nu i databasen för varje reservation, inte bara i
--      Edge Functionerna. En överhoppad modell (0 kr) loggas som förut.
--      Växelbrytaren (vaxel_pa) stannar i växeln: äldre självtester
--      (multiprojekt, nycklar) reserverar i arbetsytor där den är av, och de
--      ändras inte i efterhand.
--   2. Jev får högst jev.prov_per_dygn reservationer per arbetsyta och
--      Stockholmsdygn, oavsett om anropet blev klart eller fel. Det stänger
--      vägen där ett fel friade idempotensnyckeln i jev-prova. 0 stänger Jev.
--   3. Jev-prisraden som lades in för hand 2026-10-18 (docs/jev/PROVPLAN.md)
--      finns nu i repot. on conflict do nothing: en befintlig rad ändras inte.
--
-- Grinden ersätts med create or replace; ingen data tas bort eller skrivs över.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('jev.prov_per_dygn', '1', '1', 'heltal', 0, 5, null, 'anrop',
   'Högst så här många Jev-anrop per arbetsyta och dygn (Stockholm), också anrop som blev fel (114). 0 stänger Jev.')
on conflict (nyckel) do nothing;

insert into zeus_model_prices
  (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla, kontrollerad_den)
values
  ('jev', 'jev-1.13.0', 'billig', 0.47, 0, true,
   'TypeSafe officiell prislista: 0,042 USD per miljon indatatokens, utdatokens gratis; konservativ omräkning 11 kr/USD ger 0,462 kr, avrundat uppåt till 0,47 kr',
   date '2026-10-18')
on conflict (provider, model) do nothing;

create or replace function zeus_vaxel_reserve_guard()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  lk zeus_model_locks;
  spent numeric;
  task_budget numeric;
  task_spent numeric;
  jev_tak int;
begin
  if new.workspace_id is null then
    raise exception 'vaxel_spärr: workspace_id saknas';
  end if;
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'vaxel_spärr: okänd arbetsyta';
  end if;
  if new.task_id is not null then
    select workspace_id into task_ws from agent_tasks where id = new.task_id;
    if task_ws is distinct from new.workspace_id then
      raise exception 'vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta';
    end if;
  end if;

  if new.status = 'hoppad' then
    if new.kostnad_sek <> 0 then
      raise exception 'vaxel_spärr: en överhoppad modell kostar 0 kr';
    end if;
    if new.fel is null then
      raise exception 'vaxel_spärr: en överhoppad modell loggas med orsak';
    end if;
    new.created_at := now();
    new.updated_at := null;
    new.godkand := null;
    return new;
  end if;

  -- 114: nödstoppet gäller i databasen, inte bara i koden.
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'vaxel_spärr: nödstoppet är på; inga modellanrop';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'vaxel_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  if new.status <> 'reserverad' then
    raise exception 'vaxel_spärr: ett anrop reserveras innan det körs (status reserverad)';
  end if;
  if not (new.provider = any(ws.tillatna_leverantorer)) then
    raise exception 'vaxel_spärr: leverantören % är inte tillåten i arbetsytan %', new.provider, ws.slug;
  end if;
  if not exists (select 1 from zeus_providers p where p.id = new.provider and p.aktiv) then
    raise exception 'vaxel_spärr: leverantören % är avstängd', new.provider;
  end if;

  -- 114: Jev-provets dygnstak räknar alla dygnets anrop, också de som blev fel.
  if new.provider = 'jev' then
    jev_tak := coalesce((zeus_installning('jev.prov_per_dygn') #>> '{}')::int, 0);
    if (select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws.id and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date
              = (now() at time zone 'Europe/Stockholm')::date) >= jev_tak then
      raise exception 'vaxel_spärr: dygnets Jev-tak (%) är nått i arbetsytan % (jev.prov_per_dygn)', jev_tak, ws.slug;
    end if;
  end if;

  select * into pr from zeus_model_prices where provider = new.provider and model = new.model;
  if not found or not pr.aktiv then
    raise exception 'vaxel_spärr: modellen %/% saknar aktivt pris', new.provider, new.model;
  end if;
  if pr.tier <> 'abonnemang' and new.kostnad_sek <= 0 then
    raise exception 'vaxel_spärr: reservationen måste uppskatta en kostnad över 0 kr';
  end if;
  new.tier := pr.tier;

  select * into lk from zeus_model_locks
  where workspace_id = ws.id and (klass = new.klass or klass is null) and giltig_till > now()
  order by (klass is null)
  limit 1;
  if found and (lk.provider, lk.model) is distinct from (new.provider, new.model) then
    raise exception 'vaxel_spärr: arbetsytan % är låst till %/%', ws.slug, lk.provider, lk.model;
  end if;

  if ws.monthly_budget_sek <= 0 then
    raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
  end if;
  spent := zeus_workspace_month_spend(ws.id);
  if spent + new.kostnad_sek > ws.monthly_budget_sek then
    raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
      ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
  end if;

  -- 055 (B9): uppdragets egen budget. Alla rader för uppdraget räknas, också
  -- tidigare försök (042 återanvänder raden). Saknad budget blir
  -- standardbudgeten, aldrig fri kostnad.
  if new.task_id is not null then
    select coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric)
      into task_budget from agent_tasks t where t.id = new.task_id;
    select coalesce(sum(l.kostnad_sek), 0) into task_spent from zeus_vaxel_log l
    where l.task_id = new.task_id and l.status in ('reserverad', 'klar', 'fel');
    if task_spent + new.kostnad_sek > coalesce(task_budget, 0) then
      raise exception 'budget_spärr: uppdraget har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        round(task_spent, 4), coalesce(task_budget, 0), round(new.kostnad_sek, 4);
    end if;
  end if;

  new.created_at := now();
  new.updated_at := null;
  new.godkand := null;
  return new;
end $$;

-- Kör: select * from zeus_selftest_jev_grind();  Varje fall rullas tillbaka och
-- beror inte på driftens inställningar: fallen sätter själva det de prövar.
create or replace function zeus_selftest_jev_grind()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  msg text;
  rad uuid;
begin
  -- Gemensamt för fallen: zeus är aktiv, tillåter anthropic och
  -- jev, har budget och inget modellås; nödstoppet är av och Jev har tak 1.
  -- 1. Nödstoppet nekar en reservation men inte en överhoppad modell.
  msg := null;
  begin
    perform zeus_jev_grind_testlage(ws);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare)
    values (ws, 'klassa', 'anthropic', 'claude-haiku-5-5', 'hoppad', 0, 'självtest', 'selftest');
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (ws, 'klassa', 'anthropic', 'claude-haiku-5-5', 'reserverad', 0.01, 'selftest');
      msg := 'en reservation gick igenom med nödstoppet på';
    exception when others then
      if sqlerrm !~ 'nödstoppet' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nödstoppet nekar reservationer i databasen; överhoppade modeller loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Jev: ett anrop per dygn, också när det första blev fel; 0 stänger.
  msg := null;
  begin
    perform zeus_jev_grind_testlage(ws);
    -- Dygnets riktiga Jev-anrop räknas med: taket sätts över dem.
    update zeus_installningar set varde = to_jsonb((select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date) + 1)
     where nyckel = 'jev.prov_per_dygn';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
    values (ws, 'klassa', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'owner-jev-trial')
    returning id into rad;
    update zeus_vaxel_log set status = 'fel', fel = 'självtest', kostnad_sek = 0 where id = rad;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (ws, 'klassa', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'owner-jev-trial');
      msg := 'ett andra Jev-anrop samma dygn gick igenom efter ett fel';
    exception when others then
      if sqlerrm !~ 'Jev-tak' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null then
      update zeus_installningar set varde = '0' where nyckel = 'jev.prov_per_dygn';
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (ws, 'klassa', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'owner-jev-trial');
        msg := 'taket 0 stängde inte Jev';
      exception when others then
        if sqlerrm !~ 'Jev-tak' then msg := 'fel orsak vid tak 0: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Jev: högst jev.prov_per_dygn anrop per dygn, också efter fel; 0 stänger';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Vanliga reservationer går igenom som förut.
  msg := null;
  begin
    perform zeus_jev_grind_testlage(ws);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
    values (ws, 'klassa', 'anthropic', 'claude-haiku-5-5', 'reserverad', 0.01, 'selftest');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en vanlig reservation går igenom';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

-- Hjälp för självtestet: ställer zeus i ett känt läge inom det rullade blocket.
create or replace function zeus_jev_grind_testlage(p_ws uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
  update zeus_workspaces
     set status = 'aktiv',
         monthly_budget_sek = greatest(monthly_budget_sek, zeus_workspace_month_spend(p_ws) + 10),
         tillatna_leverantorer = (select array_agg(distinct x) from unnest(tillatna_leverantorer || array['anthropic', 'jev']) x)
   where id = p_ws;
  update zeus_providers set aktiv = true where id in ('anthropic', 'jev');
  update zeus_model_prices set aktiv = true
   where (provider, model) in (('anthropic', 'claude-haiku-5-5'), ('jev', 'jev-1.13.0'));
  update zeus_model_locks set giltig_till = now() - interval '1 second'
   where workspace_id = p_ws and giltig_till > now();
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '1' where nyckel = 'jev.prov_per_dygn';
end $$;

revoke all on function zeus_selftest_jev_grind() from public, anon, authenticated;
revoke all on function zeus_jev_grind_testlage(uuid) from public, anon, authenticated;
