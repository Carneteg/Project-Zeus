-- Framåtriktad återställning av enbart 282:s privata fixturtillägg.
-- Detta är ett gransknings-/provunderlag, inte en automatiskt körd migration.
-- Produktion kräver samma versions-, ägar- och driftgrindar som införandet.
do $aterstall282$
declare
  target regprocedure := to_regprocedure('public.zeus_fore265_selftest_projektimport_237()');
  definition text;
  body text;
  addition constant text := $positiv282$-- 282: ge endast det positiva provet exakt 500 kr ledigt utrymme.
    -- De föregående 2500/2501- och nollproven samt efterföljande summaprov är kvar.
    -- Detta ligger i självtestets befintliga rollbackblock, aldrig i installationsdata.
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar
       set varde = to_jsonb((
         select coalesce(sum(coalesce(zeus_projekt_bygg_budget(b.id), 0)), 0) + 500
           from board_projects b
          where b.status = 'aktiv'
            and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.id and i.sjalv)
       ))
     where nyckel = 'budget.manadstak_totalt_sek';
    perform set_config('request.jwt.claims', imp, true);

    $positiv282$;
begin
  if target is null then raise exception '282 rollback: ursprunglig delegat saknas'; end if;
  select pg_get_functiondef(target),prosrc into definition,body from pg_proc where oid=target;
  if (length(body)-length(replace(body,addition,'')))/length(addition)<>1
     or md5(replace(body,addition,'')) is distinct from '05081b5aae45202c43ff95ab0ca5caed' then
    raise exception '282 rollback: okänd version, inget skrivs';
  end if;
  execute replace(definition,addition,'');
  if (select md5(prosrc) from pg_proc where oid=target)
       is distinct from '05081b5aae45202c43ff95ab0ca5caed' then
    raise exception '282 rollback: före-versionen återställdes inte exakt';
  end if;
end $aterstall282$;
