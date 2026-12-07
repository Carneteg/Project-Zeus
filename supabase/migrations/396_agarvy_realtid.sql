-- 396. En privat signal gör att den redan inloggade ägaren läser om aktuella källor.
-- Underlag och beslut lämnar aldrig sina befintliga RLS-skyddade läsvägar.
begin;

-- Installera bara på en värd som faktiskt tillhandahåller privat Supabase Broadcast.
do $$
begin
  if to_regprocedure('realtime.send(jsonb,text,text,boolean)') is null
     or to_regprocedure('realtime.topic()') is null
     or not coalesce((select relrowsecurity from pg_catalog.pg_class
                       where oid = to_regclass('realtime.messages')), false) then
    raise exception '396 kräver Supabase Realtime med RLS och privat Broadcast';
  end if;
end $$;

drop policy if exists zeus_agarvy_las_396 on realtime.messages;
create policy zeus_agarvy_las_396 on realtime.messages for select to authenticated
using (topic = 'zeus-agarvy' and extension = 'broadcast'
       and (select realtime.topic()) = 'zeus-agarvy' and (select public.is_admin()));

create or replace function public.zeus_agarvy_signal_396() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if current_setting('zeus.agarvy_signal_396', true) is distinct from 'skickad' then
    perform realtime.send('{}'::jsonb, 'underlag_andrat', 'zeus-agarvy', true);
    perform set_config('zeus.agarvy_signal_396', 'skickad', true);
  end if;
  return null;
exception when others then
  -- En trasig meddelandetjänst får inte ändra resultatet av verksamhetens skrivning.
  raise warning '396: uppdateringssignalen uteblev (SQLSTATE %)', SQLSTATE;
  return null;
end $$;
revoke all on function public.zeus_agarvy_signal_396() from public, anon, authenticated, service_role;

do $$
declare
  kalla text;
begin
  foreach kalla in array array[
    'board_projects',
    'board_revenue',
    'board_requests',
    'agent_approvals',
    'zeus_agarbeslut',
    'zeus_arende',
    'zeus_budgetbegaran',
    'zeus_eskaleringar',
    'zeus_bestallningar',
    'zeus_ideer',
    'zeus_leveranssteg',
    'zeus_bygggodkannanden',
    'zeus_byggorder',
    'zeus_byggplaner',
    'zeus_projektbyggen',
    'zeus_rollhandelse',
    'zeus_projektledare_beslut',
    'zeus_projektledare_arbete_390',
    'zeus_projekt_leveranskvitton'
  ] loop
    execute format('drop trigger if exists zeus_agarvy_396 on public.%I', kalla);
    execute format('create trigger zeus_agarvy_396 after insert or update or delete on public.%I
                    for each row execute function public.zeus_agarvy_signal_396()', kalla);
  end loop;
end $$;
commit;
