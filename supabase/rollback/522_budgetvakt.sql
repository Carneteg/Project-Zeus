-- Efter 526. Behåll kampanjvillkoret.
do $guard$
declare fn regprocedure := 'public.dispatch_due_schedules()'::regprocedure;
  src text := pg_get_functiondef(fn);
  fore text := (select md5(prosrc) from pg_proc where oid=fn);
begin
  if fore is distinct from '4767eda11969483bbd306ca3012f37d8' then raise exception 'Okänd schemaläggare 522'; end if;
  src := replace(src,$a$b integer; g integer; stopp uuid[] := '{}';$a$,$b$over_budget boolean;$b$);
  src := replace(src,$a$select case when blocked is null or blocked is distinct from (total_sek>=cap_sek) then 100 else public.zeus_budgetniva_522(total_sek,cap_sek) end,
         case when blocked is null or blocked is distinct from (total_sek>=cap_sek) then 100 else public.zeus_budgetniva_522(total_sek,public.zeus_budget_globalt_tak()) end
    into strict b,g from public.board_budget_status();$a$,$b$select blocked into over_budget from public.board_budget_status();$b$);
  src := replace(src,$a$select a.*, public.zeus_global_bevakning_522(a) as global_522 from public.agent_schedules a$a$,$b$select * from agent_schedules$b$);
  src := replace(src,$a$      and (position('[UTSKICK]' in goal) = 0 or zeus_utskick_har_arbete_526())
    order by a.id for update of a
  loop
    if s.budget_gated is not false and (g=100 or (b=100 and not s.global_522)) then
      stopp := array_append(stopp,s.id);
      continue;
    end if;$a$,$b$      and (not budget_gated or not over_budget)
      and (position('[UTSKICK]' in goal) = 0 or zeus_utskick_har_arbete_526())
  loop$b$);
  src := replace(src,$a$  end loop;
  begin
    perform public.zeus_budgetvakt_522(b,g,stopp);
  exception when others then
    raise warning 'Budgetvakt 522 saknar kvitto (%)',sqlstate;
  end;$a$,$b$  end loop;$b$);
  execute src;
  if (select md5(prosrc) from pg_proc where oid=fn) <>
    'b37fd7dbb209dd763c1ceac9f66a62f7'
    then raise exception 'Fel efterbild 522'; end if;
end $guard$;
drop function public.zeus_budgetvakt_522(integer,integer,uuid[]);
drop function public.zeus_budgetniva_522(numeric,numeric);
drop function public.zeus_global_bevakning_522(public.agent_schedules);
drop index public.zeus_budgetvakt_522_idx;
-- Befintliga uppdrag och historiska händelser bevaras.
