-- 055: Budget per uppdrag (B9, ZEUS-UPPDRAG).
--
-- Varje uppdrag får en budget i kronor. Växelns spärr nekar ett anrop som
-- tillsammans med allt uppdraget redan har reserverat eller förbrukat (också
-- tidigare försök) skulle gå över budgeten. Arbetsytans månadsbudget och
-- Zeus tak på 500 kr gäller som förut, före uppdragets budget.
--
--   uppdrag.standardbudget_sek  budgeten för uppdrag som inte får en egen
--                               (Tobias 2026-10-12: 10 kr). 0 = strikt läge:
--                               utan egen budget görs inga anrop.
--   agent_tasks.budget_sek      sätts vid skapandet; bara ägaren anger en
--                               egen budget eller ändrar den.
--   zeus_uppdrag_budget         budget mot förbrukning per uppdrag, bara
--                               metadata (inget mål eller resultat).
--
-- Workern stoppar ett uppdrag med budget när växelvägen är av (B3), så att
-- budgeten aldrig kringgås av ett direktanrop.
-- Bara nya objekt och ersatta funktioner; inga data tas bort eller skrivs över.
-- Självtestet zeus_selftest_uppdragsbudget ligger i 056.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('uppdrag.standardbudget_sek', '10', '10', 'heltal', 0, 500, null, 'kr',
   'Budget för ett uppdrag som inte får en egen av ägaren. Omförsök räknas in. 0 = inga anrop utan egen budget.');

alter table agent_tasks add column budget_sek numeric(10, 2)
  check (budget_sek is null or (budget_sek >= 0 and budget_sek <= 500));

create or replace function zeus_uppdrag_budget_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
begin
  if tg_op = 'UPDATE' then
    if new.budget_sek is distinct from old.budget_sek and not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren ändrar ett uppdrags budget';
    end if;
    return new;
  end if;
  if new.budget_sek is null then
    new.budget_sek := standard;
  elsif new.budget_sek <> standard and not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren sätter en egen budget för ett uppdrag';
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_budget_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_budget_guard();

revoke execute on function zeus_uppdrag_budget_guard() from public, anon, authenticated;

-- Växelns spärr: samma som 038 med uppdragets budget efter månadsbudgeten.
create or replace function zeus_vaxel_reserve_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  lk zeus_model_locks;
  spent numeric;
  task_budget numeric;
  task_spent numeric;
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

create view zeus_uppdrag_budget with (security_invoker = true) as
select t.id as task_id, w.slug as arbetsyta, t.source, t.status,
       coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric) as budget_sek,
       coalesce(sum(l.kostnad_sek) filter (where l.status in ('klar', 'fel')), 0) as forbrukat_sek,
       coalesce(sum(l.kostnad_sek) filter (where l.status = 'reserverad'), 0) as reserverat_sek,
       coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric)
         - coalesce(sum(l.kostnad_sek) filter (where l.status in ('reserverad', 'klar', 'fel')), 0) as kvar_sek,
       count(l.id) filter (where l.status in ('klar', 'fel')) as anrop,
       coalesce(t.forsok, 0) as forsok,
       t.created_at, t.completed_at
from agent_tasks t
left join zeus_workspaces w on w.id = t.workspace_id
left join zeus_vaxel_log l on l.task_id = t.id
group by t.id, w.slug;

revoke all on zeus_uppdrag_budget from anon;
grant select on zeus_uppdrag_budget to authenticated;
