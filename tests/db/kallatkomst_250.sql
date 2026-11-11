-- 250: planeraren läser projektets repo, och saknad källa blir ett uppdrag, inte ett avslag (Tobias 2026-11-06).
-- Självtestet zeus_selftest_kallatkomst_250 ska vara grönt i alla femton delar, och 212:s, 227:s och 229:s självtester
-- (som använder zeus_byggdel_beroenden_klara och zeus_byggorder_vantar) ska också vara gröna. Mutationsproven tar bort
-- det 250 lägger till (grinden i urvalet och i väntan, läsfelet, kraver_kod, sökvägsprovet, nya filer i tidigare delar,
-- repo- och exekverarkontrollen, ägarfrågan bara när ägaren behövs, lagningen, intervallet, ägarens ja, ett uppdrag i
-- taget, omprövningen, ordern, ingen modell utan läst repo, planens läsning, rättigheterna, och efter Qodos granskning
-- maskeringen av läsfelet, rättningsordrar i grinden och i omplaneringen, och ett uppdrag som körs igen, och i andra omgången antagandena utan läst repo, det avkortade trädet, ägarens ja
-- och låsen, och i tredje omgången tidigare delars nya filer utan läst repo, och efter den oberoende granskningen åtkomstfrågans
-- kategori under 253, sökvägsprovet och skrivrätten utan läst repo); varje mutation ska ge rött
-- i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from agent_tasks), '') || coalesce((select count(*)::text from zeus_repo_lasningar), '')
          || coalesce((select string_agg(x.id::text || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into fore;
  for r in select * from zeus_selftest_kallatkomst_250() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_byggorder_budget_229', 'zeus_selftest_nasta_steg_230', 'zeus_selftest_nasta_atgard_251'] loop
    if to_regproc(t) is not null then
      for r in execute format('select * from %I()', t) loop
        if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
      end loop;
    end if;
  end loop;
  select md5(coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from agent_tasks), '') || coalesce((select count(*)::text from zeus_repo_lasningar), '')
          || coalesce((select string_agg(x.id::text || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into efter;
  if fel <> '' then raise exception '250: självtestet är rött: %', fel; end if;
  if n <> 15 then raise exception '250: självtestet gav % rader, väntade 15', n; end if;
  if fore <> efter then raise exception '250: självtestet lämnade händelser, frågor, uppdrag, läsningar eller ordrar efter sig'; end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_kallatkomst_250() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '250: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera250(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Urvalet utan grinden: delen som kräver kod får en order fast repot inte är läst: prov 3 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_beroenden_klara(uuid,jsonb)', 'and zeus_byggdel_kallhinder(p_plan, p_del) is null  -- 250',
                         'and true', array[3], 'urvalet utan grinden');
rollback;
-- B. Väntan utan grinden: en planerad order för en väntande del startar: prov 3 rött.
begin;
select pg_temp.mutera250('zeus_byggorder_vantar(uuid)', 'if zeus_byggorder_kallhinder(p_order) is not null then  -- 250',
                         'if false then  -- 250', array[3], 'väntan utan grinden');
rollback;
-- C. Ett läsfel spärrar inte delen som kräver kod: prov 3 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)',
                         'return ''repo_olast: delen bygger på kod i '' || v_repo || '' och repot är inte läst än (åtkomsten lagas)'';',
                         'return null;', array[3], 'läsfelet spärrar inte');
rollback;
-- D. kraver_kod false räknas inte: delen utan kod väntar också: prov 3 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)',
                         'if jsonb_typeof(p_del -> ''kraver_kod'') = ''boolean'' and not (p_del ->> ''kraver_kod'')::boolean then',
                         'if false then', array[3], 'kraver_kod räknas inte');
rollback;
-- E. Inget sökvägsprov: en gissad sökväg går in: prov 5 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'where not zeus_sokvag_finns(l.sokvagar || l.lasta, v)',
                         'where false and not zeus_sokvag_finns(l.sokvagar || l.lasta, v)', array[5], 'inget sökvägsprov');
