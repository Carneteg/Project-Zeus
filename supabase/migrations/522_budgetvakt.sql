-- 522. Ändrat mål, tid, arbetsyta eller förmåga faller tillbaka på BoardOS.
create function public.zeus_global_bevakning_522(s public.agent_schedules)
returns boolean language sql stable set search_path = pg_catalog, public, pg_temp as $$
 select coalesce(s.enabled and s.budget_gated
   and not exists (select from public.agent_schedules x
     where x.enabled and x.id<>s.id and x.workspace_id=s.workspace_id
       and x.name=s.name and x.goal=s.goal) and s.run_dom is null and s.requires_capability is null
   and s.rad_skills is null and exists (
     select from public.zeus_workspaces w where w.id=s.workspace_id and w.slug='zeus'
       and w.status='aktiv' and not w.is_test)
   and ((s.name='Idébevakning (måndag)' and s.run_dow=1 and s.run_at=time '06:00'
     and encode(sha256(convert_to(s.goal,'UTF8')),'hex')='f4325a9ab6cb5c6e87ea3be7d44b508404d7942ea92577475f20b6e825183848')
   or (s.name='GitHub-bevakning (daglig)' and s.run_dow is null and s.run_at=time '07:00'
     and encode(sha256(convert_to(s.goal,'UTF8')),'hex')='fb91ac4e96ef7a4beb7153b79eec9d360e503a484e6021d22adcc262efcef1fc')),false)
$$;
revoke all on function public.zeus_global_bevakning_522(public.agent_schedules) from public, anon, authenticated, service_role;

create function public.zeus_budgetniva_522(total numeric, tak numeric)
returns integer language sql immutable set search_path = pg_catalog as $$
 select case when total is null or tak is null or tak<=0 or total>=tak then 100
             when total>=tak*0.90 then 90 when total>=tak*0.75 then 75 else 0 end
$$;
revoke all on function public.zeus_budgetniva_522(numeric,numeric) from public, anon, authenticated, service_role;

-- Intern status vid övergång. Inga mål eller belopp i loggen.
create index zeus_budgetvakt_522_idx on public.agent_events(id desc) where event_type='budgetvakt_522';
create function public.zeus_budgetvakt_522(b integer, g integer, stopp uuid[])
returns void language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare lage jsonb; oklara bigint;
begin
 select count(*) into oklara from public.zeus_extern_budget_488 r
 where r.status in ('active','revoked') and r.expires_at<=now()
 and exists (select from public.zeus_extern_anrop_488 a where a.grant_id=r.id and a.status in ('unknown','reserved'));
 lage := jsonb_build_object('manad',to_char(now() at time zone 'Europe/Stockholm','YYYY-MM'),
   'boardos',b,'globalt',g,'budgetstopp',stopp,'utgangna_oavstamda',oklara);
 if lage is distinct from (select data from public.agent_events where event_type='budgetvakt_522' order by id desc limit 1) then
   insert into public.agent_events(event_type,data) values ('budgetvakt_522',lage);
 end if;
end $$;
revoke all on function public.zeus_budgetvakt_522(integer,integer,uuid[]) from public, anon, authenticated, service_role;
-- Efter 526. Behåll kampanjvillkoret.
do $guard$
declare fn regprocedure := 'public.dispatch_due_schedules()'::regprocedure;
  src text := pg_get_functiondef(fn);
  fore text := (select md5(prosrc) from pg_proc where oid=fn);
begin
  if fore is distinct from 'b37fd7dbb209dd763c1ceac9f66a62f7' then raise exception 'Okänd schemaläggare 522'; end if;
  src := replace(src,$a$over_budget boolean;$a$,$b$b integer; g integer; stopp uuid[] := '{}';$b$);
  src := replace(src,$a$select blocked into over_budget from public.board_budget_status();$a$,$b$select case when blocked is null or blocked is distinct from (total_sek>=cap_sek) then 100 else public.zeus_budgetniva_522(total_sek,cap_sek) end,
         case when blocked is null or blocked is distinct from (total_sek>=cap_sek) then 100 else public.zeus_budgetniva_522(total_sek,public.zeus_budget_globalt_tak()) end
    into strict b,g from public.board_budget_status();$b$);
  src := replace(src,$a$select * from agent_schedules$a$,$b$select a.*, public.zeus_global_bevakning_522(a) as global_522 from public.agent_schedules a$b$);
  src := replace(src,$a$      and (not budget_gated or not over_budget)
      and (position('[UTSKICK]' in goal) = 0 or zeus_utskick_har_arbete_526())
  loop$a$,$b$      and (position('[UTSKICK]' in goal) = 0 or zeus_utskick_har_arbete_526())
    order by a.id for update of a
  loop
    if s.budget_gated is not false and (g=100 or (b=100 and not s.global_522)) then
      stopp := array_append(stopp,s.id);
      continue;
    end if;$b$);
  src := replace(src,$a$  end loop;$a$,$b$  end loop;
  begin
    perform public.zeus_budgetvakt_522(b,g,stopp);
  exception when others then
    raise warning 'Budgetvakt 522 saknar kvitto (%)',sqlstate;
  end;$b$);
  execute src;
  if (select md5(prosrc) from pg_proc where oid=fn) <>
    '4767eda11969483bbd306ca3012f37d8'
    then raise exception 'Fel efterbild 522'; end if;
end $guard$;
