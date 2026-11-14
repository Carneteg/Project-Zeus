-- 315: mutationsprov för mergevaktens väg för ägarens Cockpit-ja (Tobias 2026-11-14: "Ja i Cockpit + följdmigration").
-- Självtestet zeus_selftest_mergevakt_cockpit_ja_315 ska vara grönt i alla 16 delar. Varje mutation tar bort ett
-- skydd i den installerade vakten (zeus_merge_vakt), hjälpfunktionen (zeus_cockpit_agarja_315) eller rättigheterna och
-- ska ge rött i just det fallet; selftest.sh räknar raderna "... fångas av ...". Varje mutation görs i en egen
-- transaktion och rullas tillbaka. Körs av tests/db/selftest.sh som postgres.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_mergevakt_cockpit_ja_315() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '315: självtestet är rött: %', fel; end if;
  if n <> 16 then raise exception '315: självtestet gav % rader, väntade 16', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_mergevakt_cockpit_ja_315() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '315: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera315(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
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
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.svar_av = ''tobias.carneteg@gmail.com''', '',
                         array[3], 'svar_av prövas inte');
rollback;
-- 2. Hjälpfunktionen prövar inte headen i frågans bunt.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)',
                         'and a.bunt = ''cockpit272:'' || p_pr || '':'' || (p_bevis ->> ''head_sha'')', '',
                         array[4], 'headen prövas inte');
rollback;
-- 3. Hjälpfunktionen prövar inte frågans PR-nummer.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'where a.pr_nummer = p_pr and', 'where',
                         array[5], 'PR-numret prövas inte');
rollback;
-- 4. Ett ja vid eller efter mergen godtas.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.besvarad_at < at', '',
                         array[6], 'tiden före mergen prövas inte');
rollback;
-- 5. Ett svar före frågan godtas.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.skapad_at <= a.besvarad_at', '',
                         array[6], 'frågan före svaret prövas inte');
rollback;
-- 6. Vakten prövar inte att CI är grön.
begin;
select pg_temp.mutera315('zeus_merge_vakt()', 'r.pr_nummer is not null and r.auto_bevis->>''ci''=''gron''',
                         'r.pr_nummer is not null', array[7], 'grön CI prövas inte');
rollback;
-- 7. Vakten prövar inte att CI gäller samma head som mergebeviset.
begin;
select pg_temp.mutera315('zeus_merge_vakt()',
                         E'and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_315',
                         E'then\n      v_fraga:=zeus_cockpit_agarja_315', array[8], 'CI-headen prövas inte');
rollback;
-- 8. Vakten prövar inte att CI-bedömningen gäller PR:en.
begin;
select pg_temp.mutera315('zeus_merge_vakt()',
                         E'and r.auto_bevis->>''pr''=r.pr_nummer::text and r.auto_bevis->>''sha''=r.sha\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_315',
                         E'and r.auto_bevis->>''sha''=r.sha\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_315',
                         array[8], 'CI-bedömningens PR prövas inte');
rollback;
-- 9. Vakten prövar inte att CI-bedömningen gäller den mergade sha:n.
begin;
select pg_temp.mutera315('zeus_merge_vakt()',
                         E'and r.auto_bevis->>''pr''=r.pr_nummer::text and r.auto_bevis->>''sha''=r.sha\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_315',
                         E'and r.auto_bevis->>''pr''=r.pr_nummer::text\n      and r.auto_bevis->>''head_sha''=r.auto_bevis#>>''{merge_identity,head_sha}'' then\n      v_fraga:=zeus_cockpit_agarja_315',
                         array[8], 'CI-bedömningens sha prövas inte');
rollback;
-- 10. Hjälpfunktionen prövar inte GitHubs mergebevis.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)',
                         'if not zeus_merge_identitet_277(p_bevis, p_pr, p_merge) then', 'if false then',
                         array[9], 'mergebeviset prövas inte');
rollback;
-- 11. Hjälpfunktionen prövar inte att svaret är ja.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.svar = ''ja''', '',
                         array[10], 'svaret ja prövas inte');
rollback;
-- 12. Hjälpfunktionen prövar inte frågans status.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.status in (''ja'', ''verkstalld'')', '',
                         array[13], 'statusen prövas inte');
rollback;
-- 13. Hjälpfunktionen prövar inte producenten.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.fragat_av = ''cockpit_atgard''', '',
                         array[12], 'producenten prövas inte');
rollback;
-- 14. Hjälpfunktionen prövar inte frågans typ.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and a.typ = ''ovrigt''', '',
                         array[12], 'typen prövas inte');
rollback;
-- 15. Hjälpfunktionen godtar ett förfallet ja.
begin;
select pg_temp.mutera315('zeus_cockpit_agarja_315(integer,text,jsonb)', 'and (a.forfaller_at is null or a.forfaller_at >= at)', '',
                         array[14], 'förfallotiden prövas inte');
rollback;
-- 16. Vakten frågar inte efter ägarens ja (315:s väg borta).
begin;
select pg_temp.mutera315('zeus_merge_vakt()', 'v_fraga:=zeus_cockpit_agarja_315(r.pr_nummer,r.sha,r.auto_bevis->''merge_identity'');',
                         'v_fraga:=null;', array[2], 'ägarens väg saknas');
rollback;
-- 17. Hjälpfunktionen kan anropas av service_role.
begin;
grant execute on function zeus_cockpit_agarja_315(integer, text, jsonb) to service_role;
select pg_temp.rott('hjälpfunktionen öppen för service_role', array[16]);
rollback;
-- 18. Vakten kan anropas av authenticated.
begin;
grant execute on function zeus_merge_vakt() to authenticated;
select pg_temp.rott('vakten öppen för authenticated', array[16]);
rollback;
