-- 170: Rättning av 167 efter Claudes DB-granskning 2026-10-27 (main 58127e2).
--
-- 1. zeus_v5_pilot_bind_bygge binder bara ett bygguppdrag som är pending,
--    aldrig har claimats och ännu inte har någon molnrad eller växelrad. Rader som skrevs före bindningen kunde
--    annars aldrig stämmas av (växel) eller uppdateras (molnbygget), och en
--    enda sådan molnrad stoppade hela zeus_moln_bygge_svep() för alla byggen.
-- 2. Molnguarden prövar run, attempt och bas-SHA när en rad skapas eller när
--    dess identitet ändras. Vanliga stegbyten (parkerad -> utgangen m.fl.) på
--    en redan prövad rad nekas inte längre, så svepet kan aldrig fastna.
-- 3. zeus_v5_pilot_slutfor kan boka utfallet misslyckad med känt runnerbelopp
--    när den bundna körningen saknar molnrad eller bara har terminalt
--    opublicerade rader (misslyckad, utgangen). En publicerad rad nekas.
--    Utfallet klar kräver fortfarande grön publicerad preview.
-- 4. Ny zeus_v5_pilot_avbryt frisläpper en kedja som aldrig dispatchades
--    (rådet sa nej eller ägaren stoppade). Ett bundet bygge måste vara
--    avbrutet utan att någonsin ha claimats och sakna molnrad. Ingen växelrad
--    får vara reserverad, osäker eller sakna betalsteg; annars behålls
--    reservationen.
--
-- Ingen produktion, ingen aktivering. Kräver 167 (oinstallerad i drift).

create or replace function public.zeus_v5_rattning_installationskrav_170()
returns void language plpgsql security definer set search_path = public as $$
begin
  if to_regclass('public.zeus_v5_piloter') is null
     or to_regclass('public.zeus_v5_betalsteg') is null
     or to_regprocedure('public.zeus_v5_pilot_slutfor(text,text,numeric)') is null
     or to_regprocedure('public.zeus_v5_pilot_bind_bygge(text,uuid)') is null
     or to_regprocedure('public.zeus_v5_moln_bygglagen_guard()') is null then
    raise exception '170 kräver migration 167 (v5-budget och idempotens)';
  end if;
end $$;

select public.zeus_v5_rattning_installationskrav_170();

-- En avbruten kedja är ett eget slutläge, skilt från en körd men misslyckad.
alter table public.zeus_v5_piloter drop constraint zeus_v5_piloter_lage_check;
alter table public.zeus_v5_piloter add constraint zeus_v5_piloter_lage_check
  check (lage in ('rad', 'bygge', 'dispatch_reserverad', 'dispatch_bunden',
                  'klar', 'misslyckad', 'okand_kostnad', 'avbruten'));

