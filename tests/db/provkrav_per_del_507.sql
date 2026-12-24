-- Kör efter 507 i flodesprov_437.sh. Allt i en kastbar testbas; ingenting sparas.
\set ON_ERROR_STOP 1
begin;
do $prov$
declare
  projekt uuid := gen_random_uuid();
  plan uuid := gen_random_uuid();
  o1 uuid := gen_random_uuid();
  o2 uuid := gen_random_uuid();
  krav jsonb;
  utfall jsonb;
  steg text;
  delar jsonb := '[
    {"nr": 1, "mal": "Skriv köregler för tjänsten på /regler.", "klart_nar": ["Sidan /regler visar dagens värden", "Kostnaden stoppar vid budget"]},
    {"nr": 2, "mal": "Lägg köpknappen på /kop.", "klart_nar": ["FLÖDE: kop | gå till /kop; vänta på \"Beställ\"", "Priset 125 kr syns"]}]';
  grund constant jsonb := '{"http_status":200,"text_tecken":800,"konsolfel":0,"priser":2,"markorer":{"a":"1,5"}}';
begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception 'Endast i testbas'; end if;
  perform set_config('session_replication_role', 'replica', true);
  -- Mandatet gäller hela produkten: värdena i varje del, formuläret först vid sista delen.
  insert into zeus_projektmandat(project_id,ide_id,kalla,mandat,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,acceptanskriterier)
    values (projekt, gen_random_uuid(), 'import', array['publicera'], 100, 0, 0,
            '["Dagens statistik visas på sidan", "Besökaren kan lämna en intresseanmälan", "Sidan går att läsa på en mobil"]');
  insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values (plan, projekt, 1, delar, 20, repeat('a',64), 'godkand', 'Prov av krav per del 507');
  insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status) values
    (o1, plan, projekt, 1, 'Regler', 'Skriv köregler', array['Sidan /regler finns'], array['regler.html'], 10, 'godkand'),
    (o2, plan, projekt, 2, 'Köp', 'Lägg köpknappen', array['Priset syns'], array['kop.html'], 10, 'stoppad');

  -- Första delen: bara dess egna krav. Köpknappen och formuläret hör till senare.
  krav := zeus_order_provkrav_400(o1);
  if not (krav->'krav' @> '[{"typ":"sida"},{"typ":"varden"}]') or krav->'krav' @> '[{"typ":"betalning"}]'
     or krav->'krav' @> '[{"typ":"formular"}]' or krav->'krav' @> '[{"typ":"priser"}]' then
    raise exception '507 första delen: %', krav;
  end if;
  if (zeus_leveranskvitto_innehall_400(krav || jsonb_build_object('gick',true,'version',400,'fakta',grund))->>'ok')::boolean
     is not true then raise exception '507 första delen underkändes: %', krav; end if;

  -- Den första delen är inte godkänd: den andra prövas bara mot sina egna krav, på sina egna sidor.
  update zeus_byggorder set status = 'stoppad' where id = o1;
  krav := zeus_order_provkrav_400(o2);
  if not (krav->'krav' @> '[{"typ":"priser"},{"typ":"betalning","sidor":["/kop"]}]') or krav->'krav' @> '[{"typ":"formular"}]' then
    raise exception '507 andra delen ensam: %', krav;
  end if;

  -- Sista delen: hela planen och hela mandatet, på alla sidor planen nämner.
  update zeus_byggorder set status = 'godkand' where id = o1;
  krav := zeus_order_provkrav_400(o2);
  if not (krav->'krav' @> '[{"typ":"priser"},{"typ":"varden"},{"typ":"betalning","sidor":["/kop","/regler"]},{"typ":"formular","sidor":["/kop","/regler"]}]') then
    raise exception '507 sista delen: %', krav;
  end if;
  for steg, utfall in select v.namn, zeus_leveranskvitto_innehall_400(krav || jsonb_build_object('gick',true,'version',400,'fakta',grund || v.fakta))
      from (values ('knappen saknas', '{"betalning":0,"formular":1}'::jsonb),
                   ('formuläret saknas', '{"betalning":1,"formular":0}'),
                   ('allt finns', '{"betalning":1,"formular":1}')) v(namn, fakta) loop
    if (utfall->>'ok')::boolean is distinct from (steg = 'allt finns')
       or (utfall->'brister' @> '["ingen betalknapp eller betallänk på sidan"]') is distinct from (steg = 'knappen saknas') then
      raise exception '507 %: %', steg, utfall;
    end if;
  end loop;

  -- Kraven ligger fast under provet: en del som godkänns efter orderns kvitto ändrar dem inte, och den som registreras
  -- sist prövar hela planen.
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_byggorder set status = 'godkand', uppdaterad_at = now() - interval '2 hours' where id = o1;
  update zeus_byggorder set status = 'godkand', uppdaterad_at = now() - interval '30 minutes' where id = o2;
  insert into zeus_projekt_leveranskvitton(order_id,project_id,nyckel,mergad_sha,vercel_status,adress,created_at) values
    (o1, projekt, 'lk-0000000000000001', repeat('a',40), 'klar', 'https://zeus-prov.vercel.app', now() - interval '1 hour');
  if zeus_order_provkrav_400(o1)->'krav' @> '[{"typ":"betalning"}]' then raise exception '507: en senare godkänd del ändrade kraven'; end if;
  insert into zeus_projekt_leveranskvitton(order_id,project_id,nyckel,mergad_sha,vercel_status,adress,created_at) values
    (o2, projekt, 'lk-0000000000000002', repeat('b',40), 'klar', 'https://zeus-prov.vercel.app', now());
  if zeus_order_provkrav_400(o1)->'krav' @> '[{"typ":"betalning"}]' then raise exception '507: ett senare kvitto ändrade kraven'; end if;
  if zeus_order_provkrav_400(o2) is distinct from krav then raise exception '507: den sist registrerade prövar inte hela planen'; end if;

  -- En nyare plan för projektet ändrar inte kraven för en order i en äldre plan.
  update zeus_byggplaner set status = 'ersatt' where id = plan;
  insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values (gen_random_uuid(), projekt, 2, '[{"nr":1,"mal":"Lägg inloggning på /konto","klart_nar":["Logga in fungerar"]}]',
            10, repeat('b',64), 'godkand', 'Nyare plan i prov 507');
  if zeus_order_provkrav_400(o2) is distinct from krav then raise exception '507: en nyare plan ändrade kraven'; end if;

  -- En order vars del inte finns i planen läses som före 507, utan sidor.
  update zeus_byggorder set del_nr = 9 where id = o2;
  krav := zeus_order_provkrav_400(o2);
  if not (krav->'krav' @> '[{"typ":"inloggning"}]') or krav::text like '%sidor%' then raise exception '507 reservvägen: %', krav; end if;

  -- En ren textdel utan egna provbara krav: startsidan och delens egna sidor ska svara, och den är inte "oprovbar".
  -- Samma texter som hel plan är oprovbara, som före 507.
  update zeus_projektmandat set acceptanskriterier =
    '["Besökaren kan beställa ett kort via Stripe", "Sidan går att läsa på en mobil", "Texterna är på svenska"]' where project_id = projekt;
  delete from zeus_projekt_leveranskvitton where project_id = projekt;
  update zeus_byggplaner set delar = '[{"nr":1,"mal":"Skriv regler","klart_nar":["Reglerna finns"],"sokvagar":["regler.html","index.html","docs/x.html"]},
    {"nr":2,"mal":"Skriv om oss","klart_nar":["Texten finns"]}]' where id = plan;
  update zeus_byggorder set del_nr = 2, status = 'stoppad' where id = o2;
  krav := zeus_order_provkrav_400(o1);
  if krav->'krav' is distinct from '[{"typ":"sida","sidor":["/regler"]}]' or krav @> '{"oprovbart":true}' or krav @> '{"generiskt":true}' then
    raise exception '507 textdelen: %', krav;
  end if;
  utfall := zeus_leveranskvitto_innehall_400(krav || jsonb_build_object('gick',true,'version',400,'fakta',grund));
  if (utfall->>'ok')::boolean is not true then raise exception '507 textdelen underkändes: %', utfall; end if;
  utfall := zeus_leveranskvitto_innehall_400(krav || jsonb_build_object('gick',true,'version',400,'fakta',grund || '{"http_status":404}'));
  if (utfall->>'ok')::boolean is not false then raise exception '507 textdelens sida svarade 404: %', utfall; end if;
  krav := zeus_order_provkrav_400(o2);  -- sista delen: mandatets köp prövas nu
  if not (krav->'krav' @> '[{"typ":"betalning"}]') then raise exception '507 textplanens sista del: %', krav; end if;
  update zeus_projektmandat set acceptanskriterier =
    '["Tjänsten är enkel att förstå", "Sidan går att läsa på en mobil", "Texterna är på svenska"]' where project_id = projekt;
  if not zeus_order_provkrav_400(o2) @> '{"oprovbart":true}' then raise exception '507: en oprovbar plan släpptes'; end if;
end $prov$;
rollback;
