-- 320: mutationsprov för uppföljningen av 316 (Qodos fynd på #827 och #828). Självtestet zeus_selftest_cockpit_fraga_320
-- ska vara grönt i alla 9 delar. Varje mutation tar bort ett skydd i Cockpits rapport (zeus_cockpit_rapportera_272)
-- eller i rättigheterna och ska ge rött i just det fallet; selftest.sh räknar raderna "... fångas av ...". Varje mutation
-- görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh som postgres.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_cockpit_fraga_320() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '320: självtestet är rött: %', fel; end if;
  if n <> 9 then raise exception '320: självtestet gav % rader, väntade 9', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_cockpit_fraga_320() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '320: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera320(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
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

-- 1. Granskning okand ger en ägarfråga igen (Qodo 6895172450: frågan döljs av vyn).
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', 'elsif coalesce(p->>''granskning'','''') not in (''klar'',''saknas'') then',
                         'elsif false then', array[6, 7], 'okand stoppar inte frågan');
rollback;
-- 2. Ett okänt granskningsläge godtas som känt.
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', 'not in (''klar'',''saknas'') then',
                         'not in (''klar'',''saknas'',''okand'') then', array[6], 'okand räknas som känt');
rollback;
-- 3. En väntande fråga med inaktuell text ersätts inte (Qodo Medium på #827).
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)',
                         'and (q.rekommendation is distinct from v_rek or q.vid_ja is distinct from v_vidja) then',
                         'and false then', array[2, 3], 'texten stäms inte av');
rollback;
-- 4. Den inaktuella frågan släpps inte, så ingen ny fråga skapas.
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', E'      q:=null;\n    end if;\n    behov:=q.id is null;',
                         E'    end if;\n    behov:=q.id is null;', array[2, 3], 'ingen ny fråga efter ersättningen');
rollback;
-- 5. En besvarad fråga (ja) ersätts också.
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', 'if q.id is not null and q.bunt=v_bunt and q.status=''vantar'' and q.svar is null',
                         'if q.id is not null and q.bunt=v_bunt and q.status in (''vantar'',''ja'')', array[5], 'ett ja ersätts');
rollback;
-- 6. Frågan skapas med merge-uppmaning oavsett kvalitet.
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', '''rekommendation'',v_rek,  -- 320',
                         '''rekommendation'',''Läs underlaget och merga själv om du godkänner ändringen.'',', array[2], 'rekommendationen följer inte kvaliteten');
rollback;
-- 7. vid_ja skapas med merge-uppmaning oavsett kvalitet.
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', '''vid_ja'',v_vidja,  -- 320',
                         '''vid_ja'',''Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.'',',
                         array[2], 'vid_ja följer inte kvaliteten');
rollback;
-- 8. Texten följer kvaliteten omvänt.
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', 'v_rek:=case when kval_ok then', 'v_rek:=case when not kval_ok then',
                         array[2, 3], 'rekommendationen omvänd');
rollback;
-- 9. blockerande_fynd prövas inte fail-closed (saknat, null eller strängen "false" ger en fråga).
begin;
select pg_temp.mutera320('zeus_cockpit_rapportera_272(jsonb)', 'p#>''{kvalitet,blockerande_fynd}'' is not distinct from ''false''::jsonb) then',
                         'p#>''{kvalitet,blockerande_fynd}'' is distinct from ''true''::jsonb) then', array[8],
                         'blockerande_fynd saknas eller null godtas');
rollback;
-- 10. Rapporten kan köras av authenticated.
begin;
grant execute on function zeus_cockpit_rapportera_272(jsonb) to authenticated;
select pg_temp.rott('rapporten för authenticated', array[9]);
rollback;
-- 11. Självtestet kan köras av service_role.
begin;
grant execute on function zeus_selftest_cockpit_fraga_320() to service_role;
select pg_temp.rott('självtestet för service_role', array[9]);
rollback;
