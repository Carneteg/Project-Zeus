-- Beteendeprov: sista felet blir en fråga, inget tredje försök eller modellpris.
-- Bara i isolerad CI-databas. Alla rader rullas tillbaka.
begin;
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.installning_fn','1',true);
update zeus_installningar set varde='2'::jsonb where nyckel='utredning.max_forsok';
do $prov$
declare a uuid; b uuid; b2 uuid; n bigint; u uuid; t uuid; old_claims text; x int; senare uuid; legacy uuid;
begin
  a := zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','selftest',
    'signatur',gen_random_uuid()::text,'rubrik','Självtest: terminal utredning',
    'beskrivning','Syntetiskt underlag utan modelltrafik.'));
  select count(*) into n from agent_tasks;
  insert into zeus_utredning(arende_id,forsok,status,leverantor,modell,tak_sek,avslutad_at)
    values(a,1,'misslyckad','mistral','mistral-small-2603',20,now());
  if zeus_utredning_agarfraga_269(a) is not null then raise exception '269: frågade före sista försöket'; end if;
  insert into zeus_utredning(arende_id,forsok,status,leverantor,modell,tak_sek,avslutad_at)
    values(a,2,'misslyckad','gemini_vertex_eu','gemini-3.5-flash-lite',20,now());
  b := zeus_utredning_agarfraga_269(a);
  b2 := zeus_utredning_agarfraga_269(a);
  if b is null or b is distinct from b2 then raise exception '269: saknad eller dubblerad fråga'; end if;
  if (select count(*) from zeus_agarbeslut where bunt='utredning269:' || a)<>1
    or not exists(select 1 from zeus_agarbeslut where id=b and status='vantar' and beslutsklass='affar'
      and rekommendation like '%Codex%' and risk is not null and jsonb_array_length(alternativ)=2)
    or not exists(select 1 from zeus_beslutsko where id=b) then raise exception '269: ofullständig/osynlig fråga'; end if;
  if (select count(*) from agent_tasks)<>n or (select count(*) from zeus_utredning where arende_id=a)<>2 then
    raise exception '269: nytt betalt försök'; end if;
  -- Slutavräkning måste faktiskt vara kopplad, inte bara en oanvänd helper.
  a := zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','selftest',
    'signatur',gen_random_uuid()::text,'rubrik','Självtest: slutavräkning',
    'beskrivning','Sista försöket kommer via befintliga avsluta.'));
  insert into zeus_utredning(arende_id,forsok,status,leverantor,modell,tak_sek,avslutad_at)
    values(a,1,'misslyckad','mistral','mistral-small-2603',20,now());
  insert into zeus_utredning(arende_id,forsok,status,leverantor,modell,tak_sek)
    values(a,2,'pagar','gemini_vertex_eu','gemini-3.5-flash-lite',20) returning id into u;
  if zeus_utredning_agarfraga_269(a) is not null then raise exception '269: frågade medan försök pågick'; end if;
  perform zeus_utredning_avsluta(u,'misslyckad',null,null,'Syntetiskt slutligt fel.');
  if not exists(select 1 from zeus_beslutsko k join zeus_agarbeslut b on b.id=k.id
                 where b.bunt='utredning269:' || a) then raise exception '269: slutavräkningen frågar inte'; end if;
  -- Stängt ärende ska aldrig återuppstå som fråga.
  update zeus_arende set status='stangd',stangd_at=now() where id=a;
  if zeus_utredning_agarfraga_269(a) is not null then raise exception '269: stängt ärende frågar'; end if;
  -- En blockerande ägaråtgärd måste synas även utan byggorder eller modellförsök.
  a := zeus_arende_oppna(jsonb_build_object('klass','arbete','kalla','selftest',
    'signatur',gen_random_uuid()::text,'rubrik','Självtest: ägaråtgärd',
    'beskrivning','Saknad åtkomst kräver ägaren.','ansvarig','agaren','nasta_atgard','Behöver ägaren (261, nyckel): anslutningen saknas.'));
  b := zeus_utredning_agarfraga_269(a);
  if b is null or not exists(select 1 from zeus_beslutsko where id=b)
    or not exists(select 1 from zeus_agarbeslut where id=b and beslutsklass='agaratgard' and kategori='nyckel') then raise exception '269: ägaråtgärd försvann/felklassades'; end if;
  -- En budgetspärr förblir ett budgetbeslut; frågan ändrar inte taket.
  a := zeus_arende_oppna(jsonb_build_object('klass','arbete','kalla','selftest',
    'signatur',gen_random_uuid()::text,'rubrik','Självtest: budget','ansvarig','agaren'));
  insert into zeus_utredning(arende_id,forsok,status,leverantor,modell,tak_sek,orsak,avslutad_at)
    values(a,1,'klar','mistral','mistral-small-2603',20,'budget',now());
  b := zeus_utredning_agarfraga_269(a);
  if not exists(select 1 from zeus_agarbeslut where id=b and beslutsklass='affar' and kategori='budget_over_mandat') then
    raise exception '269: budgethinder felklassades'; end if;
  -- Femtio gamla, redan svarbara ärenden får inte svälta ett senare terminalt ärende.
  for x in 1..51 loop
    a := zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','selftest',
      'signatur',gen_random_uuid()::text,'rubrik','Självtest: gammalt ärende ' || x));
    insert into zeus_utredning(arende_id,forsok,status,leverantor,modell,tak_sek,avslutad_at)
      values(a,1,'misslyckad','mistral','mistral-small-2603',20,now()),
            (a,2,'misslyckad','gemini_vertex_eu','gemini-3.5-flash-lite',20,now());
    if x<=50 then
      legacy := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ','ovrigt','fragat_av','zeus','kategori','riktning',
        'rubrik','Självtest: befintlig riktning ' || x,'forklaring','Ett befintligt ägarbeslut för provet.',
        'rekommendation','Manuell rättning.','risk','Arbetet står still.','alternativ',jsonb_build_array('Rätta','Stå kvar'),
        'vid_ja','Rätta manuellt.','vid_nej','Stå kvar.'));
      perform zeus_utredning_logga('utredning',null,'riktning:' || a,'utredning','riktning',
        'Självtest: äldre verklig fråga.',jsonb_build_object('fraga',legacy));
    else senare:=a; end if;
  end loop;
  perform zeus_utredning_agarfraga_svep_269();
  if not exists(select 1 from zeus_agarbeslut where bunt='utredning269:' || senare) then
    raise exception '269: äldre frågor svälter senare ärenden'; end if;
  if has_function_privilege('anon','zeus_utredning_agarfraga_269(uuid)','execute')
     or has_function_privilege('authenticated','zeus_utredning_agarfraga_269(uuid)','execute')
     or has_function_privilege('service_role','zeus_utredning_agarfraga_269(uuid)','execute') then
    raise exception '269: intern eskalering är publik'; end if;
  raise notice '269: terminal fråga, före gräns, dubblett, kö, struktur, noll nya försök, pågående, slutavräkning, stängt ärende, ägarhinder och ACL gröna';
end $prov$;
rollback;
