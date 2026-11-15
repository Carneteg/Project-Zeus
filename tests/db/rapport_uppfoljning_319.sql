-- 319: mutationsprov för uppföljningen av 318 (Qodos fynd på #826). Självtestet zeus_selftest_rapport_uppfoljning_319
-- ska vara grönt i alla 11 delar. Varje mutation tar bort en av 319:s regler i den installerade funktionen och ska ge
-- rött i just den delen; selftest.sh räknar raderna "... fångas av ...". Varje mutation görs i en egen transaktion och
-- rullas tillbaka. Låset på uppdragets rad prövas med två sessioner i tests/db/selftest.sh. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_rapport_uppfoljning_319() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '319: självtestet är rött: %', fel; end if;
  if n <> 11 then raise exception '319: självtestet gav % rader, väntade 11', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_rapport_uppfoljning_319() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '319: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera319(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- 1. En 319-funktion öppnas för authenticated.
begin;
grant execute on function zeus_projektanalys_fortsatt_319(uuid, uuid, jsonb) to authenticated;
select pg_temp.rott('fortsättningen öppen för authenticated', array[1]);
rollback;
-- 1b. Manifestets främmande nyckel project_id saknar index (Codex på #832: prestandarådgivarens unindexed_foreign_keys).
begin;
drop index zeus_projektanalys_fortsattning_project_id_idx;
select pg_temp.rott('project_id utan index', array[1]);
rollback;
-- 2. Omförsökets trigger finns inte (318 som förut).
begin;
drop trigger zeus_projektanalys_ur_uppdrag_z319 on agent_tasks;
select pg_temp.rott('ingen uppsamling vid omförsök', array[2]);
rollback;
-- 3. Omförsöket räknar det nya försöket i stället för försöket som gav svaret.
begin;
select pg_temp.mutera319('zeus_projektanalys_ur_omforsok_319()', '''resultat'', old.forsok);', '''resultat'', new.forsok);', array[2],
                         'fel försök vid omförsöket');
rollback;
-- 4. Källan resultat godtas inte för ett avslutat försök i ett uppdrag som görs om.
begin;
select pg_temp.mutera319('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'and not (p_forsok is not null and p_forsok < coalesce(t.forsok, 0)) then', 'then', array[2, 4],
                         'resultat bara för ett avslutat uppdrag');
rollback;
-- 5. Källan resultat godtas också för det pågående försöket.
begin;
select pg_temp.mutera319('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'p_forsok < coalesce(t.forsok, 0)', 'p_forsok <= coalesce(t.forsok, 0)', array[4], 'resultat för det pågående försöket');
rollback;
-- 6. 318:s uppsamling räknar old.forsok också från pending och failed: samma avsnitt skrivs igen som en ny version.
begin;
select pg_temp.mutera319('zeus_projektanalys_ur_misslyckat_318()', 'case when old.status in (''pending'', ''failed'') then greatest(old.forsok - 1, 0)',
                         'case when false then 0', array[3], 'dubbla skrivningar från pending och failed');
rollback;
-- 7. Ett avsnitt som inte ryms hoppas över (318) i stället för att bli en referens.
begin;
select pg_temp.mutera319('zeus_projektanalys_fortsattning_319(uuid,integer,integer)', 'v_lage[k] := ''referens'';', 'v_lage[k] := ''ute'';',
                         array[5], 'inga referenser');
rollback;
-- 8. Taket räknar bara innehållet (318), inte rubrikerna, referenserna och inledningen.
begin;
select pg_temp.mutera319('zeus_projektanalys_fortsattning_319(uuid,integer,integer)', 'if length(v_text) <= p_budget then',
                         'if (select coalesce(sum(length(v_innehall[j])), 0) from generate_subscripts(v_namn, 1) j where v_lage[j] = ''hel'') <= p_budget then',
                         array[5], 'rubrikerna räknas inte');
rollback;
-- 9. En referens återställs inte.
begin;
select pg_temp.mutera319('zeus_projektanalys_fortsatt_319(uuid,uuid,jsonb)', 'where a.project_id = p and a.mall_version = m.mall_version order by a.id',
                         'where a.project_id = p and a.mall_version = m.mall_version and not coalesce((x ->> ''referens'')::boolean, false) order by a.id',
                         array[5], 'referensen återställs inte');
rollback;
-- 10. Blocket budgeteras inte med utdragen (318: 16 000 tecken, sedan kapas målet från slutet).
begin;
select pg_temp.mutera319('zeus_projektanalys_begar(uuid,text)', 'least(16000, v_tak - length(v_fore) - length(v_efter))', '16000',
                         array[6], 'utdragen kapas av blocket');
rollback;
-- 11. Manifestet sparas inte.
begin;
select pg_temp.mutera319('zeus_projektanalys_begar(uuid,text)', 'if v_fort is not null then  -- 319', 'if false then  -- 319',
                         array[5, 8], 'inget manifest');
rollback;
-- 12. Uppsamlingen läser markören ur målet (318) i stället för manifestet.
begin;
select pg_temp.mutera319('zeus_projektanalys_ur_uppdrag()', 'j := zeus_projektanalys_fortsatt_319(p, new.id, j);  -- 319',
                         'j := zeus_projektanalys_fortsatt_318(p, new.id, new.goal, j);  -- 319', array[8], 'markören i målet räknas');
rollback;
-- 13. Manifestet läses för ett annat projekt.
begin;
select pg_temp.mutera319('zeus_projektanalys_fortsatt_319(uuid,uuid,jsonb)', 'where f.task_id = p_task and f.project_id = p;',
                         'where f.task_id = p_task or f.project_id = p;', array[8], 'ett annat uppdrags manifest');
rollback;
-- 14. Nekandet loggar meddelandets text (265 och 318).
begin;
select pg_temp.mutera319('zeus_projektanalys_ur_uppdrag()', '''orsak'', zeus_projektanalys_nekad_orsak_319(p, v_omg, sqlstate, sqlerrm)));  -- 319',
                         '''orsak'', left(sqlerrm, 300)));  -- 319', array[9], 'sqlerrm loggas');
rollback;
-- 15. Ett okänt meddelande går igenom orört.
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)',
                         '''zeus_spärr: rapporten underkändes eller kunde inte sparas (felkod '' || coalesce(left(p_kod, 5), ''okänd'') || '')'';',
                         'p_meddelande;', array[9, 10], 'okänt meddelande orört');
rollback;
-- 16. Ett citat ur svaret står kvar i den fasta orsaken.
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)', '''^zeus_spärr: citatet ".*" står inte i (.*)$'',
          ''zeus_spärr: citatet "…" står inte i @SOKVAG@'', 1, null)', '''^zeus_spärr: citatet "(.*)" står inte i (.*)$'',
          ''zeus_spärr: citatet "\1" står inte i \2'', null, null)', array[9, 10], 'citatet och sökvägen ur svaret står kvar');
