-- 539: rätt lärdom till rätt mottagare. Kräver 456, 534 och 535 i basen. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
create temp table fore539 on commit drop as
  select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
\ir ../../supabase/migrations/539_projektminne.sql

do $prov$
declare
  v text; a uuid; b uuid; pl1 uuid; pl2 uuid; plb uuid; ny uuid; rattad uuid; t uuid; m uuid; l text;
begin
  if current_database() !~ '^zeus_selftest_' then raise exception 'Kräver testdatabas'; end if;
  -- Bara de namngivna källorna är bytta, med samma rättigheter.
  select string_agg(x.fn, ',' order by x.fn) into v from (
    select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    except select fn, h, acl from fore539) x where x.fn !~ '_539\(';
  if v is distinct from 'zeus_bygg_lardomar(uuid,integer,uuid),zeus_byggorder_mal(uuid),zeus_selftest_projektlardomar_456()' then
    raise exception '539: ändrade %', v;
  end if;
  select string_agg(x.fn, ',') into v from fore539 x join pg_proc p on p.oid::regprocedure::text = x.fn
   where coalesce(p.proacl::text, '') <> x.acl;
  if v is not null then raise exception '539: rättigheter ändrade %', v; end if;

  -- Två projekt. Provet gäller urvalet, så spärrarna för nya ordrar är av i transaktionen.
  set local session_replication_role = replica;
  insert into board_projects (name, thesis, status, phase) values ('Prov 539 a', 'Syntetisk tes.', 'aktiv', 'Validering') returning id into a;
  insert into board_projects (name, thesis, status, phase) values ('Prov 539 b', 'Syntetisk tes.', 'aktiv', 'Validering') returning id into b;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (a, 1, '[{"nr":1}]', 10, repeat('a', 64), 'ersatt', 'Prov 539, äldre plan.', now()) returning id into pl1;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (a, 2, '[{"nr":1}]', 10, repeat('b', 64), 'godkand', 'Prov 539, ny plan.', now()) returning id into pl2;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (b, 1, '[{"nr":1}]', 10, repeat('c', 64), 'godkand', 'Prov 539, annat projekt.', now()) returning id into plb;
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall, uppdaterad_at)
  select x.pl, x.pr, x.del, x.f, 'Del', 'Prov av minnet 539.', array['klart'], x.sok, 10, x.st, x.u, now() - x.dagar * interval '1 day'
    from (values
      (pl1, a, 1, 0, array['api/pris.js'], 'underkand', 'Granskaren: Sakfel: api/pris.js: beloppen är i ören', 30),
      (pl1, a, 2, 0, array['om.html'], 'stoppad', 'K1 stoppar publicering. avsändare /om, målytor', 20),
      (pl1, a, 8, 0, array['index.html'], 'underkand', 'K1 stoppar publicering. extern länk, målytor', 25),
      (pl1, a, 3, 0, array['api/pris.js'], 'stoppad', 'Byggaren stoppade (424): filen får inte ändras', 19),
      (pl1, a, 4, 0, array['api/pris.js'], 'stoppad', 'Granskningshinder (365): ingen modell kunde granska', 2),
      (pl1, a, 5, 0, array['api/pris.js'], 'stoppad', 'Planen ersattes av version 2.', 1),
      (pl1, a, 6, 0, array['db/12_upp.sql'], 'underkand', 'Granskaren: Sakfel: db/12_upp.sql: går inte att köra två gånger', 18),
      (pl2, a, 7, 0, array['docs/annat.md'], 'underkand', 'Granskaren: Sakfel: docs/annat.md: fel rubrik', 0),
      (plb, b, 1, 0, array['api/pris.js'], 'underkand', 'Granskaren: Sakfel: api/pris.js: hemligt i projekt b', 0)
    ) x(pl, pr, del, f, sok, st, u, dagar);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
    values (pl2, a, 1, 'Del 1', 'Räkna ut priset.', array['klart'], array['api/pris.js'], 10, 'planerad') returning id into ny;

  -- Samma delnummer i en äldre plan når fram. Beställningsfel, driftfel, andra filer och andra projekt gör det inte.
  if zeus_byggarens_lardomar_539(ny) is distinct from '- Granskaren: Sakfel: api/pris.js: beloppen är i ören' then
    raise exception '539: byggaren fick %', zeus_byggarens_lardomar_539(ny);
  end if;
  if strpos(zeus_byggorder_mal(ny), E'\n\nLärdomar från tidigare ordrar i projektet:\n- Granskaren: Sakfel: api/pris.js: beloppen är i ören') = 0 then
    raise exception '539: lärdomen saknas i uppdraget';
  end if;
  update zeus_byggorder set sokvagar = array['db/601_upp.sql'] where id = ny;
  if zeus_byggarens_lardomar_539(ny) not like '%går inte att köra två gånger' then raise exception '539: samma sorts fil'; end if;
  update zeus_byggorder set sokvagar = array['kontakt.html'] where id = ny;
  if zeus_byggarens_lardomar_539(ny) is distinct from '- K1 stoppar publicering. avsändare /om, målytor' then raise exception '539: K1 för en sida'; end if;
  update zeus_byggorder set sokvagar = array['server/ny.js'] where id = ny;
  if zeus_byggarens_lardomar_539(ny) is not null or strpos(zeus_byggorder_mal(ny), 'Lärdomar från') > 0 then
    raise exception '539: en order utan passande lärdom ska inte få någon';
  end if;
  -- Samma del i samma plan undantas: dess förra försök står redan i målet.
  update zeus_byggorder set sokvagar = array['api/pris.js'], plan_id = pl1, forsok = 1 where id = ny;
  if zeus_byggarens_lardomar_539(ny) is not null then raise exception '539: egen del'; end if;
  update zeus_byggorder set plan_id = pl2, forsok = 0 where id = ny;

  -- Planeraren: K1 en gång, sedan beställningsfelet, aldrig driftfel eller annat projekt.
  l := zeus_bygg_lardomar(a, 5);
  if split_part(l, E'\n', 1) <> '- K1 stoppar publicering. avsändare /om, målytor'
     or split_part(l, E'\n', 2) <> '- Byggaren stoppade (424): filen får inte ändras'
     or l ~ '365|Planen ersattes|projekt b' or (select count(*) from regexp_split_to_table(l, E'\n')) <> 5 then
    raise exception '539: planeraren fick %', l;
  end if;

  -- Gamla beställningsfel tränger inte ut nya sakfel: högst två går före.
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall, uppdaterad_at)
    select pl1, a, 9 + n, 'Del', 'Prov av minnet 539.', array['klart'], array['x.js'], 10, 'stoppad',
           'Byggaren stoppade (424): gammalt krav ' || n, now() - interval '60 days' - n * interval '1 day' from generate_series(1, 6) n;
  l := zeus_bygg_lardomar(a, 5);
  if (select count(*) from regexp_matches(l, 'Byggaren stoppade', 'g')) <> 2 or l !~ 'fel rubrik' or l !~ 'två gånger' then
    raise exception '539: gamla beställningsfel trängde ut nya sakfel: %', l;
  end if;

  -- Filträff: mönster räknas, och gemensamma filer bara när felet nämner dem.
  if zeus_filtraff_539(array['api/*'], array['api/pris.js'], null) <> 3 or zeus_filtraff_539(array['api/pris.js'], array['api/*'], null) <> 3
     or zeus_filtraff_539(array['api/'], array['api/pris.js'], null) <> 3 or zeus_filtraff_539(array['api/'], array['apix/pris.js'], null) <> 0
     or zeus_filtraff_539(array['a_b.js'], array['axb.js'], null) <> 0 or zeus_filtraff_539(array['*'], array['api/pris.js'], null) <> 0
     or zeus_filtraff_539(array['.vercelignore', 'a.js'], array['.vercelignore', 'b.js'], 'Granskaren: Sakfel: b.js: fel') <> 0
     or zeus_filtraff_539(array['.vercelignore', 'a.js'], array['.vercelignore'], 'Granskaren: Sakfel: .vercelignore: fel') <> 3 then
    raise exception '539: filträffen';
  end if;
  foreach v in array array['app/page.tsx', '*'] loop
    update zeus_byggorder set sokvagar = array[v] where id = ny;
    if zeus_byggarens_lardomar_539(ny) is distinct from '- K1 stoppar publicering. avsändare /om, målytor' then raise exception '539: K1 för %', v; end if;
  end loop;

  -- Högst tre, närmast först, även när något mindre nära är nyare.
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall, uppdaterad_at)
    select pl1, a, 15 + n, 'Del', 'Prov av minnet 539.', array['klart'], array['lib/' || n || '.js'], 10, 'underkand',
           'Granskaren: Sakfel: lib/' || n || '.js: fel nummer ' || n, now() - n * interval '1 day' from generate_series(1, 4) n;
  update zeus_byggorder set sokvagar = array['lib/4.js'] where id = ny;
  l := zeus_byggarens_lardomar_539(ny);
  if (select count(*) from regexp_split_to_table(l, E'\n')) <> 3 or split_part(l, E'\n', 1) not like '%fel nummer 4' then raise exception '539: antal och ordning: %', l; end if;
  update zeus_byggorder set sokvagar = array['api/pris.js', '.vercelignore'] where id = ny;

  -- Arbetssätt: bara ur en rättning av ett byggfel som granskaren godkände utan sakfel.
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall)
    select pl1, a, 1, 1, id, 'Del', 'Rättning av felet i prisräkningen.', klart_nar, array['api/pris.js', '.vercelignore'], 10, 'godkand', 'CI grön och granskaren fann inget sakfel: bra.'
      from zeus_byggorder where plan_id = pl1 and del_nr = 1 and forsok = 0 returning id into rattad;
  if zeus_byggarens_lardomar_539(ny) ~ 'Fungerade' then raise exception '539: obekräftat arbetssätt visas'; end if;
  foreach v in array array['status = ''granskas''', 'foregaende = null', 'utfall = ''CI grön; granskningen kunde inte genomföras''',
      'foregaende = (select id from zeus_byggorder where utfall like ''Granskningshinder%ingen modell kunde%'' limit 1)'] loop
    begin
      execute 'update zeus_byggorder set ' || v || ' where id = $1' using rattad;
      perform zeus_projektlardom_spara_539(rattad, 'Räkna i ören och dela med 100 sist.');
      raise exception '539: sparades trots %', v;
    exception when others then if sqlerrm not like '%ingen godkänd rättning%' then raise; end if; end;
  end loop;
  begin perform zeus_projektlardom_spara_539(rattad, 'för kort'); raise exception '539: kort text sparades';
  exception when others then if sqlerrm not like '%20–250%' then raise; end if; end;
  if not zeus_projektlardom_spara_539(rattad, E'Räkna i ören\noch dela med 100 sist.')
     or zeus_projektlardom_spara_539(rattad, 'En annan text som inte ska ersätta.') then raise exception '539: sparas en gång'; end if;
  if strpos(zeus_byggarens_lardomar_539(ny), '- Fungerade: Räkna i ören och dela med 100 sist.') = 0 then raise exception '539: arbetssättet saknas'; end if;

  -- Motbevis. Varje rad ändrar en sak: bara ett sakfel som nämner filen, i ett bygge som startade efteråt, räknas.
  t := gen_random_uuid();
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall, task_id)
    values (pl2, a, 9, 'Del', 'Prov av motbevis 539.', array['klart'], array['api/pris.js', '.vercelignore', 'karta.js'], 10, 'stoppad',
            'Granskaren: Sakfel: api/pris.js: avrundar fel', t) returning id into m;
  insert into zeus_moln_korningar (task_id, forsok, status, startad_at, byggorder_id) values (t, 0, 'klar', now() + interval '1 second', m);
  if zeus_byggarens_lardomar_539(ny) ~ 'Fungerade' then raise exception '539: motbevisat arbetssätt visas'; end if;
  foreach v in array array['zeus_byggorder set utfall = ''Granskningshinder (365): api/pris.js''', 'zeus_byggorder set utfall = ''Granskaren: Sakfel: karta.js: laddar inte''',
      'zeus_byggorder set status = ''godkand''', 'zeus_byggorder set project_id = ''' || b || '''', 'zeus_byggorder set sokvagar = array[''karta.js'', ''.vercelignore'']',
      'zeus_moln_korningar set startad_at = now() - interval ''1 day'''] loop
    begin
      execute 'update ' || v || ' where ' || case when v like 'zeus_moln%' then 'byggorder_id' else 'id' end || ' = $1' using m;
      if zeus_byggarens_lardomar_539(ny) ~ 'Fungerade' then raise exception 'visas'; end if;
      raise exception '539: räknades som motbevis: %', v;
    exception when others then if sqlerrm <> 'visas' then raise; end if; end;
  end loop;
  -- Nya databasändringar har alltid nya nummer, och en order kan ha mönster. Motbeviset ska gälla även där.
  for v, l in values ('db/12_upp.sql', 'db/601_upp.sql'), ('api/*', 'api/x.js') loop
    update zeus_byggorder set sokvagar = array[v] where id = rattad;
    update zeus_byggorder set sokvagar = array[l], utfall = 'Granskningshinder (365): ingen modell' where id = m;
    update zeus_byggorder set sokvagar = array[l] where id = ny;
    if zeus_byggarens_lardomar_539(ny) !~ 'Fungerade' then raise exception '539: arbetssättet saknas för %', l; end if;
    update zeus_byggorder set utfall = 'Granskaren: Sakfel: ' || l || ': blev fel' where id = m;
    if zeus_byggarens_lardomar_539(ny) ~ 'Fungerade' then raise exception '539: motbeviset missar %', l; end if;
  end loop;
  update zeus_byggorder set sokvagar = array['api/pris.js', '.vercelignore'] where id in (rattad, ny);
  delete from zeus_moln_korningar where byggorder_id = m;
  delete from zeus_byggorder where id = m;
  if not zeus_projektlardom_aterkalla_539(rattad, 'Gäller inte längre efter bytet.') or zeus_projektlardom_aterkalla_539(rattad, 'Gäller inte längre.') then
    raise exception '539: återkallas en gång'; end if;
  if zeus_byggarens_lardomar_539(ny) ~ 'Fungerade' then raise exception '539: återkallat arbetssätt visas'; end if;
  if zeus_byggarens_lardomar_539(ny) is null then raise exception '539: fellärdomen ska vara kvar'; end if;

  -- 535 jämför summan av samma text som byggaren får.
  if (select count(*) filter (where ok) from zeus_selftest_byggkvitto_535()) <> 2 then raise exception '539: 535 är röd'; end if;
  if (select count(*) filter (where ok) from zeus_selftest_projektminne_539()) <> 4 then raise exception '539: självtestet är rött'; end if;
  set local session_replication_role = origin;
