-- Låsta källor för 415, 423 och 452. Bevara samtliga befintliga prov.
do $$
declare src text;
begin
  src:=pg_get_functiondef('public.zeus_qa_underlag_415(uuid)'::regprocedure);
  if md5(src)<>'ab7ec79ad590880962eeddf7775ac7d2' then raise exception '482: okänd källa zeus_qa_underlag_415(uuid)'; end if;
  src:=replace(src,$a$generate_series(1,greatest(5,cardinality(o.klart_nar))) x(n)$a$,$b$unnest(coalesce(o.klart_nar, '{}')) with ordinality x(t, n)$b$);
  src:=replace(src,$a$o.klart_nar[x.n]$a$,$b$left(x.t, 300)$b$);
  if md5(src)<>'8f28f6aeddfc85a1cda6f68c13b00ab1' then raise exception '482: fel byte zeus_qa_underlag_415(uuid)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_rollpaket_415()'::regprocedure);
  if md5(src)<>'2cb455463d518b311c18e58281538cba' then raise exception '482: okänd källa zeus_qa_rollpaket_415()'; end if;
  src:=replace(src,$a$med en tillåten sökväg. Svara alltid på K1–K5 och alla ytterligare krav. '
      || 'För [QA priser >= 24] anger du belagg kvitto.webblasarprov.priser och varde som uppmätt JSON-tal. '
      || 'Samma för booleska värden med =. Jämför mot orderns gräns. Utan mätning eller gräns krävs '
      || 'kan_ej_provas med egen orsak per K och inget varde. Databasen kontrollerar källan, värdet och gränsen.$a$,$b$med en tillåten sökväg.$b$);
  src:=replace(src,$a$v0.3$a$,$b$v0.2$b$);
  if md5(src)<>'91ec793df827c758e1629c7f3e49486b' then raise exception '482: fel byte zeus_qa_rollpaket_415()'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_vack_415(uuid,text)'::regprocedure);
  if md5(src)<>'f70547eabb4d0a48c910fd2d74f3ca5e' then raise exception '482: okänd källa zeus_qa_vack_415(uuid,text)'; end if;
  src:=replace(src,$a$och belagg som sökväg, högst 200 tecken, samt varde eller orsak enligt rollpaketet$a$,$b$och belagg: en sökväg i underlaget och värdet, högst 200 tecken$b$);
  if md5(src)<>'9f59c9631915d1f9289c1f522c11fe64' then raise exception '482: fel byte zeus_qa_vack_415(uuid,text)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_kontroll_415(jsonb,jsonb)'::regprocedure);
  if md5(src)<>'bafc52fea68de5555ec7c722532e9808' then raise exception '482: okänd källa zeus_qa_kontroll_415(jsonb,jsonb)'; end if;
  src:=replace(src,$a$  if cardinality(o)=0 then o:=zeus_qa_matfel_482(p_underlag,p_svar); end if;
  return jsonb_build_object('godkand', cardinality(o)$a$,$b$  return jsonb_build_object('godkand', cardinality(o)$b$);
  if md5(src)<>'9e34d4aae625b133cb7fd699e28c01af' then raise exception '482: fel byte zeus_qa_kontroll_415(jsonb,jsonb)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_selftest_qa_415()'::regprocedure);
  if md5(src)<>'2cf6eb66aa350355735f784b4e5ca6b9' then raise exception '482: okänd källa zeus_selftest_qa_415()'; end if;
  src:=replace(src,$a$'ofullstandig', '{x}', '{"priser":0,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}')$a$,$b$'ofullstandig', '{x}')$b$);
  src:=replace(src,$a$adress, status, saknas, webblasarprov)$a$,$b$adress, status, saknas)$b$);
  src:=replace(src,$a$'{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'$a$,$b$'{"gick":true,"priser":24}'$b$);
  src:=replace(src,$a$array['24 priser [QA priser = 24]','Svar [QA fakta.http_status = 200]','Synlig [QA synlig = true]','Besök [QA besok >= 1]','Bredd [QA bredd <= 360]']$a$,$b$array['Sidan visar priser', 'Sidan svarar 200']$b$);
  src:=replace(src,$a$zeus_qa_kontroll_415(jsonb_set(u,'{kvitto,webblasarprov,priser}','0'), underk::jsonb)$a$,$b$zeus_qa_kontroll_415(u, underk::jsonb)$b$);
  src:=replace(src,$a${"utfall":"underkand","krav":[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":0},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}],"fel":{"krav":"K1","steg":["Öppna startsidan"],"forvantat":"24 priser","faktiskt":"Inga priser"}}$a$,$b${"utfall":"underkand","krav":[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser=0"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}],"fel":{"krav":"K1","steg":["Öppna startsidan"],"forvantat":"24 priser","faktiskt":"Inga priser"}}$b$);
  src:=replace(src,$a${"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":24},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]}$a$,$b${"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser=24"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}]}$b$);
  src:=replace(src,$a${"krav":[{"id":"K1","text":"24 priser [QA priser = 24]"},{"id":"K2","text":"Svar [QA fakta.http_status = 200]"},{"id":"K3","text":"Synlig [QA synlig = true]"},{"id":"K4","text":"Besök [QA besok >= 1]"},{"id":"K5","text":"Bredd [QA bredd <= 360]"}],"kvitto":{"status":"klar","webblasarprov":{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}}}$a$,$b${"krav":[{"id":"K1","text":"a"},{"id":"K2","text":"b"}],"kvitto":{"status":"klar"}}$b$);
  if md5(src)<>'5f1b5a9915af289cdb2eada9316c2eca' then raise exception '482: fel byte zeus_selftest_qa_415()'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_selftest_support_rattning_423()'::regprocedure);
  if md5(src)<>'16022b046b50af10f6cc2cb692884135' then raise exception '482: okänd källa zeus_selftest_support_rattning_423()'; end if;
  src:=replace(src,$a$      raise exception 'negativt prov 482';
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
      -- 4: ett godkänt prov på ordern med referensen.$a$,$b$      -- 4: ett godkänt prov på ordern med referensen.$b$);
  src:=replace(src,$a$      begin -- isolera negativ mätning 482
      insert into zeus_projekt_leveranskvitton (order_id$a$,$b$      insert into zeus_projekt_leveranskvitton (order_id$b$);
  src:=replace(src,$a$'underkand', '[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":0},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]', '{"krav":"K1","steg":["Öppna startsidan"],"forvantat":"24 priser","faktiskt":"Inga priser"}'$a$,$b$'underkand', '[]', '{"steg":"Öppna sidan","forvantat":"rätt timme","faktiskt":"fel timme"}'$b$);
  src:=replace(src,$a$'godkand', '[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser","varde":24},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status","varde":200},{"id":"K3","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.synlig","varde":true},{"id":"K4","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.besok","varde":1},{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}]' from zeus_projekt_leveranskvitton$a$,$b$'godkand', '[]' from zeus_projekt_leveranskvitton$b$);
  src:=replace(src,$a$case when o.id=o1 then '{"priser":24,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'::jsonb else '{"priser":0,"fakta":{"http_status":200},"synlig":true,"besok":1,"bredd":360,"gick":true}'::jsonb end, now(), now(),$a$,$b$'{"gick":true}', now(), now(),$b$);
  src:=replace(src,$a$array['24 priser [QA priser = 24]','Svar [QA fakta.http_status = 200]','Synlig [QA synlig = true]','Besök [QA besok >= 1]','Bredd [QA bredd <= 360]']$a$,$b$array['Sidan visar rätt timme']$b$);
  if md5(src)<>'c21dea39bbec20decf313e1ad459705a' then raise exception '482: fel byte zeus_selftest_support_rattning_423()'; end if;
  execute src;
end $$;
drop trigger zz_qa_skrivgrind_482 on public.zeus_qa_prov;
drop function public.zeus_qa_skrivgrind_482(),public.zeus_qa_matfel_482(jsonb,jsonb);
drop function public.zeus_selftest_qa_matning_482();