rollback;
-- F. Nya filer i tidigare delar räknas inte: prov 7 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'where (d ->> ''nr'')::int < v_nr',
                         'where false', array[7], 'tidigare delars nya filer');
rollback;
-- G. Läsningen av ett annat repo sparas: prov 1 rött.
begin;
select pg_temp.mutera250('zeus_repo_lasning_spara(uuid,uuid,jsonb)', 'if b ->> ''repo'' is distinct from v_repo then',
                         'if false then', array[1], 'annat repo');
rollback;
-- H. En läst fil utanför trädet sparas: prov 1 rött.
begin;
select pg_temp.mutera250('zeus_repo_lasning_spara(uuid,uuid,jsonb)', 'if exists (select 1 from unnest(v_lasta) x where not x = any(v_vagar))',
                         'if false', array[1], 'läst fil utanför trädet');
rollback;
-- I. En annan exekverare får repot: prov 1 rött.
begin;
select pg_temp.mutera250('zeus_kalluppdrag_las(uuid,uuid)', 't.claimed_by is distinct from p_worker or ', '', array[1], 'annan exekverare');
rollback;
-- J. Varje läsfel blir en ägarfråga (även ett nätfel): prov 2 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_folj(uuid)', 'if l.felklass in (''ingen_nyckel'', ''installation'', ''behorighet'')',
                         'if true', array[2], 'fråga för varje fel');
rollback;
-- K. Ingen ägarfråga när bara ägaren kan laga åtkomsten: prov 4 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_folj(uuid)', 'if l.felklass in (''ingen_nyckel'', ''installation'', ''behorighet'')',
                         'if false', array[4], 'ingen ägarfråga');
rollback;
-- L. En lyckad läsning lagar inte åtkomstuppdraget: prov 5 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_folj(uuid)', 'if k.id is not null then
      update zeus_kallatkomst set status = ''lagad''', 'if false then
      update zeus_kallatkomst set status = ''lagad''', array[5], 'ingen lagning');
rollback;
-- M. Inget intervall: svepet försöker igen direkt: prov 4 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_svep_plan(uuid)', 'if v_senast.created_at > now() - make_interval(hours => v_h)',
                         'if false', array[4], 'inget intervall');
rollback;
-- N. Ägarens ja räknas inte: prov 5 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_svep_plan(uuid)', 'and not exists (select 1 from zeus_agarbeslut b where b.id = k.agarbeslut_id',
                         'and not exists (select 1 from zeus_agarbeslut b where false and b.id = k.agarbeslut_id', array[5], 'ägarens ja');
rollback;
-- O. Ett andra uppdrag medan det första väntar: prov 3 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_svep_plan(uuid)', 'if v_senast.status in (''pending'', ''claimed'', ''running'', ''waiting_approval'') then',
                         'if false then', array[3], 'två uppdrag samtidigt');
rollback;
-- P. Omplaneringen prövar inte sökvägarna igen: prov 5 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_omplanera(uuid,uuid,jsonb)', 'if v_h is not null then', 'if false then', array[5], 'ingen omprövning');
rollback;
-- Q. Den planerade ordern får inte omplaneringen: prov 6 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_omplanera(uuid,uuid,jsonb)', 'and status = ''planerad'';  -- 250: alla försök',
                         'and false;', array[6], 'ordern ändras inte');
