-- Kör endast i en isolerad PG16-testbas efter 502.
\set ON_ERROR_STOP 1
begin;
do $prov$
declare
  projekt uuid := gen_random_uuid();
  plan uuid := gen_random_uuid();
  ord_id uuid := gen_random_uuid();
  r record;
  krav jsonb;
begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception 'Endast i testbas'; end if;
  for r in select * from (values
    ('Visa 125 kr per månad. Verifiera betalningsvilja och räkna bort betalningskostnader.', false),
    ('Betalningsvilja är inte verifierad och inget betalflöde finns', false),
    ('Verifiera betalningsvilja men kräv betalning', true),
    ('Betalningskostnader. Lägg till köpknapp', true),
    ('Betalningssätt', true),
    ('Lägg till Stripe', true),
    ('Gå till kassan', true),
    ('Beställ', true),
    ('Förbeställ', true)
  ) t(rad, nytt) loop
    -- Undanta bara testfixturer från orelaterade arbetsflöden.
    perform set_config('session_replication_role','replica',true);
    insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values(plan,projekt,8,jsonb_build_array(jsonb_build_object('nr',1,'klart_nar',
      jsonb_build_array(r.rad,'Visa 125 kr och dagens värden','GET /bad','data-zeus-prov="bad"'))),10,repeat('a',64),'godkand','Avgränsa betalningskrav för prisanalys');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Prisanalys','Visa priser och dagens värden',array['WEBBPROV: bad | text | Badplats'],array['index.html'],10,'stoppad');
    perform set_config('session_replication_role','origin',true);
    krav := zeus_order_provkrav_400(ord_id)->'krav';
    if krav is null or (krav @> '[{"typ":"betalning"}]') is distinct from r.nytt
       or not (krav @> '[{"typ":"sida"},{"typ":"priser"},{"typ":"varden"},{"typ":"api","sokvag":"/bad"},{"typ":"markor","namn":"bad"},{"typ":"webbprov"}]') then
      raise exception 'Fel för %, %',r.rad,krav;
    end if;
    projekt := gen_random_uuid(); plan := gen_random_uuid(); ord_id := gen_random_uuid();
  end loop;
end $prov$;
rollback;

-- Kör efter 445 och 502 i flodesprov_437.sh. Allt i en kastbar testbas.
begin;
do $prov$
declare
  r record;
  projekt uuid;
  plan uuid;
  ord_id uuid;
  krav jsonb;
  prov jsonb;
  utfall jsonb;
  fakta constant jsonb := '{"http_status":200,"text_tecken":800,"konsolfel":0,"priser":2,"betalning":0}';
begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception 'Endast i testbas'; end if;
  for r in select * from (values
    ('Betalningsvilja är inte verifierad. Redovisa betalningskostnader.', false, false, true),
    ('Analysera betalningsviljans styrka. Redovisa betalningskostnadernas utveckling.', false, false, true),
    ('Betalningsvilja och betalningskostnader. Lägg till betalningslänk.', true, false, false),
    ('Betalningsviljans nivå och betalningskostnadernas utveckling. Lägg till betalningslänk.', true, false, false),
    ('Visa betalningskostnad och erbjud Stripe Checkout.', true, false, false),
    ('Betalning krävs.', true, false, false),
    ('Testa betalningsviljan på 49 kr med en betallänk', true, false, false),
    ('Testa betalningsviljan på 49 kr med en betalknapp', true, false, false),
    ('Mät betalningsvilja: ta betalt med Swish, 49 kr', true, false, false),
    ('Testa betalningsviljan på 49 kr, besökaren ska kunna betala', true, false, false),
    ('Visa BETALLÄNKEN på prissidan', true, false, false),
    ('Pröva betalknapparna för olika prisnivåer', true, false, false),
    ('Prissidan tar betalt vid val av tjänst', true, false, false),
    ('Mät betalningsviljan på 49 kr. Provresultat utan betallänk ska underkännas.', true, false, false),
    ('Mät betalningsviljan på 49 kr. Ingen betallänk får saknas på prissidan.', true, false, false),
    ('Mät betalningsvilja. Ta emot betalt med Swish, 49 kr.', true, false, false),
    ('Verifiera betalningsviljan. Ingen betallänk ska byggas.', false, false, true),
    ('Visa betalningskostnader. Utan betalknapp. Vi ska inte ta betalt.', false, false, true),
    ('Undersök betalningsviljan. Utan att ta betalt.', false, false, true),
    ('Testa intresset, ta inte betalt i provet.', false, false, true),
    ('Ingen betallänk, men bygg en betalknapp.', true, false, false),
    (E'Ingen betallänk.\nTa betalt med Swish.', true, false, false),
    ('Ingen betalknapp, men ta betalt med Swish.', true, false, false),
    ('Ingen betallänk, men besökaren måste kunna betala.', true, false, false),
    ('Jämför betalningsviljan. Visa formulär.', false, true, false),
    (E'Visa betalningskostnader.\nWEBBPROV: rubrik | text | Om oss', false, false, false)
  ) t(rad, betalning, formular, godkand) loop
    projekt := gen_random_uuid(); plan := gen_random_uuid(); ord_id := gen_random_uuid();
    -- Isolera fixturens inläggning från orelaterade arbetsflöden.
    perform set_config('session_replication_role','replica',true);
    insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values(plan,projekt,1,jsonb_build_array(jsonb_build_object('nr',1,'mal','Visa priser i kr',
      'klart_nar',jsonb_build_array(r.rad))),10,repeat('a',64),'klar','Prov av betalningskrav 502');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Prov 502','Visa priser',string_to_array(r.rad,E'\n'),array['index.html'],10,'stoppad');
    perform set_config('session_replication_role','origin',true);
    krav := zeus_order_provkrav_400(ord_id);
    prov := krav || jsonb_build_object('gick',true,'fakta',fakta,'version',400);
    utfall := zeus_leveranskvitto_innehall_400(prov);
    if (krav->'krav' @> '[{"typ":"betalning"}]') is distinct from r.betalning
        or (krav->'krav' @> '[{"typ":"formular"}]') is distinct from r.formular
        or (krav->'krav' @> '[{"typ":"webbprov","id":"rubrik"}]') is distinct from (r.rad like '%WEBBPROV:%')
        or (krav->'krav' @> '[{"typ":"priser"},{"typ":"sida"}]') is not true
        or (utfall->>'ok')::boolean is distinct from r.godkand
        or (utfall->'brister' @> '["ingen betalknapp eller betallänk på sidan"]') is distinct from r.betalning
        or (zeus_leveranskvitto_innehall_400(jsonb_set(prov,'{fakta,betalning}','1'))->>'ok')::boolean
           is distinct from (r.godkand or r.betalning)
        or (zeus_leveranskvitto_innehall_400(jsonb_set(prov,'{fakta,priser}','0'))->>'ok')::boolean is not false
    then raise exception '502: %: %, %',r.rad,krav,utfall; end if;
  end loop;
  -- En ekonomitext utan mätbart innehåll får inte ge ett generiskt godkännande.
  perform set_config('session_replication_role','replica',true);
  update zeus_byggplaner set delar='[{"nr":1,"mal":"Visa antaganden","klart_nar":["Bedöm betalningsvilja."]}]'
    where id=plan;
  update zeus_byggorder set mal='Visa antaganden', klart_nar=array['Bedöm betalningsvilja.'] where id=ord_id;
  perform set_config('session_replication_role','origin',true);
  krav := zeus_order_provkrav_400(ord_id);
  if (krav @> '{"oprovbart":true,"generiskt":false}') is not true then
    raise exception '502: ett omätbart krav måste stoppas: %',krav;
  end if;
end $prov$;
rollback;
