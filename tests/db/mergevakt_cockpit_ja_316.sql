-- 316: mutationsprov för mergevaktens väg för ägarens Cockpit-ja (Tobias 2026-11-14: "Ja i Cockpit + följdmigration").
-- Självtestet zeus_selftest_mergevakt_cockpit_ja_316 ska vara grönt i alla 25 delar. Varje mutation tar bort ett
-- skydd i den installerade vakten (zeus_merge_vakt), hjälpfunktionen (zeus_cockpit_agarja_316), Cockpits rapport
-- (zeus_cockpit_rapportera_272) eller rättigheterna och
-- ska ge rött i just det fallet; selftest.sh räknar raderna "... fångas av ...". Varje mutation görs i en egen
-- transaktion och rullas tillbaka. Körs av tests/db/selftest.sh som postgres.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_mergevakt_cockpit_ja_316() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '316: självtestet är rött: %', fel; end if;
  if n <> 25 then raise exception '316: självtestet gav % rader, väntade 25', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_mergevakt_cockpit_ja_316() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '316: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera316(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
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

-- 1. Hjälpfunktionen prövar inte att svaret är ägarens.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.svar_av = ''tobias.carneteg@gmail.com''', '',
                         array[3], 'svar_av prövas inte');
rollback;
-- 2. Hjälpfunktionen prövar inte headen i frågans bunt.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)',
                         'and a.bunt = ''cockpit272:'' || p_pr || '':'' || (p_bevis ->> ''head_sha'')', '',
                         array[4], 'headen prövas inte');
rollback;
-- 3. Hjälpfunktionen prövar inte frågans PR-nummer.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'where a.pr_nummer = p_pr and', 'where',
                         array[5], 'PR-numret prövas inte');
rollback;
-- 4. Ett ja vid eller efter mergen godtas.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.besvarad_at < at', '',
                         array[6], 'tiden före mergen prövas inte');
rollback;
-- 5. Ett svar före frågan godtas.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.skapad_at <= a.besvarad_at', '',
                         array[6], 'frågan före svaret prövas inte');
rollback;
-- 6. Vakten prövar inte att CI är grön.
begin;
select pg_temp.mutera316('zeus_merge_vakt()', 'r.pr_nummer is not null and r.auto_bevis->>''ci''=''gron''',
                         'r.pr_nummer is not null', array[7], 'grön CI prövas inte');
rollback;
-- 7. Vakten prövar inte att CI gäller samma head som mergebeviset.
begin;
select pg_temp.mutera316('zeus_merge_vakt()',
                         E'and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_316',
                         E'then\n      v_fraga:=zeus_cockpit_agarja_316', array[8], 'CI-headen prövas inte');
rollback;
-- 8. Vakten prövar inte att CI-bedömningen gäller PR:en.
begin;
select pg_temp.mutera316('zeus_merge_vakt()',
                         E'and r.auto_bevis->>''pr''=r.pr_nummer::text and r.auto_bevis->>''sha''=r.sha\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_316',
                         E'and r.auto_bevis->>''sha''=r.sha\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_316',
                         array[8], 'CI-bedömningens PR prövas inte');
rollback;
-- 9. Vakten prövar inte att CI-bedömningen gäller den mergade sha:n.
begin;
select pg_temp.mutera316('zeus_merge_vakt()',
                         E'and r.auto_bevis->>''pr''=r.pr_nummer::text and r.auto_bevis->>''sha''=r.sha\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_316',
                         E'and r.auto_bevis->>''pr''=r.pr_nummer::text\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_316',
                         array[8], 'CI-bedömningens sha prövas inte');
rollback;
-- 10. Hjälpfunktionen prövar inte GitHubs mergebevis.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)',
                         'if not zeus_merge_identitet_277(p_bevis, p_pr, p_merge) then', 'if false then',
                         array[9], 'mergebeviset prövas inte');
rollback;
-- 11. Hjälpfunktionen prövar inte att svaret är ja.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.svar = ''ja''', '',
                         array[10], 'svaret ja prövas inte');
rollback;
-- 12. Hjälpfunktionen prövar inte frågans status.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.status in (''ja'', ''verkstalld'')', '',
                         array[13], 'statusen prövas inte');
rollback;
-- 13. Hjälpfunktionen prövar inte producenten.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.fragat_av = ''cockpit_atgard''', '',
                         array[12], 'producenten prövas inte');
