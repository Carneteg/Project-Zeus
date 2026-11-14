-- 313: tre kantfall i 308:s zeus_projektens_lage() (Qodo på #797; Tobias: "Merga nu + uppföljning").
--
-- 308 räknar fram ett läge per projekt. Tre fall gav ett läge som inte stämmer med det som dispatchern
-- (zeus_moln_nasta_bygge, 280) faktiskt gör:
--   1. Baslinje före godkänd plan. Med förståelse men utan gällande målprofil valdes stationen baslinje innan planen
--      prövades. Ett projekt vars plan var godkänd när det skrevs in (zeus_projekt_fore_plan, 237) bygger ändå vidare
--      på den planen utan Proceed, så det visades som baslinjearbete fast byggdelar var öppna. Nu: när den gällande
--      planen är förplanen och har en öppen del (planerad, byggs, granskas eller stoppad) är stationen bygg. Baslinjen
--      döljs inte: dess läge står i varför, och väntar baslinjen på ägarens Proceed eller Adjust väntar projektet på
--      ägaren (samma regel som 308: det som väntar på ägaren går före Zeus eget arbete; byggläget står kvar som varför).
--   2. Urvalets väntan. En planerad del räknades som "Står på tur" utan att zeus_byggorder_vantar (227/229/250/251,
--      senast 280) prövades. Dispatchern startar inte en sådan del. Nu: en planerad del som väntar är spärrad, med
--      orsaken (projektets kod enligt zeus_byggorder_kallhinder, 250, eller en ledig byggarmodell som ryms i budgeten).
--      En annan del som kan gå vidare gör fortfarande projektet aktivt (308:s regel står kvar).
--   3. Ägarens valda byggare. zeus_stopp_orsak (276) prövar orderns lagrade byggare. Dispatchern använder den
--      effektiva byggaren zeus_byggorder_byggare (226/276): ägarens modellval (zeus_byggorder_agarval, 210) när det
--      finns, annars orderns. Nu: för en planerad del med ägarens modellval prövas spärrarna med ägarens val; kan
--      valet inte användas (zeus_byggorder_byggare ger null, samma villkor som dispatchern) eller klarar det inte delens
--      förmågenivå efter en kontrollpunkt (zeus_byggorder_niva_ok_280, som dispatchern; Codex på #810) är delen
--      spärrad hos ägaren.
--      Utan ägarval används zeus_stopp_orsak som i 308.
-- Bara zeus_projektens_lage ersätts (create or replace, samma signatur, ägare, rättigheter och search_path som 308).
-- Kontraktet contracts/rpc/zeus_projektens_lage.response.schema.json är oförändrat. Läser bara.
-- Före ersättningen kontrolleras den installerade källan (md5 av prosrc): bara 308:s funktion eller exakt 313:s egen
-- (en andra körning) godtas; varje annan källa stoppar migrationen utan ändring (Qodo på #810).
-- Självtest zeus_selftest_projekt_lage_313 (5 delar), rullas tillbaka. Mutationsprov: tests/db/projekt_lage_313.sql.
-- Kräver 308, 210, 226, 237, 250 och 280. Återställning: supabase/rollback/313_projektlage_kantfall.sql.

do $fore313$
declare v text;
begin
  if to_regprocedure('zeus_projektens_lage()') is null or to_regprocedure('zeus_projekt_planhinder_308(text,text)') is null
     or to_regprocedure('zeus_byggorder_vantar(uuid)') is null or to_regprocedure('zeus_byggorder_kallhinder(uuid)') is null
     or to_regprocedure('zeus_byggorder_agarval(uuid)') is null or to_regprocedure('zeus_byggorder_byggare(uuid)') is null
     or to_regprocedure('zeus_projekt_fore_plan(uuid)') is null then
    raise exception '313 kräver 308, 210, 226, 237, 250 och 280';
  end if;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure;
  -- Qodo på #810: bara 308:s källa eller exakt 313:s källa (en andra körning) godtas.
  if v not in ('b52fc1bc9b03a778164e63a5174f84f9', '976a6b52a4daf89cfa18da7b81b1060a') then
    raise exception '313: zeus_projektens_lage har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
end $fore313$;

create or replace function zeus_projektens_lage()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb := '[]'::jsonb;
  bp record; pl record; o record; q record; m record;
  v_station text; v_lage text; v_vem text; v_nasta text; v_varfor text; v_sedan timestamptz;
  v_vantar jsonb; v_antal int; v_mots jsonb; v_pausad boolean; v_hinder text; v_delar int; v_klara int;
  v_stopp text; h jsonb; v_stoppad boolean; v_stoppnot text; v_text text; v_arbete text; v_forsta text;
  v_fsedan timestamptz; v_sparrar text[]; v_agarsparr boolean;
  v_fore boolean; v_bas_svar boolean; v_bas_text text; v_agarval jsonb; v_kall text; v_byggare jsonb; v_niva_ok boolean; v_vant jsonb;
begin
  if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then
    raise exception 'zeus_spärr: bara ägaren läser projektens läge';
  end if;
  for bp in select p.id, p.name, p.status, p.phase, p.waiting_on_owner, p.goal_target
              from board_projects p where p.status <> 'dödad' order by p.created_at desc, p.id loop
    v_lage := null; v_vem := null; v_nasta := null; v_varfor := null; v_sedan := null; v_hinder := null;
    v_fore := false; v_bas_svar := false; v_bas_text := null;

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
    -- 313 (Qodo på #797): baslinjens läge räknas för sig, så att det kan stå kvar som varför när förplanen byggs.
    if exists (select 1 from zeus_projekt_forstaelse f where f.project_id = bp.id)
       and not exists (select 1 from zeus_malprofil s where s.project_id = bp.id and s.status = 'gallande') then
      select u.code, u.hinder, u.omgang into q from zeus_projekt_underlag_ko u where u.project_id = bp.id;
      if exists (select 1 from zeus_projektanalys a where a.project_id = bp.id and a.status = 'vantar_svar') then
        v_bas_svar := true;
        v_bas_text := 'Baslinjen väntar på ditt Proceed eller Adjust.';
      elsif q.code is not null then
        v_bas_text := 'Baslinjen: repot kunde inte läsas (' || q.code || '): ' || coalesce(q.hinder, 'okänt hinder') || '.';
      else
        v_bas_text := 'Baslinjen: Zeus läser repot och lämnar en baslinje.';
      end if;
      -- 313: planen som var godkänd när projektet skrevs in byggs vidare utan Proceed (237, zeus_projekt_fore_plan,
      -- samma villkor som zeus_moln_nasta_bygge). Har den en öppen del är stationen bygg, inte baslinje.
      v_fore := coalesce(pl.status = 'godkand' and pl.id = zeus_projekt_fore_plan(bp.id)
                         and exists (select 1 from zeus_byggorder x where x.plan_id = pl.id
                                      and x.status in ('planerad', 'byggs', 'granskas', 'stoppad')), false);
    end if;
    -- Codex på #797: Zeus egen cell (211) har inget mandat utan styrs av självbygget; dess station kommer ur planen.
    if not exists (select 1 from zeus_projektmandat d where d.project_id = bp.id) and not zeus_ar_egen_cell(bp.id) then
      v_station := 'ide';
      v_lage := 'zeus_arbetar'; v_vem := 'zeus';
      v_nasta := 'Idén bedöms innan projektet får ett mandat';
    elsif v_bas_text is not null and not v_fore then
      v_station := 'baslinje';
      if v_bas_svar then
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
      for o in select x.id, x.del_nr, x.titel, x.status, x.uppdaterad_at, x.granskare_leverantor, x.granskare_modell, x.task_id,
                      x.budget_sek, x.project_id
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
          -- 313 (Qodo på #797): dispatchern startar en planerad del med den effektiva byggaren (zeus_byggorder_byggare):
          -- ägarens modellval (210) när det finns. Spärrarna prövas då med ägarens val i stället för orderns lagrade
          -- byggare, i samma ordning som zeus_stopp_orsak (276). En del som byggs har redan den effektiva byggaren.
          v_agarval := case when o.status = 'planerad' then zeus_byggorder_agarval(o.id) end;
          if v_agarval ->> 'modell' is not null then
            v_byggare := zeus_byggorder_byggare(o.id);
            -- Codex på #810: dispatchern kräver också att den effektiva byggaren klarar delens förmågenivå efter en
            -- kontrollpunkt no_verified_capable_model (zeus_byggorder_niva_ok_280). Före 280 finns ingen sådan nivå.
            v_niva_ok := true;
            if v_byggare is not null and to_regprocedure('zeus_byggorder_niva_ok_280(uuid,text,text)') is not null then
              v_niva_ok := zeus_byggorder_niva_ok_280(o.id, v_byggare ->> 'leverantor', v_byggare ->> 'modell');
            end if;
            v_stopp := case
              when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'Nödstoppet är på.'
              when not coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false) then 'Molnbyggen är avstängda (bygge.molnet).'
              when v_byggare is null
                then 'Ägarens valda byggarmodell ' || coalesce(left(v_agarval ->> 'leverantor', 40) || '/', '')
                     || left(v_agarval ->> 'modell', 80) || ' kan inte användas av Växeln. Välj en annan modell för delen.'
              when not coalesce(v_niva_ok, false)
                then 'Ägarens valda byggarmodell ' || coalesce(left(v_agarval ->> 'leverantor', 40) || '/', '')
                     || left(v_agarval ->> 'modell', 80) || ' klarar inte den förmågenivå som delen kräver. Välj en annan modell för delen.'
              when o.task_id is null and o.budget_sek > zeus_byggplan_kvar(o.project_id)
                then 'Byggbudgeten räcker inte: delen behöver ' || o.budget_sek || ' kr och ' || round(zeus_byggplan_kvar(o.project_id), 2) || ' kr finns kvar. Höj budgeten i cellens Styrning.'
              when exists (select 1 from agent_tasks t where t.id = o.task_id and t.nasta_forsok_at > now()) then 'Delen väntar på ett omförsök.'
              when exists (select 1 from agent_tasks t where t.id = o.task_id and t.i_felko) then 'Delen har fastnat i felkön.' end;
          else
            v_stopp := zeus_stopp_orsak(o.id);
          end if;
          -- 313 (Qodo på #797): en planerad del som väntar (zeus_byggorder_vantar) startas inte av dispatchern. Den är
          -- spärrad med orsaken, inte "på tur"; en annan del som kan gå vidare gör ändå projektet aktivt.
          if o.status = 'planerad' and (v_stopp is null or v_stopp like 'Zeus hittar ingen spärr%')
             and zeus_byggorder_vantar(o.id) then
            v_kall := zeus_byggorder_kallhinder(o.id);
            -- Qodo på #810: inom väntetiden (227) svarar zeus_byggorder_vantar ja innan någon ledig modell prövas;
            -- då väntar delen på tiden, inte på en byggare.
            v_vant := zeus_byggorder_vantan(o.id);
            v_stopp := case when v_kall is not null then 'Delen väntar på projektets kod: ' || left(v_kall, 160) || '.'
                            when v_vant is not null and now() < (v_vant ->> 'senaste_at')::timestamptz
                                                               + zeus_byggorder_vantetid((v_vant ->> 'antal')::int)
                              then 'Delen väntar till ' || to_char(((v_vant ->> 'senaste_at')::timestamptz
                                     + zeus_byggorder_vantetid((v_vant ->> 'antal')::int)) at time zone 'Europe/Stockholm', 'HH24:MI')
                                   || ' innan Zeus prövar igen om en byggarmodell klarar delen.'
                            else 'Delen väntar på en ledig byggarmodell som ryms i budgeten.' end;
          end if;
        end if;
        v_text := case o.status when 'granskas' then 'Granskar' when 'byggs' then 'Bygger' else 'Står på tur:' end
                  || ' del ' || o.del_nr || ' av ' || greatest(v_delar, o.del_nr) || ': ' || left(o.titel, 150);
        if v_stopp is null or v_stopp like 'Zeus hittar ingen spärr%' then
          if v_arbete is null then v_arbete := v_text; v_sedan := o.uppdaterad_at; end if;
        else
          v_sparrar := v_sparrar || ('del ' || o.del_nr || ': ' || v_stopp);
          -- Nödstopp, avstängda molnbyggen, byggbudget och ägarens modellval är ägarens att ändra; övriga spärrar rättar Zeus.
          v_agarsparr := v_agarsparr or v_stopp like 'Nödstoppet%' or v_stopp like 'Molnbyggen%' or v_stopp like 'Byggbudgeten%'
                         or v_stopp like 'Ägarens valda byggarmodell%';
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
      -- 313: förplanen byggs medan baslinjen inte är klar. Baslinjen står kvar i varför, och väntar den på ägarens
      -- Proceed eller Adjust gäller det före Zeus eget arbete (som ett väntande beslut nedan); byggläget står kvar.
      -- Qodo på #810: baslinjen står först, så att varför-gränsen (500 tecken) aldrig klipper bort den. Väntar bygget
      -- redan på ägaren (en stoppad del eller ägarens spärr) står det steget kvar, och planen sägs inte byggas vidare.
      if v_fore then
        v_varfor := v_bas_text || ' Planen var godkänd före baslinjen'
                    || case when v_vem = 'tobias' then '. ' else ' och byggs vidare. ' end || v_varfor;
        if v_bas_svar and v_vem <> 'tobias' then
          v_varfor := 'Stationen: ' || v_nasta || '. ' || v_varfor;
          v_lage := 'vantar_dig'; v_vem := 'tobias';
          v_nasta := 'Svara Proceed eller Adjust på Zeus baslinje';
        end if;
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
create or replace function zeus_selftest_projekt_lage_313()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. förplanen med öppna delar visas som bygg när baslinjen inte är klar, och baslinjen står kvar (Proceed väntar på ägaren)',
    '2. en planerad del som väntar (zeus_byggorder_vantar) är spärrad med orsak, och en annan del som kan gå vidare gör projektet aktivt',
    '3. ägarens valda byggare prövas: ett val som inte kan användas eller ligger under delens förmågenivå är en spärr hos ägaren, ett som kan användas är ingen',
    '4. 308:s självtest går fortfarande igenom',
    '5. samma signatur, ägare, rättigheter och search_path som 308; självtestet kan inte köras av en API-roll'];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', null];
  p uuid[] := array[]::uuid[];
  v_ide uuid; v_plan uuid; x uuid; o1 uuid; o2 uuid; v_ov bigint; v_ov2 bigint; n_lev text; n_mod text; n_niva int;
  r jsonb; rad jsonb; j int; v_org text; v_slug text;
  b_lev text; b_mod text; g_lev text; g_mod text; v5 text;
begin
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('zeus.moln_dispatch_av', '1', true);
    -- Modellnycklar och modellbevis i projektets arbetsyta (190/201/279), bara i den här transaktionen.
    perform zeus_testhjalp_projekt_nycklar();
    select x2.provider, x2.model into b_lev, b_mod from zeus_routing x2
     where x2.klass = 'koda-liten' and zeus_modell_valbar(x2.klass, x2.provider, x2.model) order by x2.ordning limit 1;
    select x2.provider, x2.model into g_lev, g_mod from zeus_routing x2
     where x2.provider <> b_lev and zeus_modell_anropbar(x2.provider, x2.model) order by x2.klass, x2.ordning limit 1;
    if b_mod is null or g_mod is null then
      raise exception 'fixturen har ingen anropbar byggare och granskare (% / %)', b_mod, g_mod;
    end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    -- Projektets kod (250) kräver ett giltigt repo: org/slug med projekt.github_org.
    v_org := zeus_installning('projekt.github_org') #>> '{}';
    if coalesce(v_org, '') !~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' or lower(v_org) = 'carneteg' then
      v_org := 'zeus-sjalvtest-313';
      update zeus_installningar set varde = to_jsonb(v_org) where nyckel = 'projekt.github_org';
    end if;

    -- p[1] förplanen byggs (fall 1), p[2] förplanen har ingen öppen del (kontroll), p[3] en del väntar på projektets
    -- kod (fall 2), p[4] ägarens valda byggare (fall 3).
    perform set_config('request.jwt.claims', agare, true);
    for j in 1 .. 4 loop
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 313 ' || j, 'Fixtur för självtest 313. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 313.')
      returning id into x;
      p := p || x;
      perform set_config('zeus.ide_fn', '1', true);
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 313 ' || j, '{"problem": "Prov för 313."}'::jsonb,
              'import', 'godkand', x)
      returning id into v_ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (x, v_ide, null, null, 100, 0, 0, 0, '{}'::text[], 'Prov för 313.', 'import');
      perform set_config('zeus.ide_fn', '', true);
    end loop;
    perform set_config('request.jwt.claims', '', true);
    v_slug := 'sjalvtest313-' || left(replace(p[3]::text, '-', ''), 8);
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
    values (p[3], v_slug, v_org || '/' || v_slug, 'team_sjalvtest313', 'klar', false);
    perform set_config('zeus.modellbudget_prov', '1', true);
    for j in 1 .. 4 loop
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
      values (p[j], 1, case when j = 3 then '[{"nr":1,"titel":"Del ett","kalla":{}},{"nr":2,"titel":"Del två"}]'::jsonb
                            else '[{"nr":1,"titel":"Del ett"},{"nr":2,"titel":"Del två"}]'::jsonb end,
              10, repeat('d', 64), 'godkand', 'Prov för 313.', now())
      returning id into v_plan;
      if j <> 2 then
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
        values (v_plan, p[j], 1, 'Del ett', 'Prov för 313.', array['a'], array['a'], 5);
      end if;
    end loop;
    -- Byggaren och granskaren som delarna har lagrat: anropbara, så att zeus_stopp_orsak inte hittar någon spärr.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = b_lev, bygg_modell = b_mod, klass = 'koda-liten',
                              granskare_leverantor = g_lev, granskare_modell = g_mod
     where project_id = any(p);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    -- p[1] och p[2] skrivs in när planen redan är godkänd: den blir förplanen (237).
    perform zeus_forstaelse_skriv_in(p[1], 'import');
    perform zeus_forstaelse_skriv_in(p[2], 'import');
    -- Frågor och ärenden som fixturens modellval ger hör till uppställningen (samma städning som 308).
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 313: fixturens modellval.'
     where project_id = any(p) and status = 'vantar';
    for x in select a.id from zeus_arende a where a.project_id = any(p) and a.status in ('oppen', 'pagar') loop
      perform zeus_arende_uppdatera(x, 'lost', 'Självtest 313: fixturens modellval.');
    end loop;

    -- 1: förplanen. Baslinjen läses fortfarande; stationen är bygg och baslinjen står i varför.
    r := zeus_projektens_lage();
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[1]::text;
    fel[1] := case
      when rad is null then 'projektet saknas'
      when (rad ->> 'station') || '/' || (rad ->> 'lage') <> 'bygg/zeus_arbetar'
        then 'förplanen gav ' || (rad ->> 'station') || '/' || (rad ->> 'lage') || ': ' || coalesce(rad ->> 'nasta_steg', '') || ' / ' || coalesce(rad ->> 'varfor', '')
      when coalesce(rad ->> 'nasta_steg', '') not like 'Står på tur: del 1 av 2: Del ett%' then 'nästa steg: ' || coalesce(rad ->> 'nasta_steg', 'inget')
      when coalesce(rad ->> 'varfor', '') not like '%Baslinjen: Zeus läser repot och lämnar en baslinje.%' then 'baslinjen döljs: ' || coalesce(rad ->> 'varfor', 'inget')
      end;
    select e into rad from jsonb_array_elements(r) e where e ->> 'project_id' = p[2]::text;
    if (rad ->> 'station') is distinct from 'baslinje' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en förplan utan öppen del gav ' || coalesce(rad ->> 'station', 'inget');
    end if;
    -- Baslinjen väntar på ägarens Proceed eller Adjust: det går före bygget, och byggläget står kvar som varför.
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projektanalys (project_id, version, omgang, mall_version, kalla, status, rapport, framtid, gap, intakt_db, citat)
    values (p[1], 1, 0, 1, 'agare_import', 'vantar_svar', '{"format":"markdown","text":"prov 313"}', '{}', '[]', '{}', 0);
    perform set_config('zeus.forstaelse_fn', '', true);
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[1]::text;
    if (rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'bygg/vantar_dig/tobias'
       or coalesce(rad ->> 'nasta_steg', '') <> 'Svara Proceed eller Adjust på Zeus baslinje'
       or coalesce(rad ->> 'varfor', '') not like 'Stationen: Står på tur: del 1%'
       or coalesce(rad ->> 'varfor', '') not like '%Baslinjen väntar på ditt Proceed eller Adjust.%' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'baslinjen som väntar på Proceed gav ' || coalesce((rad ->> 'station') || '/' || (rad ->> 'lage') || '/'
                 || (rad ->> 'vem') || ': ' || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    -- Qodo på #810: en stoppad del i förplanen håller tillbaka bygget. Ägarens steg är den stoppade delen, inte
    -- baslinjens Proceed, och planen sägs inte byggas vidare; baslinjen står först i varför.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where project_id = p[1] and del_nr = 1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Frågorna som analysraden ovan ger hör till uppställningen (samma städning som ovan); de går annars först.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 313: fixturens analys.'
     where project_id = p[1] and status = 'vantar';
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[1]::text;
    if (rad ->> 'station') || '/' || (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'bygg/blockerad/tobias'
       or coalesce(rad ->> 'nasta_steg', '') not like 'Ta ställning till den stoppade del 1%'
       or coalesce(rad ->> 'varfor', '') not like 'Baslinjen väntar på ditt Proceed eller Adjust. Planen var godkänd före baslinjen. %'
       or coalesce(rad ->> 'varfor', '') like '%byggs vidare%' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en stoppad förplan gav ' || coalesce((rad ->> 'station') || '/' || (rad ->> 'lage') || '/'
                 || (rad ->> 'vem') || ': ' || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    fel[1] := coalesce(fel[1], 'ok');

    -- 2: del 1 i p[3] bygger på kod i ett repo som inte är läst (250): urvalet väntar och dispatchern startar den inte.
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[3]::text;
    fel[2] := case
      when rad is null then 'projektet saknas'
      when (rad ->> 'lage') || '/' || (rad ->> 'vem') <> 'blockerad/zeus'
           or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Delen väntar på projektets kod: repo_olast%'
        then 'en väntande del gav ' || (rad ->> 'lage') || '/' || (rad ->> 'vem') || ': ' || coalesce(rad ->> 'nasta_steg', '') || ' / ' || coalesce(rad ->> 'varfor', '')
      end;
    -- Del 2 väntar inte och kan gå vidare: projektet arbetar, och del 1:s spärr står kvar (308:s regel).
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
    select plan_id, project_id, 2, 'Del två', 'Prov för 313.', array['b'], array['b'], 5 from zeus_byggorder where project_id = p[3] and del_nr = 1
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = b_lev, bygg_modell = b_mod, klass = 'koda-liten',
                              granskare_leverantor = g_lev, granskare_modell = g_mod where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 313: fixturens modellval.'
     where project_id = p[3] and status = 'vantar';
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[3]::text;
    if (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'zeus_arbetar/zeus'
       or coalesce(rad ->> 'nasta_steg', '') not like 'Står på tur: del 2 av 2: Del två%'
       or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Delen väntar på projektets kod: repo_olast%' then
      fel[2] := coalesce(fel[2] || '; ', '') || 'en del som kan gå vidare gav ' || coalesce((rad ->> 'lage') || '/' || (rad ->> 'vem') || ': '
                 || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    -- Qodo på #810: del 2 är inom väntetiden efter en kontrollpunkt (227/280). Den väntar på tiden, inte på en byggare.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    insert into zeus_byggorder_forbedomning (order_id, typ, svarighet, min_niva, steg, tokens_in, tokens_out, minuter,
                                             risk_tid, dela, motivering, bygg, val)
    values (o2, 'kod', 'lag', 1, 1, 1000, 100, 1, 'lag', false, 'Prov för självtest 313.', false,
            jsonb_build_object('vanta', true, 'reason', 'no_verified_capable_model', 'orsak', 'Prov för självtest 313.'));
    if zeus_byggorder_vantar(o2) then
      select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[3]::text;
      if coalesce(rad ->> 'varfor', '') not like '%del 2: Delen väntar till __:__ innan Zeus prövar igen om en byggarmodell klarar delen.%'
         or coalesce(rad ->> 'varfor', '') like '%del 2: Delen väntar på en ledig byggarmodell%' then
        fel[2] := coalesce(fel[2] || '; ', '') || 'väntetiden gav ' || coalesce((rad ->> 'lage') || ': ' || coalesce(rad ->> 'varfor', ''), 'inget');
      end if;
    end if;
    fel[2] := coalesce(fel[2], 'ok');

    -- 3a: p[4]:s del har en anropbar lagrad byggare, men ägaren har valt en modell som Växeln inte kan använda.
    -- Dispatchern bygger med ägarens val (zeus_byggorder_byggare) och startar därför inte delen.
    select id into o1 from zeus_byggorder where project_id = p[4] and del_nr = 1;
    v_ov := zeus_overstyrning_logga(p[4], 'overstyr', 'byggorder', o1::text, o1, '{}'::jsonb,
              jsonb_build_object('leverantor', b_lev, 'modell', 'sjalvtest-313-finns-inte'), 'Prov för självtest 313.', null);
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[4]::text;
    fel[3] := case
      when rad is null then 'projektet saknas'
      when (rad ->> 'lage') || '/' || (rad ->> 'vem') <> 'blockerad/tobias'
           or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Ägarens valda byggarmodell ' || b_lev || '/sjalvtest-313-finns-inte kan inte användas av Växeln.%'
        then 'ägarens val som inte kan användas gav ' || (rad ->> 'lage') || '/' || (rad ->> 'vem') || ': ' || coalesce(rad ->> 'nasta_steg', '') || ' / ' || coalesce(rad ->> 'varfor', '')
      end;
    -- 3b: delen saknar lagrad byggare, och ägaren väljer en modell som kan användas: ingen spärr.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v_ov2 := zeus_overstyrning_logga(p[4], 'overstyr', 'byggorder', o1::text, o1, '{}'::jsonb,
               jsonb_build_object('leverantor', b_lev, 'modell', b_mod), 'Prov för självtest 313.', null);
    perform zeus_overstyrning_ersatt(v_ov, v_ov2);
    select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[4]::text;
    if zeus_byggorder_byggare(o1) is null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'fixturen: ägarens val ' || b_lev || '/' || b_mod || ' kan inte användas';
    elsif (rad ->> 'lage') is distinct from 'zeus_arbetar' or coalesce(rad ->> 'nasta_steg', '') not like 'Står på tur: del 1 av 2: Del ett%'
          or coalesce(rad ->> 'varfor', '') like 'Spärrat%' then
      fel[3] := coalesce(fel[3] || '; ', '') || 'ägarens val som kan användas gav ' || coalesce((rad ->> 'lage') || ': ' || (rad ->> 'nasta_steg')
                 || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
    end if;
    -- 3c (Codex på #810): efter en kontrollpunkt no_verified_capable_model (280) kräver delen en förmågenivå. Ägarens val
    -- kan användas men ligger under nivån: dispatchern avvisar det (zeus_byggorder_niva_ok_280), så delen är spärrad hos
    -- ägaren. Före 280 finns ingen nivåspärr, och då prövas bara att delen fortfarande arbetar.
    select r2.provider, r2.model, f2.niva into n_lev, n_mod, n_niva
      from zeus_routing r2 join zeus_modell_formaga f2 on f2.provider = r2.provider and f2.model = r2.model and f2.vag = 'api'
     where r2.klass in ('koda-liten', 'koda-stor') and f2.niva < 3 and zeus_modell_valbar(r2.klass, r2.provider, r2.model)
     order by f2.niva, r2.klass, r2.ordning limit 1;
    if n_mod is null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'fixturen har ingen valbar byggare under nivå 3';
    else
      insert into agent_tasks (goal, workspace_id) values ('Självtest 313 nivå', (select id from zeus_workspaces where slug = 'projekt'))
      returning id into x;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = x where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      perform zeus_overstyrning_ersatt(v_ov2, zeus_overstyrning_logga(p[4], 'overstyr', 'byggorder', o1::text, o1, '{}'::jsonb,
                jsonb_build_object('leverantor', n_lev, 'modell', n_mod), 'Prov för självtest 313.', null));
      -- Kontrollpunkten har 279:s form; före 279/280 (CI-kedjans tidiga svep) läggs den inte in.
      if to_regprocedure('zeus_byggorder_niva_ok_280(uuid,text,text)') is not null then
        insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, min_niva, steg, tokens_in, tokens_out, minuter,
                                                 risk_tid, dela, motivering, bygg, val)
        select b.id, b.task_id, 'kod', 'hog', n_niva + 1, 3, 1000, 100, 1, 'lag', false, 'Prov för självtest 313.', false,
               jsonb_build_object('reason', 'no_verified_capable_model', 'checkpoint', jsonb_build_object(
                 'order_id', b.id::text, 'task_id', b.task_id::text, 'order_revision', zeus_byggorder_scope_revision_279(b),
                 'bedomning', jsonb_build_object('min_niva', n_niva + 1)))
          from zeus_byggorder b where b.id = o1;
      end if;
      select e into rad from jsonb_array_elements(zeus_projektens_lage()) e where e ->> 'project_id' = p[4]::text;
      if zeus_byggorder_byggare(o1) is null then
        fel[3] := coalesce(fel[3] || '; ', '') || 'fixturen: ägarens val ' || n_lev || '/' || n_mod || ' kan inte användas';
      elsif to_regprocedure('zeus_byggorder_niva_ok_280(uuid,text,text)') is null then
        if (rad ->> 'lage') is distinct from 'zeus_arbetar' then
          fel[3] := coalesce(fel[3] || '; ', '') || 'utan 280 gav ägarens val ' || coalesce((rad ->> 'lage') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
        end if;
      elsif (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'blockerad/tobias'
            or coalesce(rad ->> 'varfor', '') not like 'Spärrat: del 1: Ägarens valda byggarmodell ' || n_lev || '/' || n_mod
                                                    || ' klarar inte den förmågenivå som delen kräver.%' then
        fel[3] := coalesce(fel[3] || '; ', '') || 'ägarens val under nivån gav ' || coalesce((rad ->> 'lage') || '/' || (rad ->> 'vem') || ': '
                   || (rad ->> 'nasta_steg') || ' / ' || coalesce(rad ->> 'varfor', ''), 'inget');
      end if;
    end if;
    fel[3] := coalesce(fel[3], 'ok');

    -- 4: 308:s självtest mot den ersatta funktionen (det rullar tillbaka sina egna fixturer).
    select count(*) filter (where s.ok is not true), string_agg(s.test || ': ' || coalesce(s.detalj, ''), '; ') filter (where s.ok is not true)
      into j, v5 from zeus_selftest_projekt_lage_308() s;
    fel[4] := case when j = 0 then 'ok' else '308:s självtest: ' || v5 end;
    v5 := null;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for j in 1 .. 4 loop
        if fel[j] in ('ok', 'ej körd') or fel[j] is null then fel[j] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 5: samma signatur, ägare, rättigheter och search_path som 308.
  select case
    when has_function_privilege('anon', 'zeus_projektens_lage()', 'execute') then 'anon kan köra zeus_projektens_lage'
    when not has_function_privilege('authenticated', 'zeus_projektens_lage()', 'execute')
      or not has_function_privilege('service_role', 'zeus_projektens_lage()', 'execute') then 'Kommandobryggan eller Zeus kan inte köra zeus_projektens_lage'
    when not p2.prosecdef or p2.proowner::regrole::text <> 'postgres' or p2.proconfig is distinct from array['search_path=public']
      or p2.provolatile <> 's' or p2.prorettype <> 'jsonb'::regtype then 'security definer, ägare, search_path eller svarstyp ändrades'
    when has_function_privilege('anon', 'zeus_selftest_projekt_lage_313()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_projekt_lage_313()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_projekt_lage_313()', 'execute') then 'självtestet kan köras av en API-roll'
    else 'ok' end
    into v5
    from pg_proc p2 where p2.oid = 'zeus_projektens_lage()'::regprocedure;
  fel[5] := coalesce(v5, 'zeus_projektens_lage saknas');

  for j in 1 .. 5 loop
    test := namn[j]; ok := fel[j] = 'ok'; detalj := fel[j]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_lage_313() from public, anon, authenticated, service_role;
