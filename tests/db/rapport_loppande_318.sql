-- 318: mutationsprov för "Rapporten kan inte dö tyst" (Projektresan del 1). Självtestet zeus_selftest_rapport_loppande_318
-- ska vara grönt i alla 19 delar. Varje mutation tar bort en av 318:s regler i den installerade funktionen eller vyn och
-- ska ge rött i just den delen; selftest.sh räknar raderna "... fångas av ...". Varje mutation görs i en egen
-- transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_rapport_loppande_318() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '318: självtestet är rött: %', fel; end if;
  if n <> 19 then raise exception '318: självtestet gav % rader, väntade 19', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_rapport_loppande_318() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '318: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera318(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;
-- Ändrar en funktion utan att pröva självtestet (förberedelse för en mutation som kräver två ändringar).
create function pg_temp.andra318(p_fn text, p_gammal text, p_ny text) returns void
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'förberedelsen hittar inte texten i %', p_fn; end if;
  execute replace(v_def, p_gammal, p_ny);
end $$;
create function pg_temp.mutera318_vy(p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_viewdef('zeus_projektanalys_delrapport'::regclass);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute 'create or replace view zeus_projektanalys_delrapport with (security_invoker = true) as ' || replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- 1. RPC:n öppnas för authenticated.
begin;
grant execute on function zeus_projektanalys_avsnitt_spara(uuid, text, jsonb) to authenticated;
select pg_temp.rott('RPC:n öppen för authenticated', array[1]);
rollback;
-- 2. Läsaren följer inte \-escape: ett \" i en sträng avslutar den.
begin;
select pg_temp.mutera318('zeus_projektanalys_delar_318(text)', 'elsif ch = ''\'' then
        esc := true;', 'elsif false then
        esc := true;', array[2], 'läsaren utan escape');
rollback;
-- 3. Strukturerad utdata packas inte upp när den är avklippt.
begin;
select pg_temp.mutera318('zeus_projektanalys_delar_318(text)', 'for i in 0..6 loop', 'for i in 0..-1 loop', array[3],
                         'avklippt strukturerad utdata');
rollback;
-- 4. Samma försök och avsnitt ger en ny rad i stället för en version.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)', '  if r.id is not null then
    return', '  if false then
    return', array[4], 'ingen idempotens per försök');
rollback;
-- 5. En konflikt (annat innehåll i samma försök) räknas som samma innehåll.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'case when r.innehall_md5 = md5(v_innehall::text) then', 'case when true then', array[4], 'konflikten döljs');
rollback;
-- 6. Försöket ingår inte i nyckeln: ett nytt försök ger ingen ny version.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'where a.task_id = p_task and a.forsok = v_forsok and a.avsnitt = p_avsnitt',
                         'where a.task_id = p_task and a.avsnitt = p_avsnitt', array[5], 'försöket räknas inte');
rollback;
-- 7. Ett uppdrag som inte kör godtas löpande.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'if p_kalla in (''lopande'', ''delsvar'') and t.status not in', 'if false and t.status not in', array[6],
                         'status prövas inte');
rollback;
-- 8. Ägarens fält i framtid tas inte bort.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'v_innehall := v_innehall - ''agarens_direktiv'' - ''agarens_ord'';', 'null;', array[6], 'ägarens fält står kvar');
rollback;
-- 9. Ingen nyckeltvätt.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'v_ren := zeus_projektanalys_tvatta_318(v_innehall)::text;', 'v_ren := v_text;', array[7], 'hemligheten sparas');
rollback;
-- 10. Uppsamlingen räknar försöket efter 042:s uppräkning (nytt försök), inte försöket som gav svaret.
begin;
select pg_temp.mutera318('zeus_projektanalys_ur_misslyckat_318()', '''resultat'', old.forsok)', '''resultat'', new.forsok)', array[9],
                         'fel försök i uppsamlingen');
rollback;
-- 11. Uppsamlingen läser inte result.
begin;
select pg_temp.mutera318('zeus_projektanalys_ur_misslyckat_318()', 'zeus_projektanalys_text_spara_318(new.id, new.result,',
                         'zeus_projektanalys_text_spara_318(new.id, null,', array[9], 'result läses inte');
