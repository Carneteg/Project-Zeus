-- 344: registret zeus_fraga_giltighet (341) lagrar giltighets- och efterfunktionen som text i stället för regprocedure.
--
-- Underlag: 341 installerades i drift 2026-11-20 (version 20261120145254, självtest 15/15), men körningen stoppade på
-- advisors: 25/0/162/1 (+2 övriga) mot väntat 23/0/162/1. De två övriga är unsupported_reg_types (WARN) för kolumnerna
-- funktion och efter, som är regprocedure; sådana kolumner blockerar pg_upgrade. De två nya rls_enabled_no_policy (INFO)
-- för zeus_fraga_giltighet och zeus_halsa_logg är samma mönster som de andra privata tabellerna och står kvar.
-- Tobias 2026-11-20: "Behåll 341, rätta med 344 (Rekommenderas)".
--
-- 1. zeus_fraga_giltighet.funktion och .efter blir text, med signaturen i den form PostgreSQL skriver den
--    (funktion::regprocedure::text, till exempel 'zeus_fraga_giltig_cockpit272_341(uuid)').
-- 2. zeus_fraga_giltighet_upplos_344(text) löser upp texten med to_regprocedure vid körning och godtar bara en funktion
--    som tar exakt en uuid och returnerar text (samma krav som 341:s trigger); annars null. En text som inte går att
--    tolka ger null, inte ett fel.
-- 3. Kontrolltriggern zeus_fraga_giltighet_kontroll_341 nekar en rad vars funktion eller efterfunktion inte löser upp
--    till en sådan funktion (samma meddelande som i 341), och skriver texten i PostgreSQL:s form.
-- 4. zeus_fraga_stada löser upp funktionen vid varje anrop och anropar den med format('select %s($1)', ...). En
--    funktion som saknas eller har fått fel signatur behandlas som ett fel i producenten, som i 341: händelsen
--    halsa_fel loggas, frågan räknas som "gäller" och de andra producenterna prövas ändå. Allt annat är 341:s text.
-- Självtest zeus_selftest_giltighet_text_344 (5 delar, rullas tillbaka; del 5 kör 341:s självtest, 15/15).
-- Inga nya tabeller, inga nya rättigheter (hjälpfunktionen och självtestet kan inte köras av någon API-roll),
-- inga ändrade rader utom registrets kolumntyp. 341:s självtest ändras inte; det är grönt med text (tests/db/giltighet_344.sh).
-- Källkontroll före allt: de två ersatta funktionerna har driftens (341:s) md5 och kolumnerna är regprocedure, eller så
-- är allt redan 344:s; annars stannar migrationen innan något ändras (granskningen av 3f4ac96a, M1).
-- Kräver 341. Prov tests/db/giltighet_344.sh. Återställning: supabase/rollback/344_giltighet_text.sql.

-- ================================================================ kontroll överst, innan något skapas
do $ordning344$
begin
  if to_regclass('zeus_fraga_giltighet') is null or to_regprocedure('zeus_fraga_stada(integer)') is null
     or to_regprocedure('zeus_fraga_giltighet_kontroll_341()') is null
     or to_regprocedure('zeus_selftest_halsa_341()') is null then
    raise exception '344 kräver 341 (zeus_fraga_giltighet, zeus_fraga_stada och självtestet). Ingenting ändrat.';
  end if;
end $ordning344$;

-- ================================================================ källkontroll (före allt; inget ändras vid ett stopp)
-- De två funktioner som skrivs över har driftens md5(pg_get_functiondef) (341, lästa med SELECT i drift 2026-11-21,
-- lika med 341 i en PG16-kedja) och kolumnerna är regprocedure, eller så är allt redan 344:s (en andra körning).
-- Upplösningen och självtestet har 344:s källa om de finns. Annars stannar migrationen innan något ändras.
do $kalla344$
declare
  k text;
  s text;
  typer text;