end $prov$;

do $nekad$
declare n int := 0;
begin
  set local role authenticated;
  begin perform public.zeus_projektlardom_spara_539(gen_random_uuid(), repeat('x', 30)); exception when insufficient_privilege then n := n + 1; end;
  begin perform public.zeus_byggarens_lardomar_539(gen_random_uuid()); exception when insufficient_privilege then n := n + 1; end;
  -- Tabellen har en rad, men bara ägaren ser den. En inloggad utan roll i token får inte heller spara.
  if (select count(*) from public.zeus_projektlardom) <> 0 then raise exception '539: en annan inloggad läser minnet'; end if;
  reset role;
  if (select count(*) from public.zeus_projektlardom) <> 1 then raise exception '539: provraden saknas'; end if;
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  begin perform public.zeus_projektlardom_spara_539(gen_random_uuid(), repeat('x', 30)); raise exception '539: fel roll sparade';
  exception when others then if sqlerrm not like '%bara Zeus granskning%' then raise; end if; end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.role', '', true);
  if n <> 2 then raise exception '539: inloggad roll nekades % av 2', n; end if;
end $nekad$;

\ir ../../supabase/rollback/539_projektminne.sql
do $ater$
declare v text;
begin
  select string_agg(coalesce(f.fn, n.fn), ',') into v from fore539 f full join (
    select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f') n using (fn)
   where f.h is distinct from n.h or f.acl is distinct from n.acl;
  if v is not null or to_regclass('public.zeus_projektlardom') is not null then raise exception '539: återställningen ändrade %', v; end if;
end $ater$;
\ir ../../supabase/migrations/539_projektminne.sql
rollback;
\echo '539 OK: urval, mottagare, arbetssätt, motbevis, återkallelse och återställning'
