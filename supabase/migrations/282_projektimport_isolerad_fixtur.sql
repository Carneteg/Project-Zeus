-- 282: veckopunkt 4, isolerade positiva budget- och platstaksfixturer för 237.
-- Kräver 265. Ingen produktionsbudget, importfunktion, wrapper eller ACL ändras.
-- Driftordning: kräver 265.
-- Supabase-gren -> rollback-torrkörning -> zeus-drift-godkand med giltigt DRIFT_JA.
do $fixtur282$
declare
  target regprocedure := to_regprocedure('public.zeus_fore265_selftest_projektimport_237()');
  wrapper regprocedure := to_regprocedure('public.zeus_selftest_projektimport_237()');
  importer regprocedure := to_regprocedure('public.zeus_projekt_importera(jsonb)');
  definition text;
  body_before text;
  wrapper_before text;
  importer_before text;
  metadata_before jsonb;
  metadata_after jsonb;
  anchor constant text := '-- Mingle: standardbudget och fas Bygge, läs-först enligt repots egna statusfiler.';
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
  slots_anchor constant text := '-- 20. platstaket: Tobias "Höj taket till 8" (2026-11-05). Fyll till taket; det nionde aktiva projektet nekas.';
  slots_addition constant text := $platser282$-- 282: tidigare positiva prov har egna aktiva projekt. De ska inte ta
    -- platser från detta separata gränsprov. Bara provets namngivna, nyskapade
    -- rader pausas; äldre/verkliga projekt lämnas orörda. Allt rullas tillbaka.
    update board_projects set status='pausad'
     where id=any(array[pm,pz,pa,p1,p2,pd]) and status='aktiv'
       and created_at>=transaction_timestamp();

    $platser282$;
begin
  if target is null or wrapper is null or importer is null then
    raise exception '282 kräver befintlig 265-wrapper, dess 237-delegat och importfunktion';
  end if;
  select pg_get_functiondef(target), pg_get_functiondef(wrapper), pg_get_functiondef(importer)
    into definition, wrapper_before, importer_before;
  if (select md5(prosrc) from pg_proc where oid=wrapper)
       is distinct from '9245a29432a132d0f4c86e954aa3488a'
     or md5(wrapper_before) is distinct from '9107706a439f9c1c76cec4118e69cd69' then
    raise exception '282: okänd 265-wrapper; inget skrivs';
  end if;
  select prosrc into body_before from pg_proc where oid=target;
  if md5(replace(replace(body_before,addition,''),slots_addition,'')) is distinct from '05081b5aae45202c43ff95ab0ca5caed'
     or (length(body_before)-length(replace(body_before,addition,'')))/length(addition)>1
     or (length(body_before)-length(replace(body_before,slots_addition,'')))/length(slots_addition)>1 then
    raise exception '282: delegaten avviker från den verifierade före-versionen';
  end if;
  select jsonb_build_array(proowner,proacl,prosecdef,proconfig,prorettype,proargtypes::text)
    into metadata_before from pg_proc where oid=target;
  if strpos(wrapper_before,'zeus_fore265_selftest_projektimport_237')=0
     or (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1
     or strpos(definition,'"budget_sek":2501')=0
     or strpos(definition,'"budget_sek":0')=0
     or strpos(definition,'"budget_sek":200')=0
     or strpos(definition,'pg_locks')=0 then
    raise exception '282: okänd testdefinition; befintliga negativa prov eller unikt ändringsankare saknas';
  end if;
  if strpos(definition,'-- 282: ge endast det positiva provet')=0 then
    execute replace(definition,anchor,addition || anchor);
  elsif strpos(definition,addition || anchor)=0 then
    raise exception '282: avvikande tidigare fixturrättning; inget skrivs';
  end if;
  select pg_get_functiondef(target) into definition;
  if (length(definition)-length(replace(definition,slots_anchor,'')))/length(slots_anchor)<>1 then
    raise exception '282: platstaksprovets unika ankare saknas';
  end if;
  if strpos(definition,'-- 282: tidigare positiva prov')=0 then
    execute replace(definition,slots_anchor,slots_addition || slots_anchor);
  elsif strpos(definition,slots_addition || slots_anchor)=0 then
    raise exception '282: avvikande tidigare platstaksfixtur; inget skrivs';
  end if;
  select jsonb_build_array(proowner,proacl,prosecdef,proconfig,prorettype,proargtypes::text)
    into metadata_after from pg_proc where oid=target;
  if metadata_after is distinct from metadata_before
     or pg_get_functiondef(wrapper) is distinct from wrapper_before
     or pg_get_functiondef(importer) is distinct from importer_before then
    raise exception '282: wrapper, importgrind eller funktionsmetadata ändrades';
  end if;
end $fixtur282$;

-- Samma 265-wrapper, oförändrad kropp och metadata. Dess befintliga 22 fall är
-- migrationens N/N-prov även i zeus-drift-godkand; inga nya privilegier behövs.
-- Kontrollera den kända wrappern före omdeklarationen, så att en senare version
-- aldrig skrivs tillbaka av denna fixturrättning.
do $wrapper282$
begin
  if (select md5(prosrc) from pg_proc
       where oid='public.zeus_selftest_projektimport_237()'::regprocedure)
       is distinct from '9245a29432a132d0f4c86e954aa3488a' then
    raise exception '282: okänd 265-wrapper; inget äldre wrapperscope skrivs tillbaka';
  end if;
end $wrapper282$;

create or replace function zeus_selftest_projektimport_237()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.fore265_prov', '1', true);
  return query select * from zeus_fore265_selftest_projektimport_237();
  perform set_config('zeus.fore265_prov', '', true);
end $$;
