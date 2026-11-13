-- Återställning 304: vyn zeus_pagar_nu, rapporteringen zeus_drift_vantar_rapportera, tabellen zeus_drift_vantar och
-- självtestet tas bort. zeus_agent_pr_rapportera läggs tillbaka ordagrant som 221 installerade den, och spärren på
-- zeus_agent_pr.agent blir 221:s igen. Rader som 304 eller dess funktion gav agenten drift (zeus-drift-godkand/)
-- eller kimi genom grenen kimi/ får först tillbaka 221:s värde 'annat'; inga PR-rader raderas.
-- Listan över väntande installationer raderas med tabellen (den skrivs om av nästa rapport efter en ny körning).
-- Driftordning: kräver 304. Ingen transaktionskontroll här (driftgrinden kör filen).
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.

drop function if exists zeus_selftest_pagar_nu_304();
drop view if exists zeus_pagar_nu;
drop function if exists zeus_drift_vantar_rapportera(jsonb);
drop table if exists zeus_drift_vantar;

update zeus_agent_pr
   set agent = 'annat'
 where agent <> 'annat' and (gren like 'kimi/%' or gren like 'zeus-drift-godkand/%');

do $sparr304$
declare
  c record;
begin
  for c in
    select con.conname
      from pg_constraint con
      join pg_attribute a on a.attrelid = con.conrelid and a.attname = 'agent'
     where con.conrelid = 'public.zeus_agent_pr'::regclass and con.contype = 'c' and con.conkey = array[a.attnum]
  loop
    execute format('alter table public.zeus_agent_pr drop constraint %I', c.conname);
  end loop;
end $sparr304$;
alter table zeus_agent_pr add constraint zeus_agent_pr_agent_check
  check (agent in ('claude_code', 'codex', 'kimi', 'zeus_byggare', 'research', 'annat'));

-- 221:s funktion, ordagrant.
create or replace function zeus_agent_pr_rapportera(p_rader jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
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
    v_agent := case
      when v_gren like 'claude/%' then 'claude_code'
      when v_gren like 'codex/%' then 'codex'
      when v_gren like 'koordinator/%' then 'kimi'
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
