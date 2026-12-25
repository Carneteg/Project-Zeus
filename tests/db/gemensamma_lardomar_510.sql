-- Syntetiska projekt och källmarkörer. Kör på kastbar PG16 efter 456, 466 och 510.
\set ON_ERROR_STOP on
begin;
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
  okand bigint;
  test_id bigint;
  felprojekt bigint;
  annan bigint;
  annat_b bigint;
  markor text;
  got jsonb;
begin
  if current_database() !~ '^zeus_selftest_' then raise exception '510 kräver testdatabas'; end if;
  if exists (select from public.zeus_lardom_belagg_510) then raise exception '510: inte tom provbank'; end if;
  perform set_config('zeus.byggorder_fn','1',true);
  foreach markor in array array['privat-510-alfa-https://example.invalid','privat-510-beta-kundnamn'] loop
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
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
      values(p,1,'[{"nr":1}]',10,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'godkand','Prov av generell lärdom 510.',now())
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
    if a is null then a:=p; ao:=o; atask:=tk; else b:=p; bo:=o; btask:=tk; end if;
  end loop;
  perform set_config('zeus.byggorder_fn','',true);

  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(a,ao,atask,'bygg','bygg','underkand','ci_rod','privat-510-alfa hemlig sökväg',false) returning id into f1;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(a,ao,atask,'bygg','bygg','underkand','ci_rod','privat-510-alfa igen',false) returning id into f2;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ci_rod','privat-510-beta hemlig URL',false) returning id into f3;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ci_rod privat-510-beta','privat-510-beta',false) returning id into okand;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ci_rod',true) returning id into test_id;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(b,ao,atask,'bygg','bygg','fel','ci_rod',false) returning id into felprojekt;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(a,ao,atask,'bygg','bygg','fel','avklippt',false) returning id into annan;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ingen_klar',false) returning id into annat_b;

  if public.zeus_lardom_registrera_510(null) is not false
     or public.zeus_lardom_registrera_510(-1) is not false
     or public.zeus_lardom_registrera_510(okand) is not false
     or public.zeus_lardom_registrera_510(test_id) is not false
     or public.zeus_lardom_registrera_510(felprojekt) is not false then
    raise exception '510: ogiltig eller privat källa blev gemensam';
  end if;
  if exists (select from public.zeus_lardom_belagg_510) then raise exception '510: nekad källa sparades'; end if;
  if public.zeus_lardom_registrera_510(f1) is not true then raise exception '510: första belägget saknas'; end if;
  if public.zeus_lardom_registrera_510(f1) is not false then raise exception '510: dubbelt belägg'; end if;
  if public.zeus_lardom_registrera_510(f2) is not true then raise exception '510: andra försöket saknas'; end if;
  if not exists (select from public.zeus_lardom_stod_510() where kod='ci_verifiering' and projekt_antal=1 and order_antal=1)
     or exists (select from public.zeus_lardom_gemensamma_510()) then
    raise exception '510: samma order/projekt räknas upp eller delas';
  end if;
  -- 343:s verkliga röktest skapar riktiga försöksrader med testfall=false.
  -- Både funktionen (intern testpekare) och den historiska nattloggen spärrar det.
  perform set_config('zeus.rokprov_prov_projekt',b::text,true);
  if public.zeus_rokprov_projekt() is distinct from b
     or public.zeus_lardom_registrera_510(f3) is not false
     or exists (select from public.zeus_lardom_gemensamma_510()) then
    raise exception '510: röktestprojektet fick lyfta stödet över gränsen';
  end if;
  perform set_config('zeus.rokprov_prov_projekt','',true);
  begin
    insert into public.zeus_rokprov(natt,project_id,plan_id,order_id,steg)
      values(current_date,b,pl,bo,'order');
    if public.zeus_lardom_registrera_510(f3) is not false
       or exists (select from public.zeus_lardom_gemensamma_510()) then
      raise exception '510: historiskt röktestprojekt delades';
    end if;
    raise exception 'syntetisk röktestrad återställs' using errcode='ZX510';
  exception when sqlstate 'ZX510' then null;
  end;
  -- Ägarens klassning omfattar också andra testprojekt än röktestsandlådan.
  begin
    update board_projects set projektklass='test' where id=b;
    if public.zeus_lardom_registrera_510(f3) is not false
       or exists (select from public.zeus_lardom_gemensamma_510()) then
      raise exception '510: testklassat projekt delades';
    end if;
    raise exception 'syntetisk testklass återställs' using errcode='ZX510';
  exception when sqlstate 'ZX510' then null;
  end;
  begin
    update agent_tasks set status='done_test' where id=btask;
    if public.zeus_lardom_registrera_510(f3) is not false
       or exists (select from public.zeus_lardom_gemensamma_510()) then
      raise exception '510: done_test delades';
    end if;
    raise exception 'syntetisk teststatus återställs' using errcode='ZX510';
  exception when sqlstate 'ZX510' then null;
  end;
  if public.zeus_lardom_registrera_510(f3) is not true then raise exception '510: oberoende projekt saknas'; end if;
  select jsonb_agg(to_jsonb(g)) into got from public.zeus_lardom_gemensamma_510() g;
  if got is distinct from jsonb_build_array(jsonb_build_object('kod','ci_verifiering','lardom',
      'Verifiera obligatorisk CI på den exakta kodversionen före leverans.')) then
    raise exception '510: projektspecifik källa eller felaktig delningsprojektion';
  end if;
  if not exists (select from public.zeus_lardom_stod_510() where kod='ci_verifiering' and projekt_antal=2 and order_antal=2) then
    raise exception '510: fel antal oberoende belägg';
  end if;

  -- Omklassning vid läsning: redan sparade belägg får inte bära gammalt stöd.
  begin
    update board_projects set projektklass='test' where id=b;
    if exists (select from public.zeus_lardom_gemensamma_510()) then
      raise exception '510: omklassat projekt delades';
    end if;
    raise exception 'syntetisk testklass återställs' using errcode='ZX510';
  exception when sqlstate 'ZX510' then null;
  end;
  begin
    update agent_tasks set status='done_test' where id=btask;
    if exists (select from public.zeus_lardom_gemensamma_510()) then
      raise exception '510: omklassat testuppdrag delades';
    end if;
    raise exception 'syntetisk teststatus återställs' using errcode='ZX510';
  exception when sqlstate 'ZX510' then null;
  end;

  -- Två olika fel generaliseras till samma råd. Det rådet visas först när
  -- båda projekten bidragit; exakt samma statiska text utan markör eller ID.
  if public.zeus_lardom_registrera_510(annan) is not true then raise exception '510: första slutkvitto'; end if;
  if exists (select from public.zeus_lardom_gemensamma_510() where kod='slutkvitto') then raise exception '510: enskilt belägg delades'; end if;
  if public.zeus_lardom_registrera_510(annat_b) is not true then raise exception '510: andra slutkvitto'; end if;
  if (select count(*) from public.zeus_lardom_gemensamma_510())<>2 then raise exception '510: generalisering eller aggregering'; end if;

  -- Ändras en källa till icke delningsbar kan dess gamla kod inte läcka.
  update zeus_forsok set testfall=true where id=annat_b;
  if exists (select from public.zeus_lardom_gemensamma_510() where kod='slutkvitto') then
    raise exception '510: förändrad källa verifierades inte om';
  end if;
  if public.zeus_lardom_aterkalla_510(f3) is not true then raise exception '510: återkallelse saknas'; end if;
  if public.zeus_lardom_aterkalla_510(f3) is not false
     or public.zeus_lardom_registrera_510(f3) is not false then raise exception '510: återkallat belägg återkom'; end if;
  if exists (select from public.zeus_lardom_gemensamma_510()) then raise exception '510: återkallat stöd delades'; end if;
  if coalesce(public.zeus_bygg_lardomar(a,5),'') not like '%privat-510-alfa%'
     or public.zeus_bygg_lardomar(a,5) like '%privat-510-beta%'
     or coalesce(public.zeus_bygg_lardomar(b,5),'') not like '%privat-510-beta%'
     or public.zeus_bygg_lardomar(b,5) like '%privat-510-alfa%' then
    raise exception '510: M1 projektisolering ändrad';
  end if;
  perform set_config('zeus.prov510_forsok',f1::text,true);
