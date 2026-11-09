-- Mutationsprov för 237: slås ett av villkoren ut ska zeus_selftest_projektimport_237() bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna.
\set ON_ERROR_STOP 1

-- p_agare: självtestet körs med ägarens session (session_user authenticator, som PostgREST); annars i direkt SQL,
-- där provet är att falska ägarclaims nekas.
create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text, p_agare boolean default true)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen hittar inte texten exakt en gång i %: %', p_fn, p_gammal;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  -- Planerna som självtestet sparade i sessionen (konstanter ur immutable-funktioner som zeus_glob_stjarna) gäller inte
  -- längre efter mutationen; de görs om. Efter 265 låg en sådan plan kvar från förra provet i samma session, och
  -- mutationen av zeus_glob_stjarna syntes inte.
  discard plans;
  if p_agare then
    grant execute on function zeus_selftest_projektimport_237() to authenticator;
    execute 'set local session authorization authenticator';
  end if;
  select string_agg(test, ' | ') into v_fall from zeus_selftest_projektimport_237() where ok is not true;
  if p_agare then
    execute 'reset session authorization';
  end if;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen "%" i % fångades inte av "%": röda prov %', p_gammal, p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ': ' || p_gammal || ' fångas av ' || p_test;
end $$;

-- Importen
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'if not zeus_import_tillaten() then', 'if false then', 'bara ägaren importerar');
rollback;
begin;
select pg_temp.mutera('zeus_import_tillaten()',
  'or (zeus_request_role() = '''' and', 'or (true and', 'bara ägaren importerar', false);
rollback;
begin;
select pg_temp.mutera('zeus_agarens_session()',
  'select session_user::text = ''authenticator'' and', 'select', 'bara ägaren importerar', false);
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_svar()',
  'if not zeus_agarens_session() then', 'if false then', 'bara ägaren svarar och sätter målprofilen', false);
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'if v_fas not in (''Validering'', ''Bygge'') then', 'if v_fas not in (''Validering'', ''Bygge'', ''Lansering'') then',
  'fasen är Validering eller Bygge');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'or v_ovriga + v_budget > v_tak then', 'then', 'budgeten ryms i totaltaket');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'if v_budget <= 0 or', 'if', 'budgeten ryms i totaltaket');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'select * into v_finns from zeus_projekt_import where lower(repo) = lower(v_repo);',
  'select * into v_finns from zeus_projekt_import where repo = v_repo;', 'importen är idempotent på repot');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'if lower(v_repo) in (''carneteg/project-zeus'', ''carneteg/zeus-produkter'') then', 'if false then',
  'validering av repo, fas och budget');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  '''vantar'', false, true);', '''vantar'', false, false);', 'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'perform zeus_forstaelse_skriv_in(v_projekt, ''import'');', 'null;', 'ingen plan, order eller planering före Proceed');
rollback;

-- Infrastrukturen: ett importerat repo får bara ett verifieringskvitto
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  'if j.importerad and p_result->>''status''=''klar'' then', 'if false then', 'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  'if j.repo_id is not null and j.repo_id is distinct from p_result->>''repo_id'' then', 'if false then',
  'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_ta(bigint)',
  'and (zeus_projekt_baslinje_godkand(q.project_id) or zeus_projekt_fore_plan(q.project_id) is not null)))',
  '))', 'ingen plan, order eller planering före Proceed');
rollback;

-- Underlaget och analysen
begin;
select pg_temp.mutera('zeus_projekt_underlag_lease(uuid,uuid,bigint)',
  'k.lease is distinct from p_lease or ', '', 'underlaget ger ett analysuppdrag med mallen');
