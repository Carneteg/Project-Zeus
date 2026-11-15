-- 317: mutationsprov för frysningen av ägarens beslut efter svaret (Tobias: "Ja, frys i 316" och "Ja, frys även de
-- fälten"). Självtestet zeus_selftest_frys_agarbeslut_317 ska vara grönt i alla 21 delar. Varje mutation tar bort ett skydd i
-- triggerfunktionen (zeus_agarbeslut_frys_317), constraint-triggern (zeus_agarbeslut_frys_317) eller rättigheterna,
-- och ska ge rött i just det fallet; selftest.sh räknar raderna "... fångas av ...". Varje
-- mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh som postgres.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_frys_agarbeslut_317() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '317: självtestet är rött: %', fel; end if;
  if n <> 21 then raise exception '317: självtestet gav % rader, väntade 21', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_frys_agarbeslut_317() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '317: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera317(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  if position(p_gammal in substr(v_def, position(p_gammal in v_def) + 1)) > 0 then
    raise exception 'mutationen (%) hittar texten mer än en gång', p_namn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;
create function pg_temp.trigger317(p_sql text, p_fall int[], p_namn text) returns text language plpgsql as $$
begin
  execute p_sql;
  return pg_temp.rott(p_namn, p_fall);
end $$;
-- Ett projekt tas bort medan ett besvarat ja pekar på det (Codex P1 på #828). Främmande nyckeln (set null) nollar
-- frågans project_id; frysningen ska släppa det, eftersom projektet inte längre finns. Prövas som vid commit
-- (set constraints immediate) och i en deltransaktion. Självtestet tar inte bort något, så det provas här.
create function pg_temp.borttag317() returns text language plpgsql as $$
declare p uuid; q uuid; v text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('Prov 317 borttagning', 'Prov för set null.', 'aktiv')
      returning id into p;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
      'pr_nummer', 990317100, 'rubrik', 'Prov 317: borttagning', 'project_id', p,
      'forklaring', 'Syntetisk fråga i ett prov som rullas tillbaka.', 'rekommendation', 'Endast ett syntetiskt prov.',
      'risk', 'Ingen extern effekt; provet rullas tillbaka.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Inget händer.', 'vid_nej', 'Inget händer.'));
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
    perform zeus_agarbeslut_svara(q, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    set constraints zeus_agarbeslut_frys_317 immediate;
    delete from board_projects where id = p;
    v := case when (select project_id is null and svar = 'ja' from zeus_agarbeslut where id = q) then 'gick igenom'
              else 'fel läge efter borttagningen' end;
    raise exception 'zeus_prov317_klar';
  exception when others then
    if sqlerrm <> 'zeus_prov317_klar' then v := 'stoppad: ' || sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $$;
create function pg_temp.mutera317(p_fn text, p_gammal text, p_ny text, p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure); v text;
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  if position(p_gammal in substr(v_def, position(p_gammal in v_def) + 1)) > 0 then
    raise exception 'mutationen (%) hittar texten mer än en gång', p_namn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  v := pg_temp.borttag317();
  if v = 'gick igenom' then
    raise exception '317: mutationen (%) fångades inte: projektet gick fortfarande att ta bort', p_namn;
  end if;
  return p_namn || ' fångas av borttagningen (' || v || ')';
end $$;
-- Utan mutation går borttagningen igenom.
begin;
do $$
declare v text := pg_temp.borttag317();
begin
  if v <> 'gick igenom' then raise exception '317: ett projekt med ett besvarat ja gick inte att ta bort: %', v; end if;
end $$;
rollback;

-- 1. typ fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.typ is distinct from old.typ then ''typ''\n', '',
                         array[4], 'typ fryses inte');
rollback;
-- 2. id fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.id is distinct from old.id then ''id''\n', '',
                         array[4], 'id fryses inte');
rollback;
-- 3. bunt fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.bunt is distinct from old.bunt then ''bunt''\n', '',
                         array[5, 12], 'bunt fryses inte');
rollback;
-- 4. pr_nummer fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.pr_nummer is distinct from old.pr_nummer then ''pr_nummer''\n', '',
                         array[6, 13], 'pr_nummer fryses inte');
rollback;
-- 5. migration fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.migration is distinct from old.migration then ''migration''\n', '',
                         array[6], 'migration fryses inte');
rollback;
-- 6. fragat_av fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.fragat_av is distinct from old.fragat_av then ''fragat_av''\n', '',
                         array[7], 'fragat_av fryses inte');
