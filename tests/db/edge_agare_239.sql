-- 239: ägarens riktiga väg, prövad med session_user 'authenticator' som i PostgREST (Kommandobryggan).
-- zeus_selftest_edge_skydd_239() kan inte pröva den: SET SESSION AUTHORIZATION går inte i en funktion med
-- security definer, och direkt SQL med ägarens claims ska just nekas (P1-A). Körs av tests/db/selftest.sh som
-- superuser (PGUSER=postgres) och läses in av tests/db/edge_skydd_mutation_239.sql. Allt rullas tillbaka.
-- Rollen authenticator skapas av selftest.sh (som i Supabase: noinherit, medlem i anon, authenticated, service_role).
\set ON_ERROR_STOP 1

-- Som svara: en funktion med security definer som sätter flaggan och uppdaterar. session_user förblir
-- authenticator. Bara för att pröva att flaggan gäller en enda rad.
create function pg_temp.edge_svar_med_flagga_239(p_id uuid, p_flagga text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.agarbeslut_svar', p_flagga, true);
  update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = p_id;
  perform set_config('zeus.agarbeslut_svar', '', true);
end $$;

create function pg_temp.edge_agarvag_239()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  fel_roll_claims text := '{"role":"service_role","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  c text := repeat('a', 40);
  c2 text := repeat('b', 40);
  msg text;
  b uuid;
  b2 uuid;
  v text;
begin
  -- 1. Ägarens svar genom PostgREST ger besvarad_via 'svara', flaggan nollställs, och ett nej är slutgiltigt.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    b := zeus_edge_fraga_skapa('vaxel', c, 'B', 'Prov 239: ägarens nej.', 'Deploya.', 'Vänta.');
    b2 := zeus_edge_fraga_skapa('vaxel', c2, 'B', 'Prov 239: ägarens ja.', 'Deploya.', 'Vänta.');
    set local session authorization authenticator;
    set local role authenticated;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'nej', 'Prov.');
    perform zeus_agarbeslut_svara(b2, 'ja', null);
    if coalesce(current_setting('zeus.agarbeslut_svar', true), '') <> '' then
      msg := 'flaggan nollställdes inte efter svaret';
    end if;
    reset role;
    reset session authorization;
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select besvarad_via || '|' || status || '|' || (besvarad_at is not null)::text
                          from zeus_agarbeslut where id = b) is distinct from 'svara|nej|true' then
      msg := 'ägarens nej gav inte besvarad_via svara';
    end if;
    if msg is null then
      begin
        update zeus_agarbeslut set status = 'vantar' where id = b;
        msg := 'ett nej gick tillbaka till vantar';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        update zeus_agarbeslut set status = 'ja' where id = b;
        msg := 'ett nej blev ja utan ägaren';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        delete from zeus_agarbeslut where id = b;
        msg := 'ett nej från edge-deploy togs bort';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform zeus_agarbeslut_verkstall(b2, 'verkstalld', 'Prov 239: deployad.');
      if (select besvarad_via || '|' || status from zeus_agarbeslut where id = b2) is distinct from 'svara|verkstalld' then
        msg := 'verkställandet tappade besvarad_via';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägarens väg: svaret genom authenticator ger besvarad_via svara och är slutgiltigt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. authenticator räcker inte: claims-rollen måste vara authenticated och e-posten ägarens.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    b := zeus_edge_fraga_skapa('vaxel', c, 'B', 'Prov 239: fel roll i claims.', 'Deploya.', 'Vänta.');
    grant execute on function zeus_agarens_session() to authenticated;  -- bara här, rullas tillbaka
    set local session authorization authenticator;
    set local role authenticated;
    perform set_config('request.jwt.claims', fel_roll_claims, true);
    begin
      perform zeus_agarbeslut_svara(b, 'ja', null);
      msg := 'claims-rollen service_role med ägarens e-post gav ett ja';
    exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null and zeus_agarens_session() then
      msg := 'claims-rollen service_role räknas som ägarens session';
    end if;
    perform set_config('request.jwt.claims', annan_claims, true);
    if msg is null and zeus_agarens_session() then
      msg := 'en annan inloggad räknas som ägarens session';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null and not zeus_agarens_session() then
      msg := 'ägaren genom authenticator räknas inte som ägarens session';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägarens session: authenticator, claims-rollen authenticated och is_admin krävs alla';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Flaggan gäller bara raden ägaren svarar på.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    b := zeus_edge_fraga_skapa('vaxel', c, 'B', 'Prov 239: flaggan för en annan rad.', 'Deploya.', 'Vänta.');
    b2 := zeus_edge_fraga_skapa('besok', c, 'B', 'Prov 239: flaggan för rätt rad.', 'Deploya.', 'Vänta.');
    set local session authorization authenticator;
    set local role authenticated;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform pg_temp.edge_svar_med_flagga_239(b, b2::text);
      msg := 'flaggan för en annan rad gav ett ja';
    exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null then
      perform pg_temp.edge_svar_med_flagga_239(b2, b2::text);
      reset role;
      reset session authorization;
      if (select besvarad_via from zeus_agarbeslut where id = b2) is distinct from 'svara' then
        msg := 'flaggan för rätt rad i ägarens session gav inte svara';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'flaggan: gäller bara frågans egen rad';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Workflowets väg (direkt SQL) går aldrig genom PostgREST, ens om en rättighet skulle ges av misstag.
  msg := null;
  begin
    grant execute on function zeus_edge_fraga_skapa(text, text, text, text, text, text) to authenticator;
    grant execute on function zeus_edge_kvittera(jsonb) to authenticator;
    set local session authorization authenticator;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform zeus_edge_fraga_skapa('vaxel', c, 'B', 'Prov 239: genom PostgREST.', 'Deploya.', 'Vänta.');
      msg := 'authenticator utan claims lade en fråga om en deploy';
    exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null then
      begin
        perform zeus_edge_kvittera(jsonb_build_object('funktion', 'vaxel', 'commit', c, 'status', 'larm'));
        msg := 'authenticator utan claims skrev ett kvitto';
      exception when others then if sqlerrm not like 'zeus_spärr%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'workflowets väg: aldrig genom PostgREST';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

do $$
declare r record; n int := 0;
begin
  for r in select * from pg_temp.edge_agarvag_239() loop
    n := n + 1;
    if r.ok is not true then
      raise exception '239 ägarens väg: % (%)', r.test, r.detalj;
    end if;
  end loop;
  if n <> 4 then raise exception '239 ägarens väg: % prov i stället för 4', n; end if;
  if session_user::text <> current_user::text then raise exception '239 ägarens väg: sessionen återställdes inte'; end if;
end $$;
