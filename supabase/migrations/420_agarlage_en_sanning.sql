-- 420: en sanning för ägarens tal (Tobias 2026-12-06, fas 1 "En sanning", Etapp 0 Sanning & frys). En läs-RPC,
-- zeus_agarlage(), räknar fram allt ägaren ser på ett ställe, så att menyn, startsidan, System, Drift, Zeus just nu och
-- områdesflikarna visar samma tal ur samma källa i stället för egna räkningar och avkortade listlängder i sidan.
--
-- Läget i drift (läst med SELECT 2026-12-06 17:04–17:20 UTC, inget skrivet): zeus_felko har 90 rader, men Cockpit och
-- Zeus just nu läser .limit(50) och Drift .limit(100) och visar listans längd; zeus_beslutsko har 1 rad;
-- zeus_installningar budget.manadstak_totalt_sek är 5000 (totaltaket, zeus_cell_ekonomi niva totalt) och
-- zeus_workspaces.monthly_budget_sek för zeus 2000 (zeus_cell_ekonomi niva zeus), men Ekonomifliken kallar totaltaket
-- "Zeus drift (tak 500 kr)" och lasCeller nollar Zeus egen budget; agent_workers zeus-cloud har last_seen_at
-- 1970-01-01, som zeus_driftstatus() skickar vidare som kontrollerad_at och Drift skriver ut som "1 jan. 01:00";
-- Elpriskollen har station mal (zeus_projektens_lage) och fas Validering (board_projects.phase, zeus_cell_styrning).
--
-- 420 gör, och inget annat:
--   1. zeus_agarlage() (security definer, bara ägaren: is_admin(), execute för authenticated) svarar med ett jsonb:
--      vantar    antalet beslut som väntar på ägaren med en enda klassning: klientens vantarKlass/vantarBild
--                (sites-admin/v3/src/js/41c-vantar.js) flyttad hit, med samma fem källor (zeus_beslutsko med
--                zeus_agarbeslut, zeus_projektens_lage(), zeus_pagar_nu typ drift, zeus_arbetslage och zeus_arende),
--                samma regler, samma nycklar per post och samma orsakstexter, och utan radtak;
--      felko     count(*) ur zeus_felko, totalt och per arbetsyta;
--      halsa     zeus_halsa rad för rad och antalet röda regler;
--      drift     zeus_driftstatus() med pulsskyddet: en tid före 1970-01-02 (molnets nollställda last_seen_at) blir
--                null och delen märks puls "vilar_eller_okand", aldrig ett datum;
--      projekt   per projekt: station (313:s ide…mal, med nummer) och fas (board_projects.phase, med steg ur
--                zeus_cell_styrning) under skilda namn, läget ur zeus_projektens_lage() och en motsägelse när
--                stationen är mal men fasen är tidig (Idé eller Validering);
--      kostnad   totaltaket (budget.manadstak_totalt_sek, "Totaltak för hela Zeus") och Zeus egen drift
--                (zeus_workspaces.monthly_budget_sek för zeus) med var sitt namn, förbrukat märkt faktisk ur
--                zeus_cell_ekonomi, reserverat ur zeus_uppdrag_reservation (reserverad) och molnkörningar som pågår,
--                och antalet poster med okänd kostnad; ett värde som inte kan läsas är null med status okand;
--      omraden   Vakter (zeus_halsa, zeus_arende), Bygge och moln (zeus_moln_korningar, zeus_byggorder,
--                zeus_rokprov_lage) och Granskning och PR (zeus_arbetslage, zeus_tekniska_arenden_lage). Ett antal
--                (count(*)) är ett riktigt tal, också 0; ett värde som hämtas ur en rad som saknas (till exempel
--                hälsans regel, senaste rökprovet eller veckan för tekniska ärenden) är null (okänt), aldrig 0.
--   2. Hjälpfunktionerna zeus_agarlage_tid(timestamptz), zeus_agarlage_klass(text, jsonb),
--      zeus_agarlage_motsagelse(text, text) och zeus_agarlage_vantar() (security invoker, ingen API-roll) och
--      självtestet zeus_selftest_agarlage_420() (5 delar, ingen API-roll).
-- Inte ändrat: zeus_driftstatus, zeus_projektens_lage, vyerna, tabellerna, triggrar, pg_cron, mandat och budget.
-- Inga rader skrivs. Kommandobryggan läser källan (37-agarlage.js); okänt visas som "okänt", aldrig 0.
-- Återställning: supabase/rollback/420_agarlage_en_sanning.sql. Prov: tests/db/agarlage_420.sh och .sql (slutprov 420
-- i tests/db/selftest.sh) och tests/test_migration_420.py. Självtest: select * from zeus_selftest_agarlage_420();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll420$
declare
  v text;