rollback;
begin;
select pg_temp.mutera('zeus_uppdrag_baslinje_guard()',
  'if new.goal ~ ''^\[TEXTLÄGE\] \[PROJEKTANALYS '' and coalesce(current_setting(''zeus.forstaelse_fn'', true), '''') <> ''1'' then',
  'if false then', 'underlaget ger ett analysuppdrag med mallen');
rollback;
begin;
select pg_temp.mutera('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
  'and strpos(zeus_citat_norm(u.text), c) > 0', '', 'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_citat_norm(text)',
  'select lower(btrim(regexp_replace(zeus_text_ren(t), ''\s+'', '' '', ''g'')))', 'select zeus_text_ren(t)',
  'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_projektfil_ny_omgang()',
  'update zeus_projekt_underlag_ko set behovs = true, orsak = ''ny_agarfil''', 'update zeus_projekt_underlag_ko set orsak = ''ny_agarfil''',
  'en ny ägarfil ger ny omgång');
rollback;

-- Grindarna före Proceed
begin;
select pg_temp.mutera('zeus_byggplan_baslinje_guard()',
  'if m.id is null then', 'if false then', 'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_baslinje_guard()',
  'if tg_op = ''INSERT'' and not zeus_projekt_baslinje_godkand(new.project_id)', 'if false',
  'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_uppdrag_baslinje_guard()',
  'if (p is not null and not zeus_projekt_baslinje_godkand(p))', 'if false',
  'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if not zeus_projekt_baslinje_godkand(p_projekt) then', 'if false then', 'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_baslinje_godkand(uuid)',
  'or exists (select 1 from zeus_malprofil m where m.project_id = p and m.status = ''gallande'')', 'or true',
  'ingen plan, order eller planering före Proceed');
rollback;

-- Svaren
begin;
select pg_temp.mutera('zeus_baslinje_svar()',
  'perform zeus_projektanalys_begar(a.project_id, new.kommentar);', 'null;', 'Adjust ger en ny version');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_svar()',
  'perform zeus_byggplan_planera_projekt(a.project_id);', 'null;', 'Proceed låser upp');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_svar()',
  'then jsonb_build_object(''agarens_ord'', new.kommentar)', 'then ''{}''::jsonb',
  'Proceed låser upp');
rollback;
begin;
select pg_temp.mutera('zeus_malprofil_satt(uuid,jsonb,jsonb)',
  'if not zeus_agarens_session() then', 'if false then', 'bara ägaren svarar och sätter målprofilen');
rollback;
begin;
select pg_temp.mutera('zeus_malprofil_satt(uuid,jsonb,jsonb)',
  'if not zeus_agarens_session() then', 'if false then', 'bara ägaren svarar och sätter målprofilen', false);
rollback;
begin;
select pg_temp.mutera('zeus_forstaelse_guard()',
  'if not zeus_agarens_session() then', 'if false then', 'bara ägaren svarar och sätter målprofilen');
rollback;

-- Planlinten, de skyddade sökvägarna och ägarens gapsteg
begin;
select pg_temp.mutera('zeus_byggplan_baslinje_guard()',
  'if m.analys_id is not null and strpos(new.motivering, ''[BASELINE '' || m.analys_id || '']'') = 0 then', 'if false then',
  'planen måste hänvisa');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_baslinje_guard()',
  'where (s ->> ''nr'')::int = (d ->> ''gap_steg'')::int) then', 'where true) then', 'planen måste hänvisa');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_baslinje_guard()',
  'and coalesce(s ->> ''typ'', ''bygg'') = ''agare'') then', 'and false) then', 'ägarens gapsteg blir frågor');
rollback;
begin;
select pg_temp.mutera('zeus_gapsteg_agarfragor(uuid)',
  'where value ->> ''typ'' = ''agare''', 'where value ->> ''typ'' = ''bygg''', 'ägarens gapsteg blir frågor');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_baslinje_guard()',
  'if v_traff is not null then', 'if false then', 'skyddade sökvägar');
rollback;

