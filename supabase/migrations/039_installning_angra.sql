-- 039: Ångra en ändring av en styrande inställning (spec 0.10).
--
-- Bröts ut ur 038: Supabase-kopplingen (MCP) kör inte den här funktionen
-- utan en bekräftelse som inte når fram, eftersom den innehåller dynamisk
-- delete/update (en ångring av en tillagd rad tar bort raden). Funktionen
-- körs därför för sig, i SQL-editorn eller med Tobias bekräftelse, först på
-- branchen och sedan i drift. Körs efter 038.

-- Ångra en ändring: allt som ändrades i samma transaktion återställs i omvänd
-- ordning. Ångringen går genom samma triggers som en vanlig ändring, så den
-- kan aldrig gå förbi spärrarna. Har ett fält ändrats igen sedan dess stoppas
-- ångringen. Nycklar ångras inte här: det gamla värdet sparas aldrig
-- (inaktivera nyckeln i stället).
create or replace function zeus_installning_angra(p_logg_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  start zeus_installning_logg;
  l zeus_installning_logg;
  cond text;
  cur jsonb;
  f text;
  sets text;
  n int := 0;
  tillatna text[] := array['zeus_workspaces', 'zeus_routing', 'zeus_model_locks', 'zeus_model_prices',
                           'zeus_model_price_schedule', 'zeus_providers', 'zeus_klasser', 'zeus_installningar',
                           'agent_schedules', 'zeus_workspace_moduler'];
begin
  perform zeus_require_owner();
  select * into start from zeus_installning_logg where id = p_logg_id;
  if not found then
    raise exception 'zeus_spärr: okänd ändring';
  end if;
  if exists (select 1 from zeus_installning_logg a join zeus_installning_logg o on a.angrar = o.id
             where o.transaktion = start.transaktion) then
    raise exception 'zeus_spärr: ändringen är redan ångrad';
  end if;
  for l in select * from zeus_installning_logg where transaktion = start.transaktion order by nr desc loop
    if not (l.tabell = any(tillatna)) then
      raise exception 'zeus_spärr: % kan inte ångras här', l.tabell;
    end if;
    select string_agg(format('t.%I::text = %L', k, l.nyckel ->> k), ' and ') into cond
    from jsonb_object_keys(l.nyckel) k;
    execute format('select to_jsonb(t) from %I t where %s', l.tabell, cond) into cur;
    perform set_config('zeus.angra', l.id::text, true);
    if l.handling = 'update' then
      if cur is null then
        raise exception 'zeus_spärr: raden i % finns inte längre; kan inte ångra', l.tabell;
      end if;
      foreach f in array l.andrade_falt loop
        if cur -> f is distinct from l.efter -> f then
          raise exception 'zeus_spärr: %.% har ändrats igen sedan dess; ångra den senare ändringen först', l.tabell, f;
        end if;
      end loop;
      select string_agg(format('%I = r.%I', x, x), ', ') into sets from unnest(l.andrade_falt) x;
      execute format('update %I t set %s from jsonb_populate_record(null::%I, $1) r where %s',
                     l.tabell, sets, l.tabell, cond) using l.fore;
    elsif l.handling = 'insert' then
      if cur is null then
        raise exception 'zeus_spärr: raden i % finns inte längre; kan inte ångra', l.tabell;
      end if;
      if (cur - 'updated_at') is distinct from (l.efter - 'updated_at') then
        raise exception 'zeus_spärr: raden i % har ändrats sedan dess; ångra den senare ändringen först', l.tabell;
      end if;
      execute format('delete from %I t where %s', l.tabell, cond);
    else
      if cur is not null then
        raise exception 'zeus_spärr: raden i % finns redan; kan inte ångra borttagningen', l.tabell;
      end if;
      execute format('insert into %I select * from jsonb_populate_record(null::%I, $1)', l.tabell, l.tabell) using l.fore;
    end if;
    n := n + 1;
  end loop;
  perform set_config('zeus.angra', '', true);
  return jsonb_build_object('angrad', true, 'andringar', n);
end $$;

revoke execute on function zeus_installning_angra(uuid) from public, anon;
grant execute on function zeus_installning_angra(uuid) to authenticated;
