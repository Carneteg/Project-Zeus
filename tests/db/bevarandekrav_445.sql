-- Kör endast i en isolerad PG16-testbas med 437 och 445.
\set ON_ERROR_STOP 1
begin;
do $prov$
declare
  projekt uuid := gen_random_uuid();
  plan uuid := gen_random_uuid();
  ord_id uuid := gen_random_uuid();
  vatten text := 'De tre korten, väntelistan, kontaktformuläret, de 9 data-zeus-proven och scriptreferenserna (zeus-besok.js, zeus-vantelista.js, zeus-kontakt.js) är oförändrade';
  r record;
  krav jsonb;
begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception 'Endast i testbas'; end if;
  for r in select * from (values
    (vatten, false),
    ('Kontaktformuläret finns redan i mallen men ska nu skicka e-post', true),
    ('Kontaktformuläret finns redan i mallen och ska validera nya fält', true),
    ('Kontaktformuläret i mallen är oförändrat', false),
    ('Behåll kontaktformuläret oförändrat', false),
    ('Kontaktformuläret ska vara oförändrat och dagens temperatur ska visas', false),
    ('Kontaktformuläret är oförändrat, men lägg till ett ansökningsformulär', true),
    ('Behåll kontaktformuläret oförändrat och skapa ett nytt formulär', true),
    ('Kontaktformuläret finns redan i mallen', false),
    ('Skapa ett nytt kontaktformulär', true),
    ('Kontaktformuläret ska vara oförändrat. Lägg till ett ansökningsformulär.', true),
    ('Formuläret ska skicka e-post och priserna ska vara oförändrade', true)
  ) t(rad, nytt) loop
    -- Undanta bara testfixturer från orelaterade arbetsflöden.
    perform set_config('session_replication_role','replica',true);
    insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
    values(plan,projekt,8,jsonb_build_array(jsonb_build_object('nr',1,'klart_nar',
      jsonb_build_array(r.rad,'Dagens värden','GET /bad','data-zeus-prov="bad"'))),10,repeat('a',64),'godkand','Vatten PR 16');
    insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
    values(ord_id,plan,projekt,1,'Vatten','Visa badtemperatur',array['WEBBPROV: bad | text | Badplats'],array['index.html'],10,'stoppad');
    perform set_config('session_replication_role','origin',true);
    krav := zeus_order_provkrav_400(ord_id)->'krav';
    if (krav @> '[{"typ":"formular"}]') is distinct from r.nytt
       or not (krav @> '[{"typ":"varden"},{"typ":"api","sokvag":"/bad"},{"typ":"markor","namn":"bad"},{"typ":"webbprov"}]') then
      raise exception 'Fel för %, %',r.rad,krav;
    end if;
    projekt := gen_random_uuid(); plan := gen_random_uuid(); ord_id := gen_random_uuid();
  end loop;
end $prov$;
rollback;
