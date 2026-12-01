do $versioner$
declare
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  tjanst constant text := '{"role":"service_role"}';
  plan uuid := (select id from zeus_byggplaner where project_id = b and version = 2);
  tidigare_merge constant text := repeat('a9', 20);
  aktuell_merge constant text := repeat('b8', 20);
  order_1 uuid;
  order_2 uuid;
  senaste_bindning bigint;
  r jsonb;
begin
  perform set_config('request.jwt.claims', tjanst, true);
  perform zeus_arende_uppdatera((select arende_id from zeus_projektledare_arbete_390 where project_id = b),
    'lost', 'Kön fungerar igen sedan provfelet kopplades bort.');
  update zeus_projektledare_arbete_390 set nasta_at = now() - interval '1 second' where project_id = b;
  -- Del 1 slutförde mergekedjan fast del 2 har högre nummer och
  -- fick sitt kvitto för den föregående releasen senare.
  order_2 := pg_temp.pl390_orderkvitto(b, plan, 2, repeat('99', 20), repeat('c7', 20), now() - interval '1 minute');
  order_1 := pg_temp.pl390_orderkvitto(b, plan, 1, repeat('c7', 20), aktuell_merge, now() - interval '3 minutes');
  perform pg_temp.pl390_planrepo(plan);
  perform zeus_byggplan_markera_klar(plan);
  if (select status from zeus_byggplaner where id = plan) is distinct from 'klar' then
    raise exception '390: fixturen saknar en avslutad plan med två giltiga orderkvitton';
  end if;
  -- Samma kravversion, gjort klart efter planens klar_at, men på
  -- en commit vars publicering inte hör till de nya byggdelarna.
  perform pg_temp.pl390_kravbindning(b, tidigare_merge, clock_timestamp());
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' is distinct from 'vantar_slutbevis'
     or not exists (select 1 from zeus_arende where id = (r ->> 'arende_id')::uuid
       and kalla = 'projektslut_verifiering' and project_id = b and status = 'oppen'
       and underlag @> jsonb_build_object('plan_id', plan, 'kravversion', 2, 'orderkvitton',
         jsonb_build_array(jsonb_build_object('order_id', order_1, 'mergad_sha', aktuell_merge),
                           jsonb_build_object('order_id', order_2, 'mergad_sha', repeat('c7', 20))))) then
    raise exception '390: ett sent 143-bevis för fel commit godtogs, eller aktuella kvitton saknas i slutärendet: % kvitton %',
      r, zeus_projektslut_kvitton_390(b, plan);
  end if;
  senaste_bindning := pg_temp.pl390_kravbindning(b, aktuell_merge, clock_timestamp());
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' is distinct from 'klar'
     or not exists (select 1 from zeus_projektbyggen where project_id = b and levererad_kravbindning = senaste_bindning
       and senaste_commit = aktuell_merge and status = 'klar') then
    raise exception '390: båda orderkvittona och rätt 143-bevis gav inte verifierad leverans: %', r;
  end if;
  raise notice '390: sen 143-kvittens för annan SHA nekades; den kontrollerade senaste releasen gav klar';
end $versioner$;