begin
  select md5(pg_get_functiondef(p.oid)) into k from pg_proc p where p.oid = to_regprocedure('public.zeus_fraga_giltighet_kontroll_341()');
  select md5(pg_get_functiondef(p.oid)) into s from pg_proc p where p.oid = to_regprocedure('public.zeus_fraga_stada(integer)');
  select string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' order by a.attname) into typer
    from pg_attribute a where a.attrelid = to_regclass('public.zeus_fraga_giltighet') and a.attname in ('funktion', 'efter')
     and not a.attisdropped;
  if not ((k = 'da8dc7a09f10830470aa6969fb18bcae' and s = 'cc9ed2e3251b12b12058861f5b5953d9'
           and typer = 'efter:regprocedure,funktion:regprocedure')
          or (k = 'd71187f705bf961f4a7060a57273e268' and s = 'fa233d5073d59558788b97729f469d6f'
              and typer = 'efter:text,funktion:text')) then
    raise exception 'zeus_spärr: 344: okänd källa (zeus_fraga_giltighet_kontroll_341 md5 %, zeus_fraga_stada md5 %, kolumner %); ingenting ändrat',
      k, s, coalesce(typer, '-');
  end if;
  if to_regprocedure('public.zeus_fraga_giltighet_upplos_344(text)') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_fraga_giltighet_upplos_344(text)'))
         is distinct from 'e97eb732d8c2ded0cfbc0ea485631401' then
    raise exception 'zeus_spärr: 344: okänd källa för zeus_fraga_giltighet_upplos_344(text); ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_giltighet_text_344()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_giltighet_text_344()'))
         is distinct from '32773180258500dbe5318bffdcc1f813' then
    raise exception 'zeus_spärr: 344: okänd källa för zeus_selftest_giltighet_text_344(); ingenting ändrat';
  end if;
end $kalla344$;

-- ================================================================ upplösningen
-- Den giltiga funktionen bakom texten, eller null: saknas, fel signatur eller text som inte går att tolka.
create or replace function zeus_fraga_giltighet_upplos_344(p_text text)
returns regprocedure language plpgsql stable set search_path = public as $$
declare
  f regprocedure;
begin
  begin
    f := to_regprocedure(p_text);
  exception when others then
    return null;
  end;
  if f is null or not exists (select 1 from pg_proc p where p.oid = f::oid
                                and p.prorettype = 'text'::regtype and p.pronargs = 1 and p.proargtypes[0] = 'uuid'::regtype
                                and p.prokind = 'f' and not p.proretset) then
    return null;
  end if;
  return f;
end $$;
revoke all on function zeus_fraga_giltighet_upplos_344(text) from public, anon, authenticated, service_role;

-- ================================================================ kontrolltriggern
-- Funktionen ska ta exakt en uuid och returnera text. Texten skrivs i PostgreSQL:s form.
create or replace function zeus_fraga_giltighet_kontroll_341()
returns trigger language plpgsql set search_path = public as $$
declare
  f regprocedure;
begin
  f := zeus_fraga_giltighet_upplos_344(new.funktion);
  if f is null then
    raise exception 'zeus_spärr: giltighetsfunktionen % ska ta en uuid och returnera text (341)', new.funktion;
  end if;
  new.funktion := f::text;
  if new.efter is not null then
    f := zeus_fraga_giltighet_upplos_344(new.efter);
    if f is null then
      raise exception 'zeus_spärr: efterfunktionen % ska ta en uuid och returnera text (341)', new.efter;
    end if;
    new.efter := f::text;
  end if;
  return new;
end $$;
revoke all on function zeus_fraga_giltighet_kontroll_341() from public, anon, authenticated, service_role;

-- ================================================================ kolumnerna
alter table zeus_fraga_giltighet
  alter column funktion type text using funktion::regprocedure::text,
  alter column efter type text using efter::regprocedure::text;

