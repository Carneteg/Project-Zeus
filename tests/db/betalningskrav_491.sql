-- Kör efter 445 och 491 i flodesprov_437.sh. Allt i en kastbar testbas.
begin;
do $prov$
declare
  r record;
  projekt uuid;
  plan uuid;
  ord_id uuid;
  krav jsonb;
  prov jsonb;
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
    ('Jämför betalningsviljan. Visa formulär.', false, true, false),
    (E'Visa betalningskostnader.\nWEBBPROV: rubrik | text | Om oss', false, false, false)
  ) t(rad, betalning, formular, godkand) loop
    projekt := gen_random_uuid(); plan := gen_random_uuid(); ord_id := gen_random_uuid();
    -- Isolera fixturens inläggning från orelaterade arbetsflöden.
    perform set_config('session_replication_role','replica',true);
    insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values(plan,projekt,1,jsonb_build_array(jsonb_build_object('nr',1,'mal','Visa priser i kr',
      'klart_nar',jsonb_build_array(r.rad))),10,repeat('a',64),'klar','Prov av betalningskrav 491');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Prov 491','Visa priser',string_to_array(r.rad,E'\n'),array['index.html'],10,'stoppad');
    perform set_config('session_replication_role','origin',true);
    krav := zeus_order_provkrav_400(ord_id);
    prov := krav || jsonb_build_object('gick',true,'fakta',fakta,'version',400);
    if (krav->'krav' @> '[{"typ":"betalning"}]') is distinct from r.betalning
        or (krav->'krav' @> '[{"typ":"formular"}]') is distinct from r.formular
        or (krav->'krav' @> '[{"typ":"webbprov","id":"rubrik"}]') is distinct from (r.rad like '%WEBBPROV:%')
        or (krav->'krav' @> '[{"typ":"priser"},{"typ":"sida"}]') is not true
        or (zeus_leveranskvitto_innehall_400(prov)->>'ok')::boolean is distinct from r.godkand
        or (zeus_leveranskvitto_innehall_400(jsonb_set(prov,'{fakta,priser}','0'))->>'ok')::boolean is not false
    then raise exception '491: %: %, %',r.rad,krav,zeus_leveranskvitto_innehall_400(prov); end if;
  end loop;
  -- En ekonomitext utan mätbart innehåll får inte ge ett generiskt godkännande.
  perform set_config('session_replication_role','replica',true);
  update zeus_byggplaner set delar='[{"nr":1,"mal":"Visa antaganden","klart_nar":["Bedöm betalningsvilja."]}]'
    where id=plan;
  update zeus_byggorder set mal='Visa antaganden', klart_nar=array['Bedöm betalningsvilja.'] where id=ord_id;
  perform set_config('session_replication_role','origin',true);
  krav := zeus_order_provkrav_400(ord_id);
  if (krav @> '{"oprovbart":true,"generiskt":false}') is not true then
    raise exception '491: ett omätbart krav måste stoppas: %',krav;
  end if;
end $prov$;
rollback;
