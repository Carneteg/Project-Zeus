-- 308: ett läge per projekt, en källa (projektresan, etapp 1; Tobias 2026-11-13: "Projektresan, etapp 1").
--
-- Vyerna i Kommandobryggan läste olika källor och sa emot varandra: arbetsrummet visade fas och nästa steg ur
-- board_projects.phase och next_action (fritext som ingen SQL håller aktuell) och "väntar på dig" bara ur
-- zeus_projekt_forlopp.kraver_atgard och waiting_on_owner, medan Hem räknade beslutskön. Exempel 13 nov: Mingle
-- visade "Fas Bygge", "Zeus läser repot" och "Inget väntar på dig" samtidigt som Hem visade två saker hos ägaren.
--
-- zeus_projektens_lage() räknar fram läget ur de källor som styr Zeus, en rad per projekt som inte är dödat:
--   station    ide | baslinje | byggplan | bygg | mal (standardresan; den första som inte är klar)
--   lage       pausad | vantar_dig | blockerad | zeus_arbetar | klar
--   vem        tobias | zeus | ingen
--   nasta_steg, varfor: fasta texter (hinder ur databasen när det finns)
--   vantar_pa_dig: varje post en gång. Exakt projektets rader i zeus_beslutsko (samma källa som Hem räknar) plus
--     ägarens öppna ärenden för projektet (ansvarig agaren, eller 306:s läslarm), utom ärenden som redan står i
--     kön som 269:s ägarfråga.
--   motsagelser: när board_projects säger något annat än läget (fas, väntar-flaggan). Visas som fel att rätta.
-- Läser bara. Ingen tabell, inget beteende och inga befintliga rader ändras.
--
-- Security definer (som zeus_projekt_puls, 230) eftersom läget behöver funktioner som inte är öppna för
-- authenticated (zeus_nasta_plan_hinder, zeus_projekt_pausar; 120:s vyregel). Bara ägaren (is_admin) eller Zeus
-- (service_role, direkt SQL) får svar. Självtest zeus_selftest_projekt_lage_308 (10 delar), rullas tillbaka.
-- Kräver 230, 237, 253, 306. Återställning: supabase/rollback/308_projekt_lage.sql.

do $ordning308$
begin
  if to_regprocedure('zeus_byggplan_gallande(uuid)') is null or to_regclass('zeus_projekt_forstaelse') is null
     or to_regclass('zeus_arende') is null or to_regprocedure('zeus_nasta_plan_hinder(uuid)') is null
     or to_regprocedure('zeus_underlag_larm_306()') is null then
    raise exception '308 kräver 230, 237, 253 och 306';
  end if;
end $ordning308$;