begin
  if to_regprocedure('public.zeus_selftest_agarlage_420()') is not null then
    raise exception '420: redan installerad; ingenting ändrat.';
  end if;
  foreach v in array array['public.is_admin()', 'public.zeus_projektens_lage()', 'public.zeus_driftstatus()'] loop
    if to_regprocedure(v) is null then
      raise exception '420 kräver %. Ingenting ändrat.', v;
    end if;
  end loop;
  foreach v in array array['zeus_beslutsko', 'zeus_agarbeslut', 'zeus_pagar_nu', 'zeus_arbetslage', 'zeus_arende',
      'zeus_felko', 'zeus_halsa', 'zeus_cell_styrning', 'zeus_cell_ekonomi', 'zeus_installningar', 'zeus_workspaces',
      'zeus_uppdrag_reservation', 'zeus_moln_korningar', 'zeus_byggorder', 'zeus_rokprov_lage',
      'zeus_tekniska_arenden_lage', 'board_projects'] loop
    if to_regclass('public.' || v) is null then
      raise exception '420 kräver %. Ingenting ändrat.', v;
    end if;
  end loop;
  foreach v in array array['zeus_agarlage()', 'zeus_agarlage_vantar()', 'zeus_agarlage_tid(timestamptz)',
      'zeus_agarlage_klass(text,jsonb)', 'zeus_agarlage_motsagelse(text,text)'] loop
    if to_regprocedure('public.' || v) is not null then
      raise exception '420: % finns redan. Ingenting ändrat.', v;
    end if;
  end loop;
end $kontroll420$;

-- ================================================================ pulsskyddet
-- Molnet nollställer agent_workers.last_seen_at till 1970-01-01 efter varje körning (172). En sådan tid är "vilar eller
-- okänd", aldrig ett datum: allt före 1970-01-02 blir null (samma gräns som molnTid i 44-zeus-drift.js).
create function public.zeus_agarlage_tid(p timestamptz)
returns timestamptz language sql immutable set search_path = public, pg_temp as $$
  select case when p is null or p < timestamptz '1970-01-02 00:00:00+00' then null else p end
$$;

-- ================================================================ klassningen (41c-vantar.js vantarKlass, flyttad hit)
-- En post in (källa och rad), {klass: beslut|hanteras, orsak} ut. Bara serverns fasta text får gömma något; modellens
-- fria text gör det aldrig. Okänd källa blir beslut.
create function public.zeus_agarlage_klass(p_kalla text, p_rad jsonb)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare
  r jsonb := case when jsonb_typeof(p_rad) = 'object' then p_rad else '{}'::jsonb end;
  v_bunt text := case when jsonb_typeof(r -> 'bunt') = 'string' then r ->> 'bunt' else '' end;
  v_n text;
  v_ansvarig text;
  v_m text[];
  v_orsak text;
  v_kalla text;
  c_falsk constant text := 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus.';
  c_avfarda constant text := 'ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING';