-- Den lämnade baslinjen
begin;
select pg_temp.mutera('zeus_baslinje_seed(uuid,jsonb)',
  'if jsonb_typeof(b) <> ''object'' or b ? ''godkand'' then', 'if jsonb_typeof(b) <> ''object'' then',
  'en lämnad baslinje');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_seed(uuid,jsonb)',
  'update zeus_projekt_underlag_ko set behovs = false, uppdaterad_at = now() where project_id = p;', 'null;',
  'en lämnad baslinje');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_baslinje_guard()',
  'and a.bunt = ''gapsteg'' and a.status in (''ja'', ''verkstalld'')', 'and a.bunt = ''gapsteg''',
  'ägarens gapsteg blir frågor');
rollback;

-- Planen från före baslinjen (Polymorphic) körs vidare
begin;
select pg_temp.mutera('zeus_byggorder_baslinje_guard()',
  'and new.plan_id is distinct from zeus_projekt_fore_plan(new.project_id) then', 'then',
  'en plan som var godkänd före baslinjen');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_ta(bigint)',
  'or zeus_projekt_fore_plan(q.project_id) is not null)))', ')))', 'en plan som var godkänd före baslinjen');
rollback;
begin;
select pg_temp.mutera('zeus_forstaelse_skriv_in(uuid,text)',
  '(select b.id from zeus_byggplaner b where b.project_id = p and b.status = ''godkand'')', 'null',
  'en plan som var godkänd före baslinjen');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_fore_plan(uuid)',
  'where f.project_id = p and b.status = ''godkand''', 'where f.project_id = p and b.status = ''ersatt''',
  'en plan som var godkänd före baslinjen');
rollback;
begin;
select pg_temp.mutera('zeus_uppdrag_baslinje_guard()',
  'if new.projekt_id is not null and not zeus_projekt_baslinje_godkand(new.projekt_id) then', 'if false then',
  'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_glob_snitt(text,text)',
  'and (right(a_slut, length(b_slut)) = b_slut or right(b_slut, length(a_slut)) = a_slut)', '', 'skyddade sökvägar');
rollback;
begin;
select pg_temp.mutera('zeus_sokvag_skyddad(text,text)',
  'zeus_glob_snitt(lower(zeus_glob_stjarna(case when s like ''%/'' then s || ''*'' else s end)),', 'zeus_glob_snitt((zeus_glob_stjarna(case when s like ''%/'' then s || ''*'' else s end)),',
  'skyddade sökvägar');
rollback;
begin;
select pg_temp.mutera('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
  'not between 20 and 300', 'not between 3 and 300', 'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
  'and (u.kalla in (''repo'', ''agarfil'') or not (p_falt like ''nulage.%'' or p_falt = ''primart_syfte''))', '',
  'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_utdrag_neutral(text)',
  '''ÄGARENS\s+JUSTERING''', '''ingen träff''', 'underlaget ger ett analysuppdrag');
rollback;
begin;
select pg_temp.mutera('zeus_projektanalys_ur_uppdrag()',
  '- ''agarens_direktiv'' - ''agarens_ord''', '', 'Proceed låser upp');
rollback;
begin;
select pg_temp.mutera('zeus_glob_snitt(text,text)',
  'return (left(a_pre, length(b_pre)) = b_pre or left(b_pre, length(a_pre)) = a_pre)', 'return true', 'skyddade sökvägar');
rollback;
begin;
select pg_temp.mutera('zeus_uppdrag_baslinje_guard()',
  'if public.is_admin() then', 'if false then', 'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_glob_stjarna(text)',
  '''\?'', ''*''', '''\?'', ''?''', 'skyddade sökvägar');
rollback;
begin;
select pg_temp.mutera('zeus_text_ren(text)',
  'normalize(coalesce(t, ''''), NFKC)', 'coalesce(t, '''')', 'underlaget ger ett analysuppdrag');
rollback;
begin;
select pg_temp.mutera('zeus_utdrag_neutral(text)',
  '''DATABASENS\s+SIFFROR''', '''ingen träff''', 'underlaget ger ett analysuppdrag');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_jobb(zeus_projekt_underlag_ko)',
  '''repo_id'', case when zeus_underlag_repo_last(i) then i.repo_id end', '''repo_id'', i.repo_id',
  'en ny ägarfil ger ny omgång');