rollback;
-- 14. Hjälpfunktionen prövar inte frågans typ.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and a.typ = ''ovrigt''', '',
                         array[12], 'typen prövas inte');
rollback;
-- 15. Hjälpfunktionen godtar ett förfallet ja.
begin;
select pg_temp.mutera316('zeus_cockpit_agarja_316(integer,text,jsonb)', 'and (a.forfaller_at is null or a.forfaller_at >= at)', '',
                         array[14], 'förfallotiden prövas inte');
rollback;
-- 16. Vakten frågar inte efter ägarens ja (316:s väg borta).
begin;
select pg_temp.mutera316('zeus_merge_vakt()', 'v_fraga:=zeus_cockpit_agarja_316(r.pr_nummer,r.sha,r.auto_bevis->''merge_identity'');',
                         'v_fraga:=null;', array[16], 'ägarens väg saknas (277:s väg godtar mergen men verkställer inte frågan)');
rollback;
-- 17. Hjälpfunktionen kan anropas av service_role.
begin;
grant execute on function zeus_cockpit_agarja_316(integer, text, jsonb) to service_role;
select pg_temp.rott('hjälpfunktionen öppen för service_role', array[21]);
rollback;
-- 18. Vakten kan anropas av authenticated.
begin;
grant execute on function zeus_merge_vakt() to authenticated;
select pg_temp.rott('vakten öppen för authenticated', array[21]);
rollback;
-- 19. Vakten gör inte frågan verkställd när den godtar mergen.
begin;
select pg_temp.mutera316('zeus_merge_vakt()', ' where id=v_fraga and status=''ja'';', ' where false;',
                         array[16], 'frågan blir inte verkställd');
rollback;
-- 20. Cockpit kräver kvalitetsbeviset också för en PR som kräver ägaren (277:s villkor).
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)',
                         E'  elsif not zeus_kvalitet_giltig(p->''kvalitet'',sha)\n    and not (p->''agare_kravs'' is not distinct from ''true''::jsonb\n             and p#>''{kvalitet,blockerande_fynd}'' is not distinct from ''false''::jsonb) then',
                         '  elsif not zeus_kvalitet_giltig(p->''kvalitet'',sha) then', array[17], 'ägarfrågan kräver kvalitetsbevis');
rollback;
-- 21. Cockpit släpper kvalitetsbeviset också utan agare_kravs.
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', E'and not (p->''agare_kravs'' is not distinct from ''true''::jsonb\n             and p#>', 'and not (p#>',
                         array[19], 'agare_kravs prövas inte');
rollback;
-- 22. Cockpit prövar inte kvalitetsbedömningens blockerande_fynd.
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)',
                         E'p->''agare_kravs'' is not distinct from ''true''::jsonb\n             and p#>''{kvalitet,blockerande_fynd}'' is not distinct from ''false''::jsonb)',
                         'p->''agare_kravs'' is not distinct from ''true''::jsonb)', array[18, 19], 'blockerande_fynd prövas inte');
rollback;
-- 23. Cockpit prövar inte granskningens fynd.
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', '  elsif p->>''granskning''=''fynd'' then', '  elsif false then',
                         array[18], 'granskningsfynd prövas inte');
rollback;
-- 24. Cockpit prövar inte att CI är grön.
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', '  elsif p->>''ci''<>''gron'' or not (p->>''redo'')::boolean then',
                         '  elsif not (p->>''redo'')::boolean then', array[19], 'grön CI prövas inte i Cockpit');
rollback;
-- 25. En äldre heads fråga stoppar som i 277 (ingen ny fråga).
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)',
                         E'\n    and not (q.typ=''ovrigt'' and q.fragat_av=''cockpit_atgard'' and q.status in (''vantar'',''ja'')\n             and q.bunt like ''cockpit272:''||nr||'':%'') then  -- 316: Cockpits fråga för en äldre head ersätts nedan',
                         ' then', array[20], 'en äldre heads fråga ersätts inte');
rollback;
-- 26. En äldre heads fråga blir inte inaktuell.
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', E'       where id=q.id and status in (''vantar'',''ja'');\n      q:=null;',
                         E'       where false;\n      q:=null;', array[20], 'den gamla frågan blir inte inaktuell');
rollback;
-- 27. Den nya headen får ingen egen fråga (den gamla återanvänds).
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', E'       where id=q.id and status in (''vantar'',''ja'');\n      q:=null;',
                         E'       where id=q.id and status in (''vantar'',''ja'');', array[20], 'den nya headen får ingen egen fråga');
rollback;
-- 28. Vakten kräver inte giltig kvalitet på 316:s väg (Codex P1 på #827: då skulle ja:et ersätta kvalitetsbeviset).
begin;
select pg_temp.mutera316('zeus_merge_vakt()',
                         ' and zeus_kvalitet_giltig(r.auto_bevis->''kvalitet'',r.auto_bevis->>''head_sha'')
      and r.auto_bevis->>''pr''=r.pr_nummer::text and r.auto_bevis->>''sha''=r.sha
      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then
      v_fraga:=zeus_cockpit_agarja_316',
                         '
      and r.auto_bevis->>''pr''=r.pr_nummer::text and r.auto_bevis->>''sha''=r.sha
      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then
      v_fraga:=zeus_cockpit_agarja_316', array[24], 'vakten kräver inte giltig kvalitet');
rollback;
-- 29. Vakten låter ägarens ja ersätta isolerad_provning och rollback ("Bara de två", ersatt av "Följ Codex").
begin;
select pg_temp.mutera316('zeus_merge_vakt()',
                         'and zeus_kvalitet_giltig(r.auto_bevis->''kvalitet'',r.auto_bevis->>''head_sha'')
      and r.auto_bevis->>''pr''=',
                         'and zeus_kvalitet_giltig(jsonb_set(r.auto_bevis->''kvalitet'',''{kontroller}'',(r.auto_bevis#>''{kvalitet,kontroller}'')||''{"isolerad_provning": true, "rollback": true}''::jsonb),r.auto_bevis->>''head_sha'')
      and r.auto_bevis->>''pr''=', array[24], 'ägarens ja ersätter isolerad_provning och rollback');
rollback;
-- 30. Cockpits mergeavstämning kräver inte giltig kvalitet (Codex P1, rapportens mergeavstämning).
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)',
                         E'\n      and zeus_kvalitet_giltig(p->''kvalitet'',sha)\n      and zeus_cockpit_merge_ja_277(nr,',
                         E'\n      and zeus_cockpit_merge_ja_277(nr,', array[23, 24], 'rapportens mergeavstämning kräver inte giltig kvalitet');
rollback;
-- 34. Vakten skriver om en fråga som rapporten redan verkställt (dubbel effekt).
begin;
select pg_temp.mutera316('zeus_merge_vakt()', ' where id=v_fraga and status=''ja'';', ' where id=v_fraga;',
                         array[23], 'vakten skriver om en verkställd fråga');
rollback;
-- 35. Cockpit ställer frågan också när kvalitetsbedömningen saknas (blockerande_fynd prövas inte fail-closed).
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', 'p#>''{kvalitet,blockerande_fynd}'' is not distinct from ''false''::jsonb) then',
                         'p#>''{kvalitet,blockerande_fynd}'' is distinct from ''true''::jsonb) then', array[19],
                         'en saknad kvalitetsbedömning ger en ägarfråga');
rollback;
-- 36. Cockpit uppmanar till merge med ägarens ja fast kvalitetsbeviset är ogiltigt (Qodo High, Codex på #827).
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', '    if giltigt_ja and not kval_ok then', '    if false then',
                         array[25], 'ett ja med ogiltig kvalitet väntar inte');
rollback;
-- 37. Frågans rekommendation och vid_ja uppmanar till merge fast kvalitetsbeviset är ogiltigt.
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', '''rekommendation'',case when kval_ok then',
                         '''rekommendation'',case when true then', array[25], 'rekommendationen uppmanar till merge');
rollback;
begin;
select pg_temp.mutera316('zeus_cockpit_rapportera_272(jsonb)', '''vid_ja'',case when kval_ok then',
                         '''vid_ja'',case when true then', array[25], 'vid_ja uppmanar till merge');
rollback;
