-- 098: Självtestet för komponentbevakningen (097). Rullas tillbaka.

-- Kör: select * from zeus_selftest_komponenter();
create or replace function zeus_selftest_komponenter()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer missar bokningar.', 'malgrupp', 'Svenska frisörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  komp jsonb := '{"repo": "https://github.com/exempel/liten-kalender", "commit": "0123456789abcdef0123456789abcdef01234567",
                  "licens": "MIT", "funktion": "En datumväljare utan beroenden", "behov": "Bokningsformuläret saknar datumval",
                  "kompatibilitet": "Ren JS och CSS, ingen byggning", "overlapp": "Inget i sajten idag",
                  "underhall": "Senaste commit för en månad sedan, 40 bidragsgivare", "sakerhet": "Scorecard 6,1; inga beroenden",
                  "kostnad": "0 kr", "storlek_kb": 30}';
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  btid uuid;
  k1 uuid;
  k2 uuid;
  i int;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokning för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 100, 0, 0, array['publicera'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '1' where nyckel = 'komponent.per_vecka';
    select id into btid from agent_tasks where projekt_id = pid;
    -- Ingen sajt än: inget komponentuppdrag; ett öppet bygguppdrag stoppar också.
    if zeus_projekt_uppdrag(pid, 'komponent') is not null then msg := 'ett projekt utan sajt fick ett komponentuppdrag'; end if;
    update zeus_projektbyggen set status = 'bygger' where project_id = pid;
    if msg is null and zeus_projekt_uppdrag(pid, 'komponent') is not null then msg := 'ett öppet uppdrag stoppade inte'; end if;
    update agent_tasks set status = 'completed' where id = btid;
    tid := zeus_projekt_uppdrag(pid, 'komponent');
    if msg is null and (tid is null or (select projekt_typ from agent_tasks where id = tid) <> 'komponent'
                        or (select budget_sek from agent_tasks where id = tid) > 10) then
      msg := 'veckans komponentuppdrag skapades inte inom sin budget';
    end if;
    if msg is null then
      update agent_tasks set status = 'completed' where id = tid;
      if zeus_projekt_uppdrag(pid, 'komponent') is not null then msg := 'två komponentuppdrag samma vecka'; end if;
      update agent_tasks set status = 'running' where id = tid;
      update zeus_installningar set varde = '2' where nyckel = 'komponent.per_vecka';
    end if;

    -- Förslag: bedömningen krävs, osäker licens blockeras, dubbletter föreslås inte igen.
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_komponent_foreslag(tid, komp);
      k1 := (svar ->> 'kandidat_id')::uuid;
      if svar ->> 'status' <> 'foreslagen' or (svar ->> 'integration_tillats')::boolean then
        msg := 'förslaget blev ' || svar::text;
      elsif (zeus_komponent_foreslag(tid, komp || '{"repo": "https://github.com/exempel/liten-kalender/"}') ->> 'ny')::boolean then
        msg := 'en dubblett föreslogs igen';
      elsif zeus_komponent_foreslag(tid, komp || '{"repo": "https://github.com/exempel/gpl-sak", "licens": "GPL-3.0"}') ->> 'status' <> 'blockerad' then
        msg := 'en osäker licens blockerades inte';
      end if;
    end if;
    if msg is null then
      for i in 1..3 loop
        exit when msg is not null;
        begin
          case i
            when 1 then perform zeus_komponent_foreslag(tid, komp || '{"repo": "https://github.com/exempel/x", "commit": "main"}');
            when 2 then perform zeus_komponent_foreslag(tid, komp - 'overlapp' || '{"repo": "https://github.com/exempel/y"}');
            when 3 then perform zeus_komponent_foreslag(btid, komp || '{"repo": "https://github.com/exempel/z"}');
          end case;
          msg := 'fall ' || i || ' godtogs';
        exception when others then if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
        end;
      end loop;
    end if;

    -- Utan ägarens komponentmandat: ingen hämtning, en sparad blockerare.
    if msg is null then
      svar := zeus_komponent_hamta_ok(tid, k1);
      if (svar ->> 'ok')::boolean or (select status from zeus_komponentkandidater where id = k1) <> 'blockerad'
         or (select blockerare from zeus_komponentkandidater where id = k1) not like 'saknat mandat%' then
        msg := 'utan mandat blev det ' || svar::text;
      end if;
    end if;
    -- Med mandatet: en kandidat provas, licensen kontrolleras, resultatet sparas med commit.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_komponenter(pid, true, 'Små komponenter i sajten är okej');
      perform set_config('request.jwt.claims', agent_claims, true);
      k2 := (zeus_komponent_foreslag(tid, komp || '{"repo": "https://github.com/exempel/liten-lightbox"}') ->> 'kandidat_id')::uuid;
      svar := zeus_komponent_hamta_ok(tid, k2);
      if (svar ->> 'ok')::boolean is not true or svar ->> 'mapp' <> 'vendor/liten-lightbox-0123456' then
        msg := 'med mandat blev det ' || svar::text;
      elsif (zeus_komponent_hamta_ok(tid, k2) ->> 'ok')::boolean then
        msg := 'samma kandidat kunde provas två gånger';
      end if;
    end if;
    if msg is null then
      svar := zeus_komponent_hamtad(tid, k2, array['dist/lightbox.min.js', 'LICENSE'], 'MIT', 6.1);
      perform zeus_komponent_resultat(tid, true, '{"rad": "Projekt frisor: pushade"}', 'abcdef1234567', null);
      if (svar ->> 'ok')::boolean is not true
         or (select (status, integrerad_commit, scorecard) from zeus_komponentkandidater where id = k2)
            is distinct from ('integrerad'::text, 'abcdef1234567'::text, 6.1::numeric) then
        msg := 'integrationen sparades inte med commit och Scorecard';
      end if;
    end if;
    -- Fel licens hos GitHub blockerar; ett misslyckat röktest blockerar med orsak.
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = tid;
      tid := zeus_projekt_uppdrag(pid, 'komponent');
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      k1 := (zeus_komponent_foreslag(tid, komp || '{"repo": "https://github.com/exempel/fel-licens"}') ->> 'kandidat_id')::uuid;
      perform zeus_komponent_hamta_ok(tid, k1);
      svar := zeus_komponent_hamtad(tid, k1, array['a.js'], 'GPL-3.0', null);
      if (svar ->> 'ok')::boolean or (select blockerare from zeus_komponentkandidater where id = k1) not like 'osäker licens: GitHub anger GPL-3.0%' then
        msg := 'en licens som inte stämmer blockerades inte';
      end if;
    end if;
    -- Läget visar kandidaterna; ägaren avvisar, och kandidaten föreslås inte igen.
    if msg is null and jsonb_array_length(zeus_projekt_lage(tid) -> 'komponentkandidater') < 4 then
      msg := 'läget visar inte kandidaterna';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_komponent_avvisa(k2, 'Vill inte ha den');
      perform set_config('request.jwt.claims', agent_claims, true);
      if (zeus_komponent_foreslag(tid, komp || '{"repo": "https://github.com/exempel/liten-lightbox"}') ->> 'ny')::boolean then
        msg := 'en avvisad kandidat föreslogs igen';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'komponenter: veckouppdrag, bedömning, licens, dubbletter, mandat, provning, resultat, avvisning';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Spärrar: bara ägaren beslutar mandatet; ingen skriver kandidater direkt.
  msg := null;
  begin
    for i in 1..3 loop
      exit when msg is not null;
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        case i
          when 1 then perform zeus_projekt_komponenter((select id from board_projects limit 1), true);
          when 2 then insert into zeus_komponentkandidater (project_id, repo, commit_sha, licens, bedomning)
                      values ((select id from board_projects limit 1), 'https://github.com/a/b', repeat('a', 40), 'MIT', '{}');
          when 3 then insert into zeus_projekt_komponentmandat (project_id, tillat) values ((select id from board_projects limit 1), true);
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then
        if sqlerrm not like '%zeus_spärr%' and sqlerrm not like '%violates not-null%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: bara ägaren ger komponentmandat, ingen skriver kandidater eller mandat direkt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: exekveraren arbetar, ägaren beslutar';
  ok := has_function_privilege('service_role', 'zeus_komponent_foreslag(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_komponent_foreslag(uuid,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_komponenter(uuid,boolean,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_komponent_hamta_ok(uuid,uuid)', 'execute')
    and not has_table_privilege('service_role', 'zeus_komponentkandidater', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet saknas' end; return next;
end $$;

revoke execute on function zeus_selftest_komponenter() from public, anon, authenticated;
grant execute on function zeus_selftest_komponenter() to service_role;