rollback;
-- 7. skapad_at fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.skapad_at is distinct from old.skapad_at then ''skapad_at''\n', '',
                         array[8], 'skapad_at fryses inte');
rollback;
-- 8. besvarad_at fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.besvarad_at is distinct from old.besvarad_at then ''besvarad_at''\n', '',
                         array[8], 'besvarad_at fryses inte');
rollback;
-- 9. besvarad_at får sättas till null (bara ändringar mellan två tider stoppas).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.besvarad_at is distinct from old.besvarad_at then',
                         'when new.besvarad_at is not null and new.besvarad_at <> old.besvarad_at then',
                         array[8], 'besvarad_at får bli null');
rollback;
-- 10. forfaller_at fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.forfaller_at is distinct from old.forfaller_at then ''forfaller_at''\n', '',
                         array[8], 'forfaller_at fryses inte');
rollback;
-- 11. verkstalld_at kan ändras när den är satt.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()',
                         E'    when old.verkstalld_at is not null and new.verkstalld_at is distinct from old.verkstalld_at then ''verkstalld_at''\n', '',
                         array[9], 'verkstalld_at sätts mer än en gång');
rollback;
-- 12. omklassificerad_at kan ändras när den är satt.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()',
                         E'    when old.omklassificerad_at is not null and new.omklassificerad_at is distinct from old.omklassificerad_at\n      then ''omklassificerad_at''\n', '',
                         array[9], 'omklassificerad_at sätts mer än en gång');
rollback;
-- 13. verkstalld_at fryses helt, också från null: ja -> verkstalld stoppas.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when old.verkstalld_at is not null and new.verkstalld_at', 'when new.verkstalld_at',
                         array[10], 'verkställandet stoppas');
rollback;
-- 14. Statusen fryses också: alla övergångar efter svaret stoppas.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.typ is distinct from old.typ then ''typ''\n',
                         E'    when new.typ is distinct from old.typ then ''typ''\n    when new.status is distinct from old.status then ''status''\n',
                         array[10, 11], 'statusövergångarna stoppas');
rollback;
-- 15. Felet saknar zeus_spärr och fältet (ett allmänt fel räknas inte som frysningen).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'raise exception ''zeus_spärr: % ändras inte efter ägarens svar (317, fråga %)'', f, old.id;',
                         'raise exception ''fel'';', array[4, 12], 'felet säger inte vad som är fryst');
rollback;
-- 16. Bara frågor med svaret ja fryses (ett nej och en omklassificerad fråga går att ändra).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'  if old.svar is null then\n    return null;',
                         E'  if old.svar is null or old.status <> ''ja'' then\n    return null;', array[9, 13], 'bara ja fryses');
rollback;
-- 17. Triggern är avstängd.
begin;
select pg_temp.trigger317('alter table zeus_agarbeslut disable trigger zeus_agarbeslut_frys_317', array[1, 4, 5],
                          'triggern är avstängd');
rollback;
-- 18. Triggern saknas.
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut', array[1, 4, 8],
                          'triggern saknas');
rollback;
-- 19. Triggern fryser också frågor utan ägarens svar (status ja med besvarad_at, Zeus inom mandat).
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut; '
                          || 'create constraint trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut '
                          || 'deferrable initially deferred for each row '
                          || 'when (old.svar is not null or old.besvarad_at is not null) execute function zeus_agarbeslut_frys_317()',
                          array[1], 'triggern har ett annat villkor');
rollback;
-- 20. Triggern prövar bara uppdateringar av status (en sats som bara byter bunt prövas inte).
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut; '
                          || 'create constraint trigger zeus_agarbeslut_frys_317 after update of status on zeus_agarbeslut '
                          || 'deferrable initially deferred for each row '
                          || 'when (old.svar is not null) execute function zeus_agarbeslut_frys_317()',
                          array[1, 5], 'triggern prövar bara statusändringar');
rollback;
-- 21. Triggern går inte att skjuta upp (prövar vid satsen, inte vid commit).
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut; '
                          || 'create constraint trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut '
                          || 'not deferrable for each row '
                          || 'when (old.svar is not null) execute function zeus_agarbeslut_frys_317()',
                          array[1, 16], 'triggern är inte uppskjuten');
rollback;
-- 22. 253:s svarstrigger är avstängd.
begin;
select pg_temp.trigger317('alter table zeus_agarbeslut disable trigger zeus_agarbeslut_svar_spara', array[1, 3],
                          '253:s svarstrigger är avstängd');