-- Indelning av svaret från zeus_nasta_plan_hinder (237) för byggplan- och målstationen: läge, vem, nästa steg och
-- orsak. Samma indelning på båda ställena (Codex och Qodo på #797).
create or replace function zeus_projekt_planhinder_308(p_hinder text, p_arbete text)
returns jsonb language sql immutable set search_path = public as $$
  select case
    when p_hinder like 'budget:%' then
      jsonb_build_object('lage', 'vantar_dig', 'vem', 'tobias', 'nasta', 'Ge projektet byggbudget, eller låt det vila',
                         'orsak', btrim(substr(p_hinder, 8)))
    when p_hinder like 'vantar: projektets underlag kunde inte läsas%' then
      jsonb_build_object('lage', 'blockerad', 'vem', 'zeus', 'nasta', 'Zeus försöker läsa repot igen',
                         'orsak', btrim(substr(p_hinder, 8)))
    -- Spärrar som bara ägaren kan häva; Zeus skapar inget planeringsuppdrag under dem.
    when p_hinder like 'vantar: nödstoppet%' or p_hinder like 'vantar: Zeus planerar inte själv%'
         or p_hinder like 'vantar: projektets baslinje%' or p_hinder like 'vantar: ägaren sa nej%' then
      jsonb_build_object('lage', 'blockerad', 'vem', 'tobias', 'nasta', 'Zeus kan inte ta fram en byggplan förrän spärren är borta',
                         'orsak', btrim(substr(p_hinder, 8)))
    -- Väntetider: inget planeringsuppdrag skapas förrän tiden har gått.
    -- Qodo på #797: Zeus egen cell planeras av självbygget (211), inte av planeraren; utan plan startar inget av sig själv.
    when p_hinder like 'vantar: Zeus egen cell planeras av självbygget%' then
      jsonb_build_object('lage', 'blockerad', 'vem', 'tobias', 'nasta', 'Ge Zeus egen cell en byggplan via självbygget',
                         'orsak', btrim(substr(p_hinder, 8)))
    when p_hinder like 'vantar: högst ett planeringsuppdrag%' or p_hinder like 'vantar: plan v%' then
      jsonb_build_object('lage', 'blockerad', 'vem', 'zeus', 'nasta', 'Zeus planerar igen när väntetiden är slut',
                         'orsak', btrim(substr(p_hinder, 8)))
    else
      jsonb_build_object('lage', 'zeus_arbetar', 'vem', 'zeus', 'nasta', p_arbete,
                         'orsak', case when p_hinder like 'vantar:%' then btrim(substr(p_hinder, 8)) end)
  end
$$;
revoke all on function zeus_projekt_planhinder_308(text, text) from public, anon, authenticated, service_role;

create or replace function zeus_projektens_lage()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb := '[]'::jsonb;
  bp record; pl record; o record; q record; m record;
  v_station text; v_lage text; v_vem text; v_nasta text; v_varfor text; v_sedan timestamptz;
  v_vantar jsonb; v_antal int; v_mots jsonb; v_pausad boolean; v_hinder text; v_delar int; v_klara int;
  v_stopp text; h jsonb; v_stoppad boolean; v_stoppnot text; v_text text; v_arbete text; v_forsta text;
  v_fsedan timestamptz; v_sparrar text[]; v_agarsparr boolean;
begin
  if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then
    raise exception 'zeus_spärr: bara ägaren läser projektens läge';
  end if;
  for bp in select p.id, p.name, p.status, p.phase, p.waiting_on_owner, p.goal_target
              from board_projects p where p.status <> 'dödad' order by p.created_at desc, p.id loop
    v_lage := null; v_vem := null; v_nasta := null; v_varfor := null; v_sedan := null; v_hinder := null;

    -- Det som väntar på ägaren: projektets rader i beslutskön (som Hem) och ägarens öppna ärenden.
    select coalesce(jsonb_agg(jsonb_build_object('kalla', x.kalla, 'id', x.id, 'rubrik', left(x.rubrik, 200),
                                                 'skapad_at', x.skapad_at) order by x.skapad_at, x.id), '[]'::jsonb)
      into v_vantar
      from (select k.kalla, k.id, k.rubrik, k.skapad_at from zeus_beslutsko k where k.project_id = bp.id
            union all
            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a
             where a.project_id = bp.id and a.status in ('oppen', 'pagar')
               and (a.ansvarig = 'agaren' or a.kalla = 'underlag_vakt')
               and not exists (select 1 from zeus_agarbeslut b where b.bunt = 'utredning269:' || a.id and b.status = 'vantar')) x;
    v_antal := jsonb_array_length(v_vantar);

    -- Stationen: den första på standardresan som inte är klar.
    select g.id, g.status, g.delar, g.beslutad_at, g.klar_at into pl from zeus_byggplaner g where g.id = zeus_byggplan_gallande(bp.id);
    -- Codex på #797: Zeus egen cell (211) har inget mandat utan styrs av självbygget; dess station kommer ur planen.
    if not exists (select 1 from zeus_projektmandat d where d.project_id = bp.id) and not zeus_ar_egen_cell(bp.id) then
      v_station := 'ide';
      v_lage := 'zeus_arbetar'; v_vem := 'zeus';
      v_nasta := 'Idén bedöms innan projektet får ett mandat';
    elsif exists (select 1 from zeus_projekt_forstaelse f where f.project_id = bp.id)
          and not exists (select 1 from zeus_malprofil s where s.project_id = bp.id and s.status = 'gallande') then
      v_station := 'baslinje';
      select u.code, u.hinder, u.omgang into q from zeus_projekt_underlag_ko u where u.project_id = bp.id;
      if exists (select 1 from zeus_projektanalys a where a.project_id = bp.id and a.status = 'vantar_svar') then
        v_lage := 'vantar_dig'; v_vem := 'tobias';
        v_nasta := 'Svara Proceed eller Adjust på Zeus baslinje';
        v_varfor := 'Zeus bygger inget nytt förrän du har godkänt eller justerat baslinjen.';
      elsif q.code is not null then
        v_lage := 'blockerad'; v_vem := 'zeus';
        v_nasta := 'Zeus försöker läsa repot igen';
        v_varfor := 'Repot kunde inte läsas (' || q.code || '): ' || coalesce(q.hinder, 'okänt hinder');
      else
        v_lage := 'zeus_arbetar'; v_vem := 'zeus';
        v_nasta := 'Zeus läser repot och lämnar en baslinje';
        v_varfor := 'Baslinjen beskriver var projektet står och vad som saknas mot målet.';
      end if;
    elsif pl.id is null
          -- Codex på #797: en klar plan och ett nytt förslag som väntar på ägaren är byggplanstationen, inte målet.
          or (pl.status = 'klar' and exists (select 1 from zeus_byggplaner f where f.project_id = bp.id and f.status = 'forslag')) then
      v_station := 'byggplan';
      if exists (select 1 from zeus_byggplaner f where f.project_id = bp.id and f.status = 'forslag') then
        v_lage := 'vantar_dig'; v_vem := 'tobias';
        v_nasta := 'Godkänn eller ändra Zeus förslag till byggplan';
      else
        h := zeus_projekt_planhinder_308(zeus_nasta_plan_hinder(bp.id), 'Zeus tar fram ett förslag till byggplan');
        v_lage := h ->> 'lage'; v_vem := h ->> 'vem'; v_nasta := h ->> 'nasta'; v_varfor := h ->> 'orsak';
      end if;
    elsif pl.status = 'godkand' then
      v_station := 'bygg';
      v_delar := coalesce(jsonb_array_length(pl.delar), 0);
      select count(distinct x.del_nr) into v_klara from zeus_byggorder x where x.plan_id = pl.id and x.status = 'godkand';
      -- Qodo på #797: en stoppad del håller tillbaka en del som bara står på tur (224/227).
      v_stoppad := exists (select 1 from zeus_byggorder x where x.plan_id = pl.id and x.status = 'stoppad');
      v_stoppnot := (select ' Del ' || x.del_nr || ' är stoppad: ' || left(x.titel, 150) || '.' from zeus_byggorder x
                      where x.plan_id = pl.id and x.status = 'stoppad' order by x.del_nr limit 1);
      -- Codex på #797: 212 tillåter flera öppna delar samtidigt. Alla vägs in: projektet arbetar om någon del kan gå
      -- vidare, och är blockerat bara när alla öppna delar har en spärr. Spärrarna listas i varför.
      v_arbete := null; v_forsta := null; v_fsedan := null; v_sparrar := '{}'; v_agarsparr := false;
      for o in select x.id, x.del_nr, x.titel, x.status, x.uppdaterad_at, x.granskare_leverantor, x.granskare_modell, x.task_id
                 from zeus_byggorder x
                where x.plan_id = pl.id and x.status in ('byggs', 'granskas', 'planerad')
                order by case x.status when 'granskas' then 0 when 'byggs' then 1 else 2 end, x.del_nr loop
        continue when o.status = 'planerad' and v_stoppad;
        -- En spärr som stoppvakten (206/276) känner till gör delen blockerad, inte pågående (Codex på #797).
        -- Codex och Qodo på #797: under granskning anropar Växeln granskaren, inte byggaren (core.ts). Byggarens spärrar
        -- och molnbyggenas startspärr gäller då inte; nödstoppet, uppdragets omförsök och felkö, och en vald granskare
        -- som inte kan anropas gör det. Spärrarna räknas om här i stället för att filtrera zeus_stopp_orsak, som svarar
        -- med den första spärren och då kan dölja omförsöket eller felkön (Codex på b59bc9a8).
        if o.status = 'granskas' then
          v_stopp := case
            when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'Nödstoppet är på.'
            when exists (select 1 from agent_tasks t where t.id = o.task_id and t.nasta_forsok_at > now()) then 'Delen väntar på ett omförsök.'
            when exists (select 1 from agent_tasks t where t.id = o.task_id and t.i_felko) then 'Delen har fastnat i felkön.'
            when o.granskare_modell is not null and not zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
              then 'Vald granskarmodell kan inte anropas av Växeln.' end;
        else
          v_stopp := zeus_stopp_orsak(o.id);
        end if;
        v_text := case o.status when 'granskas' then 'Granskar' when 'byggs' then 'Bygger' else 'Står på tur:' end
                  || ' del ' || o.del_nr || ' av ' || greatest(v_delar, o.del_nr) || ': ' || left(o.titel, 150);
        if v_stopp is null or v_stopp like 'Zeus hittar ingen spärr%' then
          if v_arbete is null then v_arbete := v_text; v_sedan := o.uppdaterad_at; end if;
        else
          v_sparrar := v_sparrar || ('del ' || o.del_nr || ': ' || v_stopp);
          -- Nödstopp, avstängda molnbyggen och byggbudget är ägarens att ändra; övriga spärrar rättar Zeus.
          v_agarsparr := v_agarsparr or v_stopp like 'Nödstoppet%' or v_stopp like 'Molnbyggen%' or v_stopp like 'Byggbudgeten%';
          if v_forsta is null then v_forsta := v_text; v_fsedan := o.uppdaterad_at; end if;
        end if;
      end loop;
      if v_arbete is not null or v_forsta is not null then
        v_lage := case when v_arbete is not null then 'zeus_arbetar' else 'blockerad' end;
        v_vem := case when v_arbete is null and v_agarsparr then 'tobias' else 'zeus' end;
        v_nasta := coalesce(v_arbete, v_forsta);
        v_sedan := case when v_arbete is not null then v_sedan else v_fsedan end;
        v_varfor := case when cardinality(v_sparrar) > 0 then 'Spärrat: ' || array_to_string(v_sparrar, '; ') || ' ' else '' end
                    || v_klara || ' av ' || v_delar || ' delar är klara.' || coalesce(v_stoppnot, '');
      elsif v_stoppad then
        -- Codex på #797: en stoppad del håller tillbaka nästa (224/227); ägaren tar ställning till den.
        select x.del_nr, x.titel into o from zeus_byggorder x where x.plan_id = pl.id and x.status = 'stoppad'
         order by x.del_nr limit 1;
        v_lage := 'blockerad'; v_vem := 'tobias';
        v_nasta := 'Ta ställning till den stoppade del ' || o.del_nr || ': ' || left(o.titel, 150);
        v_varfor := 'Zeus startar ingen ny del medan en del i planen är stoppad. '
                    || v_klara || ' av ' || v_delar || ' delar är klara.';
      else
        v_lage := 'blockerad'; v_vem := 'zeus';
        v_nasta := 'Nästa del har ingen byggorder';
        v_varfor := v_klara || ' av ' || v_delar || ' delar är klara.';
      end if;
    else
      v_station := 'mal';
      select x.mal, x.varde, x.verifierad, x.enhet into m from zeus_projekt_mal x where x.project_id = bp.id;
      if m.mal is null then
        v_lage := 'vantar_dig'; v_vem := 'tobias';
        v_nasta := 'Sätt ett mätbart mål för projektet';
        v_varfor := 'Byggplanen är klar, men utan mål kan Zeus inte visa om projektet lyckas.';
      elsif m.verifierad and m.varde >= m.mal then
        v_lage := 'klar'; v_vem := 'ingen';
        v_nasta := 'Målet är nått';
        v_varfor := m.varde || ' av ' || m.mal || coalesce(' ' || m.enhet, '') || ', verifierat.';
      else
        v_lage := 'zeus_arbetar'; v_vem := 'zeus';
        v_nasta := 'Zeus tar fram nästa byggplan mot målet';
        v_varfor := case when m.verifierad then m.varde || ' av ' || m.mal || coalesce(' ' || m.enhet, '')
                         else 'Målet mäts inte än (okänt värde).' end;
        -- Codex och Qodo på #797: nästa plan har samma spärrar som den första (237), med samma indelning.
        h := zeus_projekt_planhinder_308(zeus_nasta_plan_hinder(bp.id), 'Zeus tar fram nästa byggplan mot målet');
        v_lage := h ->> 'lage'; v_vem := h ->> 'vem'; v_nasta := h ->> 'nasta';
        v_varfor := coalesce((h ->> 'orsak') || '. ', '') || v_varfor;
      end if;
      v_sedan := pl.klar_at;
    end if;

    -- Väntar något på ägaren gäller det före Zeus eget arbete (som Hem); ett hinder står kvar som varför.
    if v_antal > 0 and v_lage <> 'vantar_dig' then
      v_varfor := coalesce(v_varfor || ' ', '') || 'Stationen: ' || v_nasta || '.';
      v_lage := 'vantar_dig'; v_vem := 'tobias';
      v_nasta := 'Svara på: ' || (v_vantar -> 0 ->> 'rubrik');
    end if;
    if v_lage = 'vantar_dig' and v_antal > 0 then
      v_sedan := (v_vantar -> 0 ->> 'skapad_at')::timestamptz;
    end if;

    -- Pausat (samma regel som 208, 210, 230 och 306) går före allt; stationen står kvar.
    v_pausad := bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(bp.id);
    if v_pausad then
      v_varfor := 'Stationen när projektet återstartas: ' || v_nasta || '.';
      v_lage := 'pausad'; v_vem := 'ingen';
      v_nasta := 'Projektet är pausat';
    end if;

    -- Motsägelser mellan board_projects och läget: visas som fel att rätta, aldrig som sanning.
    v_mots := '[]'::jsonb;
    if bp.waiting_on_owner and v_antal = 0 then
      v_mots := v_mots || jsonb_build_array('Projektet är markerat som väntande på dig, men inget beslut väntar.');
    elsif not coalesce(bp.waiting_on_owner, false) and v_antal > 0 then
      -- Codex på #797: också åt andra hållet, när flaggan säger att inget väntar.
      v_mots := v_mots || jsonb_build_array('Projektet är markerat som att inget väntar på dig, men ' || v_antal
                                            || case when v_antal = 1 then ' sak väntar.' else ' saker väntar.' end);
    end if;
    if bp.phase in ('Bygge', 'Lansering', 'Intäkt', 'Skala') and v_station in ('ide', 'baslinje', 'byggplan') then
      v_mots := v_mots || jsonb_build_array('Fasen är ' || bp.phase || ', men projektet har ingen godkänd byggplan.');
    end if;
    if bp.status = 'aktiv' and bp.phase in ('Pausat', 'Avvecklat') then
      v_mots := v_mots || jsonb_build_array('Status är aktiv men fasen är ' || bp.phase || '; Zeus behandlar projektet som pausat.');
    end if;

    v := v || jsonb_build_array(jsonb_build_object(
      'project_id', bp.id, 'projekt', left(bp.name, 200), 'station', v_station, 'lage', v_lage, 'vem', v_vem,
      'nasta_steg', left(v_nasta, 300), 'varfor', left(v_varfor, 500), 'sedan', v_sedan,
      'vantar_pa_dig', v_vantar, 'antal_vantar', v_antal, 'motsagelser', v_mots));
  end loop;
  return v;
end $$;
revoke all on function zeus_projektens_lage() from public, anon;
grant execute on function zeus_projektens_lage() to authenticated, service_role;

-- ================================================================ självtest
create or replace function zeus_selftest_projekt_lage_308()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  namn text[] := array[
    '1. stationen och läget räknas fram ur källorna (idé, baslinje, byggplan, bygg med spärr, mål, pausad)',
    '2. ett väntande beslut går före Zeus eget arbete, och stationen står kvar som varför',
    '3. ägarens ärende räknas, en ägarfråga ur 269 räknas en gång, Zeus egna ärenden inte alls',
    '4. väntar på dig är exakt projektets rader i beslutskön plus ägarens ärenden (samma källa som Hem)',
    '5. motsägelser mellan board_projects och läget visas, åt båda hållen',
    '6. bara ägaren och Zeus får svar',
    '7. varje rad följer kontraktet',
    '8. dödade projekt visas inte',
    '9. nästa plans spärr, ett nytt planförslag efter en klar plan och en stoppad del visas för ägaren',
    '10. varje svar från zeus_nasta_plan_hinder delas in rätt, och Zeus egen cell är ingen idé',
    '11. alla öppna delar vägs in: en spärrad del döljer inte en som arbetar, och blockerad bara när alla är spärrade'];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd'];
  p uuid[] := array[]::uuid[];
  v_ide uuid; v_plan uuid; v_beslut uuid; v_arende uuid; v_arende2 uuid; v_dod uuid; x uuid;
  r jsonb; rad jsonb; j int; v_saknas int; v_nod jsonb; v_hfall text[]; v_hvan text[];
begin
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    -- p[1] idé (inget mandat), p[2] baslinje väntar på svar, p[3] baslinje blockerad, p[4] byggplan,
    -- p[5] bygg, p[6] mål utan mätbart mål, p[7] pausad, p[8] bygg med väntande beslut.
    for j in 1 .. 8 loop
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 308 ' || j, 'Fixtur för självtest 308. Rullas tillbaka.', case when j = 7 then 'pausad' else 'aktiv' end,
              'Validering', 'Prov för 308.')
      returning id into x;
      p := p || x;
      if j > 1 then
        perform set_config('zeus.ide_fn', '1', true);
        insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
        values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 308 ' || j, '{"problem": "Prov för 308."}'::jsonb,
                'import', 'godkand', x)
        returning id into v_ide;
        insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                        budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
        values (x, v_ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 308.', 'import');
        perform set_config('zeus.ide_fn', '', true);
      end if;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_forstaelse_skriv_in(p[2], 'import');
    perform zeus_forstaelse_skriv_in(p[3], 'import');
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projektanalys (project_id, version, omgang, mall_version, kalla, status, rapport, framtid, gap, intakt_db, citat)
    values (p[2], 1, 0, 1, 'agare_import', 'vantar_svar', '{"format":"markdown","text":"prov 308"}', '{}', '[]', '{}', 0);
    update zeus_projekt_underlag_ko set code = 'transport', hinder = 'nätverket svarade inte (självtest 308)' where project_id = p[3];
    perform set_config('zeus.forstaelse_fn', '', true);
    -- Flaggan sätts före varje rad: triggrar på byggordrar (185, 212) nollställer den efter sig.
    -- Modellvalet vid insättning (241) ska inte pröva budgeten här (201:s provflagga), annars frågar det ägaren
    -- om budget när databasen har nycklar och ett projekt med väntande fråga blir fel fixtur.
    perform set_config('zeus.modellbudget_prov', '1', true);
    foreach x in array array[p[5], p[8]] loop
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
      values (x, 1, '[{"titel":"Del ett"},{"titel":"Del två"}]'::jsonb, 10, repeat('a', 64), 'godkand', 'Prov för 308.', now())
      returning id into v_plan;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
      values (v_plan, x, 1, 'Del ett', 'Prov för 308.', array['a'], array['a'], 5);
    end loop;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, klar_at)
    values (p[6], 1, '[{"titel":"Del ett"}]'::jsonb, 5, repeat('b', 64), 'klar', 'Prov för 308.', now(), now());
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    -- Har databasen nycklar kan modellvalet för fixturens delar ändå fråga om budget (CI-kedjan: "Budgeten räcker
    -- inte för Del 1"). Sådana frågor hör till uppställningen, inte till det som prövas, och läggs undan här.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 308: fixturens modellval.'
     where project_id in (p[5], p[8]) and status = 'vantar';
    for x in select a.id from zeus_arende a where a.project_id in (p[5], p[8]) and a.status in ('oppen', 'pagar') loop
      perform zeus_arende_uppdatera(x, 'lost', 'Självtest 308: fixturens modellval.');
    end loop;
    -- En fråga med kostnad blir aldrig teknisk (253:s regel 92), så den står kvar i beslutskön som ett affärsbeslut.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, kostnad_sek)
    values ('ovrigt', 'Självtest 308 beslut', 'Prov för 308.', 'Ingenting startas.', 'Ingenting ändras.', 'zeus', p[8], 'normal', 'vantar', 1)
    returning id into v_beslut;

    -- Nödstoppet ger en känd spärr för byggets del (zeus_stopp_orsak, 276) oberoende av nycklar och modeller.
    select varde into v_nod from zeus_installningar where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    r := zeus_projektens_lage();
    update zeus_installningar set varde = v_nod where nyckel = 'nodstopp';
    -- 1
    fel[1] := null;
    for j in 1 .. 7 loop
      select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[j]::text;
      if rad is null then
        fel[1] := coalesce(fel[1] || '; ', '') || 'projekt ' || j || ' saknas';
      elsif (rad ->> 'station') || '/' || (rad ->> 'lage') is distinct from (array[
               'ide/zeus_arbetar', 'baslinje/vantar_dig', 'baslinje/blockerad', 'byggplan/' || (rad ->> 'lage'),
               'bygg/blockerad', 'mal/vantar_dig', (rad ->> 'station') || '/pausad'])[j] then
        fel[1] := coalesce(fel[1] || '; ', '') || 'projekt ' || j || ' gav ' || (rad ->> 'station') || '/' || (rad ->> 'lage');
      end if;
    end loop;
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[3]::text;
    if coalesce(rad ->> 'varfor', '') not like '%nätverket svarade inte (självtest 308)%' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'läshindret syns inte som varför';
    end if;
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[5]::text;
    if coalesce(rad ->> 'nasta_steg', '') not like 'Står på tur: del 1 av 2: Del ett%' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'byggets nästa steg: ' || coalesce(rad ->> 'nasta_steg', 'inget');
    end if;
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[4]::text;
    if (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'blockerad/tobias'
       or coalesce(rad ->> 'varfor', '') not like 'nödstoppet är på%' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'byggplanens spärr syns inte: ' || coalesce((rad ->> 'lage') || '/' || (rad ->> 'vem') || ' ' || (rad ->> 'varfor'), 'inget');
    end if;
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[5]::text;
    if coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Nödstoppet är på.%' or rad ->> 'vem' <> 'tobias' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'spärren syns inte: ' || coalesce(rad ->> 'vem', '?') || ' ' || coalesce(rad ->> 'varfor', 'inget');
    end if;
    fel[1] := coalesce(fel[1], 'ok');

    -- 2
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[8]::text;
    fel[2] := case
      when rad is null then 'projektet saknas'
      when rad ->> 'station' <> 'bygg' or rad ->> 'lage' <> 'vantar_dig' or rad ->> 'vem' <> 'tobias' then
        'gav ' || (rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem')
      when (rad ->> 'antal_vantar')::int <> 1 or rad -> 'vantar_pa_dig' -> 0 ->> 'id' <> v_beslut::text then 'beslutet räknas inte en gång'
      when rad ->> 'nasta_steg' <> 'Svara på: Självtest 308 beslut' then 'nästa steg: ' || (rad ->> 'nasta_steg')
      when coalesce(rad ->> 'varfor', '') not like '%Står på tur: del 1%' then 'stationen syns inte som varför'
      else 'ok' end;

    -- 3: ett ägarärende, en 269-spegel och ett ärende hos Zeus på samma projekt.
    v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'sjalvtest_lage', 'signatur', 'st308:agaren',
                  'ansvarig', 'agaren', 'project_id', p[4], 'rubrik', 'Självtest 308 ärende', 'beskrivning', 'Prov.'));
    v_arende2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'sjalvtest_lage', 'signatur', 'st308:spegel',
                  'ansvarig', 'agaren', 'project_id', p[4], 'rubrik', 'Självtest 308 spegel', 'beskrivning', 'Prov.'));
    perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'sjalvtest_lage', 'signatur', 'st308:zeus',
                  'ansvarig', 'zeus', 'project_id', p[4], 'rubrik', 'Självtest 308 Zeus', 'beskrivning', 'Prov.'));
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, bunt, kostnad_sek)
    values ('ovrigt', 'Självtest 308 utredning', 'Prov för 308.', 'Ingenting startas.', 'Ingenting ändras.', 'zeus', p[4], 'normal', 'vantar', 'utredning269:' || v_arende2, 1);
    r := zeus_projektens_lage();
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[4]::text;
    select count(*) into j from jsonb_array_elements(rad -> 'vantar_pa_dig') e;
    fel[3] := case
      when (rad ->> 'antal_vantar')::int <> 2 or j <> 2 then 'väntar på dig har ' || j || ' poster, väntat 2 (ärendet och 269-frågan)'
      when not exists (select 1 from jsonb_array_elements(rad -> 'vantar_pa_dig') e where e ->> 'id' = v_arende::text) then 'ägarens ärende saknas'
      when exists (select 1 from jsonb_array_elements(rad -> 'vantar_pa_dig') e where e ->> 'id' = v_arende2::text) then '269-ärendet räknas två gånger'
      else 'ok' end;

    -- 4: varje projekts rader i beslutskön finns, och inget annat än kön och ägarens ärenden.
    v_saknas := 0;
    for rad in select e from jsonb_array_elements(r) e loop
      select count(*) into j from zeus_beslutsko k where k.project_id = (rad ->> 'project_id')::uuid
         and not exists (select 1 from jsonb_array_elements(rad -> 'vantar_pa_dig') w where w ->> 'id' = k.id::text);
      v_saknas := v_saknas + j;
      select count(*) into j from jsonb_array_elements(rad -> 'vantar_pa_dig') w
       where not exists (select 1 from zeus_beslutsko k where k.id::text = w ->> 'id' and k.project_id = (rad ->> 'project_id')::uuid)
         and not exists (select 1 from zeus_arende a where a.id::text = w ->> 'id' and a.project_id = (rad ->> 'project_id')::uuid);
      v_saknas := v_saknas + j;
      if (rad ->> 'antal_vantar')::int <> jsonb_array_length(rad -> 'vantar_pa_dig') then v_saknas := v_saknas + 1; end if;
    end loop;
    fel[4] := case when v_saknas = 0 then 'ok' else v_saknas || ' poster skiljer mellan läget och beslutskön' end;

    -- 5: väntar-flaggan utan beslut, och fasen Bygge utan godkänd plan.
    perform set_config('request.jwt.claims', agare, true);
    -- p[3] (baslinjen blockerad) har inget som väntar på ägaren.
    update board_projects set waiting_on_owner = true, phase = 'Bygge' where id = p[3];
    perform set_config('request.jwt.claims', '', true);
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[3]::text;
    fel[5] := case
      when (rad ->> 'antal_vantar')::int <> 0 then 'fixturen har något som väntar: ' || (rad -> 'vantar_pa_dig')::text
      when jsonb_array_length(rad -> 'motsagelser') <> 2 then 'motsägelser: ' || coalesce((rad -> 'motsagelser')::text, 'inga')
      else 'ok' end;
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[5]::text;
    if jsonb_array_length(rad -> 'motsagelser') <> 0 then
      fel[5] := 'ett projekt utan motsägelse fick ' || (rad -> 'motsagelser')::text;
    end if;
    -- p[8] har ett väntande beslut men flaggan säger att inget väntar (Codex på #797).
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[8]::text;
    if coalesce((rad -> 'motsagelser')::text, '') not like '%inget väntar på dig, men 1 sak väntar%' then
      fel[5] := 'den omvända motsägelsen syns inte: ' || coalesce((rad -> 'motsagelser')::text, 'inga');
    end if;

    -- 6
    fel[6] := null;
    perform set_config('request.jwt.claims', annan, true);
    begin
      perform zeus_projektens_lage();
      fel[6] := 'en annan inloggad fick svar';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara ägaren läser projektens läge%' then fel[6] := 'fel nej: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agare, true);
    if jsonb_array_length(zeus_projektens_lage()) < 8 then fel[6] := coalesce(fel[6] || '; ', '') || 'ägaren fick inte alla projekt'; end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if jsonb_array_length(zeus_projektens_lage()) < 8 then fel[6] := coalesce(fel[6] || '; ', '') || 'Zeus fick inte alla projekt'; end if;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_projektens_lage()', 'execute') then fel[6] := coalesce(fel[6] || '; ', '') || 'anon kan köra funktionen'; end if;
    if not has_function_privilege('authenticated', 'zeus_projektens_lage()', 'execute') then fel[6] := coalesce(fel[6] || '; ', '') || 'Kommandobryggan kan inte köra funktionen'; end if;
    fel[6] := coalesce(fel[6], 'ok');

    -- 7
    fel[7] := null;
    for rad in select e from jsonb_array_elements(zeus_projektens_lage()) e loop
      if not (rad ?& array['project_id', 'projekt', 'station', 'lage', 'vem', 'nasta_steg', 'varfor', 'sedan', 'vantar_pa_dig', 'antal_vantar', 'motsagelser'])
         or rad ->> 'station' not in ('ide', 'baslinje', 'byggplan', 'bygg', 'mal')
         or rad ->> 'lage' not in ('pausad', 'vantar_dig', 'blockerad', 'zeus_arbetar', 'klar')
         or rad ->> 'vem' not in ('tobias', 'zeus', 'ingen')
         or coalesce(length(rad ->> 'nasta_steg'), 0) not between 1 and 300
         or jsonb_typeof(rad -> 'vantar_pa_dig') <> 'array' or jsonb_typeof(rad -> 'motsagelser') <> 'array' then
        fel[7] := 'en rad följer inte kontraktet: ' || left(rad::text, 200);
        exit;
      end if;
    end loop;
    fel[7] := coalesce(fel[7], 'ok');

    -- 8
    perform set_config('request.jwt.claims', agare, true);
    update board_projects set status = 'dödad' where id = p[1];
    perform set_config('request.jwt.claims', '', true);
    fel[8] := case when exists (select 1 from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[1]::text)
                   then 'ett dödat projekt visas' else 'ok' end;

    -- 9a: p[6] får ett mål som inte är nått; under nödstopp kan nästa plan inte tas fram (Codex på #797).
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_projektmal_satt(p[6], 10, 'betalda_kop', 'stripe');
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[6]::text;
    update zeus_installningar set varde = v_nod where nyckel = 'nodstopp';
    fel[9] := null;
    if (rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'mal/blockerad/tobias'
       or coalesce(rad ->> 'varfor', '') not like 'nödstoppet är på%' then
      fel[9] := 'nästa plans spärr syns inte: ' || coalesce((rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem') || ' ' || (rad ->> 'varfor'), 'inget');
    end if;

    -- 9b: p[5]:s del granskas utan vald byggare och utan granskare, med molnbyggen avstängda; varken byggarens spärr
    -- eller molnbyggenas startspärr gäller under granskning.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = null, bygg_modell = null,
                              granskare_leverantor = null, granskare_modell = null
     where project_id = p[5];
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[5]::text;
    update zeus_installningar set varde = v_nod where nyckel = 'nodstopp';
    if (rad ->> 'lage') is distinct from 'zeus_arbetar' or coalesce(rad ->> 'nasta_steg', '') not like 'Granskar del 1%' then
      fel[9] := coalesce(fel[9] || '; ', '') || 'granskningen gav ' || coalesce((rad ->> 'lage') || ': ' || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    -- 9c: samma granskning med ett uppdrag i felkön är blockerad, trots att molnbyggen är avstängda (Codex på b59bc9a8).
    perform set_config('zeus.moln_dispatch_av', '1', true);
    insert into agent_tasks (goal, workspace_id) values ('Självtest 308 granskning', (select id from zeus_workspaces where slug = 'zeus'))
    returning id into x;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true where id = x;
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = x where project_id = p[5];
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[5]::text;
    update zeus_installningar set varde = v_nod where nyckel = 'nodstopp';
    if (rad ->> 'lage') is distinct from 'blockerad' or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Delen har fastnat i felkön.%' then
      fel[9] := coalesce(fel[9] || '; ', '') || 'felkön under granskning gav ' || coalesce((rad ->> 'lage') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;

    -- 9: p[6] har en klar plan; ett nytt förslag väntar på ägaren. p[5]:s del stoppas.
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (p[6], 2, '[{"titel":"Del ett"}]'::jsonb, 5, repeat('c', 64), 'forslag', 'Prov för 308.');
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where project_id = p[5];
    -- Qodo på #797: en del som står på tur får inte dölja den stoppade.
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
    select plan_id, project_id, 2, 'Del två', 'Prov för 308.', array['a'], array['a'], 5 from zeus_byggorder where project_id = p[5] and del_nr = 1;
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 308: fixturens modellval.'
     where project_id = p[5] and status = 'vantar';
    r := zeus_projektens_lage();
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[6]::text;
    if (rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'byggplan/vantar_dig/tobias' then
      fel[9] := coalesce(fel[9] || '; ', '') || 'nytt förslag gav ' || coalesce((rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem'), 'inget');
    end if;
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[5]::text;
    if (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'blockerad/tobias'
       or coalesce(rad ->> 'nasta_steg', '') not like 'Ta ställning till den stoppade del 1%' then
      fel[9] := coalesce(fel[9] || '; ', '') || 'stoppad del gav ' || coalesce((rad ->> 'lage') || '/' || (rad ->> 'vem'), '?') || ': ' || coalesce(rad ->> 'nasta_steg', '');
    end if;
    fel[9] := coalesce(fel[9], 'ok');

    -- 10
    fel[10] := null;
    v_hfall := array['budget: projektet har inget mandat med byggbudget',
                     'vantar: projektets underlag kunde inte läsas (transport): nätverket svarade inte',
                     'vantar: nödstoppet är på', 'vantar: Zeus planerar inte själv (bygge.planera_auto är av)',
                     'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)',
                     'vantar: ägaren sa nej till ett planförslag utan kommentar för mindre än 7 dagar sedan',
                     'vantar: högst ett planeringsuppdrag per projekt och dygn',
                     'vantar: plan v1 blev klar för mindre än 1 timmar sedan och ingen ny information har kommit',
                     'vantar: Zeus egen cell planeras av självbygget (211)',
                     'vantar: ett planeringsuppdrag pågår', null];
    v_hvan := array['vantar_dig/tobias', 'blockerad/zeus', 'blockerad/tobias', 'blockerad/tobias', 'blockerad/tobias',
                    'blockerad/tobias', 'blockerad/zeus', 'blockerad/zeus', 'blockerad/tobias', 'zeus_arbetar/zeus', 'zeus_arbetar/zeus'];
    for j in 1 .. array_length(v_hvan, 1) loop
      r := zeus_projekt_planhinder_308(v_hfall[j], 'Arbete');
      if (r ->> 'lage') || '/' || (r ->> 'vem') is distinct from v_hvan[j] then
        fel[10] := coalesce(fel[10] || '; ', '') || coalesce(v_hfall[j], 'inget hinder') || ' gav ' || coalesce((r ->> 'lage') || '/' || (r ->> 'vem'), '?');
      end if;
    end loop;
    -- Zeus egen cell (211) saknar mandat men är ingen idé.
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e
     where e ->> 'project_id' = (select i.project_id::text from zeus_projekt_infra i where i.sjalv limit 1);
    if rad is not null and rad ->> 'station' = 'ide' then
      fel[10] := coalesce(fel[10] || '; ', '') || 'Zeus egen cell visas som idé';
    end if;
    if has_function_privilege('authenticated', 'zeus_projekt_planhinder_308(text,text)', 'execute') then
      fel[10] := coalesce(fel[10] || '; ', '') || 'hjälpfunktionen kan anropas utifrån';
    end if;
    fel[10] := coalesce(fel[10], 'ok');

    -- 11 (Codex på #797): p[5]:s två delar granskas parallellt (212). Del 1 har uppdraget i felkön, del 2 kan gå vidare.
    fel[11] := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', granskare_leverantor = null, granskare_modell = null,
                              task_id = case when del_nr = 1 then x end
     where project_id = p[5];
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 308: fixturens modellval.'
     where project_id = p[5] and status = 'vantar';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[5]::text;
    if (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'zeus_arbetar/zeus'
       or coalesce(rad ->> 'nasta_steg', '') not like 'Granskar del 2%'
       or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Delen har fastnat i felkön.%' then
      fel[11] := 'en spärrad del dolde den som arbetar: ' || coalesce((rad ->> 'lage') || '/' || (rad ->> 'vem') || ': '
                 || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    -- Båda delarna i felkön: blockerad, och båda spärrarna står i varför.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = x where project_id = p[5];
    perform set_config('zeus.byggorder_fn', '', true);
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[5]::text;
    update zeus_installningar set varde = v_nod where nyckel = 'nodstopp';
    if (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'blockerad/zeus'
       or coalesce(rad ->> 'nasta_steg', '') not like 'Granskar del 1%'
       or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Delen har fastnat i felkön.; del 2: Delen har fastnat i felkön.%' then
      fel[11] := coalesce(fel[11] || '; ', '') || 'två spärrade delar gav ' || coalesce((rad ->> 'lage') || '/' || (rad ->> 'vem') || ': '
                 || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    fel[11] := coalesce(fel[11], 'ok');

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for j in 1 .. 11 loop
        if fel[j] in ('ok', 'ej körd') or fel[j] is null then fel[j] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;
  for j in 1 .. 11 loop
    test := namn[j]; ok := fel[j] = 'ok'; detalj := fel[j]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_lage_308() from public, anon, authenticated, service_role;
