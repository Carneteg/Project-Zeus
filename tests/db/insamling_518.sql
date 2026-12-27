-- Efter 516 och 518 i kastbar provdatabas. Samma planfixtur som 516.
\set ON_ERROR_STOP on
begin;
-- Samma databasläge inför varje anrop, även dygnsspärren. Inga produktionsfunktioner ersätts.
create function pg_temp.prova516(pid uuid, vantat text, koder jsonb) returns void language plpgsql as $$
declare
  uppdrag uuid;
  mal text;
  kvitto jsonb;
begin
  uppdrag := public.zeus_nasta_plan_lagg(pid,'planera');
  if uppdrag is null then raise exception '516: inget uppdrag (%)', zeus_nasta_plan_hinder(pid); end if;
  select t.goal, e.data->'planeringsrad_516' into strict mal, kvitto
    from agent_tasks t join agent_events e on e.task_id=t.id
   where t.id=uppdrag and e.event_type='byggplan_planering' and e.data->>'project_id'=pid::text;
  if mal is distinct from vantat or kvitto is distinct from koder or length(mal)>8000 then
    raise exception '516: fel mål eller läskvitto (väntat %, fick %, längd %/%)', koder, kvitto, length(vantat), length(mal);
  end if;
  raise exception using errcode='ZX516';
exception when sqlstate 'ZX516' then null;
end $$;
do $prov$
declare
  p uuid;
  pl uuid;
  o uuid;
  tk uuid;
  t uuid;
  k uuid;
  a uuid;
  b uuid;
  ao uuid;
  atask uuid;
  bo uuid;
  btask uuid;
  f1 bigint;
  f2 bigint;
  f3 bigint;
  markor text;
  ide uuid;
  grund text;
  rad text;
  c uuid;