rollback;
-- R. Omplaneringen kör modellen utan läst repo: prov 4 rött.
begin;
select pg_temp.mutera250('zeus_repo_lasning_spara(uuid,uuid,jsonb)', '''kor_modell'', l.status = ''ok'' or not (u ->> ''omplanering'')::boolean',
                         '''kor_modell'', true', array[4], 'modell utan läst repo');
rollback;
-- S. Planen får inte planeringsuppdragets läsning: prov 2 rött.
begin;
select pg_temp.mutera250('zeus_byggplan_kalla_satt()', 'if new.foreslagen_av_task is not null then', 'if false then', array[2], 'planens läsning');
rollback;
-- T. En omplanering utan läst repo loggas inte som väntande: prov 4 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_ur_omplanering()', '''byggdel_omplanering_vantar''', '''byggdel_omplanering_x''',
                         array[4], 'väntan loggas inte');
rollback;
-- U. Bytet kan ändra kostnaden uppåt utan spärr och utan sha: prov 6 rött (sha256 räknas inte om).
begin;
select pg_temp.mutera250('zeus_byggdel_omplanera(uuid,uuid,jsonb)', 'update zeus_byggplaner set delar = v_delar, total_sek = v_summa, sha256 = v_sha',
                         'update zeus_byggplaner set delar = v_delar, total_sek = v_summa', array[6], 'sha256 räknas inte om');
rollback;
-- V. Inloggade når läsningen: prov 15 rött.
begin;
grant execute on function zeus_repo_lasning_spara(uuid, uuid, jsonb) to authenticated;
select pg_temp.rott('inloggade sparar läsningar', array[15]);
rollback;
-- W. Tjänsterollen läser åtkomstuppdragen: prov 15 rött.
begin;
grant select on zeus_kallatkomst to service_role;
select pg_temp.rott('tjänsterollen läser tabellen', array[15]);
rollback;
-- X. Ett nej på åtkomstfrågan frågas om (som i #588 före granskningen): prov 8 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_folj(uuid)', 'b.status in (''ja'', ''verkstalld'')', 'b.status not in (''vantar'')',
                         array[8], 'ett nej frågas om');
rollback;
-- Y. En del utan kod får peka på befintliga filer utan läst repo: prov 7 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'if cardinality(v_saknas) = 0 then  -- 250: utan läst repo',
                         'if true then  -- 250: utan läst repo', array[7], 'del utan kod med befintlig sökväg');
rollback;
-- Efter Qodos granskning av #588 (tre höga fynd).
-- Z1. Läsfelets orsak sparas omaskerad (en nyckel når läsningen, åtkomstuppdraget och frågan): prov 9 rött.
begin;
select pg_temp.mutera250('zeus_repo_lasning_spara(uuid,uuid,jsonb)', 'nullif(btrim(zeus_maskera(b ->> ''orsak'')), '''')',
                         'nullif(btrim(b ->> ''orsak''), '''')', array[9], 'orsaken maskeras inte');
rollback;
-- Z2. En rättningsorder prövas inte av grinden (bara forsok 0, som före granskningen): prov 10 rött.
begin;
select pg_temp.mutera250('zeus_byggorder_kallhinder(uuid)', 'where o.id = p_order and o.status = ''planerad''',
                         'where o.id = p_order and o.status = ''planerad'' and o.forsok = 0', array[10], 'rättningsorder utan grind');
rollback;
-- Z3. Ett uppdrag som körs igen får inte spara sin nya läsning (nekas, och planerar utan repot): prov 10 rött.
begin;
select pg_temp.mutera250('zeus_repo_lasning_spara(uuid,uuid,jsonb)', 'v_nytt := l.id is not null and',
                         'v_nytt := false and', array[10], 'omförsöket läser inte om');
rollback;
-- Z4. Väntelistan ser bara första ordern: en väntande rättning planeras aldrig om: prov 11 rött.
begin;
select pg_temp.mutera250('zeus_byggplan_kallvantan(uuid)', 'o.status = ''planerad'' order by o.forsok desc limit 1',
                         'o.status = ''planerad'' and o.forsok = 0 limit 1', array[11], 'rättningen saknas i väntelistan');
rollback;
-- Z5. Omplaneringen ändrar bara en första order: rättningsordern behåller den gissade sökvägen: prov 11 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_omplanera(uuid,uuid,jsonb)', 'and status = ''planerad'';  -- 250: alla försök',
                         'and status = ''planerad'' and forsok = 0;', array[11], 'rättningsordern omplaneras inte');
rollback;
-- Z6. Rättningsordern tappar granskningens text vid omplaneringen: prov 11 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_omplanera(uuid,uuid,jsonb)', 'when forsok = 0 then d ->> ''mal''',
                         'when true then d ->> ''mal''', array[11], 'granskningens text tappas');
