do $rollback324$
begin
 if (select md5(prosrc) from pg_proc where oid='public.zeus_v5_vaxel_guard()'::regprocedure)
   not in ('87e2d840ca810d9bced1619ba977db94','b47d017a1b5758826a641d973bf254bd') then
   raise exception '324 rollback: okänd V5-version';
 end if;
 if (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)'))
   is distinct from 'e518ab3eecaab6adecabdebc39fa4fff' then
   raise exception '324 rollback: okänd betaladapter-version';
 end if;
 if exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_selftest_betaladapter_324()')
    and md5(prosrc)<>'b9e6e2e6c79fd9ad9004095c20b7c721') then
   raise exception '324 rollback: okänd självtest-version';
 end if;
end $rollback324$;
-- Historiken och RPC:n står kvar (RPC:n återkallad för service_role, så att nya Växeln stoppar):
-- isolerat-prov: kvar tabell public.zeus_vaxel_forsok_324
-- isolerat-prov: kvar funktion public.zeus_vaxel_reservera_324
revoke all on function public.zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean) from public,anon,authenticated,service_role;
drop function if exists public.zeus_selftest_betaladapter_324();
create or replace function public.zeus_v5_vaxel_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  s public.zeus_v5_betalsteg%rowtype;
  v_modell numeric;
  v_over boolean;
  v_osaker boolean;
begin
  select p0.* into p from public.zeus_v5_piloter p0
  where p0.bygg_task_id = new.task_id
     or exists (select 1 from public.agent_tasks t where t.id = new.task_id and t.rad_id = p0.rad_id)
  limit 1 for update;
  if not found then return new; end if;
  if new.idempotency_key is null then
    raise exception 'zeus_spärr: pilotbundet modellanrop saknar aktiv reservation/idempotens';
  end if;
  select * into s from public.zeus_v5_betalsteg
   where pilot_id = p.id and task_id = new.task_id
     and idempotency_key = new.idempotency_key
   for update;
  if not found or (s.provider, s.model) is distinct from (new.provider, new.model) then
    raise exception 'zeus_spärr: pilotens betalsteg saknas eller gäller annan modell';
  end if;
  if tg_op = 'INSERT' then
    if p.reservationslage <> 'aktiv' or s.status <> 'reserverad'
       or s.kostnadstak_sek < new.kostnad_sek
       or s.pris_kontrollerad_at < now() - interval '6 hours' then
      raise exception 'zeus_spärr: pilotens reservation är stängd, förbrukad, gammal eller för liten';
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_betalsteg
       set status = 'forbrukad', vaxel_log_id = new.id where id = s.id;
    perform set_config('zeus.v5_fn', '', true);
  elsif s.status <> 'forbrukad' or s.vaxel_log_id is distinct from new.id then
    raise exception 'zeus_spärr: settlement saknar exakt förbrukad v5-reservation';
  end if;

  select coalesce(sum(case
           when x.status = 'reserverad' then x.kostnadstak_sek
           when v.status in ('reserverad', 'osaker') then greatest(x.kostnadstak_sek, v.kostnad_sek)
           else v.kostnad_sek end), 0),
         coalesce(bool_or(x.status = 'forbrukad' and v.status not in ('reserverad', 'osaker')
                          and v.kostnad_sek > x.kostnadstak_sek), false),
         coalesce(bool_or(v.status = 'osaker'), false)
    into v_modell, v_over, v_osaker
    from public.zeus_v5_betalsteg x
    left join public.zeus_vaxel_log v on v.id = x.vaxel_log_id
    where x.pilot_id = p.id;
  -- En enda okänd leverantörseffekt stänger hela kedjan även om den bevarade
  -- reservationen fortfarande ryms under 39,80. Inga fler betalsteg eller
  -- dispatch får då passera de aktiva reservationsgrindarna.
  if v_osaker or v_over or v_modell + p.runner_reserv_sek > p.max_total_sek then
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter
       set reservationslage = 'okand_kostnad', lage = 'okand_kostnad'
     where id = p.id and reservationslage <> 'frislappt';
    perform set_config('zeus.v5_fn', '', true);
  end if;
  return new;
end $$;