begin
  if current_database() !~ '^zeus_selftest_' then raise exception '510 kräver testdatabas'; end if;
  if exists (select from public.zeus_lardom_belagg_510) then raise exception '510: inte tom provbank'; end if;
  update zeus_installningar set varde=to_jsonb(nyckel='bygge.planera_auto')
    where nyckel in ('bygge.planera_auto','nodstopp','flodesprov.aktiv','produktforslag.aktiv');
  perform set_config('zeus.byggorder_fn','1',true);
  foreach markor in array array['privat-510-alfa-https://example.invalid','privat-510-beta-kundnamn','privat-516-gamma'] loop
    insert into board_projects (name, thesis, status, phase)
      values ('Prov 510 ' || gen_random_uuid(), markor, 'aktiv', 'Validering') returning id into p;
    -- Samma startunderlag som i 456:s tvåprojektsprov, även om 481 är installerad.
    if to_regclass('public.zeus_kartbeslut_481') is not null then
      insert into agent_tasks(goal,status,workspace_id) select 'Prov karta 510','completed',id
        from zeus_workspaces where slug='zeus' returning id into strict t;
      perform set_config('zeus.systemkarta_fn','1',true);
      insert into zeus_systemkartor(project_id,task_id,version,karta) values(p,t,1,
        '{"sammanfattning":"Prov av systemkarta","komponenter":[{"id":"sida","namn":"Startsida","lager":"gransnitt","status":"finns","kalla":"plattform.publicering","utforande":"automatiskt"}]}')
        returning id into k;
      perform set_config('zeus.systemkarta_fn','',true);
      insert into zeus_kartbeslut_481(karta_id) values(k);
      perform set_config('zeus.forstaelse_fn','1',true);
      insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat)
        values(p,1,1,1,'godkand','{}','{}','[]','{}',1);
      perform set_config('zeus.forstaelse_fn','',true);
      update board_projects set goal_target=5,goal_unit='besokare',goal_source='besok' where id=p;
    end if;
    insert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)
      select id,'Prov 516','{}','tobias','godkand',p from zeus_workspaces where slug='zeus' returning id into strict ide;
    insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,mandat,kommentar,kalla)
      values(p,ide,600,0,0,'{}','Prov 516','import');
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at,klar_at)
      values(p,1,'[{"nr":1}]',10,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'klar','Prov av generell lärdom 510.',now()-interval '31 days',now()-interval '30 days')
      returning id into pl;
    insert into zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,utfall)
      values(pl,p,1,'Del 1','Prov av generell lärdom 510.',array['klart'],array['test.txt'],10,'underkand',markor)
      returning id into o;
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status)
      values ('[BYGGORDER ' || o || '] ' || markor,
        (select id from zeus_workspaces where slug='projekt'),'projekt',10,p,'bygg','pending') returning id into tk;
    perform set_config('zeus.projekt_fn','',true);
    update zeus_byggorder set task_id=tk where id=o;
    if a is null then a:=p; ao:=o; atask:=tk; elsif b is null then b:=p; bo:=o; btask:=tk; else c:=p; end if;
  end loop;
  perform set_config('zeus.byggorder_fn','',true);
  grund := zeus_byggplan_planeringsmal(a);
  rad := E'\n\nBekräftade tekniska råd för planen:\n- Verifiera obligatorisk CI på den exakta kodversionen före leverans.';
  perform zeus_forsok_logga(atask,'{"resultat":"godkand","fel":"CI är röd"}');
  perform zeus_forsok_logga(btask,'{"resultat":"fel","fel":"okänd privat-510-beta"}');
  if exists (select from zeus_lardom_belagg_510) then raise exception '518: falskt belägg'; end if;

  -- Ett påtvingat skrivfel får varken rulla tillbaka loggen eller hindra planering.
  begin
    alter table public.zeus_lardom_belagg_510 add constraint prov518 check (false);
    f1 := zeus_forsok_logga(atask,'{"resultat":"fel","fel":"CI är röd"}');
    if not exists (select from zeus_forsok where id=f1 and felsignatur='ci_rod')
       or exists (select from zeus_lardom_belagg_510) then raise exception '518: felisolering'; end if;
    perform pg_temp.prova516(a,grund,null);
    raise exception using errcode='ZX518';
  exception when sqlstate 'ZX518' then null;
  end;

  f1 := zeus_forsok_logga(atask,'{"resultat":"underkand","fel":"CI är röd","sammanfattning":"privat-510-alfa"}');
  if not exists (select from zeus_lardom_belagg_510 where forsok_id=f1 and aktiv and kod='ci_verifiering')
     or zeus_lardom_registrera_510(f1) then raise exception '518: första registrering eller dubblett'; end if;
  perform pg_temp.prova516(a,grund,null);
  f2 := zeus_forsok_logga(btask,'{"resultat":"fel","fel":"CI är röd","sammanfattning":"privat-510-beta"}');
  if (select count(*) from zeus_lardom_belagg_510) <> 2
     or exists (select from zeus_lardom_belagg_510 x where to_jsonb(x) <>
        jsonb_build_object('forsok_id',x.forsok_id,'kod','ci_verifiering','aktiv',true)) then
    raise exception '518: bankens innehåll';
  end if;
  perform pg_temp.prova516(a,grund || rad,'["ci_verifiering"]');
  perform pg_temp.prova516(c,zeus_byggplan_planeringsmal(c),null);

  update zeus_forsok set felsignatur='system_ci' where id=f2;
  perform pg_temp.prova516(a,grund,null);
  update zeus_forsok set felsignatur='ci_rod' where id=f2;
  if zeus_lardom_registrera_510(f2) then raise exception '518: omklassad källa'; end if;
  perform pg_temp.prova516(a,grund,null);
  f3 := zeus_forsok_logga(btask,'{"resultat":"fel","fel":"CI är röd"}');
  perform pg_temp.prova516(a,grund || rad,'["ci_verifiering"]');
  update zeus_forsok set testfall=true where id=f3;
  update zeus_forsok set testfall=false where id=f3;
  perform zeus_lardom_aterkalla_510(f1);
  update zeus_forsok set resultat=resultat where id=f1;
  if zeus_lardom_registrera_510(f1) or exists (select from zeus_lardom_belagg_510 where aktiv)
     or (select count(*) from zeus_lardom_belagg_510) <> 3 then
    raise exception '518: återaktivering eller dubblett';
  end if;
  perform pg_temp.prova516(a,grund,null);

  -- 261:s riktiga BEFORE INSERT-trigger får första ordet.
  begin
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,nasta_atgard,status,project_id)
      values('incident','system_ci','system_ci:' || left(replace(gen_random_uuid()::text,'-',''),12),'Prov 518',
             'CI-fel vid insättning.','Kontrollera CI.','oppen',a) returning id into t;
    insert into zeus_utredning_hall(order_id,arende_id,typ,fran_status,task_id)
      values(ao,t,'system_ci','byggs',atask);
    f1 := zeus_forsok_logga(atask,'{"resultat":"fel","fel":"CI är röd"}');
    if not exists (select from zeus_forsok f join zeus_lardom_belagg_510 x on x.forsok_id=f.id
                    where f.id=f1 and f.felsignatur_fore='ci_rod' and f.felsignatur='system_ci'
                      and x.aktiv and x.kod='ci_infrastruktur') then
      raise exception '518: systemfel redan vid insättning';
    end if;
    raise exception using errcode='ZX518';
  exception when sqlstate 'ZX518' then null;
  end;

  perform zeus_forsok_logga(atask,'{"resultat":"fel","fel":"Bygget stoppades: GitHub svarade inte","sammanfattning":"K1 stoppar publicering. prov"}');
  perform zeus_forsok_logga(atask,'{"resultat":"underkand","fel":"annat","sammanfattning":"privat K1 stoppar publicering. prov"}');
  if exists (select from zeus_lardom_belagg_510 where aktiv) then raise exception '518: för bred matchning'; end if;

  foreach tk in array array[atask,btask] loop
    f1 := zeus_forsok_logga(tk,'{"resultat":"fel","fel":"Ordern går inte att bygga"}');
    f2 := zeus_forsok_logga(tk,'{"resultat":"underkand","fel":"K1 stoppar publicering. målytor","sammanfattning":"K1 stoppar publicering. privat-518"}');
    if not exists (select from zeus_lardom_belagg_510 where forsok_id=f1 and aktiv and kod='orderkrav')
       or not exists (select from zeus_lardom_belagg_510 where forsok_id=f2 and aktiv and kod='publicering_k1') then
      raise exception '518: saknar order- eller K1-belägg';
    end if;
    if tk=atask then perform pg_temp.prova516(a,grund,null); end if;
  end loop;
  rad := E'\n\nBekräftade tekniska råd för planen:\n- Kontrollera före beställning att varje krav kan uppfyllas inom orderns sökvägar och klarar de låsta kravproven.';
  perform pg_temp.prova516(a,grund || rad || E'\n- Ta med avsändare, standardsidor, metadata och målytor i planen från början.',
                           '["orderkrav","publicering_k1"]');
  perform pg_temp.prova516(c,zeus_byggplan_planeringsmal(c),null);
  begin
    update zeus_forsok set sammanfattning='annat' where id=f2;
    update zeus_forsok set sammanfattning='K1 stoppar publicering. igen' where id=f2;
    perform pg_temp.prova516(a,grund || rad,'["orderkrav"]');
    raise exception using errcode='ZX518';
  exception when sqlstate 'ZX518' then null;
  end;

  -- Tvinga två skrivfel i följd utan att behöva en andra psql-session.
  -- Den här extra CI-rösten ska förbli spärrad även efter rollback.
  f3 := zeus_forsok_logga(btask,'{"resultat":"fel","fel":"CI är röd"}');
  alter table public.zeus_lardom_belagg_510 add constraint prov518_aterkalla check (aktiv) not valid;
  update zeus_forsok set testfall=true where id=f3;
  update zeus_forsok set testfall=false where id=f3;
  alter table public.zeus_lardom_belagg_510 drop constraint prov518_aterkalla;
  if not exists (select from zeus_lardom_belagg_510 where forsok_id=f3 and aktiv)
     or not exists (select from zeus_lardom_sparr_518 where forsok_id=f3)
     or exists (select from zeus_lardom_kalla_510(f3))
     or exists (select from zeus_lardom_stod_510() where kod='ci_verifiering') then
    raise exception '518: källan återkom efter misslyckad återkallelse';
  end if;
end $prov$;

-- Kontrollera båda riktningarna med såväl aktiva som återkallade rader.
create temporary table sparat518 on commit drop as
  select b.forsok_id,b.kod,b.aktiv and s.forsok_id is null as aktiv
    from public.zeus_lardom_belagg_510 b left join public.zeus_lardom_sparr_518 s using(forsok_id);
\ir ../../supabase/rollback/518_insamling.sql
do $$
begin
  if exists (select from zeus_lardom_gemensamma_510())
     or exists (select from zeus_lardom_stod_510() where kod in ('orderkrav','publicering_k1'))
     or exists (table sparat518 except table public.zeus_lardom_belagg_510)
     or exists (table public.zeus_lardom_belagg_510 except table sparat518) then
    raise exception '518: rollback ändrade historik eller lämnade råd';
  end if;
end $$;
\ir ../../supabase/migrations/518_insamling.sql
do $$
begin
  if (select count(*) from zeus_lardom_gemensamma_510() where kod in ('orderkrav','publicering_k1')) <> 2
     or exists (table sparat518 except table public.zeus_lardom_belagg_510)
     or exists (table public.zeus_lardom_belagg_510 except table sparat518) then
    raise exception '518: ominstallation med sparade belägg';
  end if;
end $$;
rollback;