-- ================================================================ städningen
-- Prövar varje väntande fråga utan svar mot registret, äldst först. En producent som felar loggas (halsa_fel) och
-- räknas som "gäller"; de andra prövas ändå. En funktion som saknas eller har fel signatur räknas som ett fel (344).
create or replace function zeus_fraga_stada(p_max int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_max int := least(greatest(coalesce(p_max, zeus_beteende_tal('halsa.max_stadade_per_svep', 50)), 0), 500);
  q record;
  g record;
  f regprocedure;
  v text;
  e text;
  n int := 0;
  ut jsonb := '[]'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus städar beslutskön';
  end if;
  -- En fråga som en annan transaktion har låst hoppas över och prövas vid nästa svep, så att svepet aldrig väntar på
  -- ett ägarsvar. no key update krockar inte med främmande nycklar som pekar på frågan.
  for q in select b.id from zeus_agarbeslut b where b.status = 'vantar' and b.svar is null
            order by b.skapad_at, b.id for no key update of b skip locked loop
    exit when n >= v_max;
    v := null;
    for g in select x.producent, x.funktion, x.efter from zeus_fraga_giltighet x where x.aktiv order by x.ordning, x.producent loop
      begin
        f := zeus_fraga_giltighet_upplos_344(g.funktion);
        if f is null then
          raise exception 'giltighetsfunktionen % finns inte eller tar inte en uuid och returnerar text (344)', g.funktion
            using errcode = '42883';
        end if;
        execute format('select %s($1)', f::regproc) into v using q.id;
      exception when others then
        v := null;
        insert into agent_events (event_type, data)
        values ('halsa_fel', jsonb_build_object('del', 'stadning', 'producent', g.producent, 'fraga', q.id,
                                                'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
      if v is not null then
        update zeus_agarbeslut
           set status = 'inaktuell', verkstalld_at = now(),
               resultat = left('Inaktuell (341, ' || g.producent || '): ' || v, 2000)
         where id = q.id and status = 'vantar' and svar is null;
        if found then
          n := n + 1;
          e := null;
          if g.efter is not null then
            begin
              f := zeus_fraga_giltighet_upplos_344(g.efter);
              if f is null then
                raise exception 'efterfunktionen % finns inte eller tar inte en uuid och returnerar text (344)', g.efter
                  using errcode = '42883';
              end if;
              execute format('select %s($1)', f::regproc) into e using q.id;
            exception when others then
              insert into agent_events (event_type, data)
              values ('halsa_fel', jsonb_build_object('del', 'efter', 'producent', g.producent, 'fraga', q.id,
                                                      'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
            end;
          end if;
          ut := ut || jsonb_build_object('fraga', q.id, 'producent', g.producent, 'orsak', left(v, 300), 'efter', e);
        end if;
        exit;
      end if;
    end loop;
  end loop;
  return jsonb_build_object('stadade', n, 'fragor', ut);
end $$;
revoke all on function zeus_fraga_stada(int) from public, anon, authenticated;
grant execute on function zeus_fraga_stada(int) to service_role;

-- ================================================================ registrets rader löser upp
do $rader344$
declare
  r record;
begin
  for r in select * from zeus_fraga_giltighet loop
    if zeus_fraga_giltighet_upplos_344(r.funktion) is null or r.funktion <> zeus_fraga_giltighet_upplos_344(r.funktion)::text
       or (r.efter is not null and (zeus_fraga_giltighet_upplos_344(r.efter) is null
                                    or r.efter <> zeus_fraga_giltighet_upplos_344(r.efter)::text)) then
      raise exception '344: registrets rad % löser inte upp (% / %)', r.producent, r.funktion, coalesce(r.efter, '-');
    end if;
  end loop;
end $rader344$;

-- ================================================================ självtestet
-- Varje del körs i en deltransaktion som alltid rullas tillbaka. Provets funktioner ligger i pg_temp och slås upp med
-- to_regprocedure vid körning, så att självtestet kan köras två gånger i samma transaktion (torrkörningens mönster).
create or replace function zeus_selftest_giltighet_text_344()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  namn text[] := array[
    '1. typerna: zeus_fraga_giltighet.funktion och .efter är text, och tabellen har ingen reg*-kolumn',
    '2. registret: fyra aktiva producenter, varje funktion och efterfunktion löser upp till en funktion (uuid) -> text och står i PostgreSQL:s form',
    '3. triggern: fel signatur, saknad funktion, text som inte går att tolka, null och en felaktig efterfunktion nekas, också vid update; en giltig text skrivs i PostgreSQL:s form',
    '4. svepet: en producent med text gör frågan inaktuell och kör efterfunktionen; en funktion som tagits bort eller bytt returtyp loggas som halsa_fel och stoppar inte de andra',
    '5. 341:s självtest är grönt (15/15)'];
  fel text[] := array_fill(null::text, array[5]);
  i int;
  q uuid;
  r jsonb;
  t text;
  rad record;
  rulla text := 'självtest 344: rullas tillbaka';
begin
  -- 1
  begin
    if (select format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'zeus_fraga_giltighet'::regclass
         and attname = 'funktion' and not attisdropped) is distinct from 'text'
       or (select format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'zeus_fraga_giltighet'::regclass
            and attname = 'efter' and not attisdropped) is distinct from 'text' then
      fel[1] := 'kolumnerna är inte text';
    elsif exists (select 1 from pg_attribute x join pg_type y on y.oid = x.atttypid
                   where x.attrelid = 'zeus_fraga_giltighet'::regclass and x.attnum > 0 and not x.attisdropped
                     and y.typnamespace = 'pg_catalog'::regnamespace and y.typname like 'reg%') then
      fel[1] := 'tabellen har en reg*-kolumn';
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2
  begin
    if (select array_agg(producent order by ordning) from zeus_fraga_giltighet where aktiv)
       is distinct from array['cockpit272', 'stoppvakt_nasta_steg', 'nyckel_utredning', 'utredning269'] then
      fel[2] := 'registret: ' || coalesce((select string_agg(producent, ',' order by ordning) from zeus_fraga_giltighet), 'tomt');
    else
      for rad in select * from zeus_fraga_giltighet loop
        if zeus_fraga_giltighet_upplos_344(rad.funktion) is null
           or rad.funktion <> zeus_fraga_giltighet_upplos_344(rad.funktion)::text
           or (rad.efter is not null and (zeus_fraga_giltighet_upplos_344(rad.efter) is null
                                          or rad.efter <> zeus_fraga_giltighet_upplos_344(rad.efter)::text)) then
          fel[2] := coalesce(fel[2] || '; ', '') || rad.producent || ' löser inte upp: ' || rad.funktion || ' / ' || coalesce(rad.efter, '-');
        end if;
      end loop;
      if fel[2] is null and (select efter from zeus_fraga_giltighet where producent = 'nyckel_utredning')
                            is distinct from 'zeus_fraga_efter_nyckel_341(uuid)' then
        fel[2] := 'nyckel_utredning saknar sin efterfunktion';
      end if;
    end if;
  exception when others then fel[2] := sqlerrm;
  end;

  -- 3
  begin
    foreach t in array array['zeus_halsa_rubrik(text)', 'zeus_finns_inte_344(uuid)', 'zeus_fraga_stada(integer)',
                             'zeus_fraga_giltig_cockpit272_341(uuid); drop table zeus_arende', '(((', ''] loop
      begin
        insert into zeus_fraga_giltighet (producent, funktion, beskrivning) values ('prov_344', t, 'Prov för 344.');
        fel[3] := coalesce(fel[3] || '; ', '') || '"' || t || '" godtogs';
      exception when others then
        if sqlerrm not like '%ska ta en uuid och returnera text%' then
          fel[3] := coalesce(fel[3] || '; ', '') || '"' || t || '": ' || sqlerrm;
        end if;
      end;
    end loop;
    begin
      insert into zeus_fraga_giltighet (producent, funktion, beskrivning) values ('prov_344', null, 'Prov för 344.');
      fel[3] := coalesce(fel[3] || '; ', '') || 'null godtogs';
    exception when others then
      if sqlerrm not like '%ska ta en uuid och returnera text%' then fel[3] := coalesce(fel[3] || '; ', '') || 'null: ' || sqlerrm; end if;
    end;
    begin
      insert into zeus_fraga_giltighet (producent, funktion, efter, beskrivning)
      values ('prov_344', 'zeus_fraga_giltig_utredning269_341(uuid)', 'zeus_halsa_rubrik(text)', 'Prov för 344.');
      fel[3] := coalesce(fel[3] || '; ', '') || 'en efterfunktion med fel signatur godtogs';
    exception when others then
      if sqlerrm not like '%efterfunktionen % ska ta en uuid och returnera text%' then fel[3] := coalesce(fel[3] || '; ', '') || 'efter: ' || sqlerrm; end if;
    end;
    begin
      update zeus_fraga_giltighet set funktion = 'zeus_finns_inte_344(uuid)' where producent = 'cockpit272';
      fel[3] := coalesce(fel[3] || '; ', '') || 'en update till en saknad funktion godtogs';
    exception when others then
      if sqlerrm not like '%ska ta en uuid och returnera text%' then fel[3] := coalesce(fel[3] || '; ', '') || 'update: ' || sqlerrm; end if;
    end;
    insert into zeus_fraga_giltighet (producent, funktion, efter, beskrivning)
    values ('prov_344', 'public.zeus_fraga_giltig_utredning269_341( uuid )', 'PUBLIC.zeus_fraga_efter_nyckel_341(UUID)', 'Prov för 344.');
    if (select funktion || ' ' || efter from zeus_fraga_giltighet where producent = 'prov_344')
       is distinct from 'zeus_fraga_giltig_utredning269_341(uuid) zeus_fraga_efter_nyckel_341(uuid)' then
      fel[3] := coalesce(fel[3] || '; ', '') || 'en giltig text skrevs som ' || (select funktion || ' ' || coalesce(efter, '-') from zeus_fraga_giltighet where producent = 'prov_344');
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); end if;
  end;

  -- 4
  begin
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Självtest 344: svep', 'Prov för 344.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'selftest344:svep', 'nyckel')
    returning id into q;
    -- Kategori nyckel, som 341:s självtest: en fråga i kategorin ovrigt routas bort vid insert (253). Bara provets fråga:
    -- producenterna svarar null för alla andra.
    execute format($f$create function pg_temp.selftest_344_byter(p uuid) returns text language sql as 'select case when p = ''%s''::uuid then ''byter'' end'$f$, q);
    execute format($f$create function pg_temp.selftest_344_saknas(p uuid) returns text language sql as 'select case when p = ''%s''::uuid then ''saknas'' end'$f$, q);
    execute format($f$create function pg_temp.selftest_344_ja(p uuid) returns text language sql as 'select case when p = ''%s''::uuid then ''provets orsak'' end'$f$, q);
    create function pg_temp.selftest_344_efter(p uuid) returns text language sql as 'select ''efter körd''';
    insert into zeus_fraga_giltighet (producent, ordning, funktion, beskrivning) values
      ('prov_byter', 1, 'pg_temp.selftest_344_byter(uuid)', 'Prov för 344.'),
      ('prov_saknas', 2, 'pg_temp.selftest_344_saknas(uuid)', 'Prov för 344.');
    insert into zeus_fraga_giltighet (producent, ordning, funktion, efter, beskrivning) values
      ('prov_ja', 3, 'pg_temp.selftest_344_ja(uuid)', 'pg_temp.selftest_344_efter(uuid)', 'Prov för 344.');
    if (select funktion from zeus_fraga_giltighet where producent = 'prov_ja') not like 'pg\_temp\_%.selftest\_344\_ja(uuid)' then
      fel[4] := 'texten för en funktion i pg_temp: ' || (select funktion from zeus_fraga_giltighet where producent = 'prov_ja');
    end if;
    -- Efter registreringen: en funktion tas bort, en annan byter returtyp (samma namn och argument).
    drop function pg_temp.selftest_344_saknas(uuid);
    drop function pg_temp.selftest_344_byter(uuid);
    create function pg_temp.selftest_344_byter(p uuid) returns boolean language sql as 'select true';
    r := zeus_fraga_stada(500);
    if fel[4] is null and (select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q)
                          is distinct from 'inaktuell Inaktuell (341, prov_ja): provets orsak' then
      fel[4] := 'frågan: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q), 'saknas');
    elsif fel[4] is null and not exists (select 1 from jsonb_array_elements(r -> 'fragor') x
                                          where x ->> 'fraga' = q::text and x ->> 'efter' = 'efter körd') then
      fel[4] := 'efterfunktionen kördes inte: ' || left(r::text, 300);
    elsif fel[4] is null and (select count(*) from agent_events where event_type = 'halsa_fel' and data ->> 'fraga' = q::text
                                and data ->> 'del' = 'stadning' and data ->> 'sqlstate' = '42883'
                                and data ->> 'producent' in ('prov_byter', 'prov_saknas')) <> 2 then
      fel[4] := 'den borttagna och den bytta funktionen loggades inte: '
                || coalesce((select string_agg(data::text, ' | ') from agent_events where event_type = 'halsa_fel' and data ->> 'fraga' = q::text), 'inga');
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
  end;

  -- 5
  begin
    select count(*) filter (where x.ok) || '/' || count(*) || coalesce(': ' || string_agg(case when not x.ok then x.test || ': ' || x.detalj end, ' | '), '')
      into t from zeus_selftest_halsa_341() x;
    if t <> '15/15' then
      fel[5] := '341:s självtest ' || t;
    end if;
  exception when others then fel[5] := sqlerrm;
  end;

  for i in 1 .. 5 loop
    test := namn[i]; ok := fel[i] is null; detalj := coalesce(fel[i], 'ok');
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_giltighet_text_344() from public, anon, authenticated, service_role;

-- ================================================================ efterkontroll: självtestet ska vara grönt
do $efter344$
declare
  st record;
begin
  select count(*) as alla, count(*) filter (where ok) as gron,
         string_agg(case when not ok then test || ': ' || detalj end, ' | ') as roda
    into st from zeus_selftest_giltighet_text_344();
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '344: självtestet är % av %: %', st.gron, st.alla, st.roda;
  end if;
end $efter344$;