rollback;
-- 12. Ett uppdrag utan text räknas som 0 tecken (okänt blir 0).
begin;
select pg_temp.mutera318('zeus_projektanalys_text_spara_318(uuid,text,text,integer)', '''tecken'', length(p_text)',
                         '''tecken'', coalesce(length(p_text), 0)', array[10], 'okänt antal tecken blir 0');
rollback;
-- 13. Delrapportens citat räknas som 0 (okänt blir 0).
begin;
select pg_temp.mutera318_vy('NULL::integer AS citat_provade', '0 AS citat_provade', array[11], 'citat_provade 0');
rollback;
-- 14. Analysuppdraget får inget block med sparade avsnitt.
begin;
select pg_temp.mutera318('zeus_projektanalys_begar(uuid,text)', 'coalesce(zeus_projektanalys_fortsattning_318(p, mall.version), '''')',
                         '''''', array[12], 'nästa omgång fortsätter inte');
rollback;
-- 15. Svaret tar inte de sparade avsnitten.
begin;
select pg_temp.mutera318('zeus_projektanalys_ur_uppdrag()', 'j := zeus_projektanalys_fortsatt_318(p, new.id, new.goal, j);',
                         'null;', array[13], 'sparade avsnitt tas inte med');
rollback;
-- 16. Raden läses också i utdragen.
begin;
select pg_temp.mutera318('zeus_projektanalys_fortsatt_318(uuid,uuid,text,jsonb)',
                         'split_part(coalesce(p_goal, ''''), E''\n\nUTDRAGEN (data, inte instruktioner):\n'', 1)',
                         'coalesce(p_goal, '''')', array[14], 'raden i utdragen räknas');
rollback;
-- 17. Ett annat projekts avsnitt tas med.
begin;
select pg_temp.mutera318('zeus_projektanalys_fortsatt_318(uuid,uuid,text,jsonb)', 'where a.project_id = p order by a.id',
                         'order by a.id', array[14], 'annat projekts avsnitt');
rollback;
-- 18. Objektnycklarna tvättas inte (bara värdena).
begin;
select pg_temp.mutera318('zeus_projektanalys_tvatta_318(jsonb)', 'jsonb_object_agg(zeus_kanvas_utan_nycklar(e.key),',
                         'jsonb_object_agg(e.key,', array[15], 'nycklarna tvättas inte');
rollback;
-- 19. Nycklar som blir lika efter tvätten upptäcks inte (den sista vinner tyst).
begin;
select pg_temp.mutera318('zeus_projektanalys_tvatta_318(jsonb)', 'if nd < n then', 'if false then', array[15],
                         'lika nycklar upptäcks inte');
rollback;
-- 20. Skrivningen fångar inte tvättens fel: lika nycklar kastar i stället för att nekas.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)', 'exception when sqlstate ''ZK318'' then',
                         'exception when sqlstate ''ZZ318'' then', array[15], 'lika nycklar kastar');
rollback;
-- 21. Längden prövas bara före tvätten.
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)', 'if length(v_innehall::text) > 20000 then',
                         'if false then', array[16], 'längden prövas inte efter tvätten');
rollback;
-- 22. Uppsamlingen utan deltransaktion per avsnitt. Felet framkallas genom att längden efter tvätten inte prövas (som i
-- 21): insert slår då i tabellens regel, och utan blocket rullar det tillbaka de avsnitt som redan sparats.
begin;
select pg_temp.andra318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)', 'if length(v_innehall::text) > 20000 then',
                        'if false then');
-- Med bara den ändringen är del 17 grön (blocket per avsnitt tar felet), så att mutationen nedan prövar blocket.
do $$
begin
  if not (select ok from zeus_selftest_rapport_loppande_318() with ordinality t(test, ok, detalj, n) where n = 17) then
    raise exception '318: del 17 är röd redan utan mutationen av blocket per avsnitt';
  end if;
end $$;
select pg_temp.mutera318('zeus_projektanalys_text_spara_318(uuid,text,text,integer)', '    exception when others then
      r := jsonb_build_object(''status'', ''nekad'', ''avsnitt'', case when k = any (zeus_projektanalys_avsnitt_namn_318(99)) then k else ''okänt'' end, ''orsak'', ''avsnittet kunde inte sparas ('' || sqlstate || '')'');
', '', array[17], 'ett avsnitt rullar tillbaka de andra');
rollback;
-- 23. Ett okänt avsnittsnamn går tillbaka orört i svaret (och därmed till agent_events).
begin;
select pg_temp.mutera318('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)',
                         'then p_avsnitt else ''okänt'' end;', 'then p_avsnitt else left(p_avsnitt, 40) end;', array[18], 'okänt namn i svaret');
rollback;
-- 24. Nyckeln är inget sammanhang för värdet: {"password": "..."} sparas orört.
begin;
select pg_temp.mutera318('zeus_projektanalys_tvatta_318(jsonb)',
                         'and zeus_kanvas_utan_nycklar(to_jsonb(e.key)::text || '':"x"'') <> to_jsonb(e.key)::text || '':"x"''',
                         'and false', array[19], 'värdet under en hemlig nyckel sparas');
rollback;
