-- 126: signaltyper i idékortet (BO-ZEUS-02 punkt 5).
--
-- Tekniksignal, kundproblem och betalningsvilja hålls isär i bedömningen. Varje belägg
-- i efterfrågan får en signaltyp:
--   teknik           – ny teknik, stjärnor, trender, lanseringar. Säger inget om köpare.
--   kundproblem      – personer eller företag som beskriver problemet själva.
--   betalningsvilja  – någon betalar redan för en lösning, eller säger uttryckligen att de skulle göra det.
--
-- Databasen nekar en okänd signaltyp. Ett belägg utan typ godtas fortfarande och räknas som
-- oklassat: äldre idéer och befintliga självtester saknar typ. Agentens verktyg (idea_submit)
-- och ägarens formulär kräver typen. Frågan till rådet, Domaren och The board grupperar
-- beläggen per typ och säger vad som saknas; oklassade belägg visas för sig. Vyn
-- zeus_ide_status får kolumnen signaler med antal per typ. Inga data ändras.

-- ================================================================ kontroll

create or replace function zeus_ide_kort_fel(p_kort jsonb)
returns text language plpgsql immutable set search_path = public as $$
declare
  k text;
begin
  if p_kort is null or jsonb_typeof(p_kort) <> 'object' then
    return 'idékortet ska vara ett objekt';
  end if;
  foreach k in array array['problem', 'malgrupp', 'konkurrenter', 'intaktsmodell', 'kostnad', 'risker', 'stoppvillkor'] loop
    if jsonb_typeof(p_kort -> k) is distinct from 'string' or length(btrim(p_kort ->> k)) < 3 then
      return 'idékortet saknar ' || k;
    end if;
  end loop;
  if jsonb_typeof(p_kort -> 'efterfragan') is distinct from 'array' or jsonb_array_length(p_kort -> 'efterfragan') = 0 then
    return 'idékortet saknar belagd efterfrågan (minst en källa)';
  end if;
  if exists (select 1 from jsonb_array_elements(p_kort -> 'efterfragan') e
              where jsonb_typeof(e) <> 'object' or coalesce(e ->> 'url', '') !~ '^https?://'
                 or length(btrim(coalesce(e ->> 'belagg', ''))) < 3) then
    return 'varje efterfrågan behöver belägg och en källa med url';
  end if;
  -- 126: en angiven signaltyp är teknik, kundproblem eller betalningsvilja.
  if exists (select 1 from jsonb_array_elements(p_kort -> 'efterfragan') e
              where e ? 'signal' and coalesce(e ->> 'signal', '') not in ('teknik', 'kundproblem', 'betalningsvilja')) then
    return 'signaltypen ska vara teknik, kundproblem eller betalningsvilja';
  end if;
  return null;
end $$;

-- Antal belägg per signaltyp. Belägg utan typ (idéer före 126) räknas som oklassade.
create or replace function zeus_ide_signaler(p_kort jsonb)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object(
    'teknik', count(*) filter (where e ->> 'signal' = 'teknik'),
    'kundproblem', count(*) filter (where e ->> 'signal' = 'kundproblem'),
    'betalningsvilja', count(*) filter (where e ->> 'signal' = 'betalningsvilja'),
    'oklassad', count(*) filter (where coalesce(e ->> 'signal', '') not in ('teknik', 'kundproblem', 'betalningsvilja')))
  from jsonb_array_elements(case when jsonb_typeof(p_kort -> 'efterfragan') = 'array'
                                 then p_kort -> 'efterfragan' else '[]'::jsonb end) e
$$;

-- ================================================================ frågan till rådet

