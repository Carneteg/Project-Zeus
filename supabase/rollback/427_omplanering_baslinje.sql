-- Återställ 427: 427:s funktioner bort, och de fyra ersatta funktionerna tillbaka till sina källor före 427 med exakt
-- omvänd textersättning (md5 före -> efter i migrationens huvud): zeus_stopp_omplanera_367, zeus_stopp_hantera_339 och
-- vaktkedjans självtester zeus_selftest_stoppad_omplanering_367 och zeus_selftest_tekniskt_stopp_424. Varje källa ska
-- vara 427:s eller redan den gamla, annars stoppar återställningen. Kan köras igen.
-- Bevaras som historik: 339-frågor som 427:s engångsdel gjorde inaktuella (de öppnas inte igen), ärenden och
-- omplaneringsuppdrag som lagts efter 427, och händelserna stopp427_fraga_inaktuell och migration_427_installerad. Utan
-- 427 faller 367 åter för projekt med baslinje (tekniskt fel), och 339 kan då fråga ägaren om byggarens stopp, som före 427.

drop table if exists pg_temp.ater427, pg_temp.ater427_md5, pg_temp.ater427_vakt;
create temporary table ater427 (fn text, nr int, gammal text, ny text);
-- De ersatta funktionerna i ordning: md5 med 427 (efter) och före 427 (fore).
create temporary table ater427_md5 as select * from (values
    (1, 'public.zeus_stopp_omplanera_367(uuid)', 'a525589fd7e7e4c3399dd6b05db2b0d2', '9252bc7b15fa0ce99fe844339bb72312'),
    (2, 'public.zeus_stopp_hantera_339(uuid,boolean)', 'f04feecd9ba60d7e9f8bc318c21a3263', 'f644178f27f9365aff9aa990f8c84773'),
    (3, 'public.zeus_selftest_stoppad_omplanering_367()', 'd6965122a8549d9887d55c4f0de4fdc0', 'e4186ae216070cc06242686f42309530'),
    (4, 'public.zeus_selftest_tekniskt_stopp_424()', '5a783fb30c17968cafce02c0d53a12f0', '693a9b8f170b60e91b23dba093d35a77'))
  x(nr, fn, efter, fore);
-- Vaktkedjan: den nya md5 tillbaka till den gamla (367:s självtest bär 339:s hantering, 424:s bär 367:s självtest).
create temporary table ater427_vakt as select * from (values
    ('public.zeus_selftest_stoppad_omplanering_367()', 'f644178f27f9365aff9aa990f8c84773', 'f04feecd9ba60d7e9f8bc318c21a3263'),
    ('public.zeus_selftest_tekniskt_stopp_424()', 'e4186ae216070cc06242686f42309530', 'd6965122a8549d9887d55c4f0de4fdc0'))
  x(fn, gammal, ny);

-- 367:s omplanering och 339:s hantering (samma textstycken som migrationen), och vaktkedjan.
do $ater427$
declare
  r record;
  e record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_stopp_omplanera_367(uuid)', 1, $g1$  v_lamnas int := 0;
$g1$, $n1$  v_lamnas int := 0;
  -- 427: det insatta målet delat i grunden (före baslinjegrinden), grindens block och baslinjens krav.
  v_b427 jsonb;