begin
  case p_kalla
  when 'agarbeslut' then
    if v_bunt like 'cockpit272:%' then
      return jsonb_build_object('klass', 'hanteras', 'orsak', 'Skyddad merge: ett procedursteg för en PR, inte ett affärsbeslut.');
    end if;
    if r ->> 'beslutsklass' = 'teknisk' and jsonb_typeof(r -> 'beslutsklass') = 'string' then
      return jsonb_build_object('klass', 'hanteras', 'orsak', 'Frågan är klassad som teknisk: Zeus utreder den.');
    end if;
    return jsonb_build_object('klass', 'beslut', 'orsak', 'Ägarfråga i beslutskön.');
  when 'ko' then
    return jsonb_build_object('klass', 'beslut', 'orsak', 'Väntar på ditt svar.');
  when 'lage' then
    return jsonb_build_object('klass', 'beslut', 'orsak', case r ->> 'typ'
      when 'sparr' then 'Spärr som bara du kan häva.'
      when 'nasta' then 'Projektets nästa steg väntar på dig.'
      else 'Beslut som projektets läge väntar på.' end);
  when 'drift' then
    return jsonb_build_object('klass', 'beslut', 'orsak', 'Drift-ja för en migration.');
  when 'arbete' then
    if r ->> 'typ' = 'pr' then
      return jsonb_build_object('klass', 'beslut', 'orsak', 'PR som väntar på ditt ja.');
    end if;
    if jsonb_typeof(r -> 'vantar_pa') = 'string'
       and regexp_replace(r ->> 'vantar_pa', '^\s+|\s+$', '', 'g') = 'Ditt ja att starta' then
      return jsonb_build_object('klass', 'hanteras', 'orsak', 'Steg i arbetsläget som väntar på startsignal: procedur, inte ett beslut.');
    end if;
    return jsonb_build_object('klass', 'beslut', 'orsak', 'Steg i arbetsläget med dig som ansvarig.');
  when 'arende' then
    v_n := case when jsonb_typeof(r -> 'nasta_atgard') = 'string'
                then regexp_replace(r ->> 'nasta_atgard', '^\s+|\s+$', '', 'g') else '' end;
    v_ansvarig := case when jsonb_typeof(r -> 'ansvarig') = 'string' then r ->> 'ansvarig' end;
    v_kalla := case when jsonb_typeof(r -> 'kalla') = 'string' then r ->> 'kalla' end;
    if v_ansvarig is null or regexp_replace(v_ansvarig, '^\s+|\s+$', '', 'g') = '' then
      return jsonb_build_object('klass', 'beslut', 'orsak', 'Ärendet saknar ansvarig: visas hellre än göms.');
    end if;
    if v_ansvarig <> 'agaren' then
      return jsonb_build_object('klass', 'hanteras', 'orsak', 'Zeus är ansvarig för ärendet.');
    end if;
    v_m := regexp_match(v_n, '^Behöver ägaren \((?:261|335), ([^)]+)\)', 'i');
    if v_m is not null then
      v_orsak := lower(regexp_replace(v_m[1], '^\s+|\s+$', '', 'g'));
      if v_orsak in ('budget', 'nyckel', 'konto') then
        if starts_with(v_n, c_falsk) then
          return jsonb_build_object('klass', 'hanteras', 'orsak', 'Utredningen saknar en modell att anropa: det löser Zeus i Växeln.');
        end if;
        return jsonb_build_object('klass', 'beslut', 'orsak', 'Fråga om ' || v_orsak || ': den är din.');
      end if;
      if v_orsak = 'riktning' then
        if right(regexp_replace(regexp_replace(v_n, '\.$', ''), '\s+$', ''), length(c_avfarda)) = c_avfarda then
          return jsonb_build_object('klass', 'hanteras', 'orsak', 'Utredningen avfärdar uppdraget: Zeus städar, inget beslut.');
        end if;
        return jsonb_build_object('klass', 'beslut', 'orsak', 'Fråga om riktning: den är din.');
      end if;
      if v_orsak in ('teknisk', 'vänta', 'kör_igen') then
        return jsonb_build_object('klass', 'hanteras', 'orsak', 'Utredningen anger en teknisk orsak: Zeus och assistenterna felsöker.');
      end if;
      return jsonb_build_object('klass', 'beslut', 'orsak', 'Ärende med dig som ansvarig.');
    end if;
    if v_kalla in ('moln_okvitterad', 'samma_fel', 'system_ci', 'merge_vakt', 'ddl_vakt', 'selftest') then
      return jsonb_build_object('klass', 'hanteras', 'orsak', case v_kalla
        when 'moln_okvitterad' then 'Molnkörning utan kvitto'
        when 'samma_fel' then 'Samma fel två gånger'
        when 'system_ci' then 'Röd CI i byggkedjan'
        when 'merge_vakt' then 'Mergevaktens ärende'
        when 'ddl_vakt' then 'Installationsvaktens ärende'
        else 'Självtest' end || ': teknik, inte en fråga till dig.');
    end if;
    return jsonb_build_object('klass', 'beslut', 'orsak', 'Ärende med dig som ansvarig.');
  else
    return jsonb_build_object('klass', 'beslut', 'orsak', 'Okänd källa: visas hellre än göms.');
  end case;
end $$;

