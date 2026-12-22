-- Återställning av 500: zeus_byggorder_sokvag_ok får 185:s källa och zeus_produktforslag_planram_433 433:s källa
-- ordagrant; självtestet och hjälpfunktionen tas bort. Inga rader berörs. En andra körning ändrar ingenting.

create or replace function public.zeus_byggorder_sokvag_ok(p text)
returns boolean language sql immutable set search_path = public as $sokvag185$
  select p is not null and length(p) between 1 and 200
     and p ~ '^[A-Za-z0-9_][A-Za-z0-9_./*-]*$'
     and p !~ '(^|/)\.\.(/|$)' and p !~ '//'
$sokvag185$;

create or replace function public.zeus_produktforslag_planram_433(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $ram433$
declare
  f zeus_produktforslag;
  v_anvant numeric;
begin
  select * into f from zeus_produktforslag where project_id = p_projekt and status = 'godkand';
  if f.id is null then
    return null;
  end if;
  select coalesce(sum(pl.total_sek), 0) into v_anvant from zeus_byggplaner pl
   where pl.project_id = p_projekt and pl.beslutad_at >= f.besvarad_at
     and (pl.status in ('godkand', 'klar', 'sparrad')
          or (pl.status = 'ersatt' and exists (select 1 from zeus_agarbeslut y where y.byggplan_id = pl.id and y.svar = 'ja')));
  return jsonb_build_object('forslag_id', f.id, 'version', f.version, 'kostnad_sek', f.kostnad_sek, 'anvant_sek', v_anvant,
                            'kvar_sek', case when f.kostnad_sek is null then null else greatest(f.kostnad_sek - v_anvant, 0) end,
                            'besvarad_at', f.besvarad_at);
end $ram433$;
revoke all on function public.zeus_byggorder_sokvag_ok(text) from public, anon, authenticated;
revoke all on function public.zeus_produktforslag_planram_433(uuid) from public, anon, authenticated, service_role;
drop function if exists public.zeus_selftest_planregler_500();
drop function if exists public.zeus_planram_byggt_500(jsonb, int[]);
