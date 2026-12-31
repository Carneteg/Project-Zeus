-- Kör endast i en isolerad PG16-testbas, i båda lägena före/efter 502.
\if :{?fore502}
\else
\set fore502 false
\endif
\set ON_ERROR_STOP 1
begin;
select set_config('zeus.test_fore502', :'fore502', true);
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
    ('Visa 125 kr per månad. Verifiera betalningsvilja och räkna bort betalningskostnader.', true, false),
    ('Betalningsvilja är inte verifierad och inget betalflöde finns', true, false),
    ('Verifiera betalningsvilja men kräv betalning', true, true),
    ('Betalningskostnader. Lägg till köpknapp', true, true),
    ('Betalningssätt', true, true),
    ('Lägg till Stripe', true, true),
    ('Gå till kassan', true, true),
    ('Beställ', true, true),
    ('Förbeställ', true, true)
  ) t(rad, fore, nytt) loop
    -- Undanta bara testfixturer från orelaterade arbetsflöden.
    perform set_config('session_replication_role','replica',true);
    insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values(plan,projekt,8,jsonb_build_array(jsonb_build_object('nr',1,'klart_nar',
      jsonb_build_array(r.rad,'Visa 125 kr och dagens värden','GET /bad','data-zeus-prov="bad"'))),10,repeat('a',64),'godkand','Avgränsa betalningskrav för prisanalys');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Prisanalys','Visa priser och dagens värden',array['WEBBPROV: bad | text | Badplats'],array['index.html'],10,'stoppad');
    perform set_config('session_replication_role','origin',true);
    krav := zeus_order_provkrav_400(ord_id)->'krav';
    if krav is null or (krav @> '[{"typ":"betalning"}]') is distinct from (case when current_setting('zeus.test_fore502')::boolean then r.fore else r.nytt end)
       or not (krav @> '[{"typ":"sida"},{"typ":"priser"},{"typ":"varden"},{"typ":"api","sokvag":"/bad"},{"typ":"markor","namn":"bad"},{"typ":"webbprov"}]') then
      raise exception 'Fel för %, %',r.rad,krav;
    end if;
    projekt := gen_random_uuid(); plan := gen_random_uuid(); ord_id := gen_random_uuid();
  end loop;
end $prov$;
rollback;

-- Kör efter 445 före och efter 502 i flodesprov_437.sh. Allt i en kastbar testbas.
begin;
select set_config('zeus.test_fore502', :'fore502', true);
do $prov$
declare
  r record;
  projekt uuid;
  plan uuid;
  ord_id uuid;
  krav jsonb;
  betalning boolean;
  godkand boolean;
  prov jsonb;
  utfall jsonb;
  fakta constant jsonb := '{"http_status":200,"text_tecken":800,"konsolfel":0,"priser":2,"betalning":0}';
begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception 'Endast i testbas'; end if;
  for r in select * from (values
    ('Betalningsvilja är inte verifierad. Redovisa betalningskostnader.', true, false, false, true),
    ('Analysera betalningsviljans styrka. Redovisa betalningskostnadernas utveckling.', true, false, false, true),
    ('Betalningsvilja och betalningskostnader. Lägg till betalningslänk.', true, true, false, false),
    ('Betalningsviljans nivå och betalningskostnadernas utveckling. Lägg till betalningslänk.', true, true, false, false),
    ('Visa betalningskostnad och erbjud Stripe Checkout.', true, true, false, false),
    ('Betalning krävs.', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med en betallänk', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med en betalknapp', true, true, false, false),
    ('Mät betalningsvilja: ta betalt med Swish, 49 kr', true, true, false, false),
    ('Testa betalningsviljan på 49 kr, besökaren ska kunna betala', true, true, false, false),
    ('Visa BETALLÄNKEN på prissidan', false, false, false, true),
    ('Pröva betalknapparna för olika prisnivåer', false, false, false, true),
    ('Prissidan tar betalt vid val av tjänst', false, false, false, true),
    ('Mät betalningsviljan på 49 kr. Provresultat utan betallänk ska underkännas.', true, true, false, false),
    ('Mät betalningsviljan på 49 kr. Ingen betallänk får saknas på prissidan.', true, true, false, false),
    ('Mät betalningsvilja. Ta emot betalt med Swish, 49 kr.', true, true, false, false),
    ('Verifiera betalningsviljan. Ingen betallänk ska byggas.', true, false, false, true),
    ('Visa betalningskostnader. Utan betalknapp. Vi ska inte ta betalt.', true, false, false, true),
    ('Undersök betalningsviljan. Utan att ta betalt.', true, false, false, true),
    ('Testa intresset, ta inte betalt i provet.', false, false, false, true),
    ('Ingen betallänk, men bygg en betalknapp.', false, false, false, true),
    (E'Ingen betallänk.\nTa betalt med Swish.', false, false, false, true),
    ('Ingen betalknapp, men ta betalt med Swish.', false, false, false, true),
    ('Ingen betallänk, men besökaren måste kunna betala.', true, true, false, false),
    ('Jämför betalningsviljan. Visa formulär.', true, false, true, false),
    (E'Visa betalningskostnader.\nWEBBPROV: rubrik | text | Om oss', true, false, false, false),
    ('Verifiera betalningsvilja', true, false, false, true),
    ('Räkna bort drift- och BETALNINGSKOSTNADER.', true, false, false, true),
    ('Betalningsviljan, betalningskostnad, betalningskostnaden och betalningskostnaderna', true, false, false, true),
    ('Betalningsviljas, betalningsviljans, betalningskostnads, betalningskostnadens, betalningskostnaders och BETALNINGSKOSTNADERNAS effekter.', true, false, false, true),
    ('Betalningskostnadsflöde', true, true, false, false),
    ('Betalningsvilja och betalning', true, true, false, false),
    ('Visa betalningskostnader och en betalningslänk', true, true, false, false),
    ('Betala här', true, true, false, false),
    ('Visa kassa', true, true, false, false),
    ('Köp via Stripe', true, true, false, false),
    ('Lägg till checkout', true, true, false, false),
    ('Visa BETALLÄNKEN och testa betalknapparna', false, false, false, true),
    ('Ingen betallänk. Utan betalknappar. Vi ska inte ta betalt.', false, false, false, true),
    ('Ingen betallänk, men bygg en betalknapp', false, false, false, true),
    ('Prova utan att ta betalt', false, false, false, true),
    ('Testa betalningsviljan på 49 kr med ett betalflöde', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med en betalsida', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med en betalfunktion', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med en betal-länk', true, true, false, false),
    ('Testa betalningsviljan: besökaren ska kunna köpa för 49 kr', true, true, false, false),
    ('Testa betalningsviljan: besökaren köper för 49 kr', true, true, false, false),
    ('Testa betalningsviljan: besökaren ska kunna beställa för 49 kr', true, true, false, false),
    ('Mät betalningsvilja: ta 49 kr betalt med Swish', true, true, false, false),
    ('Mät betalningsvilja. Då tar vi betalt 49 kr', true, true, false, false),
    ('Mät betalningsvilja: besökaren betalar 49 kr', true, true, false, false),
    ('Mät betalningsvilja: 49 kr betalas med kort', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med Swish', true, true, false, false),
    ('Testa betalningsviljan: ta emot 49 kr via Swish', true, true, false, false),
    ('Mät betalningsvilja med en köplänk', true, true, false, false),
    ('Mät betalningsvilja med ett köpflöde', true, true, false, false),
    ('Ingen betallänk i testet', false, false, false, true),
    ('Sidan har ingen betallänk', false, false, false, true),
    ('Prototyp utan betallänk', false, false, false, true),
    ('Prototyp utan betalknapp och kassafunktion', false, false, false, true),
    ('Betallänk ingår inte', false, false, false, true),
    ('Testet görs utan att ta betalt av besökaren', false, false, false, true),
    ('Sidan har en betallänk', false, false, false, true),
    ('Ingen betalning tas ut', true, true, false, false),
    ('Ingen betalning i testet', true, true, false, false),
    ('Inget köp genomförs', true, true, false, false),
    ('Ingen betalning i testet, men sidan ska ha en betallänk', true, true, false, false),
    ('Betalningsvilja är inte verifierad', true, false, false, true),
    ('Redovisa betalningskostnader', true, false, false, true),
    ('Prototypen har inget betalflöde. Verifiera betalningsvilja', true, false, false, true),
    ('Betalningsvilja är inte verifierad och inget betalflöde finns', true, false, false, true),
    ('Mät betalningsviljan. Sidan har ingen betallänk', true, false, false, true),
    ('Mät betalningsviljan. Testet görs utan att ta betalt av besökaren', true, false, false, true),
    ('Ingen betallänk, men bygg en betalknapp. Mät betalningsvilja.', true, true, false, false),
    ('Mät betalningsvilja. Ingen betallänk. Ta betalt med Swish.', true, true, false, false),
    ('Betalningskostnad. Ska kunna betala.', true, true, false, false),
    ('Testa betalningsviljan på 49 kr med kortbetalning', true, true, false, false),
    ('Testa betalningsviljan med en Swishbetalning', true, true, false, false),
    ('Testa betalningsviljan med en engångsbetalning', true, true, false, false),
    ('Testa betalningsviljan med förskottsbetalning', true, true, false, false),
    ('Testa betalningsviljan. Fakturabetalning ska kunna väljas', true, true, false, false),
    ('Testa betalningsviljan. Köpet på 49 kr ska gå att slutföra', true, true, false, false),
    ('Testa betalningsviljan. Besökaren kan slutföra köpet', true, true, false, false),
    ('Testa betalningsviljan med en köpsida', true, true, false, false),
    ('Testa betalningsviljan med en köpfunktion', true, true, false, false),
    ('Testa betalningsviljan med ett köpformulär', true, true, true, false),
    ('Testa betalningsviljan: besökaren har köpt för 49 kr', true, true, false, false),
    ('Testa betalningsviljan med ett testköp på 49 kr', true, true, false, false),
    ('Testa betalningsviljan med ett provköp på 49 kr', true, true, false, false),
    ('Testa betalningsviljan. Kassan visar 49 kr', true, true, false, false),
    ('Testa betalningsviljan med ett kassaflöde', true, true, false, false),
    ('Testa betalningsviljan med en kassasida', true, true, false, false),
    ('Visa betalningskostnaden i kassan', true, true, false, false),
    ('Testa betalningsviljan med en swishknapp', true, true, false, false),
    ('Testa betalningsviljan. Besökaren kan swisha', true, true, false, false),
    ('Testa betalningsviljan med Klarna', true, true, false, false),
    ('Testa betalningsviljan med PayPal', true, true, false, false),
    ('Testa betalningsviljan med en varukorg', true, true, false, false),
    ('Testa betalningsviljan: besökaren kan förhandsbeställa', true, true, false, false),
    ('Testa betalningsviljan: besökaren kan prenumerera', true, true, false, false),
    ('Testa betalningsviljan: besökaren ska kunna handla för 49 kr', true, true, false, false),
    ('Redovisa betalningskostnaderna. Kortbetalningen ska fungera.', true, true, false, false),
    ('Mät betalningsviljan. Testköpet ska gå att slutföra.', true, true, false, false),
    ('Mät betalningsviljan med en kassavy.', true, true, false, false)
  ) t(rad, fore, betalning, formular, godkand) loop
    projekt := gen_random_uuid(); plan := gen_random_uuid(); ord_id := gen_random_uuid();
    -- Isolera fixturens inläggning från orelaterade arbetsflöden.
    perform set_config('session_replication_role','replica',true);
    insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values(plan,projekt,1,jsonb_build_array(jsonb_build_object('nr',1,'mal','Visa priser i kr',
      'klart_nar',jsonb_build_array(r.rad))),10,repeat('a',64),'klar','Prov av betalningskrav 502');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Prov 502','Visa priser',string_to_array(r.rad,E'\n'),array['index.html'],10,'stoppad');
    perform set_config('session_replication_role','origin',true);
    betalning := case when current_setting('zeus.test_fore502')::boolean then r.fore else r.betalning end;
    godkand := not (betalning or r.formular or r.rad like '%WEBBPROV:%');
    if r.godkand is distinct from (not (r.betalning or r.formular or r.rad like '%WEBBPROV:%')) then raise exception 'Felaktigt provfacit för %', r.rad; end if;
    krav := zeus_order_provkrav_400(ord_id);
    prov := krav || jsonb_build_object('gick',true,'fakta',fakta,'version',400);
    utfall := zeus_leveranskvitto_innehall_400(prov);
    if (krav->'krav' @> '[{"typ":"betalning"}]') is distinct from betalning
        or (krav->'krav' @> '[{"typ":"formular"}]') is distinct from r.formular
        or (krav->'krav' @> '[{"typ":"webbprov","id":"rubrik"}]') is distinct from (r.rad like '%WEBBPROV:%')
        or (krav->'krav' @> '[{"typ":"priser"},{"typ":"sida"}]') is not true
        or (utfall->>'ok')::boolean is distinct from godkand
        or (utfall->'brister' @> '["ingen betalknapp eller betallänk på sidan"]') is distinct from betalning
        or (zeus_leveranskvitto_innehall_400(jsonb_set(prov,'{fakta,betalning}','1'))->>'ok')::boolean
           is distinct from (not (r.formular or r.rad like '%WEBBPROV:%'))
        or (zeus_leveranskvitto_innehall_400(jsonb_set(prov,'{fakta,priser}','0'))->>'ok')::boolean is not false
    then raise exception '502: %: %, %',r.rad,krav,utfall; end if;
  end loop;
  if current_setting('zeus.test_fore502')::boolean then return; end if;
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