rollback;
-- 23. Triggerfunktionen kan köras av en API-roll.
begin;
select pg_temp.trigger317('grant execute on function zeus_agarbeslut_frys_317() to authenticated', array[15],
                          'triggerfunktionen nås av authenticated');
rollback;
-- 24. Triggerfunktionen är security definer.
begin;
select pg_temp.trigger317('alter function zeus_agarbeslut_frys_317() security definer', array[15],
                          'triggerfunktionen är security definer');
rollback;
-- 25. Självtestet kan köras av service_role.
begin;
select pg_temp.trigger317('grant execute on function zeus_selftest_frys_agarbeslut_317() to service_role', array[15],
                          'självtestet nås av service_role');
rollback;
-- 26. Kategori fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.kategori is distinct from old.kategori then ''kategori''\n', '',
                         array[17], 'kategori fryses inte');
rollback;
-- 27. Rubrik fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.rubrik is distinct from old.rubrik then ''rubrik''\n', '',
                         array[17], 'rubrik fryses inte');
rollback;
-- 28. Forklaring fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.forklaring is distinct from old.forklaring then ''forklaring''\n', '',
                         array[17], 'forklaring fryses inte');
rollback;
-- 29. Rekommendation fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.rekommendation is distinct from old.rekommendation then ''rekommendation''\n', '',
                         array[17], 'rekommendation fryses inte');
rollback;
-- 30. Risk fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.risk is distinct from old.risk then ''risk''\n', '',
                         array[17], 'risk fryses inte');
rollback;
-- 31. Alternativ fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.alternativ is distinct from old.alternativ then ''alternativ''\n', '',
                         array[17], 'alternativ fryses inte');
rollback;
-- 32. Vid_ja fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.vid_ja is distinct from old.vid_ja then ''vid_ja''\n', '',
                         array[17], 'vid_ja fryses inte');
rollback;
-- 33. Vid_nej fryses inte (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.vid_nej is distinct from old.vid_nej then ''vid_nej''\n', '',
                         array[17], 'vid_nej fryses inte');
rollback;
-- 34. Kategori får sättas från null (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.kategori is distinct from old.kategori then',
                         'when old.kategori is not null and new.kategori is distinct from old.kategori then',
                         array[17], 'kategori får sättas från null');
rollback;
-- 35. Rekommendation får bli null (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.rekommendation is distinct from old.rekommendation then',
                         'when new.rekommendation is not null and new.rekommendation is distinct from old.rekommendation then',
                         array[17], 'rekommendation får bli null');
rollback;
-- 36. Risk jämförs med <> (null räknas inte som en ändring) (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.risk is distinct from old.risk then',
                         'when new.risk <> old.risk then',
                         array[17], 'risk jämförs med <> (null räknas inte som en ändring)');
rollback;
-- 37. Alternativ får bli null (Tobias: "Ja, frys även de fälten").
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.alternativ is distinct from old.alternativ then',
                         'when new.alternativ is not null and new.alternativ is distinct from old.alternativ then',
                         array[17], 'alternativ får bli null');
rollback;
-- 38. Detaljer fryses inte (Codex P1 på #828: frågans grund fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.detaljer is distinct from old.detaljer then ''detaljer''\n', '',
                         array[17], 'detaljer fryses inte');
rollback;
-- 39. Kostnad_sek fryses inte (Codex P1 på #828: frågans grund fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.kostnad_sek is distinct from old.kostnad_sek then ''kostnad_sek''\n', '',
                         array[17], 'kostnad_sek fryses inte');
rollback;
-- 40. Lank fryses inte (Codex P1 på #828: frågans grund fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.lank is distinct from old.lank then ''lank''\n', '',
                         array[17], 'lank fryses inte');
rollback;
-- 41. Byggplan_id fryses inte (Codex P1 på #828: frågans grund fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.byggplan_id is distinct from old.byggplan_id then ''byggplan_id''\n', '',
                         array[17], 'byggplan_id fryses inte');
rollback;
-- 42. Detaljer får bli null (Codex P1 på #828: frågans grund fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.detaljer is distinct from old.detaljer then',
                         'when new.detaljer is not null and new.detaljer is distinct from old.detaljer then',
                         array[17], 'detaljer får bli null');
rollback;
-- 43. Byggplan_id får sättas från null (Codex P1 på #828: frågans grund fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.byggplan_id is distinct from old.byggplan_id then',
                         'when old.byggplan_id is not null and new.byggplan_id is distinct from old.byggplan_id then',
                         array[17], 'byggplan_id får sättas från null');
