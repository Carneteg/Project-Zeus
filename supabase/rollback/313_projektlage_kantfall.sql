-- Återställning av 313: zeus_projektens_lage blir 308:s version ordagrant (samma rättigheter), självtestet tas bort.
-- 313 ändrade inga tabeller, rader eller andra funktioner.
-- Codex på #810: den installerade källan kontrolleras först (md5 av prosrc): är den 313:s ersätts den med 308:s; är
-- den redan 308:s görs ingen ersättning; annars stannar återställningen och ingenting ändras. Efteråt kontrolleras
-- att källan är 308:s.

do $ater313$
declare
  v text;
  v_gammal text := $gammal313$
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
$gammal313$;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure;
  if v = 'b52fc1bc9b03a778164e63a5174f84f9' then
    raise notice 'återställning 313: zeus_projektens_lage är redan 308:s version (md5 %). Ingen ersättning.', v;
    return;
  end if;
  if v is distinct from '976a6b52a4daf89cfa18da7b81b1060a' then
    raise exception 'återställning 313: zeus_projektens_lage har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_gammal;
end $ater313$;
revoke all on function zeus_projektens_lage() from public, anon;
grant execute on function zeus_projektens_lage() to authenticated, service_role;

drop function if exists zeus_selftest_projekt_lage_313();

do $efter313$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure) <> 'b52fc1bc9b03a778164e63a5174f84f9' then
    raise exception 'återställning 313: zeus_projektens_lage är inte 308:s version';
  end if;
end $efter313$;
