-- 520: Ett sent avslut ändrar inte kvittots status. Därför väcks inte 388 igen.
-- Kräver 517. Läs från databasen vid varje varv, också efter omstart.
-- Ingen kö i minnet, inga nya kvitton och inget nytt bygge. Avslutet görs bara av 517.
-- Återställning: supabase/rollback/520_aterkontroll.sql. Prov: tests/db/aterkontroll_520.sql.
do $fore520$
begin
  if to_regprocedure('public.zeus_projektbygge_slutrelease_517(uuid)') is null
     or to_regprocedure('public.zeus_projektslut_kvitton_390(uuid,uuid)') is null then
    raise exception '520 kräver slutrelease 517';
  end if;
end $fore520$;

create function public.zeus_aterkontroll_520() returns integer
language plpgsql security definer set search_path = public, pg_temp as $svep$
declare
  p uuid;
  plan uuid;
  kv jsonb;
  sista uuid;
  befintlig_sha text;
  antal integer := 0;
begin
  if (public.zeus_installning('nodstopp') #>> '{}') is distinct from 'false' then
    return 0;
  end if;
  for p in
    select b.project_id from public.zeus_projektbyggen b
    join public.board_projects bp on bp.id = b.project_id
    where b.status = 'bygger' and bp.status = 'aktiv' and bp.phase not in ('Pausat','Avvecklat')
    order by b.project_id
  loop
    begin
      -- FOR UPDATE hindrar också att nya planer eller återställningar refererar till
      -- projektet mellan kontroll och avslut. FOR SHARE räcker inte för främmande nycklar.
      -- Lås projektet och bygget innan planen läses. Lämna upptagna rader till nästa varv.
      perform 1 from public.board_projects bp where bp.id = p and bp.status = 'aktiv'
        and bp.phase not in ('Pausat','Avvecklat') for update skip locked;
      continue when not found or public.zeus_projekt_pausar(p) is not false;
      select b.senaste_commit into befintlig_sha from public.zeus_projektbyggen b where b.project_id = p and b.status = 'bygger'
        and b.klar_at is null for update skip locked;
      continue when not found;

      -- Välj aldrig en äldre plan för att den senaste är låst eller inte avslutad.
      select x.id into plan from public.zeus_byggplaner x
       where x.project_id = p and x.status = 'klar' and x.beslutad_at is not null
         and not exists (select 1 from public.zeus_byggplaner y
           where y.project_id = p and y.version > x.version)
       for update skip locked;
      continue when not found;
      continue when exists (select 1 from public.zeus_byggorder o
        where o.plan_id = plan and public.zeus_kanvas_blockerar(o.id));
      kv := public.zeus_projektslut_kvitton_390(p, plan);
      continue when kv ->> 'slutlig_mergad_sha' is null
        or (befintlig_sha is not null and befintlig_sha <> (kv ->> 'slutlig_mergad_sha'))
        or kv -> 'saknas' is distinct from '[]'::jsonb
        or not exists (select 1 from jsonb_array_elements(kv -> 'klara') d where d ? 'ersatt_av');

      -- Ta ordern från samma bevis, inte senaste klockslag eller ett äldre försök.
      select o.id into strict sista
        from jsonb_array_elements(kv -> 'klara') d
        join public.zeus_byggorder o on o.id = (d ->> 'order_id')::uuid
        join public.zeus_projekt_leveranskvitton k on k.order_id = o.id and k.project_id = p
       where o.plan_id = plan and o.project_id = p and o.status = 'godkand'
         and k.status = 'klar' and k.mergad_sha = kv ->> 'slutlig_mergad_sha';
      -- Ett senare försök eller återställningsbeslut får inte skrivas över av historiska bevis.
      continue when exists (select 1 from jsonb_array_elements(kv -> 'klara') d
        join public.zeus_byggorder o on o.id = (d ->> 'order_id')::uuid
        join public.zeus_byggorder y on y.plan_id = plan and y.del_nr = o.del_nr and y.forsok > o.forsok)
        or exists (select 1 from public.zeus_kod_aterstallningar a
          join public.zeus_projekt_leveranskvitton k on k.order_id = sista
          where a.project_id = p and a.skapad_at >= k.created_at);
      if public.zeus_projektbygge_slutrelease_517(sista) then
        antal := antal + 1;
      end if;
    exception when others then
      -- Rulla tillbaka bara detta projekt. Logga aldrig innehåll eller exceptionstext.
      raise warning '520: projekt %, SQLSTATE %', p, sqlstate;
    end;
  end loop;
  return antal;
end $svep$;
revoke all on function public.zeus_aterkontroll_520() from public, anon, authenticated, service_role;

do $jobb520$
begin
  if to_regclass('cron.job') is not null then
    if to_regprocedure('cron.schedule(text,text,text)') is null or to_regprocedure('cron.unschedule(text)') is null then
      raise exception '520: kan inte registrera och återställa jobbet';
    end if;
    if exists (select 1 from cron.job where jobname = 'zeus-aterkontroll-520') then
      raise exception '520: jobbnamnet upptaget';
    end if;
    perform cron.schedule('zeus-aterkontroll-520', '*/10 * * * *', 'select public.zeus_aterkontroll_520()');
  elsif exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise exception '520: oväntad pg_cron';
  end if;
end $jobb520$;

create function public.zeus_selftest_aterkontroll_520()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov$
begin
  return query select '517 finns', to_regprocedure('public.zeus_projektbygge_slutrelease_517(uuid)') is not null, null::text;
  return query select 'ingen API-roll', not exists (
    select 1 from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r, 'public.zeus_aterkontroll_520()', 'EXECUTE')
       or has_function_privilege(r, 'public.zeus_selftest_aterkontroll_520()', 'EXECUTE')), null::text;
  if to_regclass('cron.job') is not null then
    return query select 'aktivt jobb', count(*) = 1, null::text from cron.job
      where jobname = 'zeus-aterkontroll-520' and active and schedule = '*/10 * * * *'
        and command = 'select public.zeus_aterkontroll_520()' and database = current_database();
  end if;
end $prov$;
revoke all on function public.zeus_selftest_aterkontroll_520() from public, anon, authenticated, service_role;
