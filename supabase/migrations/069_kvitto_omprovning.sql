-- 069: omprövning av ett rött leveranskvitto (Tobias beslut 2026-10-15).
--
-- Försök 4 av generalrepetitionen fick ett rött kvitto (2 av 212) som berodde
-- på workerns testmiljö (ZEUS_LOOP ärvdes), inte på koden. Samma commit är
-- grön när sviten körs om. Claude får därför, med zeus_drift('kvitto_omprova'),
-- stänga en öppen eskalering för röda tester när en driftkommando-testsvit på
-- exakt samma gren och commit, körd efter kvittot, är grön. Kvittot ändras
-- aldrig; omprövningen sparas i zeus_kvitto_omprovningar, och statusvyn visar
-- omprövningens utfall. Inga pengar, ingen ny kod, inga andra eskaleringar.

create table zeus_kvitto_omprovningar (
  id uuid primary key default gen_random_uuid(),
  kvitto_id uuid not null references zeus_leveranskvitton (id),
  kommando_id uuid not null unique references zeus_driftkommandon (id),
  tester jsonb not null check (jsonb_typeof(tester -> 'ok') = 'boolean'),
  aktor text not null default 'claude',
  created_at timestamptz not null default now()
);
comment on table zeus_kvitto_omprovningar is
  'Omprövningar av röda leveranskvitton (069): en grön testsvit på samma gren och commit. Ändras eller tas aldrig bort.';
alter table zeus_kvitto_omprovningar enable row level security;
create policy zeus_kvitto_omprovningar_agare on zeus_kvitto_omprovningar for select to authenticated using (public.is_admin());
revoke all on zeus_kvitto_omprovningar from anon, authenticated, service_role;
grant select on zeus_kvitto_omprovningar to authenticated;

-- 061:s statusvy; tester_ok visar omprövningen när en sådan finns.
create or replace view zeus_bestallning_status with (security_invoker = true) as
select b.id as bestallning_id, b.titel, b.status, b.ronder_max,
       (select count(*) from zeus_rad r where r.bestallning_id = b.id) as ronder,
       u.id as bedomning_id, u.version as utlatande_version, u.utlatande_kod, u.sakerhet, u.sha,
       g.id as godkannande_id, g.status as godkannande_status, g.budget_sek,
       (select count(*) from agent_tasks t where g.id is not null and t.bygg_godkannande_id = g.id) as bygguppdrag,
       (select coalesce(sum(l.kostnad_sek), 0) from zeus_vaxel_log l
          join agent_tasks t on t.id = l.task_id
          join zeus_rad r on r.bestallning_id = b.id
        where l.status in ('reserverad', 'klar', 'fel')
          and (t.rad_id = r.id or t.bygg_godkannande_id in
                 (select x.id from zeus_bygggodkannanden x join zeus_bedomningar y on y.id = x.bedomning_id
                  where y.rad_id = r.id))) as forbrukat_sek,
       k.branch, k.commit_sha,
       coalesce((select (o.tester ->> 'ok')::boolean from zeus_kvitto_omprovningar o
                 where o.kvitto_id = k.id order by o.created_at desc limit 1),
                (k.tester ->> 'ok')::boolean) as tester_ok,
       k.created_at as kvitto_at,
       (select count(*) from zeus_eskaleringar e where e.bestallning_id = b.id and e.status = 'oppen') as oppna_eskaleringar,
       b.created_at, b.updated_at
from zeus_bestallningar b
left join lateral (select y.* from zeus_bedomningar y join zeus_rad r on r.id = y.rad_id
                   where r.bestallning_id = b.id order by y.created_at desc limit 1) u on true
left join lateral (select x.* from zeus_bygggodkannanden x join zeus_bedomningar y on y.id = x.bedomning_id
                   join zeus_rad r on r.id = y.rad_id
                   where r.bestallning_id = b.id
                   order by (x.status = 'giltig') desc, x.created_at desc limit 1) g on true
left join lateral (select * from zeus_leveranskvitton q where q.bestallning_id = b.id
                   order by q.created_at desc limit 1) k on true;