$n1$),
      ('public.zeus_stopp_omplanera_367(uuid)', 2, $g2$      select t.goal into v_mal from agent_tasks t where t.id = v_task;
$g2$, $n2$      select t.goal into v_mal from agent_tasks t where t.id = v_task;
      -- 427: triggern zeus_237_uppdrag_baslinje har skrivit om målet för ett projekt med baslinje (ett block före den
      -- första regelraden och baslinjens krav sist). Allt nedan arbetar på grunden, målet före triggern. Är målet inte
      -- exakt grindens text kastar delningen, och inget uppdrag läggs (tekniskt fel). Utan baslinje: tomt block och krav.
      v_b427 := zeus_stopp_baslinje_dela_427(o.project_id, v_mal);
      v_mal := v_b427 ->> 'grund';
$n2$),
      ('public.zeus_stopp_omplanera_367(uuid)', 3, $g3$      update agent_tasks t set goal = v_mal || v_not || v_svans where t.id = v_task;
$g3$, $n3$      -- 427: baslinjens block direkt före 367:s stycke och reglerna, baslinjens krav sist (efter svarsformatet och
      -- 356:s stycke, där triggern lägger det). Triggern körs igen men lägger inte in blocket en gång till. Målet läses
      -- tillbaka: har en trigger ändrat det, eller nekat ändringen, läggs inget uppdrag (tekniskt fel).
      v_mal := v_mal || (v_b427 ->> 'block') || v_not || v_svans || (v_b427 ->> 'krav');
      update agent_tasks t set goal = v_mal where t.id = v_task;
      if (select t.goal from agent_tasks t where t.id = v_task) is distinct from v_mal then
        raise exception 'planeringsmålet blev inte det väntade när det skrevs (en trigger på agent_tasks ändrade det)';
      end if;
$n3$),
      ('public.zeus_stopp_hantera_339(uuid,boolean)', 1, $g$  v_ja := zeus_stopp_ja_hinder_339(o.project_id);
$g$, $n$  -- 427: byggarens stopp (424) frågas aldrig till ägaren. Delen får ett ärende av typen hinder, och 367 planerar om
  -- den; ett tekniskt fel i omplaneringen räknas av 367/370 och blir 367:s ärende, aldrig en fråga.
  if exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
               and e.data ->> 'order' = o.id::text) then
    v_id := zeus_stopp_arende_339(o.id, 'hinder',
      'Därför inget nytt försök: ' || v_hinder || E'\n' || 'Därför ingen fråga till ägaren: byggaren stoppade ordern (424), '
      || 'och Zeus planerar om delen (367). Ett tekniskt fel i omplaneringen blir ett ärende, aldrig en fråga (427).');
    perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
    return jsonb_build_object('atgard', 'arende', 'typ', 'hinder', 'arende', v_id, 'orsak', v_hinder, 'via', '427');
  end if;
  v_ja := zeus_stopp_ja_hinder_339(o.project_id);
$n$)) x(fn, nr, gammal, ny) order by 1, 2 loop
    insert into pg_temp.ater427 values (r.fn, r.nr, r.gammal, r.ny);
  end loop;
  -- Först kontrollen: varje källa är 427:s eller redan den gamla.
  for r in select * from pg_temp.ater427_md5 loop
    if to_regprocedure(r.fn) is null then
      raise exception '427 återställning: % saknas; ingenting ändrat', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v not in (r.efter, r.fore) then
      raise exception '427 återställning: oväntad källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
  end loop;
  -- Sedan den omvända ersättningen, i ordning, för varje funktion som har 427:s källa.
  for r in select * from pg_temp.ater427_md5 order by nr loop
    v := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(v) = r.efter then
      for e in select * from pg_temp.ater427 a where a.fn = r.fn order by a.nr loop
        if (length(v) - length(replace(v, e.ny, ''))) / length(e.ny) <> 1 then
          raise exception '427 återställning: 427:s text (%) finns inte exakt en gång i %', e.nr, r.fn;
        end if;
        v := replace(v, e.ny, e.gammal);
      end loop;
      for e in select * from pg_temp.ater427_vakt a where a.fn = r.fn loop
        v := replace(v, e.ny, e.gammal);
      end loop;
      execute v;
    end if;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception '427 återställning: oväntad % efter återställning (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $ater427$;

drop function if exists public.zeus_selftest_omplanering_baslinje_427();
drop function if exists public.zeus_stopp_baslinje_dela_427(uuid, text);
drop table if exists pg_temp.ater427, pg_temp.ater427_md5, pg_temp.ater427_vakt;