-- ================================================================ station mot fas
-- Station (313: ide, baslinje, byggplan, bygg, mal) och fas (board_projects.phase) är två begrepp. Stationen mal med en
-- tidig fas (Idé eller Validering) säger emot sig själv; svaret är motsägelsen i klartext, annars null.
create function public.zeus_agarlage_motsagelse(p_station text, p_fas text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case when p_station = 'mal' and p_fas in ('Idé', 'Validering')
    then 'Station Mål (5 av 5) men fasen är ' || p_fas || ': stationen och fasen säger emot varandra.' end
$$;

-- ================================================================ väntar på ägaren (41c-vantar.js vantarBild, flyttad hit)
-- Samma fem källor och regler som sidans vantarBild, utan radtak. Varje post har sidans nyckel (ko-<id>,
-- lage-<projekt>-<id|nasta|beslut>, drift-<nr>, arbete-<nyckel>, arende-<id>) och klassning. Antalet är beslut som
-- inte är osäkra (en post är osäker när kön är läst men en ägarfråga i kön saknar sin rad, så att den kan stå dubbelt).
create function public.zeus_agarlage_vantar()
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  v_poster jsonb := '[]'::jsonb;
  v_ko_ids text[] := '{}';
  v_ko_pr int[] := '{}';
  v_ko_mig text[] := '{}';
  v_ko_bunt text[];
  v_avgjord int[];
  v_agar_ok boolean;
  v_avgjorda int := 0;
  v_n_ko int := 0; v_n_lage int := 0; v_n_drift int := 0; v_n_arbete int := 0; v_n_arende int := 0;
  v_lage jsonb;
  v_saknas int;
  r record;
  a zeus_agarbeslut;
  e jsonb;
  v jsonb;
  k jsonb;
  v_typ text;
  v_pr int;
begin
  select coalesce(array_agg(l.pr), '{}') into v_avgjord
    from zeus_arbetslage l
   where l.ansvarig = 'tobias' and l.typ = 'pr' and l.pr_lage in ('mergad', 'stangd') and l.pr is not null;
  select coalesce(array_agg(x.bunt) filter (where x.bunt is not null), '{}') into v_ko_bunt
    from zeus_agarbeslut x where x.status = 'vantar';
  v_agar_ok := not exists (select 1 from zeus_beslutsko b
                            where b.kalla = 'agarbeslut'
                              and not exists (select 1 from zeus_agarbeslut x where x.id = b.id and x.status = 'vantar'));

  -- 1. Beslutskön med ägarfrågornas rader. En "Skyddad merge"-fråga vars PR redan är mergad eller stängd visas inte.
  for r in select b.kalla, b.id from zeus_beslutsko b order by b.skapad_at desc, b.id loop
    v_ko_ids := v_ko_ids || r.id::text;
    a := null;
    if r.kalla = 'agarbeslut' then
      select * into a from zeus_agarbeslut x where x.id = r.id and x.status = 'vantar';
    end if;
    if a.id is not null then
      if a.pr_nummer is not null then v_ko_pr := v_ko_pr || a.pr_nummer; end if;
      if a.migration is not null and btrim(a.migration) <> '' then
        v_ko_mig := v_ko_mig || case when btrim(a.migration) ~ '^[0-9]+(\.[0-9]+)?$' and btrim(a.migration)::numeric <> 0
                                     then trim_scale(btrim(a.migration)::numeric)::text else btrim(a.migration) end;
      end if;
      v_pr := case when a.pr_nummer > 0 then a.pr_nummer
                   else (regexp_match(coalesce(a.bunt, ''), '^cockpit272:([0-9]+):'))[1]::int end;
      if coalesce(a.bunt, '') like 'cockpit272:%' and v_pr = any(v_avgjord) then
        v_avgjorda := v_avgjorda + 1;
        continue;
      end if;
    end if;
    k := case when r.kalla = 'agarbeslut' then zeus_agarlage_klass('agarbeslut', case when a.id is null then null else to_jsonb(a) end)
              else zeus_agarlage_klass('ko', null) end;
    v_poster := v_poster || jsonb_build_object('nyckel', 'ko-' || r.id, 'kalla', 'ko', 'klass', k ->> 'klass',
                                               'orsak', k ->> 'orsak', 'osaker', false);
    v_n_ko := v_n_ko + 1;
  end loop;

  -- 2. Projektens läge: nästa steg, ägarspärrar och beslut som inte står i kön. Ärendena tas ur ärendekällan.
  v_lage := zeus_projektens_lage();
  for e in select x from jsonb_array_elements(case when jsonb_typeof(v_lage) = 'array' then v_lage else '[]'::jsonb end) x loop
    if not (e ->> 'lage' = 'vantar_dig' or (e ->> 'lage' = 'blockerad' and e ->> 'vem' = 'tobias')) then
      continue;
    end if;
    for v in select y from jsonb_array_elements(case when jsonb_typeof(e -> 'vantar_pa_dig') = 'array'
                                                     and jsonb_array_length(e -> 'vantar_pa_dig') > 0
                                                     then e -> 'vantar_pa_dig'
                                                     else jsonb_build_array(jsonb_build_object('kalla', 'nasta_steg', 'id', null)) end) y loop
      v_typ := case v ->> 'kalla' when 'arende' then 'arende' when 'nasta_steg' then 'nasta' else 'beslut' end;
      continue when v_typ = 'arende';
      continue when v_typ = 'beslut' and coalesce(v ->> 'id', '') <> '' and (v ->> 'id') = any(v_ko_ids);
      k := zeus_agarlage_klass('lage', jsonb_build_object('typ', case when v_typ = 'nasta'
             then case when e ->> 'lage' = 'blockerad' then 'sparr' else 'nasta' end else 'beslut' end));
      v_poster := v_poster || jsonb_build_object('nyckel', 'lage-' || (e ->> 'project_id') || '-' || coalesce(nullif(v ->> 'id', ''), v_typ),
                                                 'kalla', 'lage', 'klass', k ->> 'klass', 'orsak', k ->> 'orsak', 'osaker', false);
      v_n_lage := v_n_lage + 1;
    end loop;
  end loop;
  select count(*) into v_saknas from board_projects bp
   where bp.status is distinct from 'dödad'
     and not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(v_lage) = 'array' then v_lage else '[]'::jsonb end) x
                      where x ->> 'project_id' = bp.id::text);

  -- 3. Drift-ja: bara "väntar på ditt ja". En fråga i kön om samma migration räknas inte två gånger.
  for r in select p.nummer from zeus_pagar_nu p
            where p.typ = 'drift' and coalesce(p.rubrik, '') ~* 'väntar på ditt ja'
              and not (v_agar_ok and p.nummer::text = any(v_ko_mig))
            order by p.nummer loop
    k := zeus_agarlage_klass('drift', null);
    v_poster := v_poster || jsonb_build_object('nyckel', 'drift-' || r.nummer, 'kalla', 'drift', 'klass', k ->> 'klass',
                                               'orsak', k ->> 'orsak', 'osaker', not v_agar_ok);
    v_n_drift := v_n_drift + 1;
  end loop;

  -- 4. Arbetsläget: PR:er och steg där ägaren är ansvarig och som inte är klara. En PR med en fråga i kön står där.
  for r in select l.* from zeus_arbetslage l
            where l.ansvarig = 'tobias' and l.lage is distinct from 'klar'
              and (l.typ is distinct from 'pr' or coalesce(l.pr_lage, '') not in ('mergad', 'stangd'))
              and not (l.typ = 'pr' and v_agar_ok and coalesce(l.pr = any(v_ko_pr), false))
            order by l.ordning, l.nyckel loop
    k := zeus_agarlage_klass('arbete', to_jsonb(r));
    v_poster := v_poster || jsonb_build_object('nyckel', 'arbete-' || r.nyckel, 'kalla', 'arbete', 'klass', k ->> 'klass',
                                               'orsak', k ->> 'orsak', 'osaker', (not v_agar_ok) and r.typ = 'pr');
    v_n_arbete := v_n_arbete + 1;
  end loop;

  -- 5. Ärenden (313:s urval). Ett ärende som speglas av en fråga i kön (bunt utredning269:<id>) räknas en gång.
  for r in select x.* from zeus_arende x
            where (x.ansvarig = 'agaren' or x.kalla = 'underlag_vakt') and x.status in ('oppen', 'pagar')
              and not (v_agar_ok and ('utredning269:' || x.id) = any(v_ko_bunt))
            order by x.skapad_at, x.id loop
    k := zeus_agarlage_klass('arende', to_jsonb(r));
    v_poster := v_poster || jsonb_build_object('nyckel', 'arende-' || r.id, 'kalla', 'arende', 'klass', k ->> 'klass',
                                               'orsak', k ->> 'orsak', 'osaker', not v_agar_ok);
    v_n_arende := v_n_arende + 1;
  end loop;

  return jsonb_build_object(
    'antal', (select count(*) from jsonb_array_elements(v_poster) p where p ->> 'klass' = 'beslut' and not (p ->> 'osaker')::boolean),
    'hanteras', (select count(*) from jsonb_array_elements(v_poster) p where p ->> 'klass' = 'hanteras'),
    'osakra', (select count(*) from jsonb_array_elements(v_poster) p where (p ->> 'osaker')::boolean),
    'avgjorda', v_avgjorda,
    'agarfragor_lasta', v_agar_ok,
    'projekt_utan_lage', v_saknas,
    'kallor', jsonb_build_object('ko', v_n_ko, 'lage', v_n_lage, 'drift', v_n_drift, 'arbete', v_n_arbete, 'arende', v_n_arende),
    'poster', v_poster);