rollback;
-- Andra omgången av Qodos granskning (två höga, fyra medel).
-- Z7. Utan läst repo prövas inte antagandena i en del utan kod: prov 12 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'then p_del -> ''antaganden'' else ''[]''::jsonb end)) s',
                         'then ''[]''::jsonb else ''[]''::jsonb end)) s', array[12], 'antagandena prövas inte');
rollback;
-- Z14. Utan läst repo räknas bara delens egna nya filer, inte tidigare delars: prov 12 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'or not (v = any(v_nya)));',
                         'or not (v = any(array(select jsonb_array_elements_text(case when jsonb_typeof(p_del -> ''nya'') = ''array'' '
                         || 'then p_del -> ''nya'' else ''[]''::jsonb end)))));',
                         array[12], 'tidigare delars nya filer räknas inte utan läst repo');
rollback;
-- Z15. (Granskningen av #588, 253) Åtkomstfrågan utan kategori: med 253 blir en saknad installation ett tekniskt
--      ärende, och ägaren får ingen fråga: prov 8 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_folj(uuid)',
                         '''kategori'', case when l.felklass = ''ingen_nyckel'' then ''nyckel'' else ''inloggning'' end,',
                         '''kategori'', null::text,', array[8], 'åtkomstfrågan utan kategori');
rollback;
-- Z16. (Granskningen av #588) Sökvägarna prövas inte med zeus_byggorder_sokvag_ok: [z-a] får grinden att kasta fel,
--      och .. och absoluta sökvägar godtas: prov 7 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'if cardinality(v_ogiltig) > 0 then', 'if false then',
                         array[7], 'sökvägarna prövas inte');
rollback;
-- Z17. (Granskningen av #588) Utan läst repo ger en ny fil skrivrätt över ett mönster eller en mapp: prov 7 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'where v ~ ''[*]'' or right(v, 1) = ''/'' or not (v = any(v_nya)));',
                         'where not exists (select 1 from unnest(v_nya) n where n = v or zeus_sokvag_finns(array[n], v)));',
                         array[7], 'en ny fil ger skrivrätt över ett mönster');
rollback;
-- Z8. En fil som lästes direkt i ett avkortat träd nekas som "utanför trädet": prov 13 rött.
begin;
select pg_temp.mutera250('zeus_repo_lasning_spara(uuid,uuid,jsonb)',
                         'and not (case when l.id is null or v_nytt then coalesce((b ->> ''trunkerad'')::boolean, false) else l.trunkerad end)',
                         'and true', array[13], 'avkortat träd nekar direkt lästa filer');
rollback;
-- Z9. Lästa filer räknas inte som befintliga: prov 13 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'zeus_sokvag_finns(l.sokvagar || l.lasta, v)',
                         'zeus_sokvag_finns(l.sokvagar, v)', array[13], 'lästa filer räknas inte');
rollback;
-- Z10. Ett avkortat träd räknas som bevis för att en fil saknas (sokvag_saknas): prov 13 rött.
begin;
select pg_temp.mutera250('zeus_byggdel_kallhinder(uuid,jsonb)', 'if v_saknas is not null and l.trunkerad then',
                         'if false then', array[13], 'avkortat träd som bevis');
rollback;
-- Z11. Ägarens ja startar inte svepet (väntar på cron): prov 5 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_ja()', 'perform zeus_kallatkomst_svep_plan(v);', 'null;', array[5], 'ägarens ja startar inget svep');
rollback;
-- Z12. Uppföljningen låser inte per projekt: prov 14 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_folj(uuid)', 'perform pg_advisory_xact_lock(2501, hashtext(l.project_id::text));',
                         'null;', array[14], 'uppföljningen utan lås');
rollback;
-- Z13. Svepet låser inte per plan: prov 14 rött.
begin;
select pg_temp.mutera250('zeus_kallatkomst_svep_plan(uuid)', 'perform pg_advisory_xact_lock(2502, hashtext(p_plan::text));',
                         'null;', array[14], 'svepet utan lås');
rollback;
