do $lage358$
declare
  fn regprocedure := 'public.zeus_projektens_lage()'::regprocedure;
  body text;
  definition text;
  old_check constant text := $old$    if exists (select 1 from zeus_projekt_forstaelse f where f.project_id = bp.id)
       and not exists (select 1 from zeus_malprofil s where s.project_id = bp.id and s.status = 'gallande') then$old$;
  new_check constant text := '    if not zeus_projekt_baslinje_godkand(bp.id) then';
begin
  select prosrc, pg_get_functiondef(oid) into strict body, definition from pg_proc where oid = fn;
  if position(old_check in body) > 0 and position(new_check in body) = 0 then return; end if;
  if position(old_check in body) > 0
     or length(body) - length(replace(body, new_check, '')) <> length(new_check) then
    raise exception '358: oväntad baslinjegren vid återställning';
  end if;
  execute replace(definition, body, replace(body, new_check, old_check));
end $lage358$;

drop function if exists public.zeus_selftest_rokprov_lagevy_358();
