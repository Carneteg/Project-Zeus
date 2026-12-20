-- 490. Bevara 475:s lås, ägare, rättigheter och övriga åtgärder.
do $patch$
declare
  f constant regprocedure := 'public.zeus_leveranssvep_475(uuid)'::regprocedure;
  s text;
  fore constant text := $fore$    elsif steg='kort' then
      -- 343 dämpar sandlådans ägarfrågor. Behåll det öppna ärendet
      -- hos mottagaren utan att kvittera, flytta fristen eller räkna leverans.
      if a.project_id = public.zeus_rokprov_projekt() then
        continue;
      end if;$fore$;
  efter constant text := $efter$    elsif steg='kort' then$efter$;
begin
  select prosrc into strict s from pg_proc where oid=f;
  if md5(s) <> '0955ff19728edbbbdfa9e05a67b831f9' or cardinality(string_to_array(s,fore)) <> 2 then
    raise exception '490: oväntad version av leveranssvepet';
  end if;
  execute replace(pg_get_functiondef(f),fore,efter);
  if (select prosrc from pg_proc where oid=f) is distinct from replace(s,fore,efter) then
    raise exception '490: ändringen kunde inte verifieras';
  end if;
end $patch$;