rollback;
-- Byggvägen och projektorganisationen (granskningen av 55659dc: ett repo i projekt.github_org godtogs av 186:s grind).
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'not i.importerad  -- 237', 'true  -- 237', 'byggvägen tar aldrig ett importerat repo');
rollback;
begin;
select pg_temp.mutera('zeus_aterstall_kontroll(uuid,text,text)',
  'and not i.importerad  -- 237', 'and true  -- 237', 'byggvägen tar aldrig ett importerat repo');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'if not zeus_projekt_import_repo_giltigt(v_repo) then', 'if false then',
  'bara ägarens repon');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_import_repo_giltigt(text)',
  'and lower(split_part(p_repo, ''/'', 1)) in', 'and lower(split_part(p_repo, ''/'', 1)) not in', 'bara ägarens repon');
rollback;

-- Adminsidan och beslutsklassen i gapet
begin;
select pg_temp.mutera('zeus_framtid_kontroll(jsonb,jsonb)',
  'or jsonb_typeof(s -> ''klass'') is distinct from ''string'' or s ->> ''klass'' not in (''A'', ''B'')', 'or false',
  'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_kontroll(uuid,integer,jsonb)',
  'if jsonb_typeof(r -> ''admin_sida'') is distinct from ''object'' or jsonb_typeof(r #> ''{admin_sida,finns}'') is distinct from ''boolean'' then',
  'if false then', 'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_kontroll(uuid,integer,jsonb)',
  'if v_adm is not null then
      raise exception ''zeus_spärr: rapporten säger', 'if false then
      raise exception ''zeus_spärr: rapporten säger', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_kontroll(uuid,integer,jsonb)',
  'if v_adm is not null then
      raise exception ''zeus_spärr: adminsidans sökväg', 'if false then
      raise exception ''zeus_spärr: adminsidans sökväg', 'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_kontroll(uuid,integer,jsonb)',
  'where k ->> ''sokvag'' = x #>> ''{}''', 'where true or k ->> ''sokvag'' = x #>> ''{}''', 'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_import_hinder_fraga(uuid,text,text,text,text)',
  'where project_id = p and hinder_nekat = v_ident) then', 'where false) then', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_import_hinder_svar()',
  'set hinder_nekat = hinder_fragat where', 'set hinder_nekat = null where', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_kontroll(uuid,integer,jsonb)',
  'n := n + zeus_pastaende_kontroll(p, p_omgang, ''nulage.admin_sida'', r -> ''admin_sida'', true);', 'null;',
  'rapporten kräver äkta filcitat');
rollback;

-- Läsdjupet och läshindret
begin;
select pg_temp.mutera('zeus_projekt_underlag_fil(uuid,uuid,bigint,jsonb)',
  'or ((p_fil ->> ''del'')::int > 1 and k.djup <> ''djup'')', '', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'update zeus_projekt_underlag_ko set djup = coalesce(p ->> ''djup'', ''standard'') where project_id = v_projekt;', 'null;',
  'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_klar(uuid,uuid,bigint,jsonb)',
  'and u.last and u.kalla = ''repo'') then', 'and u.last) then', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_klar(uuid,uuid,bigint,jsonb)',
  'case when p_result ->> ''status'' = ''blockerad'' then p_result ->> ''atgard'' end);', 'null);', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  'if j.importerad then
      v_atgard :=', 'if false then
      v_atgard :=',
  'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_djup(uuid,text)',
  'if not zeus_agarens_session() then', 'if false then', 'läsdjup', false);
rollback;
begin;
select pg_temp.mutera('zeus_planeringsmal_baslinje(uuid,text)',
  'then E''\n\nRepot är privat', 'and false then E''\n\nRepot är privat', 'Proceed låser upp');
rollback;
begin;
select pg_temp.mutera('zeus_import_tillaten()',
  'between 10 and 200', 'between 1 and 200', 'bara ägaren importerar', false);
rollback;