-- 1. Bindningen kräver ett orört bygguppdrag: pending och aldrig claimat. En
--    claimad task kan redan köras utan att ha skrivit någon rad, så frånvaro
--    av rader bevisar inget där. Radlåset (FOR UPDATE) på agent_tasks
--    serialiserar mot claim och mot nya molnrader och växelrader.
create or replace function public.zeus_v5_pilot_bind_bygge(p_markor text, p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  t public.agent_tasks%rowtype;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren binder v5-bygget';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found then raise exception 'zeus_spärr: v5-piloten saknas'; end if;
  if p.bygg_task_id is not null then
    if p.bygg_task_id is distinct from p_task then
      raise exception 'zeus_spärr: v5-piloten är redan bunden till ett annat bygge';
    end if;
    return jsonb_build_object('pilot_id', p.id, 'task_id', p_task, 'duplicate', true);
  end if;
  if p.reservationslage <> 'aktiv' or p.lage <> 'rad' then
    raise exception 'zeus_spärr: v5-bygget binds bara från en aktiv rådskedja';
  end if;
  select * into t from public.agent_tasks where id = p_task for update;
  if not found or t.source <> 'bygge' or t.rad_id is not null
     or public.zeus_uppdrag_bestallning(t.id) is distinct from p.bestallning_id
     or coalesce(t.budget_sek, 0) <= 0 or t.budget_sek > p.bygg_tak_sek
     or not exists (
       select 1 from public.zeus_bygggodkannanden g
       join public.zeus_bedomningar b on b.id = g.bedomning_id
       where g.id = t.bygg_godkannande_id and g.status = 'giltig'
         and g.sha = b.sha and b.rad_id = p.rad_id and b.utlatande_kod = 'KÖR'
     )
     or (select status from public.zeus_bestallningar where id = p.bestallning_id)
        not in ('bygge', 'levererad') then
    raise exception 'zeus_spärr: bygguppdraget saknar pilotens KÖR-godkännande, orderbindning eller 11-kronorstak';
  end if;
  if t.status <> 'pending' or t.claimed_at is not null or t.claimed_by is not null
     or exists (select 1 from public.zeus_moln_bygglagen m where m.task_id = t.id)
     or exists (select 1 from public.zeus_vaxel_log v where v.task_id = t.id) then
    raise exception 'zeus_spärr: v5-bygget binds bara innan uppdraget har körts, parkerats eller anropat en modell';
  end if;
  perform set_config('zeus.v5_fn', '1', true);
  update public.zeus_v5_piloter set bygg_task_id = p_task, lage = 'bygge' where id = p.id;
  perform set_config('zeus.v5_fn', '', true);
  return jsonb_build_object('pilot_id', p.id, 'task_id', p_task, 'duplicate', false);
end $$;

-- 2. Identiteten prövas vid INSERT och när den ändras. 134:s egen guard
--    håller task, run och bas fasta; stegbyten på en prövad rad går igenom.
create or replace function public.zeus_v5_moln_bygglagen_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare p public.zeus_v5_piloter%rowtype;
begin
  if tg_op = 'UPDATE'
     and (new.task_id, new.github_run_id, new.github_run_attempt, new.bas_sha)
         is not distinct from
         (old.task_id, old.github_run_id, old.github_run_attempt, old.bas_sha) then
    return new;
  end if;
  select * into p from public.zeus_v5_piloter where bygg_task_id = new.task_id;
  if not found then return new; end if;
  if new.github_run_attempt <> 1 or p.github_run_id is null
     or (new.github_run_id, new.github_run_attempt) is distinct from
        (p.github_run_id, p.github_run_attempt)
     or new.bas_sha is distinct from p.github_sha then
    raise exception 'zeus_spärr: v5-bygget kräver sin enda bundna run, bas-SHA och attempt=1';
  end if;
  return new;
end $$;

-- 3. Samma slutavräkning som 167, med ett eget bevis för misslyckad: den
--    bundna körningen får inte ha en pågående eller oklar molnrad. Utan
--    molnrad har körningen inte publicerat något.
create or replace function public.zeus_v5_pilot_slutfor(
  p_markor text, p_utfall text, p_runner_faktisk_sek numeric
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  v_modell_faktisk numeric;
  v_over boolean;
  v_evidence boolean;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den betrodda exekveraren avslutar v5-piloten';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found or p.github_run_attempt is distinct from 1 then
    raise exception 'zeus_spärr: v5-piloten saknar sin bundna förstagångskörning';
  end if;
  if p.reservationslage = 'frislappt' then
    if p_utfall in ('klar', 'misslyckad')
       and p.lage = p_utfall
       and p_runner_faktisk_sek is not null
       and p_runner_faktisk_sek::text not in ('NaN', 'Infinity', '-Infinity')
       and p_runner_faktisk_sek >= 0
       and p.runner_faktisk_sek = round(p_runner_faktisk_sek, 4) then
      return jsonb_build_object('pilot_id', p.id, 'lage', p.lage,
                                'reservation', 'frislappt', 'slutford', true,
                                'duplicate', true);
    end if;
    raise exception 'zeus_spärr: v5-piloten är redan slutavräknad och får inte återöppnas';
  elsif p.reservationslage = 'okand_kostnad' then
    raise exception 'zeus_spärr: v5-piloten har sticky okänd kostnad och får inte frisläppas eller återöppnas';
  end if;
  if p_utfall = 'okand_kostnad' then
    if p_runner_faktisk_sek is not null then
      raise exception 'zeus_spärr: okänd runnerkostnad anges inte som ett belopp';
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter set lage = 'okand_kostnad', reservationslage = 'okand_kostnad'
      where id = p.id;
    perform set_config('zeus.v5_fn', '', true);
  elsif p_utfall in ('klar', 'misslyckad') then
    if p.reservationslage <> 'aktiv' then
      raise exception 'zeus_spärr: v5-piloten har okänd/överskriden kostnad och får inte frisläppas';
    end if;
    if p_runner_faktisk_sek is null or p_runner_faktisk_sek::text in ('NaN', 'Infinity', '-Infinity')
       or p_runner_faktisk_sek < 0 then
      perform set_config('zeus.v5_fn', '1', true);
      update public.zeus_v5_piloter
         set lage = 'okand_kostnad', reservationslage = 'okand_kostnad'
       where id = p.id;
      perform set_config('zeus.v5_fn', '', true);
      return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                                'reservation', 'behallen', 'slutford', false,
                                'orsak', 'runnerkostnad_okand_eller_ogiltig');
    elsif p_runner_faktisk_sek > p.runner_reserv_sek then
      perform set_config('zeus.v5_fn', '1', true);
      update public.zeus_v5_piloter
         set lage = 'okand_kostnad', reservationslage = 'okand_kostnad',
             runner_faktisk_sek = round(p_runner_faktisk_sek, 4),
             runner_avstamd_at = now()
       where id = p.id;
      perform set_config('zeus.v5_fn', '', true);
      return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                                'reservation', 'behallen', 'slutford', false,
                                'orsak', 'runnerkostnad_over_reservation');
    end if;
    if exists (
      select 1 from public.zeus_v5_betalsteg s
      join public.zeus_vaxel_log v on v.id = s.vaxel_log_id
      where s.pilot_id = p.id and v.status in ('reserverad', 'osaker')
    ) or exists (select 1 from public.zeus_v5_betalsteg s
                 where s.pilot_id = p.id and s.status = 'reserverad') then
      raise exception 'zeus_spärr: betalsteg är fortfarande reserverade eller har okänd kostnad';
    end if;
    if not public.zeus_v5_kedja_godkand(p.id) then
      raise exception 'zeus_spärr: slutavräkning kräver pilotens KÖR och giltiga ägargodkännande';
    end if;
    select coalesce(sum(v.kostnad_sek), 0),
           coalesce(bool_or(v.kostnad_sek > s.kostnadstak_sek), false)
      into v_modell_faktisk, v_over
      from public.zeus_v5_betalsteg s
      join public.zeus_vaxel_log v on v.id = s.vaxel_log_id
      where s.pilot_id = p.id and v.status not in ('reserverad', 'osaker');
    if exists (
      select 1 from public.zeus_vaxel_log v
      where (v.task_id = p.bygg_task_id
             or exists (select 1 from public.agent_tasks t
                        where t.id = v.task_id and t.rad_id = p.rad_id))
        and not exists (select 1 from public.zeus_v5_betalsteg s
                        where s.pilot_id = p.id and s.vaxel_log_id = v.id)
    ) then
      raise exception 'zeus_spärr: pilotens faktiska modellkostnad saknar v5-reservation';
    end if;
    if v_over or v_modell_faktisk + p_runner_faktisk_sek > p.max_total_sek then
      perform set_config('zeus.v5_fn', '1', true);
      update public.zeus_v5_piloter
         set lage = 'okand_kostnad', reservationslage = 'okand_kostnad',
             runner_faktisk_sek = round(p_runner_faktisk_sek, 4),
             runner_avstamd_at = now()
       where id = p.id;
      perform set_config('zeus.v5_fn', '', true);
      return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                                'reservation', 'behallen', 'slutford', false,
                                'orsak', 'faktisk_kostnad_over_reservation_eller_39_80');
    end if;
    if p_utfall = 'klar' then
      select exists (
        select 1 from public.zeus_moln_bygglagen m
        where m.task_id = p.bygg_task_id
          and (m.github_run_id, m.github_run_attempt) = (p.github_run_id, 1)
          and m.steg = 'publicerad' and m.test_ok is true
          and public.zeus_moln_bygge_testfel(m.test_resultat, m.commit_sha) is null
          and m.mal_ref ~ '^zeus/b-'
          and m.kvitto ->> 'commit' = m.commit_sha
          and m.kvitto ->> 'ref' = m.mal_ref
      ) into v_evidence;
      if not v_evidence then
        raise exception 'zeus_spärr: slutavräkning kräver terminal molnrad, gröna tester och verifierad preview-branch';
      end if;
    else
      if exists (
        select 1 from public.zeus_moln_bygglagen m
        where m.task_id = p.bygg_task_id
          and m.steg not in ('misslyckad', 'utgangen')
      ) then
        raise exception 'zeus_spärr: misslyckad kräver att den bundna körningen saknar molnrad som pågår, är oklar eller har publicerats';
      end if;
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter set lage = p_utfall, reservationslage = 'frislappt',
      runner_faktisk_sek = round(p_runner_faktisk_sek, 4), runner_avstamd_at = now()
      where id = p.id;
    perform set_config('zeus.v5_fn', '', true);
  else
    raise exception 'zeus_spärr: utfallet är klar, misslyckad eller okand_kostnad';
  end if;
  return jsonb_build_object('pilot_id', p.id, 'lage', p_utfall,
                            'reservation', case when p_utfall = 'okand_kostnad' then 'behallen' else 'frislappt' end,
                            'slutford', p_utfall <> 'okand_kostnad');
