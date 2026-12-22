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
    ('Visa 200 kr per förening. Verifiera betalningsvilja och räkna bort betalningskostnader.', false),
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
      jsonb_build_array(r.rad,'Visa 200 kr och dagens värden','GET /bad','data-zeus-prov="bad"'))),10,repeat('a',64),'godkand','Prov 502');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Pris','Visa pris',array['WEBBPROV: bad | text | Badplats'],array['index.html'],10,'stoppad');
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