rollback;
-- 44. Project_id fryses inte (Codex P1 på #828: projektet fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'  if f is null and new.project_id is distinct from old.project_id then\n', E'  if false then\n',
                         array[17, 18], 'project_id fryses inte');
rollback;
-- 45. Project_id får bli null fast projektet finns (Codex P1 på #828: projektet fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'if new.project_id is not null or exists (select 1 from board_projects where id = old.project_id) then',
                         'if new.project_id is not null then',
                         array[18], 'project_id får bli null fast projektet finns');
rollback;
-- 46. Project_id får aldrig bli null (borttagningen av ett projekt stoppas) (Codex P1 på #828: projektet fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'if new.project_id is not null or exists (select 1 from board_projects where id = old.project_id) then',
                         'if true then', 'project_id får aldrig bli null (borttagningen av ett projekt stoppas)');
rollback;
-- 47. Project_id får sättas från null (Codex P1 på #828: projektet fryses).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'if f is null and new.project_id is distinct from old.project_id then',
                         'if f is null and old.project_id is not null and new.project_id is distinct from old.project_id then',
                         array[17], 'project_id får sättas från null');
rollback;
-- 48. Ett ja avslutas fast ägarens svar inte är ja (status ja, svar nej) (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'old.status = ''ja'' and old.svar = ''ja''',
                         'old.status = ''ja''',
                         array[21], 'ett ja avslutas fast ägarens svar inte är ja (status ja, svar nej)');
rollback;
-- 49. Ett nej avslutas fast ägarens svar inte är nej (status nej, svar ja) (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'old.status = ''nej'' and old.svar = ''nej''',
                         'old.status = ''nej''',
                         array[21], 'ett nej avslutas fast ägarens svar inte är nej (status nej, svar ja)');
rollback;
-- 50. Ett ja får gå till vilken status som helst (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'', ''omklassificerad'')',
                         'true',
                         array[20], 'ett ja får gå till vilken status som helst');
rollback;
-- 51. Ett nej får gå till vilken status som helst (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'')) then',
                         'true) then',
                         array[20], 'ett nej får gå till vilken status som helst');
rollback;
-- 52. Ett ja får inte omklassificeras (253) (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', '''inaktuell'', ''omklassificerad'')',
                         '''inaktuell'')',
                         array[19], 'ett ja får inte omklassificeras (253)');
rollback;
-- 53. Ett nej får omklassificeras (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'')) then',
                         'new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'', ''omklassificerad'')) then',
                         array[20], 'ett nej får omklassificeras');
rollback;
-- 54. Ett nej får inte bli inaktuellt (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'')) then',
                         'new.status in (''verkstalld'', ''misslyckad'')) then',
                         array[19], 'ett nej får inte bli inaktuellt');
rollback;
-- 55. Ett nej får inte verkställas (avslaget) (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'new.status in (''verkstalld'', ''misslyckad'', ''inaktuell'')) then',
                         'new.status in (''misslyckad'', ''inaktuell'')) then',
                         array[13, 19], 'ett nej får inte verkställas (avslaget)');
rollback;
-- 56. Status prövas inte alls efter svaret (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'if new.status is distinct from old.status\n',
                         E'if false\n',
                         array[20, 21], 'status prövas inte alls efter svaret');
rollback;
-- 57. Status ja eller nej behöver inte stämma med ägarens svar (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'if new.status in (''ja'', ''nej'') and new.status is distinct from new.svar then',
                         'if false then',
                         array[21], 'status ja eller nej behöver inte stämma med ägarens svar');
rollback;
-- 58. Bara status ja behöver stämma med ägarens svar (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'if new.status in (''ja'', ''nej'') and new.status is distinct from new.svar then',
                         'if new.status = ''ja'' and new.status is distinct from new.svar then',
                         array[21], 'bara status ja behöver stämma med ägarens svar');
rollback;
-- 59. En avslutad fråga med svar ja får byta status (verkstalld -> misslyckad) (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'old.status = ''ja'' and old.svar = ''ja''',
                         'old.svar = ''ja''',
                         array[20], 'en avslutad fråga med svar ja får byta status (verkstalld -> misslyckad)');
rollback;
-- 60. En avslutad fråga med svar nej får byta status (verkstalld -> inaktuell) (Codex P1 på #828: status går bara framåt efter svaret).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'old.status = ''nej'' and old.svar = ''nej''',
                         'old.svar = ''nej''',
                         array[20], 'en avslutad fråga med svar nej får byta status (verkstalld -> inaktuell)');
rollback;