rollback;
-- 17. Sökvägen prövas inte mot projektets utdrag.
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)', 'order by (u.sokvag = g[x.sokvag]) desc limit 1), ''…''));',
                         'order by (u.sokvag = g[x.sokvag]) desc limit 1), g[x.sokvag]));', array[10], 'sökvägen prövas inte');
rollback;
-- 17b. En kortad sökväg (120 tecken, som 237:s och 265:s mallar) jämförs bara exakt (Gemini på #832).
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)', 'or left(u.sokvag, 120) = left(g[x.sokvag], 120))',
                         'or false)', array[10], 'kortad sökväg jämförs bara exakt');
rollback;
-- 17c. Bara utdragets sida kortas (som före Geminis fynd): en hel sökväg längre än 120 tecken blir "…".
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)', 'and (u.sokvag = g[x.sokvag] or left(u.sokvag, 120) = left(g[x.sokvag], 120))',
                         'and left(u.sokvag, 120) = g[x.sokvag]', array[10], 'hel lång sökväg nekas');
rollback;
-- 17d. Lika i de första 120 tecknen ger hela meddelandets sökväg (resten läcker).
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)', 'else left(g[x.sokvag], 120) end',
                         'else g[x.sokvag] end', array[10], 'resten efter 120 tecken läcker');
rollback;
-- 18. Nästa block tar ett äldre nekande utan felkod (med svarets text).
begin;
select pg_temp.mutera319('zeus_projektanalys_fortsattning_319(uuid,integer,integer)', 'where e.event_type = ''projektanalys_nekad'' and e.data ? ''kod'' and',
                         'where e.event_type = ''projektanalys_nekad'' and', array[9], 'äldre nekande i blocket');
rollback;
-- 19. Adminsidans sökväg står kvar oprövad (också en som inte är en ren sökväg).
begin;
select pg_temp.mutera319('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)', 'case when g[x.sti] ~',
                         'case when true or g[x.sti] ~', array[10], 'adminsidans sökväg oprövad');
rollback;
-- 20. Delsvaret prövar inte workern (318 som förut; Codex på #832): en annan worker sparar under det nya försöket.
begin;
select pg_temp.mutera319('zeus_projektanalys_delsvar_spara(uuid,text,uuid)',
                         'if t.id is not null and (p_worker is null or t.claimed_by is distinct from p_worker) then',
                         'if false then', array[11], 'delsvaret utan workerns identitet');
rollback;
-- 21. Den gamla signaturen utan worker finns kvar för service_role.
begin;
create function zeus_projektanalys_delsvar_spara(p_task uuid, p_text text) returns jsonb language sql as $$ select '{}'::jsonb $$;
grant execute on function zeus_projektanalys_delsvar_spara(uuid, text) to service_role;
select pg_temp.rott('delsvarets gamla signatur kvar', array[1]);
rollback;