end $$;

-- 4. Avbrott före dispatch. Ingen runner har körts, så runnerkostnaden är
--    känd och noll. Modellkostnaden finns redan i växelloggen. Ett betalsteg
--    som reserverades men aldrig förbrukades kan inte längre förbrukas:
--    växelguarden kräver reservationslage = 'aktiv' vid INSERT.
create or replace function public.zeus_v5_pilot_avbryt(p_markor text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  v_modell_faktisk numeric;
  v_over boolean;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara den betrodda exekveraren avbryter v5-piloten';
  end if;
  select * into p from public.zeus_v5_piloter where markor = p_markor for update;
  if not found then raise exception 'zeus_spärr: v5-piloten saknas'; end if;
  if p.reservationslage = 'frislappt' then
    if p.lage = 'avbruten' then
      return jsonb_build_object('pilot_id', p.id, 'lage', p.lage,
                                'reservation', 'frislappt', 'duplicate', true);
    end if;
    raise exception 'zeus_spärr: v5-piloten är redan slutavräknad och får inte återöppnas';
  elsif p.reservationslage = 'okand_kostnad' then
    raise exception 'zeus_spärr: v5-piloten har sticky okänd kostnad och får inte frisläppas';
  end if;
  if p.dispatch_nonce is not null then
    raise exception 'zeus_spärr: en dispatchad v5-kedja avslutas med zeus_v5_pilot_slutfor';
  end if;
  -- Ett bundet bygge kan redan köras utan att ha skrivit någon rad. Avbrott
  -- kräver därför att uppdraget är stoppat innan det någonsin claimades.
  if p.bygg_task_id is not null and not exists (
    select 1 from public.agent_tasks t
    where t.id = p.bygg_task_id and t.status = 'cancelled'
      and t.claimed_at is null and t.claimed_by is null
    for update
  ) or exists (select 1 from public.zeus_moln_bygglagen m where m.task_id = p.bygg_task_id) then
    raise exception 'zeus_spärr: det bundna bygget måste vara avbrutet innan det claimades; annars stäms kostnaden av';
  end if;
  if exists (
    select 1 from public.zeus_vaxel_log v
    where (v.task_id = p.bygg_task_id
           or exists (select 1 from public.agent_tasks t
                      where t.id = v.task_id and t.rad_id = p.rad_id))
      and v.status in ('reserverad', 'osaker')
  ) then
    raise exception 'zeus_spärr: ett modellanrop i kedjan pågår eller har okänd kostnad';
  end if;
  if exists (
    select 1 from public.zeus_vaxel_log v
    where (v.task_id = p.bygg_task_id
           or exists (select 1 from public.agent_tasks t
                      where t.id = v.task_id and t.rad_id = p.rad_id))
      and not exists (select 1 from public.zeus_v5_betalsteg s
                      where s.pilot_id = p.id and s.vaxel_log_id = v.id)
  ) then
    raise exception 'zeus_spärr: pilotens faktiska modellkostnad saknar v5-reservation';
  end if;
  select coalesce(sum(v.kostnad_sek), 0),
         coalesce(bool_or(v.kostnad_sek > s.kostnadstak_sek), false)
    into v_modell_faktisk, v_over
    from public.zeus_v5_betalsteg s
    join public.zeus_vaxel_log v on v.id = s.vaxel_log_id
    where s.pilot_id = p.id;
  perform set_config('zeus.v5_fn', '1', true);
  if v_over or v_modell_faktisk > p.max_total_sek then
    update public.zeus_v5_piloter set lage = 'okand_kostnad', reservationslage = 'okand_kostnad'
     where id = p.id;
    perform set_config('zeus.v5_fn', '', true);
    return jsonb_build_object('pilot_id', p.id, 'lage', 'okand_kostnad',
                              'reservation', 'behallen', 'slutford', false,
                              'orsak', 'faktisk_kostnad_over_reservation_eller_39_80');
  end if;
  update public.zeus_v5_piloter set lage = 'avbruten', reservationslage = 'frislappt',
    runner_faktisk_sek = round(0::numeric, 4), runner_avstamd_at = now()
   where id = p.id;
  perform set_config('zeus.v5_fn', '', true);
  return jsonb_build_object('pilot_id', p.id, 'lage', 'avbruten',
                            'reservation', 'frislappt', 'duplicate', false,
                            'modell_faktisk_sek', v_modell_faktisk);
end $$;

create or replace function public.zeus_selftest_v5_rattning_170()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test := '170: avbrytporten är stängd för webbläsaren och öppen för exekveraren';
  ok := not has_function_privilege('anon', 'public.zeus_v5_pilot_avbryt(text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_v5_pilot_avbryt(text)', 'execute')
    and has_function_privilege('service_role', 'public.zeus_v5_pilot_avbryt(text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_v5_moln_bygglagen_guard()', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_v5_moln_bygglagen_guard()', 'execute')
    and has_function_privilege('authenticated', 'public.zeus_v5_pilot_bind_bygge(text,uuid)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_v5_pilot_bind_bygge(text,uuid)', 'execute')
    and has_function_privilege('service_role', 'public.zeus_v5_pilot_slutfor(text,text,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_v5_pilot_slutfor(text,text,numeric)', 'execute');
  detalj := case when ok then 'ok' else 'en v5-rättighet är fel' end; return next;

  test := '170: avbruten är ett giltigt slutläge';
  ok := exists (select 1 from pg_constraint
                where conrelid = 'public.zeus_v5_piloter'::regclass
                  and conname = 'zeus_v5_piloter_lage_check'
                  and pg_get_constraintdef(oid) like '%avbruten%');
  detalj := case when ok then 'ok' else 'lage-villkoret saknar avbruten' end; return next;
end $$;

revoke all on function public.zeus_v5_rattning_installationskrav_170()
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_v5_moln_bygglagen_guard()
  from public, anon, authenticated, service_role;
revoke all on function public.zeus_v5_pilot_bind_bygge(text, uuid) from public, anon, service_role;
grant execute on function public.zeus_v5_pilot_bind_bygge(text, uuid) to authenticated;
revoke all on function public.zeus_v5_pilot_slutfor(text, text, numeric)
  from public, anon, authenticated;
grant execute on function public.zeus_v5_pilot_slutfor(text, text, numeric) to service_role;
revoke all on function public.zeus_v5_pilot_avbryt(text) from public, anon, authenticated;
grant execute on function public.zeus_v5_pilot_avbryt(text) to service_role;
revoke all on function public.zeus_selftest_v5_rattning_170()
  from public, anon, authenticated, service_role;
