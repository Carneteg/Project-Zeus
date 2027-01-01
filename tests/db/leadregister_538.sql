-- 538: leadregistret på en driftlik bas. Allt rullas tillbaka. Installation, självtest, rättigheter, läget, paus och nödstopp,
-- läckprovet, gallringens gräns och återställningen.
\set ON_ERROR_STOP on
begin;
-- pg_cron finns inte i provbasen. Stubben ligger i transaktionen, som i qa_530.sql.
create table cron.job (jobname text primary key, schedule text, command text);
create or replace function cron.schedule(a text, b text, c text) returns bigint language sql as $$
  insert into cron.job values (a, b, c) returning 1::bigint $$;
create function cron.unschedule(a text) returns boolean language sql as $$ delete from cron.job where jobname = a returning true $$;
create temp table fore538 on commit drop as
  select 'f:' || p.oid::regprocedure::text as namn, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '') as h
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
  union all select 'r:' || c.oid::regclass::text, c.relkind::text || coalesce(c.relacl::text, '') from pg_class c where c.relnamespace = 'public'::regnamespace
  union all select 'j:' || jobname, schedule || command from cron.job;
\ir ../../supabase/migrations/538_leadregister.sql

do $prov$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  marke constant text := 'lackmarke538qzx';
  adress constant text := 'lackmarke538qzx@example.com';
  r record; pid uuid; pid2 uuid; l uuid; l2 uuid; v text; n int := 0; x int; svar jsonb; felt text[] := '{}'; idag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  for r in select * from zeus_selftest_leadregister_538() loop
    n := n + 1;
    if r.ok is not true then raise exception '538: självtestet: % (%)', r.test, r.detalj; end if;
  end loop;
  if n <> 3 then raise exception '538: självtestet gav % rader', n; end if;
  if exists (select 1 from zeus_lead_projekt) or exists (select 1 from zeus_lead) then raise exception '538: självtestet lämnade rader'; end if;
  if (select count(*) from cron.job where jobname = 'zeus-lead-gallra-538' and schedule = '27 4 * * *') <> 1 then raise exception '538: jobbet saknas'; end if;

  -- Ingen API-roll kör något. Bara inloggad ägare läser.
  if exists (select 1 from pg_proc p, unnest(array['anon', 'authenticated', 'service_role']) roll
              where p.proname like 'zeus%\_538' and has_function_privilege(roll, p.oid, 'execute')) then
    raise exception '538: en API-roll kan köra en 538-funktion';
  end if;
  for v in select unnest(array['zeus_lead_projekt', 'zeus_lead', 'zeus_lead_meddelande', 'zeus_lead_handelse']) loop
    if has_table_privilege('anon', v, 'select') or has_table_privilege('service_role', v, 'select,insert,update,delete')
       or has_table_privilege('authenticated', v, 'insert,update,delete') or not (select relrowsecurity from pg_class where oid = v::regclass) then
      raise exception '538: rättigheterna på % är fel', v;
    end if;
  end loop;

  if exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) roll where has_sequence_privilege(roll, 'zeus_lead_handelse_id_seq', 'usage,select,update')) then
    raise exception '538: en API-roll når sekvensen';
  end if;
  perform set_config('zeus.moln_dispatch_av', '1', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
  values ('Prov 538', 'Fixtur för prov 538. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov.', 'prov-538-' || left(md5(random()::text), 6), 'prov')
  returning id into pid;

  -- Öppet läge nekas för varje uppgift som saknas, även direkt i tabellen.
  for n in 1..4 loop
    perform zeus_lead_uppgifter_538(pid, case when n <> 1 then 'Provansvarig' end, case when n <> 2 then 'https://example.com/integritet' end,
      case when n <> 3 then array['provleverantör'] end, case when n <> 4 then 'Vi har fått ditt meddelande.' end, '{}');
    begin
      perform zeus_lead_lage_538(pid, 'oppet');
      raise exception 'släpptes';
    exception when others then
      if sqlerrm <> 'zeus_spärr: 538: saknas: ' || (array['ansvarig', 'integritet', 'leverantorer', 'kvittotext'])[n] then raise exception '538: öppning % gav %', n, sqlerrm; end if;
    end;
    begin
      update zeus_lead_projekt set lage = 'oppet', forst_oppnad_at = now() where project_id = pid;
      raise exception 'släpptes';
    exception when check_violation then null;
    end;
  end loop;
  perform zeus_lead_uppgifter_538(pid, 'Provansvarig', 'https://example.com/integritet', array['provleverantör'], 'Vi har fått ditt meddelande.', '{}');
  perform zeus_lead_lage_538(pid, 'oppet');
  begin
    perform zeus_lead_uppgifter_538(pid, null, 'https://example.com/integritet', array['provleverantör'], 'Vi har fått ditt meddelande.', '{}');
    raise exception 'släpptes';
  exception when others then
    if sqlerrm <> 'zeus_spärr: 538: ogiltiga_uppgifter (23514)' then raise exception '538: ett öppet projekt tappade ansvarig: %', sqlerrm; end if;
  end;
  for n in 1..3 loop
    begin
      -- Saknat projekt, tom leverantör och för lång text, alla med märket i provadressen.
      perform zeus_lead_uppgifter_538(case when n > 1 then pid end, 'Provansvarig', 'https://example.com/integritet', array[case when n = 2 then ' ' else 'x' end],
        case when n = 3 then repeat('x', 2001) else 'Vi har fått ditt meddelande.' end, array[adress]);
      raise exception 'släpptes';
    exception when others then
      get stacked diagnostics v = pg_exception_detail;
      if sqlerrm <> (array['zeus_spärr: 538: okant_projekt', 'zeus_spärr: 538: ogiltiga_uppgifter (23514)', 'zeus_spärr: 538: ogiltiga_uppgifter (23514)'])[n]
         or coalesce(v, '') <> '' then raise exception '538: uppgifter % gav % (%)', n, sqlerrm, v; end if;
    end;
  end loop;

  -- Felaktigt innehåll ger en fast kod, och innehållet följer inte med i felet.
  for r in select * from (values
      ('formular', 'ref-538-0123456789', marke, adress, 'okänd', marke, 'okand_typ'),
      ('telefon', 'ref-538-0123456789', marke, adress, 'privat', marke, 'okand_kalla'),
      ('formular', marke || '@x', marke, adress, 'privat', marke, 'ogiltigt_id'),
      ('formular', 'ref-538-0123456789', marke, marke, 'privat', marke, 'ogiltig_adress'),
      ('formular', 'ref-538-0123456789', marke, adress || ',b@example.com', 'privat', marke, 'ogiltig_adress'),
      ('formular', 'ref-538-0123456789', repeat(marke, 10), adress, 'privat', marke, 'for_langt_namn'),
      ('formular', 'ref-538-0123456789', marke, adress, 'privat', E' \n\t', 'tom_text'),
      ('formular', 'ref-538-0123456789', marke, adress, 'privat', repeat(marke, 500), 'for_lang_text')) f(kalla, ref, namn, epost, typ, txt, vantat) loop
    begin
      perform zeus_lead_ta_emot_538(pid, r.kalla, r.ref, r.namn, r.epost, r.typ, r.txt);
      raise exception 'släpptes';
    exception when others then
      get stacked diagnostics v = pg_exception_detail;
      if sqlerrm <> 'zeus_spärr: 538: ' || r.vantat or coalesce(v, '') <> '' then raise exception '538: % gav % (%)', r.vantat, sqlerrm, v; end if;
    end;
  end loop;
  -- Ett oväntat fel i skrivningen får inte bära med sig raden.
  alter table zeus_lead_meddelande add constraint prov538 check (text not like 'lackmarke%');
  begin
    perform zeus_lead_ta_emot_538(pid, 'formular', 'ref-538-0123456789', marke, adress, 'privat', marke);
    raise exception 'släpptes';
  exception when others then
    get stacked diagnostics v = pg_exception_detail;
    if sqlerrm <> 'zeus_spärr: 538: kunde_inte_sparas (23514)' or coalesce(v, '') <> '' then raise exception '538: felet blev % (%)', sqlerrm, v; end if;
  end;
  alter table zeus_lead_meddelande drop constraint prov538;
  if exists (select 1 from zeus_lead where project_id = pid) then raise exception '538: ett misslyckat försök lämnade ett lead'; end if;

  -- Har projektet varit öppet når en begäran ägaren även under paus, säljpaus, nödstopp och efter stängning.
  update board_projects set status = 'pausad' where id = pid;
  perform zeus_lead_saljpaus_538(pid, true);
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  perform zeus_lead_lage_538(pid, 'stangt');
  svar := zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456789', marke, '  ' || upper(adress), 'forening', 'radera mina uppgifter ' || marke, marke);
  l := (svar ->> 'lead')::uuid;
  if svar::text ilike '%' || marke || '%' or svar ->> 'nytt' <> 'true' then raise exception '538: svaret är fel: %', svar; end if;
  if (select count(*) from zeus_agarnotis where project_id = pid and ref_id = l and text = 'Ett lead väntar på dig' and last_at is null) <> 1 then
    raise exception '538: ägaren fick ingen notis';
  end if;
  if coalesce(current_setting('zeus.produktforslag_fn', true), '') = '1' then raise exception '538: markören läckte'; end if;
  if (select epost from zeus_lead where id = l) <> adress then raise exception '538: adressen normaliserades inte'; end if;
  if (select prov or samtycke_text is distinct from marke or samtycke_at is null or namn is null from zeus_lead where id = l)
     or (select saljpaus_at is null from zeus_lead_projekt where project_id = pid) then raise exception '538: fälten sparades inte'; end if;
  begin
    perform zeus_lead_uppgifter_538(pid, null, null, null, null, '{}');
    raise exception 'släpptes';
  exception when others then
    if sqlerrm <> 'zeus_spärr: 538: ogiltiga_uppgifter (23514)' then raise exception '538: ett stängt men öppnat projekt tappade uppgifter: %', sqlerrm; end if;
  end;
  begin
    perform zeus_lead_lage_538(pid, 'prov');
    raise exception 'släpptes';
  exception when others then
    if sqlerrm <> 'zeus_spärr: 538: redan_oppnat' then raise exception '538: öppnat projekt till prov: %', sqlerrm; end if;
  end;

  -- Ett svar hamnar i samma dialog bara från samma avsändare, och en oläst notis räcker.
  -- Svaret förnyar kontaktdatumet, så att en pågående dialog inte gallras, och sparar ett nytt samtycke.
  update zeus_lead set senaste_kontakt_at = now() - interval '1 year', samtycke_at = now() - interval '1 year' where id = l;
  perform zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456790', marke, adress, 'okand', 'mer ' || marke, 'nytt ' || marke, l);
  if (select senaste_kontakt_at <> now() or samtycke_at <> now() or samtycke_text <> 'nytt ' || marke from zeus_lead where id = l) then raise exception '538: svaret uppdaterade inte leadet'; end if;
  if (select count(*) from zeus_lead_meddelande where lead_id = l) <> 2 or (select count(*) from zeus_agarnotis where project_id = pid) <> 1 then
    raise exception '538: svaret hamnade fel';
  end if;
  begin
    perform zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456791', marke, 'annan@example.com', 'okand', 'hej', null, l);
    raise exception 'släpptes';
  exception when others then
    if sqlerrm <> 'zeus_spärr: 538: okand_dialog' then raise exception '538: fel avsändare: %', sqlerrm; end if;
  end;

  -- Samma person har skrivit en gång till, och adressen står i provlistan.
  perform zeus_lead_ta_emot_538(pid, 'formular', 'ref-538-0123456795', marke, adress, 'privat', 'igen ' || marke);
  update zeus_lead_projekt set provadresser = array[adress, 'kvar@example.com'] where project_id = pid;

  -- Läckprovet: märket finns bara i registret, och ingenstans efter raderingen.
  for x in 0..1 loop
    felt := '{}';
    for r in select c.oid::regclass as t from pg_class c join pg_namespace s on s.oid = c.relnamespace
              where c.relkind in ('r', 'p', 'm') and s.nspname not in ('pg_catalog', 'information_schema') and s.nspname not like 'pg\_%' loop
      execute format('select count(*) from %s z where z::text ilike %L', r.t, '%' || marke || '%') into n;
      if n > 0 then felt := felt || r.t::text; end if;
    end loop;
    select array_agg(f order by f) into felt from unnest(felt) f;
    if x = 0 then
      if felt is distinct from array['zeus_lead', 'zeus_lead_meddelande', 'zeus_lead_projekt'] then raise exception '538: märket finns i %', felt; end if;
      if zeus_lead_radera_538(pid, l, true) <> 2 or zeus_lead_radera_538(pid, l, true) <> 0 then raise exception '538: raderingen'; end if;
    elsif felt is not null then raise exception '538: märket finns kvar i %', felt;
    end if;
  end loop;
  if (select provadresser from zeus_lead_projekt where project_id = pid) <> array['kvar@example.com'] then raise exception '538: provlistan efter raderingen'; end if;

  -- Raderingen tar bara den personens leads i just det projektet.
  insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
  values ('Prov 538 b', 'Fixtur för prov 538. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov.', 'prov-538b-' || left(md5(random()::text), 6), 'prov')
  returning id into pid2;
  perform zeus_lead_uppgifter_538(pid2, 'Provansvarig', 'https://example.com/integritet', array['x'], 'Vi har fått ditt meddelande.', array['x@example.com']);
  perform zeus_lead_lage_538(pid2, 'prov');
  l := (zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456801', null, 'x@example.com', 'okand', 'a') ->> 'lead')::uuid;
  perform zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456802', null, 'y@example.com', 'okand', 'b');
  perform zeus_lead_ta_emot_538(pid2, 'mejl', 'ref-538-0123456801', null, 'x@example.com', 'okand', 'c');
  if zeus_lead_radera_538(pid, l) <> 1 then raise exception '538: raderingen tog fel antal'; end if;
  select string_agg(d.epost || ':' || d.prov || ':' || (select count(*) from zeus_lead_meddelande m where m.lead_id = d.id), ',' order by d.epost) into v
    from zeus_lead d where d.avidentifierad_at is null;
  if v is distinct from 'x@example.com:true:1,y@example.com:false:1' then raise exception '538: raderingen lämnade %', v; end if;
  if not exists (select 1 from zeus_sparrlista where hash = zeus_sparr_hash(adress) and orsak = 'agaren') then raise exception '538: spärren saknas'; end if;
  begin
    perform zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456792', marke, adress, 'okand', 'igen', null, l);
    raise exception 'släpptes';
  exception when others then
    if sqlerrm <> 'zeus_spärr: 538: okand_dialog' then raise exception '538: raderad dialog: %', sqlerrm; end if;
  end;

  -- Gallringens gräns, köpta leads och nödstopp.
  l := (zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456793', null, adress, 'okand', 'a') ->> 'lead')::uuid;
  l2 := (zeus_lead_ta_emot_538(pid, 'mejl', 'ref-538-0123456794', null, adress, 'okand', 'b') ->> 'lead')::uuid;
  perform zeus_lead_utfall_538(pid, l2, 'nej');
  if (select nej_at is null from zeus_lead where id = l2) then raise exception '538: nej sparades inte'; end if;
  perform zeus_lead_utfall_538(pid, l2, 'kopt');
  -- Strax efter svensk midnatt är det fortfarande gårdagen i UTC.
  for n in 1..3 loop
    -- Den senaste dagen vars sexmånadersdag är före i dag, och dagen därefter.
    select max(d)::date into r from generate_series(idag - 200, idag, '1 day') d where (d::date + interval '6 months')::date < idag;
    update zeus_lead set senaste_kontakt_at = ((r.max + case when n = 2 then 1 else 0 end) + time '00:30') at time zone 'Europe/Stockholm' where id in (l, l2);
    update zeus_installningar set varde = case when n = 1 then 'true' else 'false' end::jsonb where nyckel = 'nodstopp';
    x := zeus_lead_gallra_538();
    if x <> (array[0, 0, 1])[n] then raise exception '538: gallring % tog %', n, x; end if;
  end loop;
  if (select avidentifierad_orsak from zeus_lead where id = l) is distinct from 'gallring' or (select epost from zeus_lead where id = l2) is null then
    raise exception '538: gallringen tog fel lead';
  end if;

  -- Bara ägaren, även med rollen service_role.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  for n in 1..5 loop
    begin
      case n when 1 then perform zeus_lead_uppgifter_538(pid, null, null, null, null, '{}');
             when 2 then perform zeus_lead_lage_538(pid, 'oppet');
             when 3 then perform zeus_lead_saljpaus_538(pid, false);
             when 4 then perform zeus_lead_utfall_538(pid, l2, 'nej');
             else perform zeus_lead_radera_538(pid, l2); end case;
      raise exception 'släpptes';
    exception when others then
      if sqlerrm <> 'zeus_spärr: 538: bara_agaren' then raise exception '538: funktion % utan ägare: %', n, sqlerrm; end if;
    end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
end $prov$;

-- Ägaren läser genom RLS, en annan inloggad ser inget.
set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"annan@example.com"}', true) \g /dev/null
do $$ begin if exists (select 1 from zeus_lead) or exists (select 1 from zeus_lead_meddelande) then raise exception '538: en annan inloggad läser leads'; end if; end $$;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true) \g /dev/null
do $$ begin if not exists (select 1 from zeus_lead) then raise exception '538: ägaren läser inte leads'; end if; end $$;
reset role;

-- Återställningen stoppar medan riktiga leads finns kvar, och ger annars läget före. En andra körning gör inget.
\set ON_ERROR_STOP off
savepoint riktiga;
\set VERBOSITY terse
\o /dev/null
\ir ../../supabase/rollback/538_leadregister.sql
\o
\set ater_stoppade :ERROR
rollback to savepoint riktiga;
\set ON_ERROR_STOP on
\if :ater_stoppade
\else
  do $$ begin raise exception '538: återställningen tog bort riktiga leads'; end $$;
\endif
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true) \g /dev/null
do $$ declare r record; begin for r in select project_id, id from zeus_lead loop perform zeus_lead_radera_538(r.project_id, r.id); end loop; end $$;
\ir ../../supabase/rollback/538_leadregister.sql
\ir ../../supabase/rollback/538_leadregister.sql
do $$
declare v text;
begin
  with efter as (
    select 'f:' || p.oid::regprocedure::text as namn, md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, '') as h
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'r:' || c.oid::regclass::text, c.relkind::text || coalesce(c.relacl::text, '') from pg_class c where c.relnamespace = 'public'::regnamespace
    union all select 'j:' || jobname, schedule || command from cron.job)
  select string_agg(namn, ', ') into v from ((table fore538 except table efter) union all (table efter except table fore538)) d where namn not like '%fore538%';
  if v is not null then raise exception '538: återställningen lämnade skillnader: %', v; end if;
end $$;
rollback;
\echo 538 OK
