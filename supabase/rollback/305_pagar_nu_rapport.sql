-- Återställning 305: zeus_agent_pr_rapportera och zeus_pagar_nu blir exakt som 304 installerade dem,
-- självtestet och tabellen zeus_agent_pr_rapport tas bort. Inga PR-rader ändras.
-- Driftordning: kräver 305. Ingen transaktionskontroll här (driftgrinden kör filen).
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.

drop function if exists zeus_selftest_pagar_nu_305();

create or replace function zeus_agent_pr_rapportera(p_rader jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r jsonb;
  v_nr int; v_gren text; v_agent text; v_tillstand text; v_sha text;
  v_skapad timestamptz; v_uppd timestamptz; v_merg timestamptz; v_commit timestamptz;
  v_ny boolean;
  v_nya int := 0; v_uppdaterade int := 0;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara agentaktiviteten rapporterar';
  end if;
  if p_rader is null or jsonb_typeof(p_rader) <> 'array' then
    raise exception 'zeus_spärr: p_rader ska vara en lista';
  end if;
  if jsonb_array_length(p_rader) > 100 then
    raise exception 'zeus_spärr: högst 100 rader per anrop';
  end if;
  for r in select value from jsonb_array_elements(p_rader) loop
    if jsonb_typeof(r) <> 'object' then
      raise exception 'zeus_spärr: varje rad ska vara ett objekt';
    end if;
    begin
      v_nr := (r ->> 'pr_nummer')::int;
      v_skapad := (r ->> 'skapad_at')::timestamptz;
      v_uppd := (r ->> 'uppdaterad_at')::timestamptz;
      v_merg := (r ->> 'mergad_at')::timestamptz;
      v_commit := (r ->> 'senaste_commit_at')::timestamptz;
    exception when others then
      raise exception 'zeus_spärr: ogiltigt PR-nummer eller datum';
    end;
    if v_nr is null or v_nr <= 0 then
      raise exception 'zeus_spärr: pr_nummer saknas';
    end if;
    if v_skapad is null or v_uppd is null then
      raise exception 'zeus_spärr: skapad_at och uppdaterad_at krävs (PR #%)', v_nr;
    end if;
    v_gren := btrim(coalesce(r ->> 'gren', ''));
    if length(v_gren) not between 1 and 255 then
      raise exception 'zeus_spärr: grenen saknas eller är för lång (PR #%)', v_nr;
    end if;
    v_tillstand := r ->> 'tillstand';
    if v_tillstand is null or v_tillstand not in ('oppen', 'utkast', 'mergad', 'stangd') then
      raise exception 'zeus_spärr: okänt tillstånd (PR #%)', v_nr;
    end if;
    v_sha := nullif(lower(btrim(coalesce(r ->> 'head_sha', ''))), '');
    if v_sha is not null and v_sha !~ '^[0-9a-f]{40}$' then
      raise exception 'zeus_spärr: head_sha ska vara 40 hexadecimala tecken (PR #%)', v_nr;
    end if;
    -- 304: kimi/ = kimi och zeus-drift-godkand/ = drift (driftflödets kvitto-PR:er).
    v_agent := case
      when v_gren like 'claude/%' then 'claude_code'
      when v_gren like 'codex/%' then 'codex'
      when v_gren like 'koordinator/%' then 'kimi'
      when v_gren like 'kimi/%' then 'kimi'
      when v_gren like 'zeus-drift-godkand/%' then 'drift'
      when v_gren like 'zeus/%' then 'zeus_byggare'
      when v_gren like 'research/%' then 'research'
      else 'annat' end;

    v_ny := null;
    insert into zeus_agent_pr as p (pr_nummer, agent, gren, titel, tillstand, head_sha, skapad_at, uppdaterad_at,
                                    mergad_at, senaste_commit_at)
    values (v_nr, v_agent, v_gren, left(coalesce(r ->> 'titel', ''), 200), v_tillstand, v_sha, v_skapad, v_uppd,
            v_merg, v_commit)
    on conflict (pr_nummer) do update
      set agent = excluded.agent, gren = excluded.gren, titel = excluded.titel, tillstand = excluded.tillstand,
          head_sha = excluded.head_sha, skapad_at = excluded.skapad_at, uppdaterad_at = excluded.uppdaterad_at,
          mergad_at = excluded.mergad_at,
          senaste_commit_at = coalesce(excluded.senaste_commit_at, p.senaste_commit_at),
          rapporterad_at = now()
      where p.uppdaterad_at < excluded.uppdaterad_at
    returning (xmax = 0) into v_ny;
    if v_ny then v_nya := v_nya + 1;
    elsif v_ny is not null then v_uppdaterade := v_uppdaterade + 1;
    end if;
  end loop;
  return jsonb_build_object('nya', v_nya, 'uppdaterade', v_uppdaterade);
end $$;
revoke all on function zeus_agent_pr_rapportera(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_agent_pr_rapportera(jsonb) to service_role;

create or replace view zeus_pagar_nu with (security_invoker = true) as
select 'pr'::text as typ,
       p.agent,
       p.pr_nummer as nummer,
       p.titel as rubrik,
       p.uppdaterad_at,
       (select max(k.rapporterad_at) from zeus_agent_pr k) as kalla_at
  from zeus_agent_pr p
 where p.tillstand in ('oppen', 'utkast')
union all
select 'drift'::text,
       null::text,
       d.nummer::int,
       case when d.har_ja then 'Migration ' || d.nummer || ' är godkänd och väntar på installation'
            else 'Migration ' || d.nummer || ' väntar på ditt ja' end,
       d.rapporterad_at,
       (select max(k.rapporterad_at) from zeus_drift_vantar k)
  from zeus_drift_vantar d;

revoke all on zeus_pagar_nu from public, anon;
grant select on zeus_pagar_nu to authenticated, service_role;

drop table if exists zeus_agent_pr_rapport;