-- Qodo #560 (granskningen av fe20826): fynden 1, 2, 3, 4, 7 och 8.
begin;
select pg_temp.mutera('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
  'if length(c) not between 20 and 300', 'if length(btrim(coalesce(k ->> ''citat'', ''''))) not between 20 and 300',
  'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_uppdrag_baslinje_guard()',
  'or (new.board_project_id is not null and not zeus_projekt_baslinje_godkand(new.board_project_id)) then', 'then',
  'ingen plan, order eller planering före Proceed');
rollback;
begin;
select pg_temp.mutera('zeus_baslinje_fraga(uuid)',
  'knappen Hela rapporten på frågan i beslutskön', 'vyn', 'en lämnad baslinje');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_klar(uuid,uuid,bigint,jsonb)',
  'behovs = begaran > coalesce(tagen_begaran, begaran)', 'behovs = false', 'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_projektfil_ny_omgang()',
  'begaran = begaran + 1, ', '', 'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_ta(bigint)',
  'tagen_begaran = begaran,', '', 'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_importera(jsonb)',
  'perform pg_advisory_xact_lock(hashtext(''zeus_budget_totaltak''), 0);', 'null;', 'budgeten ryms i totaltaket');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_underlag_ta(bigint)',
  'and zeus_underlag_finns(q.project_id)', '', 'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_underlag_finns(uuid)',
  '(i.importerad or zeus_underlag_repo_last(i))', 'true', 'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'and not zeus_underlag_finns(p_projekt)', 'and false', 'en ny ägarfil ger ny omgång');
rollback;

-- Granskningen av 0fdfbcde: ägarfilen räcker som underlag (P2-a), ägarens nya begäran under insamlingen (P2-b),
-- påståendets text prövas normaliserad och hindret undantar en rapport som väntar på svar (P3).
begin;
select pg_temp.mutera('zeus_underlag_finns(uuid)',
  'or exists (select 1 from zeus_projektfiler f where f.project_id = p and f.anvand_i_ai and not f.radering_begard)', '',
  'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_projektanalys_igen(uuid)',
  'begaran = begaran + 1, ', '', 'en ny ägarfil ger ny omgång');
rollback;
begin;
select pg_temp.mutera('zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
  'length(zeus_citat_norm(x ->> ''text'')) not between 3 and 600', 'length(btrim(coalesce(x ->> ''text'', ''''))) not between 3 and 600',
  'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'and not exists (select 1 from zeus_projektanalys a where a.project_id = p_projekt and a.status = ''vantar_svar'')', '',
  'en ny ägarfil ger ny omgång');
rollback;

-- Granskningen av b76f6256: P1 (projektuppdraget nekas med ett fel, utom byggordrarna i planen från före baslinjen,
-- och molnets urval tar bara sådana ordrar), P2 (bara ägarens åtgärder blir frågor) och P3 (ägare är klass B,
-- svepet frågar efter en ägarfil).
begin;
select pg_temp.mutera('zeus_uppdrag_baslinje_guard()',
  'and o.project_id = new.projekt_id and o.plan_id = zeus_projekt_fore_plan(new.projekt_id)) then', 'and false) then',
  'en plan som var godkänd före baslinjen');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and (zeus_projekt_baslinje_godkand(o.project_id) or o.plan_id = zeus_projekt_fore_plan(o.project_id))', '',
  'en plan som var godkänd före baslinjen');
rollback;
begin;
select pg_temp.mutera('zeus_import_hinder_fraga(uuid,text,text,text,text)',
  'if p_atgard is null then', 'if false then', 'läsdjup');
rollback;
begin;
select pg_temp.mutera('zeus_framtid_kontroll(jsonb,jsonb)',
  'or (coalesce(s ->> ''typ'', ''bygg'') = ''agare'' and s ->> ''klass'' <> ''B'')', '', 'rapporten kräver äkta filcitat');
