-- 527: ägaren svarar själv på varje byggplan tills vidare (ägarbeslut 2026-12-29).
--
-- Zeus kan svara ja på ett plankort på tre vägar (408, 426 och 433). Ägaren har valt att pausa dem. En vakt på
-- zeus_agarbeslut nekar ett ja på ett plankort som inte kommer från ägarens inloggning. De tre vägarna fångar redan felet,
-- rullar tillbaka sitt svar och låter kortet vänta på ägaren, så inget mer behöver ändras. En ny väg nekas
-- också, så länge den som de tre tömmer inloggningen före svaret.
-- Orört: ägarens ja och nej, baslinjens Proceed, redan godkända planer, omprövningen efter 370 och 400, alla befintliga
-- funktioner och inställningar. Andra självtester än 527:s släpps förbi, som i 426 och 433.
-- Pausen hävs med återställningen: supabase/rollback/527_planja_bara_agaren.sql.
-- Prov: tests/db/planja_bara_agaren_527.sql. Kör i en transaktion.

create function public.zeus_agarbeslut_vakt_527() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_kontext text;
begin
  if public.is_admin() then
    return new;
  end if;
  get diagnostics v_kontext = pg_context;
  if exists (select 1 from regexp_matches(v_kontext, '(?:^|\n)PL/pgSQL function (?:public\.)?(zeus_(?:fore[0-9]+_)?selftest_[a-z0-9_]+)\(', 'g') m
              where m[1] <> 'zeus_selftest_planja_bara_agaren_527') then
    return new;
  end if;
  raise exception 'zeus_spärr: 527: byggplanen väntar på ägarens svar';
end $fn$;
revoke all on function public.zeus_agarbeslut_vakt_527() from public, anon, authenticated, service_role;

create trigger zeus_agarbeslut_a527_vakt before update on public.zeus_agarbeslut
  for each row when (old.svar is null and new.byggplan_id is not null
                     and (new.svar = 'ja' or (new.status = 'ja' and old.status is distinct from 'ja')))
  execute function public.zeus_agarbeslut_vakt_527();

-- Prövar de tre vägarnas svar och ägarens ja på ett provkort och rullar tillbaka allt.
create function public.zeus_selftest_planja_bara_agaren_527() returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  pid uuid; pl uuid; k uuid; b zeus_agarbeslut; i int;
  utfall text[] := '{}'; ja text; fel text;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    update zeus_installningar set varde = 'false' where nyckel = 'produktforslag.aktiv';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 527', 'Fixtur för självtest 527. Rullas tillbaka.', 'aktiv', 'Bygge', 'Prov för 527.',
            'selftest-527-' || left(md5(random()::text), 6)) returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Prov","mal":"Prov 527.","klart_nar":["provet finns"],"sokvagar":["index.html"],"beror_pa":[],"uppskattad_sek":1}]',
            1, repeat('5', 64), 'forslag', 'Självtest 527: en liten plan för provet.') returning id into pl;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, byggplan_id, fragat_av, kategori, kostnad_sek)
    values ('ovrigt', 'Självtest 527', 'Självtest 527: ett plankort.', 'Ja.', 'Nej.', pid, pl, 'zeus', 'riktning', 1) returning id into k;
    for i in 1..3 loop
      begin
        case i
          when 1 then perform zeus_agarkort_svara_408(k, jsonb_build_object('ide_id', pid, 'godkand_at', now(), 'kort', 'Självtest 527'));
          when 2 then perform zeus_teknisk_plan_svara_426(k, 'zeus_teknisk_omplanering_426: självtest 527');
          else perform zeus_produktforslag_plan_svara_433(k, 'produktforslag_433: självtest 527');
        end case;
        utfall := utfall || 'svarade'::text;
      exception when others then
        utfall := utfall || case when sqlerrm like 'zeus_spärr: 527:%' then 'nekad' else left(sqlerrm, 200) end;
      end;
    end loop;
    select * into b from zeus_agarbeslut where id = k;
    utfall := utfall || (b.status || coalesce(':' || b.svar, ''));
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_agarbeslut_svara(k, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    select svar || ':' || (svar_av = 'tobias.carneteg@gmail.com') into ja from zeus_agarbeslut where id = k;
    raise exception 'rulla_tillbaka_527';
  exception when others then
    if sqlerrm <> 'rulla_tillbaka_527' then fel := sqlerrm; end if;
  end;
  test := '1 Zeus tre vägar nekas och kortet väntar';
  ok := (fel is null and utfall = array['nekad', 'nekad', 'nekad', 'vantar']) is true;
  detalj := coalesce(fel, array_to_string(utfall, ', ')); return next;
  test := '2 ägarens ja sparas som förut';
  ok := (fel is null and ja = 'ja:true') is true;
  detalj := coalesce(fel, ja, 'inget svar'); return next;
end $fn$;
revoke all on function public.zeus_selftest_planja_bara_agaren_527() from public, anon, authenticated, service_role;