end $prov$;

-- Verkligt nekade SQL-anrop för alla tre API-rollerna, även med giltig källa.
set local role anon;
do $nekad$
begin
  begin
    perform public.zeus_lardom_registrera_510(current_setting('zeus.prov510_forsok')::bigint);
    raise exception '510: API-roll kunde registrera belägg';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_lardom_gemensamma_510();
    raise exception '510: API-roll kunde läsa delade råd';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_lardom_aterkalla_510(current_setting('zeus.prov510_forsok')::bigint);
    raise exception '510: API-roll kunde återkalla belägg';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.zeus_lardom_belagg_510;
    raise exception '510: API-roll kunde läsa privata belägg';
  exception when insufficient_privilege then null; end;
end $nekad$;
reset role;
set local role authenticated;
do $nekad$
begin
  begin
    perform public.zeus_lardom_registrera_510(current_setting('zeus.prov510_forsok')::bigint);
    raise exception '510: API-roll kunde registrera belägg';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_lardom_gemensamma_510();
    raise exception '510: API-roll kunde läsa delade råd';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_lardom_aterkalla_510(current_setting('zeus.prov510_forsok')::bigint);
    raise exception '510: API-roll kunde återkalla belägg';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.zeus_lardom_belagg_510;
    raise exception '510: API-roll kunde läsa privata belägg';
  exception when insufficient_privilege then null; end;
end $nekad$;
reset role;
set local role service_role;
do $nekad$
begin
  begin
    perform public.zeus_lardom_registrera_510(current_setting('zeus.prov510_forsok')::bigint);
    raise exception '510: API-roll kunde registrera belägg';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_lardom_gemensamma_510();
    raise exception '510: API-roll kunde läsa delade råd';
  exception when insufficient_privilege then null; end;
  begin
    perform public.zeus_lardom_aterkalla_510(current_setting('zeus.prov510_forsok')::bigint);
    raise exception '510: API-roll kunde återkalla belägg';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.zeus_lardom_belagg_510;
    raise exception '510: API-roll kunde läsa privata belägg';
  exception when insufficient_privilege then null; end;
end $nekad$;
reset role;
rollback;
