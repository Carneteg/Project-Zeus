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
end $prov$;
rollback;
