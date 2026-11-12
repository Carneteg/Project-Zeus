-- Återställning 300: vakten från 122 och vyn från 182 läggs tillbaka ordagrant, och 300:s funktioner tas bort.
-- Kolumnerna arkiverad_at och arkiverad_orsak ligger kvar (ingen data raderas); utan vyns filter syns de arkiverade
-- underlagen igen. Produktion endast via ordinarie driftflöde.
create or replace function zeus_ide_underlag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if coalesce(current_setting('zeus.ide_radera', true), '') = '1' then
      return old;
    end if;
    raise exception 'zeus_spärr: ett underlag tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.ideunderlag_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: underlag ändras bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if (new.sokvag, new.filnamn, new.typ, new.storlek, new.workspace_id, new.created_at)
       is distinct from (old.sokvag, old.filnamn, old.typ, old.storlek, old.workspace_id, old.created_at)
       or (old.task_id is not null and new.task_id is distinct from old.task_id)
       or (old.ide_id is not null and new.ide_id is distinct from old.ide_id) then
      raise exception 'zeus_spärr: ett underlags fil, uppdrag och idé ändras aldrig';
    end if;
    if old.status <> 'vantar' then
      raise exception 'zeus_spärr: ett underlag är låst när det har fått sitt utfall';
    end if;
    new.updated_at := now();
  end if;
  return coalesce(new, old);
end $$;
revoke execute on function zeus_ide_underlag_guard() from public, anon, authenticated;

create or replace view zeus_ide_underlag_status with (security_invoker = true) as
select u.id as underlag_id, u.filnamn, u.typ, u.storlek, u.status, u.saknas, u.ide_id,
       t.status as uppdrag_status,
       case when u.status <> 'vantar' then u.status
            when t.status in ('failed', 'cancelled') then 'misslyckad'
            when t.status = 'completed' then 'utan_ide'
            else 'analyseras' end as lage,
       u.created_at, u.updated_at, u.utkast
  from zeus_ide_underlag u
  left join agent_tasks t on t.id = u.task_id;

revoke all on zeus_ide_underlag_status from anon;
grant select on zeus_ide_underlag_status to authenticated;

drop function if exists zeus_selftest_underlag_arkiv_300();
drop function if exists zeus_ide_underlag_arkivera(uuid, text);
