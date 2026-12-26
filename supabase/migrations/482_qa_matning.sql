-- 482 G-Q efter 452. Gränsen hämtas ur orderns krav och värdet ur rätt leveranskvitto.
-- Suffix i klart_nar: [QA fakta.http_status = 200] eller [QA priser >= 24].
create function public.zeus_qa_matfel_482(u jsonb,s jsonb) returns text[]
language plpgsql immutable set search_path=public,pg_temp as $$
declare
  fel text[]:='{}';
  k text;
  rad jsonb;
  regel text[];
  matt jsonb;
  klar boolean;
  i int;
begin
  -- Utan krav i underlaget finns inget att pröva mot: neka, i stället för att släppa igenom en tom prövning.
  if jsonb_typeof(u->'krav') is distinct from 'array' or u->'krav'='[]'::jsonb then return array['underlagets krav saknas']; end if;
  if jsonb_typeof(s->'krav') is distinct from 'array' then return array['kraven saknas']; end if;
  for i in 1..jsonb_array_length(u->'krav') loop
    k:='K'||i;
    select value into rad from jsonb_array_elements(s->'krav') where value->>'id'=k;
    if rad is null then
      fel:=array_append(fel,k||' saknas');
      continue;
    end if;
    select regexp_match(value->>'text',
      '\[QA ([a-zA-Z0-9_]+(\.[a-zA-Z0-9_]+)*) (>=|<=|=|<|>) (-?[0-9]+(?:\.[0-9]+)?|true|false)\]$')
      into regel from jsonb_array_elements(u->'krav') where value->>'id'=k;
    matt:=u#>('{kvitto,webblasarprov}'::text[]||string_to_array(regel[1],'.'));
    if rad->>'utfall'='kan_ej_provas' then
      if rad ? 'varde' or jsonb_typeof(rad->'orsak') is distinct from 'string'
         or (rad->>'orsak') !~ '[[:alnum:]]' or length(rad->>'orsak')>300 then
        fel:=array_append(fel,k||' behöver en uttrycklig orsak utan värde');
      end if;
      continue;
    end if;
    if regel is null or rad ? 'orsak' or jsonb_typeof(matt) not in ('number','boolean')
       or matt is null or rad->'varde' is distinct from matt
       or jsonb_typeof(matt)<>jsonb_typeof(regel[4]::jsonb)
       or (jsonb_typeof(matt)='boolean' and regel[3]<>'=')
       or rad->>'belagg' is distinct from 'kvitto.webblasarprov.'||regel[1] then
      fel:=array_append(fel,k||' saknar styrkt värde, källa eller gräns');
      continue;
    end if;
    klar:=case regel[3] when '=' then matt=regel[4]::jsonb
      when '>=' then matt>=regel[4]::jsonb when '<=' then matt<=regel[4]::jsonb
      when '>' then matt>regel[4]::jsonb when '<' then matt<regel[4]::jsonb end;
    if klar is distinct from (rad->>'utfall'='uppfyllt') then
      fel:=array_append(fel,k||' utfallet strider mot gränsen');
    end if;
  end loop;
  return fel;
end $$;
revoke all on function public.zeus_qa_matfel_482(jsonb,jsonb) from public,anon,authenticated,service_role;

-- Även en direkt skrivning måste klara hela 415-kontrollen på aktuellt underlag.
create function public.zeus_qa_skrivgrind_482() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
declare u jsonb; kontroll jsonb;
begin
  if new.utfall='nekad' then return new; end if;
  perform 1 from zeus_projekt_leveranskvitton where order_id=new.order_id and project_id=new.project_id
    and nyckel=new.kvitto_nyckel and status=new.kvitto_status and uppdaterad_at=new.kvitto_uppdaterad_at for share;
  if not found then raise exception '482: inaktuellt QA-kvitto'; end if;
  u:=zeus_qa_underlag_415(new.order_id);
  kontroll:=zeus_qa_kontroll_415(u,jsonb_build_object('utfall',new.utfall,'krav',new.krav,'fel',new.fel));
  if kontroll->>'utfall' is distinct from new.utfall then
    raise exception '482: QA nekad %',kontroll->'orsaker';
  end if;
  return new;