end $$;

-- ================================================================ källan
create function public.zeus_agarlage()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_vantar jsonb;
  v_drift jsonb;
  v_drift_fel text;
  v_delar jsonb := '[]'::jsonb;
  d jsonb;
  v_t timestamptz;
  v_ogiltig boolean;
  v_puls timestamptz;
  v_lage jsonb;
  v_projekt jsonb := '[]'::jsonb;
  v_mots jsonb := '[]'::jsonb;
  e jsonb;
  v_station text;
  v_fas text;
  v_steg int;
  v_m text;
  v_tak numeric;
  v_zeus_budget numeric;
  v_ek_tot record;
  v_ek_zeus record;
  v_idag timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm')) at time zone 'Europe/Stockholm';
  v_tek record;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';
  end if;

  v_vantar := zeus_agarlage_vantar();

  -- Drift med pulsskyddet. Kan zeus_driftstatus() inte läsas är delarna okända (null), aldrig "OK".
  begin
    v_drift := zeus_driftstatus();
  exception when others then
    v_drift_fel := sqlerrm;
  end;
  if v_drift is not null then
    for d in select x from jsonb_array_elements(coalesce(v_drift -> 'delar', '[]'::jsonb)) x loop
      -- En tid som inte går att tolka fäller inte anropet: den är okänd, som en tid före 1970-01-02.
      v_t := null;
      v_ogiltig := false;
      if jsonb_typeof(d -> 'kontrollerad_at') = 'string' then
        begin
          v_t := (d ->> 'kontrollerad_at')::timestamptz;
        exception when others then
          v_ogiltig := true;
        end;
      end if;
      if v_ogiltig or (v_t is not null and zeus_agarlage_tid(v_t) is null) then
        d := jsonb_set(d, '{kontrollerad_at}', 'null'::jsonb) || jsonb_build_object('puls', 'vilar_eller_okand');
      else
        d := d || jsonb_build_object('puls', null);
      end if;
      if jsonb_typeof(d -> 'varde' -> 'puls') = 'string' then
        v_ogiltig := false;
        v_puls := null;
        begin
          v_puls := (d -> 'varde' ->> 'puls')::timestamptz;
        exception when others then
          v_ogiltig := true;
        end;
        if v_ogiltig or zeus_agarlage_tid(v_puls) is null then
          d := jsonb_set(d, '{varde,puls}', 'null'::jsonb);
        end if;
      end if;
      v_delar := v_delar || d;
    end loop;
  end if;

  -- Projekten: station (313) och fas (board_projects.phase) under skilda namn, och motsägelsen mellan dem.
  v_lage := zeus_projektens_lage();
  for e in select x from jsonb_array_elements(case when jsonb_typeof(v_lage) = 'array' then v_lage else '[]'::jsonb end) x loop
    v_station := e ->> 'station';
    select bp.phase, cs.steg into v_fas, v_steg
      from board_projects bp left join zeus_cell_styrning cs on cs.project_id = bp.id
     where bp.id::text = e ->> 'project_id';
    v_m := zeus_agarlage_motsagelse(v_station, v_fas);
    if v_m is not null then
      v_mots := v_mots || jsonb_build_object('project_id', e -> 'project_id', 'projekt', e -> 'projekt', 'text', v_m);
    end if;
    v_projekt := v_projekt || jsonb_build_object(
      'project_id', e -> 'project_id', 'projekt', e -> 'projekt',
      'station', v_station,
      'station_nr', array_position(array['ide', 'baslinje', 'byggplan', 'bygg', 'mal'], v_station),
      'stationer', 5,
      'fas', v_fas, 'fas_steg', v_steg,
      'lage', e -> 'lage', 'vem', e -> 'vem', 'antal_vantar', e -> 'antal_vantar', 'nasta_steg', e -> 'nasta_steg',
      'motsagelser', coalesce(e -> 'motsagelser', '[]'::jsonb) || case when v_m is null then '[]'::jsonb else jsonb_build_array(v_m) end);
  end loop;

  -- Kostnad: två tak med var sitt namn; förbrukat ur kostnadsposterna (faktisk), reserverat för sig, okänt är null.
  select case jsonb_typeof(i.varde) when 'number' then (i.varde #>> '{}')::numeric
              when 'string' then case when (i.varde #>> '{}') ~ '^[0-9]+(\.[0-9]+)?$' then (i.varde #>> '{}')::numeric end end
    into v_tak from zeus_installningar i where i.nyckel = 'budget.manadstak_totalt_sek';
  select w.monthly_budget_sek into v_zeus_budget from zeus_workspaces w where w.slug = 'zeus';
  select c.forbrukat_manad_sek, c.manad_start into v_ek_tot from zeus_cell_ekonomi c where c.niva = 'totalt' limit 1;
  select c.forbrukat_manad_sek into v_ek_zeus from zeus_cell_ekonomi c where c.niva = 'zeus' limit 1;
  select max(t.vecka) as vecka into v_tek from zeus_tekniska_arenden_lage t;

  return jsonb_build_object(
    'version', 420,
    'genererad_at', now(),
    'vantar', v_vantar,
    'felko', jsonb_build_object(
      'antal', (select count(*) from zeus_felko),
      'per_arbetsyta', coalesce((select jsonb_object_agg(a, n) from (select coalesce(f.arbetsyta, 'okänd') a, count(*) n
                                                                       from zeus_felko f group by 1) x), '{}'::jsonb),
      'kalla', 'count(*) ur zeus_felko'),
    'halsa', jsonb_build_object(
      'regler', coalesce((select jsonb_agg(jsonb_build_object('regel', h.regel, 'rubrik', h.rubrik, 'lage', h.lage,
                                  'antal', h.antal, 'fynd', h.fynd, 'sedan', zeus_agarlage_tid(h.sedan)) order by h.ordning)
                            from zeus_halsa h), '[]'::jsonb),
      'roda', (select count(*) from zeus_halsa h where h.lage = 'rott'),
      'kalla', 'zeus_halsa'),
    'drift', jsonb_build_object(
      'delar', case when v_drift is null then null else v_delar end,
      'genererad_at', v_drift -> 'genererad_at',
      'fel', v_drift_fel,
      'kalla', 'zeus_driftstatus() med pulsskydd (tid före 1970-01-02 = vilar eller okänd)'),
    'projekt', v_projekt,
    'kostnad', jsonb_build_object(
      'manad_start', v_ek_tot.manad_start,
      'totaltak', jsonb_build_object(
        'etikett', 'Totaltak för hela Zeus',
        'kalla', 'zeus_installningar budget.manadstak_totalt_sek',
        'tak_sek', v_tak,
        'forbrukat_sek', v_ek_tot.forbrukat_manad_sek,
        'forbrukat_status', case when v_ek_tot.forbrukat_manad_sek is null then 'okand' else 'faktisk' end,
        'kvar_sek', v_tak - v_ek_tot.forbrukat_manad_sek),
      'zeus_egen', jsonb_build_object(
        'etikett', 'Zeus egen drift',
        'kalla', 'zeus_workspaces.monthly_budget_sek (zeus)',
        'budget_sek', v_zeus_budget,
        'forbrukat_sek', v_ek_zeus.forbrukat_manad_sek,
        'forbrukat_status', case when v_ek_zeus.forbrukat_manad_sek is null then 'okand' else 'faktisk' end,
        'kvar_sek', v_zeus_budget - v_ek_zeus.forbrukat_manad_sek),
      'reserverad_sek', (select coalesce(sum(u.belopp_sek), 0) from zeus_uppdrag_reservation u where u.status = 'reserverad')
                        + (select coalesce(sum(m.reservation_sek_315), 0) from zeus_moln_korningar m where m.status in ('begard', 'startad')),
      'okand_kostnad_antal', (select count(*) from zeus_uppdrag_reservation u where u.status = 'okand_kostnad')),
    'omraden', jsonb_build_object(
      'vakter', jsonb_build_object(
        'oppna_arenden', (select count(*) from zeus_arende a where a.status in ('oppen', 'pagar')),
        'stangda_7d', (select count(*) from zeus_arende a where a.status in ('stangd', 'lost')
                                                           and coalesce(a.stangd_at, a.uppdaterad_at) > now() - interval '7 days'),
        'jobb_utan_puls', (select h.fynd from zeus_halsa h where h.regel = 'hjarta'),
        'kanda_fel', (select h.fynd from zeus_halsa h where h.regel = 'fel'),
        'roda_regler', (select count(*) from zeus_halsa h where h.lage = 'rott'),
        'vakternas_arenden', (select count(*) from zeus_arende a where a.status in ('oppen', 'pagar') and a.kalla in ('merge_vakt', 'ddl_vakt')),
        'stoppvaktens_fragor', (select count(*) from zeus_agarbeslut x where x.status = 'vantar' and x.fragat_av = 'stoppvakt'),
        'natt', (select jsonb_build_object('lage', h.lage, 'sedan', zeus_agarlage_tid(h.sedan), 'fynd', h.fynd)
                   from zeus_halsa h where h.regel = 'natt')),
      'bygge', jsonb_build_object(
        'korningar_idag', (select count(*) from zeus_moln_korningar m where m.begard_at >= v_idag),
        'pagar', (select count(*) from zeus_moln_korningar m where m.status in ('begard', 'startad')),
        'klara_idag', (select count(*) from zeus_moln_korningar m where m.status = 'klar' and m.klar_at >= v_idag),
        'ordrar', (select jsonb_build_object(
                     'planerad', count(*) filter (where o.status = 'planerad'),
                     'byggs', count(*) filter (where o.status in ('byggs', 'granskas')),
                     'godkand', count(*) filter (where o.status = 'godkand'),
                     'fel', count(*) filter (where o.status in ('underkand', 'stoppad')))
                     from zeus_byggorder o),
        'rokprov', (select jsonb_build_object('natt', r.natt, 'steg', r.steg, 'nadde_malet', r.nadde_malet, 'avslut', r.avslut)
                      from zeus_rokprov_lage r order by r.natt desc nulls last limit 1)),
      'granskning', jsonb_build_object(
        'oppna_pr', (select count(*) from zeus_arbetslage l where l.typ = 'pr' and l.pr_lage in ('oppen', 'utkast')),
        'ci_rod', (select count(*) from zeus_arbetslage l where l.typ = 'pr' and l.pr_lage in ('oppen', 'utkast') and l.ci = 'rod'),
        'mergade_24h', (select count(*) from zeus_arbetslage l where l.typ = 'pr' and l.pr_lage = 'mergad' and l.andrad_at > now() - interval '24 hours'),
        'tekniska_oppna', (select sum(t.oppna) from zeus_tekniska_arenden_lage t where t.vecka = v_tek.vecka),
        'tekniska_over_24h', (select sum(t.oppna_over_24h) from zeus_tekniska_arenden_lage t where t.vecka = v_tek.vecka),
        'tekniska_vecka', v_tek.vecka)),
    'motsagelser', v_mots);
end $$;

-- ================================================================ självtestet (läser bara schemat och rena funktioner; inga rader)
create function public.zeus_selftest_agarlage_420()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_ok boolean;
begin
  return query select '1. funktioner'::text,
    to_regprocedure('public.zeus_agarlage()') is not null and to_regprocedure('public.zeus_agarlage_vantar()') is not null
    and (select p.prosecdef and p.provolatile = 's' from pg_proc p where p.oid = 'public.zeus_agarlage()'::regprocedure)
    and (select bool_and(not p.prosecdef) from pg_proc p where p.oid in ('public.zeus_agarlage_vantar()'::regprocedure,
         'public.zeus_agarlage_tid(timestamptz)'::regprocedure, 'public.zeus_agarlage_klass(text,jsonb)'::regprocedure,
         'public.zeus_agarlage_motsagelse(text,text)'::regprocedure)),
    'källan är security definer och stable, hjälpfunktionerna är security invoker';
  return query select '2. rättigheter'::text,
    (select coalesce(p.proacl::text, '') = '{postgres=X/postgres,authenticated=X/postgres}'
            and pg_get_userbyid(p.proowner) = 'postgres' and array_to_string(p.proconfig, ',') = 'search_path=public, pg_temp'
       from pg_proc p where p.oid = 'public.zeus_agarlage()'::regprocedure)
    and (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres}')
           from pg_proc p where p.oid in ('public.zeus_agarlage_vantar()'::regprocedure, 'public.zeus_agarlage_tid(timestamptz)'::regprocedure,
                'public.zeus_agarlage_klass(text,jsonb)'::regprocedure, 'public.zeus_agarlage_motsagelse(text,text)'::regprocedure,
                'public.zeus_selftest_agarlage_420()'::regprocedure)),
    'källan för authenticated, hjälpfunktionerna och självtestet utan API-roll';
  begin
    perform zeus_agarlage();
    v_ok := public.is_admin();
  exception when others then
    v_ok := sqlerrm like 'zeus_spärr: bara ägaren%' and not public.is_admin();
  end;
  return query select '3. ägarvakt'::text, v_ok, 'bara ägaren läser källan';
  return query select '4. klassning'::text,
    zeus_agarlage_klass('agarbeslut', '{"bunt":"cockpit272:12:abc"}') ->> 'klass' = 'hanteras'
    and zeus_agarlage_klass('agarbeslut', '{"beslutsklass":"teknisk"}') ->> 'klass' = 'hanteras'
    and zeus_agarlage_klass('agarbeslut', null) ->> 'klass' = 'beslut'
    and zeus_agarlage_klass('arbete', '{"typ":"steg","vantar_pa":" Ditt ja att starta "}') ->> 'klass' = 'hanteras'
    and zeus_agarlage_klass('arende', '{"ansvarig":"agaren","nasta_atgard":"Behöver ägaren (261, budget): mer pengar"}') ->> 'klass' = 'beslut'
    and zeus_agarlage_klass('arende', '{"ansvarig":"agaren","nasta_atgard":"Behöver ägaren (335, teknisk): x"}') ->> 'klass' = 'hanteras'
    and zeus_agarlage_klass('arende', '{"ansvarig":"agaren","kalla":"merge_vakt"}') ->> 'klass' = 'hanteras'
    and zeus_agarlage_klass('arende', '{"ansvarig":" "}') ->> 'klass' = 'beslut'
    and zeus_agarlage_klass('okand', null) ->> 'klass' = 'beslut',
    'vantarKlass regler: merge och teknik hanteras, pengar och okänt är beslut';
  return query select '5. puls och motsägelse'::text,
    zeus_agarlage_tid('1970-01-01 00:00:00+00') is null and zeus_agarlage_tid(null) is null
    and zeus_agarlage_tid('2026-12-06 12:00:00+00') = timestamptz '2026-12-06 12:00:00+00'
    and zeus_agarlage_motsagelse('mal', 'Validering') is not null and zeus_agarlage_motsagelse('mal', 'Lansering') is null
    and zeus_agarlage_motsagelse('bygg', 'Validering') is null,
    'en puls 1970 är okänd, aldrig ett datum; station mal med tidig fas är en motsägelse';
end $$;

do $ratt420$
begin
  revoke all on function public.zeus_agarlage() from public, anon, authenticated, service_role;
  revoke all on function public.zeus_agarlage_vantar() from public, anon, authenticated, service_role;
  revoke all on function public.zeus_agarlage_tid(timestamptz) from public, anon, authenticated, service_role;
  revoke all on function public.zeus_agarlage_klass(text, jsonb) from public, anon, authenticated, service_role;
  revoke all on function public.zeus_agarlage_motsagelse(text, text) from public, anon, authenticated, service_role;
  revoke all on function public.zeus_selftest_agarlage_420() from public, anon, authenticated, service_role;
  grant execute on function public.zeus_agarlage() to authenticated;
end $ratt420$;
