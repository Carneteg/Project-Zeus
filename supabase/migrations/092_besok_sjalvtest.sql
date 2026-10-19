-- 092: Självtestet för besök och köpklick (091). Rullas tillbaka.

-- Kör: select * from zeus_selftest_besok();
create or replace function zeus_selftest_besok()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer missar bokningar.', 'malgrupp', 'Svenska frisörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  v_slug text;
  sajt text;
  s zeus_projekt_besok_7d;
  v_md text;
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
    svar := zeus_ide_godkann(ide, v_sha, 50, 0, 0, array['publicera'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    select slug into v_slug from zeus_projektbyggen where project_id = pid;
    sajt := 'https://zeus-' || v_slug || '.vercel.app';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);

    svar := zeus_besok_registrera(v_slug, 'sidvisning', sajt || '/om/?utm_source=nyhetsbrev#x', 'https://www.google.com/search',
                                  '{"source": "nyhetsbrev", "evil": "x"}', null, '203.0.113.7', 'Mozilla/5.0');
    if (svar ->> 'sparad')::boolean is not true then msg := 'en sidvisning sparades inte'; end if;
    if msg is null and exists (select 1 from zeus_projekt_besok where project_id = pid
                                and (besokare like '%203.0.113.7%' or sokvag <> '/om/' or hanvisare <> 'www.google.com'
                                     or utm <> '{"source": "nyhetsbrev"}')) then
      msg := 'besöket sparades med ip, fel sökväg, hänvisare eller UTM';
    end if;
    -- Andra adresser, okänt projekt och köpklick utan klick-id sparas inte.
    if msg is null then
      if (zeus_besok_registrera(v_slug, 'sidvisning', 'https://annan.example/', null, '{}', null, '1.1.1.1', 'x') ->> 'sparad')::boolean
         or (zeus_besok_registrera('finns-inte', 'sidvisning', sajt || '/', null, '{}', null, '1.1.1.1', 'x') ->> 'sparad')::boolean
         or (zeus_besok_registrera(v_slug, 'kopklick', sajt || '/', null, '{}', null, '1.1.1.1', 'x') ->> 'sparad')::boolean
         or (zeus_besok_registrera(v_slug, 'sidvisning', 'http://zeus-' || v_slug || '.vercel.app/', null, '{}', null, '1.1.1.1', 'x') ->> 'sparad')::boolean then
        msg := 'en händelse från fel adress, fel projekt eller utan klick-id sparades';
      end if;
    end if;
    -- Ett köpklick och ett köp som kom från det.
    if msg is null then
      perform zeus_besok_registrera(v_slug, 'kopklick', sajt || '/', null, '{}', 'klick_abcdef12', '203.0.113.7', 'Mozilla/5.0');
      perform set_config('request.jwt.claims', '', true);
      insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
      values (pid, 490, 'verifierad', 'stripe:cs_selftest', 'pi_selftest');
      perform set_config('zeus.salj_fn', '1', true);
      insert into zeus_stripe_kopklick (source, klick_id) values ('stripe:cs_selftest', 'klick_abcdef12');
      perform set_config('zeus.salj_fn', '', true);
      select * into s from zeus_projekt_besok_7d where project_id = pid;
      if (s.unika_besokare, s.sidvisningar, s.kopklick, s.kop, s.kop_fran_klick) is distinct from (1::bigint, 1::bigint, 1::bigint, 1::bigint, 1::bigint) then
        msg := 'vyn visar fel siffror: ' || row_to_json(s)::text;
      end if;
    end if;
    -- Veckorapporten tar med siffrorna.
    if msg is null then
      select content into v_md from agent_reports where path = zeus_projektrapport_skriv(current_date);
      if v_md not like '%1 besökare, 1 sidvisningar, 1 köpklick, 1 köp (1 från ett klick på sajten)%' then
        msg := 'veckorapporten saknar besöken';
      end if;
    end if;
    -- Högst 60 händelser per besökare och timme.
    if msg is null then
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      for i in 1..60 loop
        perform zeus_besok_registrera(v_slug, 'sidvisning', sajt || '/', null, '{}', null, '198.51.100.9', 'bot?');
      end loop;
      if (select count(*) from zeus_projekt_besok where project_id = pid) <> 62 then
        msg := 'taket per besökare och timme håller inte';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'besök: bara egna adresser, ingen ip, UTM och hänvisare, köpklick till köp, rapport och tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, besokare)
    values ((select id from board_projects limit 1), 'sidvisning', '/', repeat('a', 64));
    msg := 'ett besök kunde skrivas direkt';
  exception when others then if sqlerrm not like '%zeus_spärr%' and sqlerrm not like '%permission denied%'
                                and sqlerrm not like '%violates not-null%' then msg := sqlerrm; end if;
  end;
  test := 'rättigheter: bara Edge Function besok sparar, ingen läser saltet eller skriver besök direkt';
  ok := msg is null
    and has_function_privilege('service_role', 'zeus_besok_registrera(text,text,text,text,jsonb,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_besok_registrera(text,text,text,text,jsonb,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_besok_registrera(text,text,text,text,jsonb,text,text,text)', 'execute')
    and not has_table_privilege('anon', 'zeus_projekt_besok', 'select')
    and not has_table_privilege('service_role', 'zeus_projekt_besok', 'insert');
  detalj := coalesce(msg, case when ok then 'ok' else 'en rättighet är öppen' end); return next;
end $$;

revoke execute on function zeus_selftest_besok() from public, anon, authenticated;
grant execute on function zeus_selftest_besok() to service_role;
