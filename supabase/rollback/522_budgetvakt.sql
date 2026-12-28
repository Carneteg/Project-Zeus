-- Två kända källtexter (med och utan kommentar).
do $guard$
declare fn regprocedure := 'public.dispatch_due_schedules()'::regprocedure;
  src text := pg_get_functiondef(fn);
  fore text := (select md5(prosrc) from pg_proc where oid=fn);
begin
  if fore not in ('93bf9846b78ecbd474792d520a7244d5','1f1379ceb85e78e7542c2dd3f20bcc40') then raise exception 'Okänd schemaläggare 522'; end if;
  src := replace(src,$a$b integer; g integer; stopp uuid[] := '{}';$a$,$b$over_budget boolean;$b$);
  src := replace(src,$a$select case when blocked is null or blocked is distinct from (total_sek>=cap_sek) then 100 else public.zeus_budgetniva_522(total_sek,cap_sek) end,
         case when blocked is null or blocked is distinct from (total_sek>=cap_sek) then 100 else public.zeus_budgetniva_522(total_sek,public.zeus_budget_globalt_tak()) end
    into strict b,g from public.board_budget_status();$a$,$b$select blocked into over_budget from public.board_budget_status();$b$);
  src := replace(src,$a$select a.*, public.zeus_global_bevakning_522(a) as global_522 from public.agent_schedules a$a$,$b$select * from agent_schedules$b$);
  src := replace(src,$a$    order by a.id for update of a
  loop
    if s.budget_gated is not false and (g=100 or (b=100 and not s.global_522)) then
      stopp := array_append(stopp,s.id);
      continue;
    end if;$a$,$b$      and (not budget_gated or not over_budget)
  loop$b$);
  src := replace(src,$a$  end loop;
  begin
    perform public.zeus_budgetvakt_522(b,g,stopp);
  exception when others then
    raise warning 'Budgetvakt 522 saknar kvitto (%)',sqlstate;
  end;$a$,$b$  end loop;$b$);
  execute src;
  if (select md5(prosrc) from pg_proc where oid=fn) <>
    (case fore when '93bf9846b78ecbd474792d520a7244d5' then '4225c67f9e7e1d0ffb66a1737fda3dbc' else '6b2f057bb7af50ac53ad63ba3873c659' end)
    then raise exception 'Fel efterbild 522'; end if;
end $guard$;
drop function public.zeus_budgetvakt_522(integer,integer,uuid[]);
drop function public.zeus_budgetniva_522(numeric,numeric);
drop function public.zeus_global_bevakning_522(public.agent_schedules);
drop index public.zeus_budgetvakt_522_idx;
-- Befintliga uppdrag och historiska händelser bevaras.
