-- Återställ 411: zeus_granskare_valbar får tillbaka 279:s källa (language sql, md5 a8a99e7e758c2a04bae4f1318b8668c5)
-- och 411:s självtest tas bort. Källan ska vara 411:s eller redan 279:s, annars ändras ingenting. Kan köras igen.
do $ater411$
declare
  v_src text;
begin
  select p.prosrc into v_src from pg_proc p where p.oid = to_regprocedure('public.zeus_granskare_valbar(text,text)');
  if v_src is null then
    raise exception 'återställning 411: zeus_granskare_valbar saknas; ingenting ändrat.';
  end if;
  if position('411:' in v_src) = 0 and md5(v_src) <> 'a8a99e7e758c2a04bae4f1318b8668c5' then
    raise exception 'återställning 411: zeus_granskare_valbar är varken 411:s eller 279:s (md5 %); ingenting ändrat.', md5(v_src);
  end if;
end $ater411$;

create or replace function zeus_granskare_valbar(p_provider text,p_model text)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from jsonb_array_elements(zeus_granskare_kandidater()) candidate
    where candidate->>'leverantor'=p_provider and candidate->>'modell'=p_model)
$$;
revoke all on function zeus_granskare_valbar(text,text) from public,anon,authenticated,service_role;

drop function if exists public.zeus_selftest_granskarval_411();