create or replace function zeus_drift(p_atgard text, p_args jsonb default '{}'::jsonb, p_motivering text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  a jsonb := coalesce(p_args, '{}'::jsonb);
  res jsonb;
  v_id uuid;
  v_task uuid;
  v_kommando text;
  n int;
  e zeus_eskaleringar;
  kv zeus_leveranskvitton;
  dk zeus_driftkommandon;
begin
  if session_user <> 'postgres' then
    raise exception 'zeus_spärr: zeus_drift körs bara från en direkt databassession';
  end if;

  begin
    case p_atgard
      when 'uppdrag_avbryt' then
        v_task := (a ->> 'task_id')::uuid;
        update agent_tasks
           set status = 'cancelled', completed_at = now(),
               error = left('Avbrutet av Claude (drift): '
                            || coalesce(nullif(btrim(a ->> 'orsak'), ''), p_motivering, 'ingen orsak angiven'), 500)
         where id = v_task and status in ('pending', 'claimed', 'running', 'waiting_approval');
        get diagnostics n = row_count;
        if n = 0 then
          raise exception 'zeus_spärr: uppdraget finns inte eller är redan avslutat';
        end if;
        update agent_approvals set status = 'expired', decided_at = now()
         where task_id = v_task and status = 'pending';
        get diagnostics n = row_count;
        res := jsonb_build_object('task_id', v_task, 'status', 'cancelled', 'godkannanden_utgangna', n);

      when 'felko_avfarda' then
        v_task := (a ->> 'task_id')::uuid;
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks
           set status = 'cancelled', i_felko = false,
               felko_orsak = felko_orsak || ' Avfärdad av Claude (drift).'
         where id = v_task and i_felko and status = 'failed';
        get diagnostics n = row_count;
        perform set_config('zeus.uppdrag_fn', '', true);
        if n = 0 then
          raise exception 'zeus_spärr: uppdraget ligger inte i felkön';
        end if;
        insert into agent_events (task_id, event_type, data)
        values (v_task, 'felko_avfarda', jsonb_build_object('aktor', 'claude (drift)'));
        res := jsonb_build_object('task_id', v_task, 'status', 'cancelled');

      when 'bygg_om' then
        -- Bara på ett godkännande Tobias redan har gett, och bara när inget
        -- annat uppdrag på det pågår. Budgeten kontrolleras av den interna
        -- starten mot godkännandets återstående belopp.
        v_id := (a ->> 'godkannande_id')::uuid;
        if exists (select 1 from agent_tasks
                    where bygg_godkannande_id = v_id
                      and status in ('pending', 'claimed', 'running', 'waiting_approval')) then
          raise exception 'zeus_spärr: ett bygge på det godkännandet pågår redan';
        end if;
        res := zeus_bygg_starta_intern(v_id, a ->> 'mal', (a ->> 'budget_sek')::numeric);

      when 'driftkommando' then
        v_kommando := a ->> 'kommando';
        select id into v_id from agent_workers
         where name = coalesce(nullif(btrim(a ->> 'worker'), ''), 'tobias-pc-1');
        if v_id is null then
          raise exception 'zeus_spärr: workern finns inte';
        end if;
        insert into zeus_driftkommandon (worker_id, kommando, argument)
        values (v_id, v_kommando, nullif(btrim(a ->> 'argument'), ''))
        returning jsonb_build_object('kommando_id', id, 'kommando', kommando, 'argument', argument) into res;

      when 'kvitto_omprova' then
        -- Ett rött kvitto som berodde på testmiljön, inte på koden: en ny
        -- grön testsvit på exakt samma gren och commit, körd efter kvittot,
        -- stänger eskaleringen och levererar. Kvittot ändras aldrig;
        -- omprövningen sparas bredvid (Tobias beslut 2026-10-15).
        select * into e from zeus_eskaleringar where id = (a ->> 'eskalering_id')::uuid for update;
        if not found or e.status <> 'oppen' or e.kod <> 'tester_roda' then
          raise exception 'zeus_spärr: omprövning gäller bara en öppen eskalering för röda tester';
        end if;
        select * into kv from zeus_leveranskvitton
         where bestallning_id = e.bestallning_id and task_id is not distinct from e.task_id
         order by created_at desc limit 1;
        if not found then
          raise exception 'zeus_spärr: eskaleringen saknar kvitto';
        end if;
        select * into dk from zeus_driftkommandon where id = (a ->> 'kommando_id')::uuid;
        if not found or dk.kommando <> 'testsvit' or dk.status <> 'klar'
           or dk.argument is distinct from kv.branch
           or dk.resultat ->> 'commit' is distinct from kv.commit_sha
           or jsonb_typeof(dk.resultat -> 'ok') is distinct from 'boolean'
           or not (dk.resultat ->> 'ok')::boolean
           or dk.klar_at < kv.created_at then
          raise exception 'zeus_spärr: omprövningen kräver en grön testsvit på exakt samma gren och commit, körd efter kvittot';
        end if;
        if exists (select 1 from zeus_eskaleringar
                    where bestallning_id = e.bestallning_id and status = 'oppen' and id <> e.id) then
          raise exception 'zeus_spärr: beställningen har fler öppna frågor till ägaren';
        end if;
        perform set_config('zeus.bestallning_fn', '1', true);
        update zeus_eskaleringar
           set status = 'besvarad', svar = 'fortsatt', besvarad_at = now(),
               kommentar = left('Omprövad av Claude (drift): testsviten är grön på ' || kv.branch
                                || ' (' || left(kv.commit_sha, 12) || '), driftkommando ' || dk.id, 2000)
         where id = e.id;
        insert into zeus_kvitto_omprovningar (kvitto_id, kommando_id, tester)
        values (kv.id, dk.id, dk.resultat - 'utdrag')
        returning id into v_id;
        perform set_config('zeus.bestallning_fn', '', true);
        perform zeus_bestallning_overga(e.bestallning_id, 'bygge', 'omprövning: grön testsvit på samma commit', true);
        perform zeus_bestallning_overga(e.bestallning_id, 'levererad',
                  'kvitto: ' || left(kv.commit_sha, 12) || ', tester gröna vid omprövning', true);
        res := jsonb_build_object('omprovning_id', v_id, 'kvitto_id', kv.id, 'bestallning_id', e.bestallning_id,
                                  'status', 'levererad');

      else
        raise exception 'zeus_spärr: okänd åtgärd %', coalesce(p_atgard, '(tom)');
    end case;

    insert into zeus_drift_logg (atgard, args, motivering, ok, resultat)
    values (coalesce(p_atgard, ''), a, p_motivering, true, res);
    return jsonb_build_object('ok', true, 'resultat', res);
  exception when others then
    insert into zeus_drift_logg (atgard, args, motivering, ok, fel)
    values (coalesce(p_atgard, ''), a, p_motivering, false, left(sqlerrm, 1000));
    return jsonb_build_object('ok', false, 'fel', sqlerrm);
  end;
end $$;

revoke execute on function zeus_drift(text, jsonb, text) from public, anon, authenticated, service_role;