rollback;
begin;
select pg_temp.mutera('zeus_projektforstaelse_svep()',
  'and not zeus_underlag_finns(f.project_id)
              and not exists', 'and false
              and not exists', 'en ny ägarfil ger ny omgång');
rollback;

-- Granskningen av 7fc844fa (P2): bara ägarens åtgärder blir frågor från verifieringen, och svepet frågar inte efter
-- en ägarfil medan rapporten väntar på Proceed eller Adjust.
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  'v_atgard := case when p_result->>''service''<>''github'' then null', 'v_atgard := case when false then null',
  'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  '(p_result->>''http_status'')::int in (403,404) then ''installera_app''', 'true then ''installera_app''',
  'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  'and p_result->>''http_status'' is null then ''valj_repo''', 'then ''valj_repo''', 'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb)',
  'when p_result->>''atgard''=''valj_repo'' and c in', 'when c in', 'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_projektforstaelse_svep()',
  'and not exists (select 1 from zeus_projektanalys a where a.project_id = f.project_id and a.status = ''vantar_svar'') loop',
  'loop', 'en ny ägarfil ger ny omgång');
rollback;

-- Granskningen av 59908a40 (Qodo #560 medel): frågan om ett utbytt repo säger att rätt repo kräver en separat import
-- (ett nytt projekt), och Ja är ett försök till, ingen slinga.
begin;
select pg_temp.mutera('zeus_import_hinder_fraga(uuid,text,text,text,text)',
  'Rätt repo kräver en separat import, som skapar ett nytt projekt. ', 'Importera rätt repo. ', 'importerad infra verifieras');
rollback;
begin;
select pg_temp.mutera('zeus_import_hinder_svar()',
  'and split_part(hinder_fragat, ''/'', 1) = ''valj_repo'';', 'and false;', 'importerad infra verifieras');
rollback;

-- Tömning: radtriggern fångar inte truncate. Varje tabell som baslinjen läser eller skriver nekas, även när
-- funktionernas markör (zeus.forstaelse_fn) är satt. Mutationerna visar att provet fäller utan spärren.
create function pg_temp.tomning_nekas(p_tabell text)
returns boolean language plpgsql as $$
begin
  perform set_config('zeus.forstaelse_fn', '1', true);
  begin
    execute format('truncate table %I cascade', p_tabell);
    raise exception 'tömningen gick igenom';
  exception when others then
    perform set_config('zeus.forstaelse_fn', '', true);
    return sqlerrm like 'zeus_spärr:%';
  end;
end $$;
create function pg_temp.tomningsprov() returns text language plpgsql as $$
declare t text; fel text;
begin
  foreach t in array array['zeus_projekt_import', 'zeus_projekt_forstaelse', 'zeus_projekt_underlag_ko', 'zeus_projekt_utdrag',
                           'zeus_projektanalys', 'zeus_malprofil', 'zeus_promptmallar'] loop
    if not pg_temp.tomning_nekas(t) then fel := coalesce(fel || ', ', '') || t; end if;
  end loop;
  return fel;
end $$;
do $$
begin
  if pg_temp.tomningsprov() is not null then
    raise exception 'tömningen nekas inte: %', pg_temp.tomningsprov();
  end if;
end $$;
begin;
drop trigger zeus_forstaelse_guard_truncate on zeus_projekt_forstaelse;
do $$
begin
  if pg_temp.tomningsprov() is distinct from 'zeus_projekt_forstaelse' then
    raise exception 'mutationen (ingen trigger för tömning) fångades inte: %', coalesce(pg_temp.tomningsprov(), 'inga');
  end if;
end $$;
rollback;
begin;
do $$
declare v_def text := pg_get_functiondef('zeus_forstaelse_guard()'::regprocedure);
begin
  if position('if tg_op in (''DELETE'', ''TRUNCATE'') then' in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i zeus_forstaelse_guard()';
  end if;
  execute replace(v_def, 'if tg_op in (''DELETE'', ''TRUNCATE'') then', 'if tg_op = ''DELETE'' then');
  if pg_temp.tomningsprov() is null then
    raise exception 'mutationen (TRUNCATE släpps av vakten) fångades inte';
  end if;
end $$;
rollback;