end $$;
revoke all on function public.zeus_qa_skrivgrind_482() from public,anon,authenticated,service_role;
create trigger zz_qa_skrivgrind_482 before insert on public.zeus_qa_prov
for each row execute function public.zeus_qa_skrivgrind_482();
-- Låsta källor för 415, 423 och 452. Bevara samtliga befintliga prov.
do $$
declare src text;
begin
  src:=pg_get_functiondef('public.zeus_qa_underlag_415(uuid)'::regprocedure);
  if md5(src)<>'8f28f6aeddfc85a1cda6f68c13b00ab1' then raise exception '482: okänd källa zeus_qa_underlag_415(uuid)'; end if;
  src:=replace(src,$a$left(x.t, 300)$a$,$b$o.klart_nar[x.n]$b$);
  src:=replace(src,$a$unnest(coalesce(o.klart_nar, '{}')) with ordinality x(t, n)$a$,$b$generate_series(1,cardinality(o.klart_nar)) x(n)$b$);
  if md5(src)<>'75ba97391b9617b56b33c4efc5b25b10' then raise exception '482: fel byte zeus_qa_underlag_415(uuid)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_rollpaket_415()'::regprocedure);
  if md5(src)<>'91ec793df827c758e1629c7f3e49486b' then raise exception '482: okänd källa zeus_qa_rollpaket_415()'; end if;
  src:=replace(src,$a$v0.2$a$,$b$v0.3$b$);
  src:=replace(src,$a$med en tillåten sökväg.$a$,$b$med en tillåten sökväg. Svara på varje krav i underlaget, varken fler eller färre. '
      || 'För [QA priser >= 24] anger du belagg kvitto.webblasarprov.priser och varde som uppmätt JSON-tal. '
      || 'Samma för booleska värden med =. Jämför mot orderns gräns. Utan mätning eller gräns krävs '
      || 'kan_ej_provas med egen orsak per K och inget varde. Databasen kontrollerar källan, värdet och gränsen.$b$);
  if md5(src)<>'4af28307d1da27997a484755d8b636a8' then raise exception '482: fel byte zeus_qa_rollpaket_415()'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_vack_415(uuid,text)'::regprocedure);
  if md5(src)<>'9f59c9631915d1f9289c1f522c11fe64' then raise exception '482: okänd källa zeus_qa_vack_415(uuid,text)'; end if;
  src:=replace(src,$a$och belagg: en sökväg i underlaget och värdet, högst 200 tecken$a$,$b$och belagg som sökväg, högst 200 tecken, samt varde eller orsak enligt rollpaketet$b$);
  if md5(src)<>'f70547eabb4d0a48c910fd2d74f3ca5e' then raise exception '482: fel byte zeus_qa_vack_415(uuid,text)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_kontroll_415(jsonb,jsonb)'::regprocedure);
  if md5(src)<>'9e34d4aae625b133cb7fd699e28c01af' then raise exception '482: okänd källa zeus_qa_kontroll_415(jsonb,jsonb)'; end if;
  src:=replace(src,$a$  return jsonb_build_object('godkand', cardinality(o)$a$,$b$  if cardinality(o)=0 then o:=zeus_qa_matfel_482(p_underlag,p_svar); end if;
  return jsonb_build_object('godkand', cardinality(o)$b$);
  if md5(src)<>'bafc52fea68de5555ec7c722532e9808' then raise exception '482: fel byte zeus_qa_kontroll_415(jsonb,jsonb)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_selftest_qa_415()'::regprocedure);
  if md5(src)<>'5f1b5a9915af289cdb2eada9316c2eca' then raise exception '482: okänd källa zeus_selftest_qa_415()'; end if;
  src:=replace(src,$a${"krav":[{"id":"K1","text":"a"},{"id":"K2","text":"b"}],"kvitto":{"status":"klar"}}$a$,$b${"krav":[{"id":"K1","text":"24 priser [QA priser = 24]"},{"id":"K2","text":"Svar [QA fakta.http_status = 200]"},{"id":"K3","text":"Synlig [QA synlig = true]"},{"id":"K4","text":"Besök [QA besok >= 1]"},{"id":"K5","text":"Bredd [QA bredd <= 360]"}],"kvitto":{"status":"klar","webblasarprov":{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}}}$b$);
  src:=replace(src,$a${"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser=24"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}]}$a$,$b${"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":24},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]}$b$);
  src:=replace(src,$a${"utfall":"underkand","krav":[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser=0"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}],"fel":{"krav":"K1","steg":["Öppna startsidan"],"forvantat":"24 priser","faktiskt":"Inga priser"}}$a$,$b${"utfall":"underkand","krav":[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":0},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}],"fel":{"krav":"K1","steg":["Öppna startsidan"],"forvantat":"24 priser","faktiskt":"Inga priser"}}$b$);
  src:=replace(src,$a$zeus_qa_kontroll_415(u, underk::jsonb)$a$,$b$zeus_qa_kontroll_415(jsonb_set(u,'{kvitto,webblasarprov,priser}','0'), underk::jsonb)$b$);
  src:=replace(src,$a$array['Sidan visar priser', 'Sidan svarar 200']$a$,$b$array['24 priser [QA priser = 24]','Svar [QA fakta.http_status = 200]','Synlig [QA synlig = true]','Besök [QA besok >= 1]','Bredd [QA bredd <= 360]']$b$);
  src:=replace(src,$a$'{"gick":true,"priser":24}'$a$,$b$'{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'$b$);
  src:=replace(src,$a$adress, status, saknas)$a$,$b$adress, status, saknas, webblasarprov)$b$);
  src:=replace(src,$a$'ofullstandig', '{x}')$a$,$b$'ofullstandig', '{x}', '{"priser":0,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}')$b$);
  if md5(src)<>'2cf6eb66aa350355735f784b4e5ca6b9' then raise exception '482: fel byte zeus_selftest_qa_415()'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_selftest_support_rattning_423()'::regprocedure);
  if md5(src)<>'c21dea39bbec20decf313e1ad459705a' then raise exception '482: okänd källa zeus_selftest_support_rattning_423()'; end if;
  src:=replace(src,$a$array['Sidan visar rätt timme']$a$,$b$array['24 priser [QA priser = 24]','Svar [QA fakta.http_status = 200]','Synlig [QA synlig = true]','Besök [QA besok >= 1]','Bredd [QA bredd <= 360]']$b$);
  src:=replace(src,$a$'{"gick":true}', now(), now(),$a$,$b$case when o.id=o1 then '{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'::jsonb else '{"priser":0,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'::jsonb end, now(), now(),$b$);
  src:=replace(src,$a$'godkand', '[]' from zeus_projekt_leveranskvitton$a$,$b$'godkand', '[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":24},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]' from zeus_projekt_leveranskvitton$b$);
  src:=replace(src,$a$'underkand', '[]', '{"steg":"Öppna sidan","forvantat":"rätt timme","faktiskt":"fel timme"}'$a$,$b$'underkand', '[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":0},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]', '{"krav":"K1","steg":["Öppna startsidan"],"forvantat":"24 priser","faktiskt":"Inga priser"}'$b$);
  src:=replace(src,$a$      insert into zeus_projekt_leveranskvitton (order_id$a$,$b$      begin -- isolera negativ mätning 482
      insert into zeus_projekt_leveranskvitton (order_id$b$);
  src:=replace(src,$a$      -- 4: ett godkänt prov på ordern med referensen.$a$,$b$      raise exception 'negativt prov 482';
      exception when raise_exception then if sqlerrm<>'negativt prov 482' then raise; end if; end;
      insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha,
        mergad_sha, vercel_status, adress, webblasarprov, webblasarprov_at, prov_start_at, projekt_url, besok_id, korning, status, klar_at)
      select o.id, pid, 'lk-' || substr(replace(o.id::text, '-', ''), 1, 16), o.head_sha, o.pr_nummer, o.head_sha, o.head_sha,
             o.head_sha, 'klar', 'https://zeus-selftest-423.vercel.app', case when o.id=o1 then '{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'::jsonb else '{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'::jsonb end, now(), now(),
             'https://zeus-selftest-423.vercel.app', besok, 'gick', 'klar', now()
        from zeus_byggorder o where o.id in (o1, o2);
      perform set_config('zeus.leveranskvitto_fn', '', true);
      insert into agent_tasks (goal, status, workspace_id) values ('[TEXTLÄGE] Självtest 423, prov 1', 'completed', (select id from zeus_workspaces where slug = 'zeus')) returning id into t1;
      insert into agent_tasks (goal, status, workspace_id) values ('[TEXTLÄGE] Självtest 423, prov 2', 'completed', (select id from zeus_workspaces where slug = 'zeus')) returning id into t2;
      insert into agent_tasks (goal, status, workspace_id) values ('[TEXTLÄGE] Självtest 423, prov 3', 'completed', (select id from zeus_workspaces where slug = 'zeus')) returning id into t3;
      perform set_config('zeus.qa_fn', '1', true);
      -- 4: ett godkänt prov på ordern med referensen.$b$);
  if md5(src)<>'16022b046b50af10f6cc2cb692884135' then raise exception '482: fel byte zeus_selftest_support_rattning_423()'; end if;
  execute src;
end $$;

create function public.zeus_selftest_qa_matning_482()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  u jsonb:='{"krav":[{"id":"K1","text":"24 priser [QA priser = 24]"},{"id":"K2","text":"Svar [QA fakta.http_status = 200]"},{"id":"K3","text":"Synlig [QA synlig = true]"},{"id":"K4","text":"Besök [QA besok >= 1]"},{"id":"K5","text":"Bredd [QA bredd <= 360]"}],"kvitto":{"status":"klar","webblasarprov":{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}}}';
  s jsonb:='{"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":24},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]}';
  x jsonb;
  y jsonb;
  i int;
begin
  test:='fem uppmätta värden'; detalj:='vid gränsen';
  ok:=zeus_qa_kontroll_415(u,s)->>'utfall'='godkand'; return next;
  for i in 0..4 loop
    test:='K'||(i+1);
    x:=s#-array['krav',i::text,'varde'];
    detalj:='saknat värde';
    ok:=zeus_qa_kontroll_415(u,x)->>'utfall'='nekad'; return next;
    x:=jsonb_set(jsonb_set(x,'{utfall}','"ofullstandigt"'),array['krav',i::text,'utfall'],'"kan_ej_provas"');
    detalj:='saknad orsak';
    ok:=zeus_qa_kontroll_415(u,x)->>'utfall'='nekad'; return next;
    x:=jsonb_set(x,array['krav',i::text,'orsak'],'"Webbläsarprovet saknar mätningen"');
    y:=u#-array['kvitto','webblasarprov',split_part(x#>>array['krav',i::text,'belagg'],'.',3)];
    detalj:='egen orsak, enbart ofullständigt';
    ok:=zeus_qa_kontroll_415(y,x)->>'utfall'='ofullstandigt'
      and zeus_qa_kontroll_415(y,jsonb_set(x,'{utfall}','"godkand"'))->>'utfall'='nekad'; return next;
  end loop;
  test:='Elpriskollen'; detalj:='K4 saknas i kundpanelen';
  ok:=zeus_qa_kontroll_415(u,s#-'{krav,3}')->>'utfall'='nekad'; return next;
  test:='K5'; detalj:='över 360 px';
  x:=jsonb_set(s,'{krav,4,varde}','361');
  y:=jsonb_set(u,'{kvitto,webblasarprov,bredd}','361');
  ok:=zeus_qa_kontroll_415(y,x)->>'utfall'='nekad'; return next;
  detalj:='påhittat värde';
  ok:=zeus_qa_kontroll_415(y,s)->>'utfall'='nekad'; return next;
  detalj:='saknad gräns';
  ok:=zeus_qa_kontroll_415(jsonb_set(u,'{krav,4,text}','"Mobil"'),s)->>'utfall'='nekad'; return next;
  -- En order med färre än fem krav prövas bara mot sina egna krav. Alla måste besvaras och mätas.
  test:='två krav'; detalj:='båda uppmätta';
  x:=jsonb_set(u,'{krav}',jsonb_build_array(u#>'{krav,0}',u#>'{krav,1}'));
  y:=jsonb_set(s,'{krav}',jsonb_build_array(s#>'{krav,0}',s#>'{krav,1}'));
  ok:=zeus_qa_kontroll_415(x,y)->>'utfall'='godkand'; return next;
  detalj:='ett obesvarat';
  ok:=zeus_qa_kontroll_415(x,y#-'{krav,1}')->>'utfall'='nekad'; return next;
  detalj:='ett utan värde';
  ok:=zeus_qa_kontroll_415(x,y#-'{krav,1,varde}')->>'utfall'='nekad'; return next;
  test:='underlag utan krav'; detalj:='saknas, tomt eller fel typ';
  ok:=(select bool_and(cardinality(zeus_qa_matfel_482(v,s))>0) from unnest(array[null,u-'krav',
    jsonb_set(u,'{krav}','[]'),jsonb_set(u,'{krav}','{}')]) v); return next;
  test:='QA-mall'; detalj:='värde eller orsak';
  ok:=zeus_qa_rollpaket_415() like '%varje krav i underlaget%varde%orsak%'; return next;
end $$;
revoke all on function public.zeus_selftest_qa_matning_482() from public,anon,authenticated,service_role;