-- Samma fråga som i 075, men efterfrågan grupperas per signaltyp och det som saknas sägs ut.
create or replace function zeus_ide_fraga(p_ide uuid, p_tillagg text default null)
returns text language sql stable set search_path = public as $$
  with i as (select x.*, zeus_ide_signaler(x.kort) as sig from zeus_ideer x where x.id = p_ide),
  grupp as (
    select i.id, t.typ, t.rubrik,
           (select string_agg(coalesce(e ->> 'belagg', '') || ' (' || coalesce(e ->> 'kalla', '')
                              || ', ' || coalesce(e ->> 'url', '') || ')', '; ')
              from jsonb_array_elements(i.kort -> 'efterfragan') e
             where case when t.typ = 'oklassad'
                        then coalesce(e ->> 'signal', '') not in ('teknik', 'kundproblem', 'betalningsvilja')
                        else e ->> 'signal' = t.typ end) as rad
    from i, (values (1, 'teknik', 'Tekniksignal'), (2, 'kundproblem', 'Kundproblem'),
                    (3, 'betalningsvilja', 'Betalningsvilja'), (4, 'oklassad', 'Oklassat belägg')) t(nr, typ, rubrik)
  )
  select left(
    'IDÉ ATT BEDÖMA: ' || i.titel || E'\n\n'
    || coalesce('GitHub-projekt: ' || (i.kort #>> '{github,repo}') || E'\n'
                || 'Licens: ' || coalesce(i.kort #>> '{github,licens}', '') || E'\n'
                || 'Varför det trendar: ' || coalesce(i.kort #>> '{github,trend}', '') || E'\n'
                || 'Pröva särskilt: vad Zeus kan sälja kring projektet utan att utge sig för projektets upphovspersoner, '
                || 'vad licensen tillåter kommersiellt, och om affären håller om projektet slutar trenda.' || E'\n\n', '')
    || 'Problem: ' || coalesce(i.kort ->> 'problem', '') || E'\n'
    || 'Målgrupp: ' || coalesce(i.kort ->> 'malgrupp', '') || E'\n'
    || E'Belagd efterfrågan per signaltyp:\n'
    || (select string_agg('- ' || g.rubrik || ': ' || coalesce(g.rad, 'inget belägg'), E'\n' order by
                          array_position(array['teknik', 'kundproblem', 'betalningsvilja', 'oklassad'], g.typ))
          from grupp g where g.typ <> 'oklassad' or g.rad is not null) || E'\n'
    || 'Konkurrenter: ' || coalesce(i.kort ->> 'konkurrenter', '') || E'\n'
    || 'Intäktsmodell: ' || coalesce(i.kort ->> 'intaktsmodell', '') || E'\n'
    || 'Kostnad: ' || coalesce(i.kort ->> 'kostnad', '') || E'\n'
    || 'Risker: ' || coalesce(i.kort ->> 'risker', '') || E'\n'
    || 'Stoppvillkor: ' || coalesce(i.kort ->> 'stoppvillkor', '') || E'\n'
    || E'\nSIGNALER: bedöm tekniksignal, kundproblem och betalningsvilja var för sig. En tekniksignal '
    || 'visar inte att någon vill köpa. '
    || case when (i.sig ->> 'kundproblem')::int = 0 and (i.sig ->> 'betalningsvilja')::int = 0
            then 'Idén saknar belägg för både kundproblem och betalningsvilja; rekommendera inte KÖR, och säg vad som behöver beläggas. '
            when (i.sig ->> 'betalningsvilja')::int = 0
            then 'Idén saknar belägg för betalningsvilja; säg det och vad som behöver beläggas före ett bygge. '
            else '' end || E'\n'
    || coalesce(E'\nÄGARENS FRÅGA INFÖR DENNA ROND: ' || p_tillagg || E'\n', '')
    || E'\nBedöm om Zeus ska bygga, marknadsföra och sälja detta inom ett mandat och en budget som Tobias sätter.', 4000)
  from i
$$;

-- ================================================================ vyn

create or replace view zeus_ide_status with (security_invoker = true) as
select i.id as ide_id, i.titel, i.kalla, i.status, i.kort, i.project_id, i.created_at, i.updated_at,
       (select count(*) from zeus_rad r where r.ide_id = i.id) as ronder,
       (select (x.varde #>> '{}')::int from zeus_installningar x where x.nyckel = 'ide.max_ronder') as max_ronder,
       d.utlatande_kod as domare_kod, d.utlatande as domare_utlatande,
       b.version as board_version, b.utlatande_kod as board_kod, b.sakerhet as board_sakerhet,
       b.utlatande as board_utlatande, b.sha as board_sha,
       m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.mandat,
       m.budget_utskick_sek,
       m.acceptanskriterier, m.designreferens,
       bt.id as board_uppdrag_id, bt.status as board_uppdrag_status, bt.i_felko as board_uppdrag_i_felko,
       ru.uppdrag as rond_uppdrag,
       zeus_ide_signaler(i.kort) as signaler
from zeus_ideer i
left join lateral (select x.* from zeus_ide_bedomningar x where x.ide_id = i.id order by x.version desc limit 1) b on true
left join lateral (select y.* from zeus_bedomningar y join zeus_rad r on r.id = y.rad_id
                   where r.ide_id = i.id order by y.created_at desc limit 1) d on true
left join lateral (select t.id, t.status, t.i_felko from agent_tasks t join zeus_rad r on r.id = t.rad_id
                   where r.ide_id = i.id and t.rad_roll = 'board'
                   order by r.created_at desc, t.created_at desc limit 1) bt on true
-- Alla uppdrag i idéns senaste rond (roll, läge, felkö, senaste ändring), så att sidan
-- kan skilja köad, körs, blockerad och klar per steg (UX-granskningen 2026-10-19, P0).
left join lateral (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'roll', t.rad_roll, 'status', t.status,
                                                                'i_felko', t.i_felko,
                                                                'andrad', coalesce(t.completed_at, t.started_at, t.claimed_at, t.created_at))
                                             order by t.created_at), '[]'::jsonb) as uppdrag
                   from agent_tasks t
                   where t.rad_id = (select r.id from zeus_rad r where r.ide_id = i.id order by r.created_at desc limit 1)) ru on true
left join zeus_projektmandat m on m.ide_id = i.id;

revoke execute on function zeus_ide_kort_fel(jsonb) from public, anon;
revoke execute on function zeus_ide_fraga(uuid, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_ide_signaler(jsonb) from public, anon;
grant execute on function zeus_ide_signaler(jsonb) to authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_signaler();  Allt rullas tillbaka.
create or replace function zeus_selftest_signaler()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  bas jsonb := jsonb_build_object('problem', 'Ett problem', 'malgrupp', 'En målgrupp', 'konkurrenter', 'Några',
                                  'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Några', 'stoppvillkor', 'Inga köp');
  teknik jsonb := jsonb_build_object('belagg', 'Repot har 4000 stjärnor', 'kalla', 'GitHub', 'url', 'https://github.com/x/y', 'signal', 'teknik');
  problem jsonb := jsonb_build_object('belagg', 'Tråd där byråer klagar', 'kalla', 'Reddit', 'url', 'https://reddit.com/r/x', 'signal', 'kundproblem');
  betalar jsonb := jsonb_build_object('belagg', 'Konkurrent tar 49 dollar i månaden', 'kalla', 'Pris', 'url', 'https://example.com/pris', 'signal', 'betalningsvilja');
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_bara uuid; v_alla uuid; v_gammal uuid;
  m1 text; m2 text; m3 text; m4 text;
  f text; s jsonb;
begin
  -- 1. Kontrollen nekar en okänd signaltyp och godtar ett belägg utan typ (oklassat).
  if zeus_ide_kort_fel(bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik - 'signal'))) is not null then
    m1 := 'ett belägg utan signaltyp nekades';
  elsif zeus_ide_kort_fel(bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik || '{"signal":null}'))) is null then
    m1 := 'signaltypen null godtogs';
  elsif zeus_ide_kort_fel(bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik || '{"signal":"hype"}'))) is null then
    m1 := 'en okänd signaltyp godtogs';
  elsif zeus_ide_kort_fel(bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik, problem, betalar))) is not null then
    m1 := 'ett giltigt kort nekades: ' || zeus_ide_kort_fel(bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik, problem, betalar)));
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla) values
      (v_ws, 'selftest-126 bara teknik', bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik)), 'tobias')
      returning id into v_bara;
    insert into zeus_ideer (workspace_id, titel, kort, kalla) values
      (v_ws, 'selftest-126 alla tre', bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik, problem, betalar)), 'tobias')
      returning id into v_alla;
    insert into zeus_ideer (workspace_id, titel, kort, kalla) values
      (v_ws, 'selftest-126 före 126', bas || jsonb_build_object('efterfragan', jsonb_build_array(teknik - 'signal')), 'tobias')
      returning id into v_gammal;
    perform set_config('zeus.ide_fn', '', true);

    -- 2. Antal per typ, och belägg från före 126 räknas som oklassade.
    s := zeus_ide_signaler((select kort from zeus_ideer where id = v_alla));
    if s <> '{"teknik":1,"kundproblem":1,"betalningsvilja":1,"oklassad":0}'::jsonb then
      m2 := 'fel antal för alla tre: ' || s::text;
    elsif zeus_ide_signaler((select kort from zeus_ideer where id = v_gammal)) <> '{"teknik":0,"kundproblem":0,"betalningsvilja":0,"oklassad":1}'::jsonb then
      m2 := 'ett belägg före 126 räknas inte som oklassat';
    end if;

    -- 3. Frågan grupperar per typ och säger vad som saknas.
    f := zeus_ide_fraga(v_bara);
    if position('- Tekniksignal: Repot har 4000 stjärnor' in f) = 0 or position('- Kundproblem: inget belägg' in f) = 0
       or position('- Betalningsvilja: inget belägg' in f) = 0 or position('rekommendera inte KÖR' in f) = 0 then
      m3 := 'frågan för en idé med bara tekniksignal säger inte vad som saknas';
    else
      f := zeus_ide_fraga(v_alla);
      if position('rekommendera inte KÖR' in f) > 0 or position('saknar belägg' in f) > 0
         or position('- Betalningsvilja: Konkurrent tar 49 dollar' in f) = 0 then
        m3 := 'frågan för en idé med alla tre typer är fel';
      elsif position('- Oklassat belägg: Repot har 4000 stjärnor' in zeus_ide_fraga(v_gammal)) = 0 then
        m3 := 'ett belägg före 126 visas inte som oklassat i frågan';
      end if;
    end if;

    -- 4. Ägaren ser antalet i vyn.
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
    if (select signaler from zeus_ide_status where ide_id = v_bara) is distinct from
       '{"teknik":1,"kundproblem":0,"betalningsvilja":0,"oklassad":0}'::jsonb then
      m4 := 'vyn visar inte signalerna';
    end if;
    perform set_config('request.jwt.claims', '', true);

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'en angiven signaltyp är teknik, kundproblem eller betalningsvilja; belägg utan typ godtas som oklassade';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'antal belägg per signaltyp; belägg från före 126 räknas som oklassade';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'frågan till rådet grupperar per signaltyp och säger vad som saknas, utan KÖR på bara tekniksignal';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'ägaren ser antalet per signaltyp i zeus_ide_status';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_signaler() from public, anon, authenticated, service_role;
