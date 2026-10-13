-- 059: Ingen självstart (B1, ZEUS-UPPDRAG).
--
-- Zeus får föreslå idéer och utreda dem själv inom budget (v1.3), men aldrig
-- själv starta ett projekt eller ett bygge. Tobias 2026-10-13: styrelsen får
-- skicka ut research och värdering (textuppdrag för att utreda idéer och
-- aktiva projekt); utkast, test och bygge spärras. Bara ägaren startar eller
-- återaktiverar ett projekt.
--
--   zeus_projekt_start_guard   bara ägaren (eller SQL utan inloggning) skapar
--                              ett projekt eller sätter status aktiv igen.
--   zeus_styrelse_uppdrag_guard  styrelsens uppdrag (source = 'board') måste
--                              vara research eller värdering, och ett
--                              projektuppdrag måste gälla ett aktivt projekt.
--
-- Bygge är redan spärrat av 057 (B7); scheman ändras bara av ägaren (038).
-- Bara nya funktioner och triggers; inga data tas bort eller skrivs över.
-- Självtestet zeus_selftest_sjalvstart ligger i 060.

create or replace function zeus_projekt_start_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if zeus_is_owner_or_sql() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    raise exception 'zeus_spärr: bara ägaren startar ett projekt (B1); föreslå en idé i stället';
  end if;
  if new.status = 'aktiv' and old.status is distinct from 'aktiv' then
    raise exception 'zeus_spärr: bara ägaren återaktiverar ett projekt (B1)';
  end if;
  return new;
end $$;

create trigger zeus_projekt_start_guard before insert or update on board_projects
  for each row execute function zeus_projekt_start_guard();

create or replace function zeus_styrelse_uppdrag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.source is distinct from 'board' then
    return new;
  end if;
  if new.goal !~ '^\[TEXTLÄGE\] (RESEARCH|VÄRDERING) ' then
    raise exception 'zeus_spärr: styrelsen skickar bara ut research och värdering (B1)';
  end if;
  if new.board_project_id is not null
     and not exists (select 1 from board_projects p where p.id = new.board_project_id and p.status = 'aktiv') then
    raise exception 'zeus_spärr: styrelsens uppdrag gäller bara aktiva projekt (B1)';
  end if;
  return new;
end $$;

-- Namnet sorteras efter zeus_task_workspace_guard (033), som prövar
-- arbetsytans mandat först.
create trigger zeus_uppdrag_styrelse_guard before insert on agent_tasks
  for each row execute function zeus_styrelse_uppdrag_guard();

revoke execute on function zeus_projekt_start_guard() from public, anon, authenticated;
revoke execute on function zeus_styrelse_uppdrag_guard() from public, anon, authenticated;
