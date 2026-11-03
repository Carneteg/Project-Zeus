-- 216: mjuk kostnadsvarning (A+B). Byggaren får en gång per försök en mjuk varning när 80 % av försökets
-- kostnads-, tids- eller stegtak är använt (cloud/projektbygge.py), så att den hinner spara det som fungerar,
-- uppdatera byggjournalen och anropa klar eller blockerad i stället för att stoppas hårt med allt arbete förlorat
-- (Polymorphic Del 5). Molnet skickar varningen i p_utfall.mjuk_varning {typ, varv, varde, tak}.
--
-- 1. zeus_forsok får mjuk_varning (jsonb, tom för befintliga rader).
-- 2. zeus_forsok_logga (209:s funktion, kopierad i sin helhet, samma signatur och rättigheter): tillägget är att
--    p_utfall.mjuk_varning kontrolleras (null eller ett objekt med typ kostnad, tid eller steg, varv ett positivt
--    heltal, varde och tak tal) och sparas. Befintliga anrop utan fältet fungerar som förut; databasen före 216
--    bortser från fältet, så ordningen merge och drift spelar ingen roll.
-- 3. zeus_projekt_tidslinje (210:s funktion, kopierad i sin helhet, samma signatur och rättigheter): försökets
--    resultat får mjuk_varning och mjuk_varning_text. Övriga steg och fält är oförändrade.
-- 4. zeus_selftest_mjuk_varning().
--
-- Inga befintliga data ändras. Kör efter 210; oberoende av 211–215.
-- Kör: select * from zeus_selftest_mjuk_varning();

-- ================================================================ 1. kolumnen

alter table zeus_forsok add column if not exists mjuk_varning jsonb
  check (mjuk_varning is null or (jsonb_typeof(mjuk_varning) = 'object' and mjuk_varning ->> 'typ' in ('kostnad', 'tid', 'steg')));

-- ================================================================ 2. försöksloggen

-- 209:s funktion, kopierad i sin helhet; tillägget är mjuk_varning (216). Allt annat är oförändrat.
create or replace function zeus_forsok_logga(p_task uuid, p_utfall jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  fb zeus_byggorder_forbedomning;
  v_id bigint;
  v_res text := p_utfall ->> 'resultat';
  v_fel text := left(p_utfall ->> 'fel', 2000);
  v_prov text := p_utfall ->> 'leverantor';
  v_mod text := p_utfall ->> 'modell';
  v_krit jsonb := p_utfall -> 'kriterier';
  v_tak jsonb;
  v_kost numeric;
  v_typ text;
  v_sig text;
  v_pr int;
  v_head text := p_utfall ->> 'head_sha';
  v_test jsonb := p_utfall -> 'tester';
  v_mjuk jsonb := p_utfall -> 'mjuk_varning';
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget loggar försök';
  end if;
  if v_res not in ('godkand', 'underkand', 'fel', 'stoppad') then
    raise exception 'zeus_spärr: okänt resultat';
  end if;
  if v_krit is not null and (jsonb_typeof(v_krit) <> 'array' or exists (
       select 1 from jsonb_array_elements(v_krit) k
        where jsonb_typeof(k -> 'uppfyllt') is distinct from 'boolean' or (k ->> 'nr') is null)) then
    raise exception 'zeus_spärr: kriteriernas utslag har fel format';
  end if;
  if v_res = 'godkand' and exists (select 1 from jsonb_array_elements(coalesce(v_krit, '[]'::jsonb)) k
                                    where not (k ->> 'uppfyllt')::boolean) then
    raise exception 'zeus_spärr: ett godkännande kräver att varje kriterium är uppfyllt';
  end if;
  -- 209: PR, head och projektets prov.
  if (p_utfall ->> 'pr_nummer') is not null then
    if (p_utfall ->> 'pr_nummer') !~ '^[1-9][0-9]{0,8}$' then
      raise exception 'zeus_spärr: pr_nummer har fel format';
    end if;
    v_pr := (p_utfall ->> 'pr_nummer')::int;
  end if;
  if v_head is not null and v_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: head_sha har fel format';
  end if;
  if jsonb_typeof(v_test) = 'null' then
    v_test := null;
  end if;
  if v_test is not null then
    if jsonb_typeof(v_test) <> 'object'
       or coalesce(v_test ->> 'grona', '0') !~ '^[0-9]{1,6}$' or coalesce(v_test ->> 'roda', '0') !~ '^[0-9]{1,6}$'
       or (v_test ->> 'ci_url' is not null and (v_test ->> 'ci_url' !~ '^https://github\.com/[A-Za-z0-9._/-]+$'
                                                or length(v_test ->> 'ci_url') > 500))
       or coalesce(v_test ->> 'lage', 'gron') not in ('gron', 'rod', 'vantar', 'ingen') then
      raise exception 'zeus_spärr: testerna har fel format';
    end if;
    v_test := jsonb_build_object('grona', (v_test ->> 'grona')::int, 'roda', (v_test ->> 'roda')::int,
                                 'ci_url', v_test ->> 'ci_url', 'lage', v_test ->> 'lage');
  end if;
  -- 216: den mjuka varningen vid 80 % av taket (null eller ett objekt med typ kostnad, tid eller steg).
  if jsonb_typeof(v_mjuk) = 'null' then
    v_mjuk := null;
  end if;
  if v_mjuk is not null then
    if jsonb_typeof(v_mjuk) <> 'object' or coalesce(v_mjuk ->> 'typ', '') not in ('kostnad', 'tid', 'steg')
       or coalesce(v_mjuk ->> 'varv', '1') !~ '^[1-9][0-9]{0,3}$'
       or jsonb_typeof(coalesce(v_mjuk -> 'varde', '0'::jsonb)) <> 'number'
       or jsonb_typeof(coalesce(v_mjuk -> 'tak', '0'::jsonb)) <> 'number' then
      raise exception 'zeus_spärr: mjuk_varning har fel format';
    end if;
    v_mjuk := jsonb_build_object('typ', v_mjuk ->> 'typ', 'varv', (v_mjuk ->> 'varv')::int,
                                 'varde', (v_mjuk ->> 'varde')::numeric, 'tak', (v_mjuk ->> 'tak')::numeric);
  end if;
  select * into t from agent_tasks where id = p_task;
  if t.id is null then
    raise exception 'zeus_spärr: uppdraget finns inte';
  end if;
  select * into o from zeus_byggorder where task_id = p_task;
  select * into fb from zeus_byggorder_forbedomning where task_id = p_task order by id desc limit 1;
  v_tak := coalesce(case when fb.bygg then fb.val -> 'tak' end, p_utfall -> 'tak');
  v_kost := coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar'
                        and l.created_at >= coalesce(zeus_forsok_start(p_task), t.created_at)), 0);
  v_typ := case when o.id is not null then 'bygg' else coalesce(t.projekt_typ, 'uppdrag') end;
  v_sig := case when v_res = 'godkand' then null else zeus_felsignatur(coalesce(v_fel, v_res)) end;
  insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                           felsignatur, sammanfattning, prognos_sek, prognos_min, roll, verktyg, version, granskare,
                           kriterier, steg, tak_sek, tak_min, tak_steg, tester, pr_nummer, head_sha, mjuk_varning)
  values (coalesce(o.project_id, t.projekt_id), o.id, p_task, v_typ,
          (select niva from zeus_modell_formaga where provider = v_prov and model = v_mod),
          v_prov, v_mod, round(v_kost, 4), least(greatest((p_utfall ->> 'minuter')::numeric, 0), 1440), v_res,
          v_sig, left(p_utfall ->> 'sammanfattning', 500),
          (fb.val ->> 'prognos_sek')::numeric, fb.minuter, 'bygg',
          case when jsonb_typeof(p_utfall -> 'verktyg') = 'object' then p_utfall -> 'verktyg' else '{}'::jsonb end,
          left(p_utfall ->> 'version', 200), left(p_utfall ->> 'granskare', 200), v_krit,
          least(greatest((p_utfall ->> 'steg')::int, 0), 1000),
          (v_tak ->> 'sek')::numeric, (v_tak ->> 'min')::numeric, (v_tak ->> 'steg')::int, v_test, v_pr, v_head, v_mjuk)
  returning id into v_id;
  -- 209: ordern får försökets PR och head; triggern sätter verifierad_sha om delen redan är godkänd.
  -- uppdaterad_at ändras inte (stoppvakten och händelseloggen läser den).
  if o.id is not null and (v_pr is not null or v_head is not null) then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set pr_nummer = coalesce(v_pr, pr_nummer), head_sha = coalesce(v_head, head_sha)
     where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  if v_sig in ('kostnadstak', 'tidstak', 'stegtak') and o.id is not null then
    perform zeus_byggorder_paus(o, p_task, 'korningstak', 'stoppad vid ' || v_sig,
      'Försöket stoppades vid ' || case v_sig when 'kostnadstak' then 'kostnadstaket (' || coalesce(v_tak ->> 'sek', '?') || ' kr)'
                                              when 'tidstak' then 'tidstaket (' || coalesce(v_tak ->> 'min', '?') || ' min)'
                                              else 'stegtaket (' || coalesce(v_tak ->> 'steg', '?') || ' modellsteg)' end
        || ' med ' || coalesce(v_prov || '/' || v_mod, 'okänd modell') || '. Kostnad ' || round(v_kost, 2) || ' kr.',
      case v_sig when 'tidstak' then 'Dela delen så att långa körningar får ett eget steg.'
                 else 'Kör igen: förbedömningen ser försöket och väljer nästa steg i trappan.' end,
      jsonb_build_array('Kör igen', 'Dela delen', 'Avbryt delen'), (v_tak ->> 'sek')::numeric);
  end if;
  perform zeus_autonomi_utvardera(coalesce(o.project_id, t.projekt_id), v_typ);
  return v_id;
end $$;

revoke all on function zeus_forsok_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_forsok_logga(uuid, jsonb) to service_role;

-- ================================================================ 3. tidslinjen

-- 210:s funktion, kopierad i sin helhet; tillägget är försökets mjuka varning i resultatet (216).
create or replace function zeus_projekt_tidslinje(p_projekt uuid)
returns table (steg_nr int, tid timestamptz, typ text, kalla_id text, rubrik text,
               observation jsonb, bedomning jsonb, alternativ jsonb, beslut jsonb, atgard jsonb,
               resultat jsonb, nasta_steg jsonb, mandat jsonb)
language plpgsql stable security definer set search_path = public as $$
declare
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_mandat jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser projektets tidslinje';
  end if;
  if not exists (select 1 from board_projects b where b.id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  -- Mandatet som gäller nu; varje steg lägger till sitt eget tak och sin regel.
  select jsonb_build_object(
           'budget_bygge_sek', zeus_projekt_bygg_budget(p_projekt),
           'budget_kvar_sek', round(zeus_byggplan_kvar(p_projekt), 2),
           'autonomi', zeus_autonomi_niva(p_projekt, 'bygg'),
           'autonomi_last', coalesce((select a.last from zeus_autonomi a where a.project_id = p_projekt and a.uppgiftstyp = 'bygg'), false),
           'handlingar', to_jsonb(coalesce(m.mandat, array[]::text[])),
           'avser', 'nu')
    into v_mandat
    from (select 1) x left join zeus_projektmandat m on m.project_id = p_projekt;

  return query
  with steg as (
    -- Planversioner: Zeus föreslår, ägaren godkänner; inget byggs före ja.
    select pl.created_at as tid, 1 as ordning, 'planversion'::text as typ, pl.id::text as kalla_id,
           left('Byggplan version ' || pl.version || ' (' || jsonb_array_length(pl.delar) || ' delar)', 300) as rubrik,
           jsonb_build_object('version', pl.version, 'delar', jsonb_array_length(pl.delar),
             'delplan', (select coalesce(jsonb_agg(jsonb_build_object('nr', d ->> 'nr', 'titel', left(d ->> 'titel', 200),
                                                                     'uppskattad_sek', d -> 'uppskattad_sek')), '[]'::jsonb)
                           from (select d from jsonb_array_elements(pl.delar) d limit 20) x)) as observation,
           jsonb_build_object('motivering', left(pl.motivering, 500), 'total_sek', pl.total_sek) as bedomning,
           jsonb_build_object('tidigare_version', (select max(x.version) from zeus_byggplaner x
                                                     where x.project_id = pl.project_id and x.version < pl.version),
                              'vid_nej', 'Planen avslås och Zeus föreslår en ny version.') as alternativ,
           jsonb_build_object('status', pl.status, 'beslutad_at', pl.beslutad_at,
                              'av', case when pl.status in ('godkand', 'avslagen') then 'agaren' when pl.status = 'ersatt' then 'zeus' end) as beslut,
           jsonb_build_object('roll', 'planera', 'version', pl.version, 'sha256', pl.sha256,
                              'foreslagen_av_uppdrag', pl.foreslagen_av_task) as atgard,
           (select jsonb_build_object('utfall', pl.status, 'klara_delar', count(distinct o.del_nr) filter (where o.status = 'godkand'),
                                      'kostnad_sek', round(coalesce(sum(o.kostnad_sek), 0), 2),
                                      'avvikelse', zeus_tidslinje_avvikelse(coalesce(sum(o.kostnad_sek), 0), pl.total_sek),
                                      'tester', null, 'minuter', null)
              from zeus_byggorder o where o.plan_id = pl.id) as resultat,
           jsonb_build_object('regel', case pl.status
             when 'forslag' then 'Väntar på ägarens ja; inget byggs före det.'
             when 'godkand' then coalesce((select 'Del ' || o.del_nr || ': ' || o.titel from zeus_byggorder o
                                            where o.plan_id = pl.id and o.status in ('planerad', 'byggs', 'granskas')
                                            order by o.del_nr limit 1), 'Alla delar i planen har en order.')
             when 'ersatt' then 'Ersatt av en senare version.'
             else 'Avslagen; Zeus föreslår en ny version.' end) as nasta_steg,
           v_mandat || jsonb_build_object('regel', 'Inget byggs före ägarens ja på planen (Planera, 203).') as mandat
      from zeus_byggplaner pl where pl.project_id = p_projekt

    union all
    -- Byggordrar: en del (eller en rättning) som Zeus ger byggaren.
    select o.created_at, 2, 'byggorder', o.id::text,
           left('Del ' || o.del_nr || case when o.forsok > 0 then ', rättning ' || o.forsok else '' end || ': ' || o.titel, 300),
           jsonb_build_object('del_nr', o.del_nr, 'titel', left(o.titel, 200), 'mal', left(o.mal, 500),
                              'klart_nar', to_jsonb(o.klart_nar), 'sokvagar', cardinality(o.sokvagar),
                              'rattning', o.forsok, 'foregaende', o.foregaende),
           jsonb_build_object('valmotivering', left(o.valmotivering, 500), 'klass', o.klass,
                              'forbedomningar', (select count(*) from zeus_byggorder_forbedomning f where f.order_id = o.id)),
           jsonb_build_object('vid_godkant', 'Nästa del i planen.',
                              'vid_underkant', 'Rättningsorder, högst ' || v_max || ' rättningar; sedan frågar Zeus ägaren.'),
           jsonb_build_object('status', o.status, 'bygg', o.bygg_leverantor || '/' || o.bygg_modell,
                              'granskare', o.granskare_leverantor || '/' || o.granskare_modell, 'vald_at', o.vald_at,
                              'godkand_min', o.godkand_min, 'av', 'zeus'),
           jsonb_build_object('roll', 'bygg', 'modell', o.bygg_modell, 'leverantor', o.bygg_leverantor,
                              'granskare', o.granskare_leverantor || '/' || o.granskare_modell,
                              'pr_nummer', o.pr_nummer, 'head_sha', o.head_sha, 'verifierad_sha', o.verifierad_sha,
                              'korningar', (select count(*) from zeus_moln_korningar k where k.byggorder_id = o.id)),
           jsonb_build_object('utfall', o.status, 'kostnad_sek', o.kostnad_sek, 'utlatande', left(o.utfall, 500),
                              'forsok', (select count(*) from zeus_forsok f where f.order_id = o.id),
                              'minuter', (select round(sum(f.minuter), 2) from zeus_forsok f where f.order_id = o.id),
                              'tester', (select f.tester from zeus_forsok f where f.order_id = o.id and f.tester is not null
                                          order by f.id desc limit 1),
                              'prognos_sek', dp.uppskattad_sek,
                              'avvikelse', zeus_tidslinje_avvikelse(o.kostnad_sek, dp.uppskattad_sek),
                              'handelser', (select coalesce(jsonb_agg(jsonb_build_object('tid', h.tid, 'typ', h.typ,
                                                     'rubrik', left(h.rubrik, 200), 'detalj', left(h.detalj, 200),
                                                     'kostnad_sek', h.kostnad_sek) order by h.tid), '[]'::jsonb)
                                              from (select * from zeus_handelselogg h
                                                     where h.project_id = o.project_id
                                                       and (h.kalla_id = o.id or h.kalla_id in (select k.id from zeus_moln_korningar k
                                                                                               where k.byggorder_id = o.id))
                                                     order by h.tid desc limit 5) h)),
           jsonb_build_object('regel', case o.status
             when 'planerad' then 'Står på tur: förbedömningen väljer byggare när delen startar.'
             when 'byggs' then 'Byggs; därefter CI och granskning från en annan leverantör.'
             when 'granskas' then 'Granskas mot klart-när och kriterierna.'
             when 'godkand' then 'Godkänd och mergad; nästa del i planen.'
             when 'underkand' then case when o.forsok < v_max then 'Underkänd; en rättningsorder byggs.'
                                        else 'Underkänd efter sista rättningen; ägaren beslutar.' end
             else 'Stoppad; ägaren beslutar.' end),
           v_mandat || jsonb_build_object('order_budget_sek', o.budget_sek,
                                          'order_kvar_sek', round(zeus_byggorder_kvar_sek(o.id), 2),
                                          'regel', 'Högst ' || v_max || ' rättningar; granskaren är en annan leverantör; godkänt kräver CI grön och alla kriterier.')
      from zeus_byggorder o
      -- Prognosen för delen är planens uppskattning (budgeten är ett tak, inte en prognos).
      left join lateral (select (d ->> 'uppskattad_sek')::numeric as uppskattad_sek
                           from zeus_byggplaner pl cross join jsonb_array_elements(pl.delar) d
                          where pl.id = o.plan_id and (d ->> 'nr') = o.del_nr::text limit 1) dp on true
     where o.project_id = p_projekt

    union all
    -- Försök: varje körning av en byggare, med förbedömningen som gällde när försöket startade.
    select f.skapad_at, 3, 'forsok', f.id::text,
           left('Försök ' || f.id || coalesce(' på del ' || o.del_nr, '') || ': ' || f.resultat
                || coalesce(' (' || f.felsignatur || ')', ''), 300),
           jsonb_build_object('del_nr', o.del_nr, 'titel', left(o.titel, 200), 'rattning', o.forsok,
                              'tidigare_forsok', (select count(*) from zeus_forsok x where x.order_id = f.order_id and x.id < f.id),
                              'senaste_felsignatur', (select x.felsignatur from zeus_forsok x
                                                       where x.order_id = f.order_id and x.id < f.id order by x.id desc limit 1),
                              'risk', to_jsonb(fb.risk)),
           case when fb.id is null then jsonb_build_object('forbedomd', false) else jsonb_build_object(
             'forbedomd', true, 'typ', fb.typ, 'svarighet', fb.svarighet, 'min_niva', fb.min_niva, 'trappsteg', fb.steg,
             'risk_tid', fb.risk_tid, 'minuter', fb.minuter, 'tokens_in', fb.tokens_in, 'tokens_out', fb.tokens_out,
             'dela', fb.dela, 'motivering', left(fb.motivering, 500), 'forbedomd_at', fb.skapad_at) end,
           jsonb_build_object('kostnad_per_niva', coalesce(fb.kostnad_per_niva, '{}'::jsonb),
                              'delningsforslag', jsonb_array_length(coalesce(fb.delningsforslag, '[]'::jsonb))),
           case when fb.id is null then jsonb_build_object('av', 'zeus', 'bygg', null)
                else jsonb_build_object('av', 'zeus', 'bygg', fb.bygg, 'orsak', left(fb.val ->> 'orsak', 500),
                                        'klass', fb.val ->> 'klass', 'val', (fb.val ->> 'leverantor') || '/' || (fb.val ->> 'modell'),
                                        'niva', fb.val -> 'niva', 'prognos_sek', fb.val -> 'prognos_sek',
                                        'per_godkand_sek', fb.val -> 'per_godkand_sek', 'prognos_min', fb.val -> 'prognos_min') end,
           jsonb_build_object('roll', f.roll, 'modell', f.model, 'leverantor', f.provider, 'niva', f.niva,
                              'version', f.version, 'granskare', f.granskare, 'pr_nummer', f.pr_nummer, 'head_sha', f.head_sha,
                              'verifierad_sha', case when f.head_sha is not null and f.head_sha = o.verifierad_sha then o.verifierad_sha end,
                              'steg', f.steg, 'verktyg', f.verktyg),
           jsonb_build_object('utfall', f.resultat, 'felsignatur', f.felsignatur, 'sammanfattning', left(f.sammanfattning, 300),
                              'tester', f.tester, 'kostnad_sek', round(f.kostnad_sek, 2), 'minuter', f.minuter,
                              'prognos_sek', f.prognos_sek, 'prognos_min', f.prognos_min,
                              'avvikelse', jsonb_build_object('kostnad', zeus_tidslinje_avvikelse(f.kostnad_sek, f.prognos_sek),
                                                              'minuter', zeus_tidslinje_avvikelse(f.minuter, f.prognos_min)),
                              'kriterier', case when f.kriterier is null then null else jsonb_build_object(
                                'uppfyllda', (select count(*) from jsonb_array_elements(f.kriterier) k where (k ->> 'uppfyllt')::boolean),
                                'totalt', jsonb_array_length(f.kriterier)) end,
                              'betyg', f.betyg,
                              -- 216: den mjuka varningen vid 80 % av taket, om byggaren fick en.
                              'mjuk_varning', f.mjuk_varning,
                              'mjuk_varning_text', case when f.mjuk_varning is not null then
                                'Mjuk varning vid 80 % av ' || case f.mjuk_varning ->> 'typ' when 'kostnad' then 'kostnadstaket'
                                                                 when 'tid' then 'tidstaket' else 'stegtaket' end
                                || ' i steg ' || (f.mjuk_varning ->> 'varv') || ' (' || (f.mjuk_varning ->> 'varde') || ' av '
                                || (f.mjuk_varning ->> 'tak') || case f.mjuk_varning ->> 'typ' when 'kostnad' then ' kr'
                                                                   when 'tid' then ' min' else ' steg' end || ').' end),
           jsonb_build_object('regel', case
             when f.resultat = 'godkand' then 'Godkänt: nästa del i planen.'
             when f.felsignatur in ('kostnadstak', 'tidstak', 'stegtak') then 'Stoppad vid ' || f.felsignatur || ': ägaren beslutar (Kör igen, Dela, Avbryt).'
             when f.resultat = 'stoppad' then 'Förbedömningen stoppade bygget: ägaren beslutar.'
             when f.resultat = 'underkand' then 'Underkänt: rättningsorder; två underkända på samma nivå ger nästa nivå i trappan.'
             else 'Fel: förbedömningen väljer nästa steg i trappan; samma fel två gånger på olika nivåer stoppar.' end),
           v_mandat || jsonb_build_object('order_budget_sek', o.budget_sek,
                                          'order_kvar_vid_beslut_sek', fb.val -> 'kvar_sek',
                                          'tak', jsonb_build_object('sek', f.tak_sek, 'min', f.tak_min, 'steg', f.tak_steg),
                                          'regel', 'Kostnad högst 1,5 × prognosen och högst det som är kvar; tid enligt godkänd tid + 20 %; högst stegtaket.')
      from zeus_forsok f
      left join zeus_byggorder o on o.id = f.order_id
      left join lateral (select x.* from zeus_byggorder_forbedomning x
                          where x.order_id = f.order_id and x.skapad_at <= f.skapad_at
                            and (x.task_id = f.task_id or x.task_id is null)
                          order by x.skapad_at desc, x.id desc limit 1) fb on true
     where f.project_id = p_projekt

    union all
    -- Ägarbeslut: det Zeus frågade om och vad ägaren svarade.
    select a.skapad_at, 4, 'agarbeslut', a.id::text, left(a.rubrik, 300),
           jsonb_build_object('rubrik', left(a.rubrik, 200), 'forklaring', left(a.forklaring, 1000), 'fragat_av', a.fragat_av,
                              'typ', a.typ, 'prioritet', a.prioritet),
           jsonb_build_object('rekommendation', a.rekommendation, 'risk', a.risk, 'kostnad_sek', a.kostnad_sek),
           jsonb_build_object('alternativ', a.alternativ, 'vid_ja', a.vid_ja, 'vid_nej', a.vid_nej),
           jsonb_build_object('status', a.status, 'av', 'agaren', 'besvarad_at', a.besvarad_at, 'kommentar', a.kommentar,
                              'forfaller_at', a.forfaller_at),
           jsonb_build_object('roll', 'agaren', 'verkstalld_at', a.verkstalld_at, 'pr_nummer', a.pr_nummer,
                              'migration', a.migration, 'byggplan_id', a.byggplan_id),
           jsonb_build_object('utfall', a.status, 'resultat', left(a.resultat, 500), 'kostnad_sek', a.kostnad_sek,
                              'tester', null, 'minuter', null, 'avvikelse', null),
           jsonb_build_object('regel', case a.status
             when 'vantar' then 'Väntar på ägarens svar.'
             when 'ja' then left(a.vid_ja, 500)
             when 'verkstalld' then left(a.vid_ja, 500)
             when 'nej' then left(a.vid_nej, 500)
             when 'misslyckad' then 'Verkställandet misslyckades; Zeus frågar igen eller Claude utreder.'
             else 'Frågan blev inaktuell.' end),
           v_mandat || jsonb_build_object('regel', 'Bara ägaren svarar; Zeus verkställer svaret.')
      from zeus_agarbeslut a where a.project_id = p_projekt

    union all
    -- 210: ägarens kontroller (riktning, överstyrning, paus och återställning) med från, till och orsak.
    select s.skapad_at, 5, 'overstyrning', s.id::text,
           left('Ägaren: ' || case s.kontroll
             when 'riktning' then 'korrigerade riktningen'
             when 'overstyr' then 'överstyrde ' || case s.kalla when 'forbedomning' then 'förbedömningen' else 'byggordern' end
             when 'paus' then case when s.till ->> 'lage' = 'aktiv' then 'återupptog projektet' else 'pausade vid säkert checkpoint' end
             else 'återställde ' || coalesce(s.till ->> 'typ', s.kalla) end
             || ' – ' || left(s.orsak, 200), 300),
           jsonb_build_object('kontroll', s.kontroll, 'kalla', s.kalla, 'kalla_id', s.kalla_id, 'order_id', s.order_id,
                              'fran', s.fran),
           jsonb_build_object('orsak', left(s.orsak, 1000)),
           jsonb_build_object('ersatt_av', s.ersatt_av,
                              'vid_fel', 'Ägaren gör en ny kontroll; den här raden ändras aldrig.'),
           jsonb_build_object('av', 'agaren', 'skapad_av', s.skapad_av, 'kontroll', s.kontroll,
                              'fran', s.fran, 'till', s.till, 'orsak', left(s.orsak, 1000)),
           jsonb_build_object('roll', 'agaren', 'kontroll', s.kontroll, 'kalla', s.kalla, 'kalla_id', s.kalla_id,
                              'order_id', s.order_id),
           jsonb_build_object('utfall', coalesce(s.resultat ->> 'status', 'vantar'), 'kvitto', s.resultat,
                              'kostnad_sek', null, 'tester', null, 'minuter', null, 'avvikelse', null),
           jsonb_build_object('regel', case s.kontroll
             when 'riktning' then 'Zeus föreslår en ny planversion enligt riktningen; inget byggs på den före ägarens ja.'
             when 'overstyr' then case when s.ersatt_av is null then 'Nästa försök på delen följer ägarens val.'
                                       else 'Ersatt av överstyrning ' || s.ersatt_av || '.' end
             when 'paus' then case when s.till ->> 'lage' = 'aktiv' then 'Projektet arbetar igen; nästa del startar som vanligt.'
                                   else 'Det som pågår får bli klart; inga nya byggordrar eller molnkörningar startar.' end
             else case s.till ->> 'typ'
               when 'kod' then 'Molnet öppnar en återställnings-PR i projektrepot; aldrig force-push, aldrig direkt mot main.'
               when 'plan' then 'Den återställda planen är ett nytt förslag; ägarens ja krävs som för andra planer.'
               else 'Autonominivån är återställd via självändringens ångra.' end end),
           v_mandat || jsonb_build_object('regel', 'Bara ägaren styr; en överstyrning skriver aldrig över historiken (210).')
      from zeus_overstyrningar s where s.project_id = p_projekt
  ),
  senaste as (
    select * from steg s order by s.tid desc, s.ordning desc, s.kalla_id desc limit 1000
  ),
  ordnad as (
    select s.*, lead(s.typ) over w as n_typ, lead(s.rubrik) over w as n_rubrik, lead(s.tid) over w as n_tid,
           row_number() over w as nr
      from senaste s
    window w as (order by s.tid, s.ordning, s.kalla_id)
  )
  select z.nr::int, z.tid, z.typ, z.kalla_id, z.rubrik, z.observation, z.bedomning, z.alternativ, z.beslut, z.atgard,
         z.resultat,
         z.nasta_steg || jsonb_build_object('faktiskt', case when z.n_typ is null then null
                                                             else jsonb_build_object('typ', z.n_typ, 'rubrik', z.n_rubrik, 'tid', z.n_tid) end),
         z.mandat
    from ordnad z
   order by z.nr;
end $$;

revoke all on function zeus_projekt_tidslinje(uuid) from public, anon, service_role;
grant execute on function zeus_projekt_tidslinje(uuid) to authenticated;

-- ================================================================ 4. självtestet

create or replace function zeus_selftest_mjuk_varning()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid; p uuid; o uuid; tk uuid;
  f1 bigint; f2 bigint;
  rad record;
  msg text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  -- Resultatets nycklar för ett försök före 216 (210:s tidslinje).
  nycklar_210 text[] := array['avvikelse', 'betyg', 'felsignatur', 'kostnad_sek', 'kriterier', 'minuter', 'prognos_min',
                              'prognos_sek', 'sammanfattning', 'tester', 'utfall'];
begin
  begin
    -- Samma projekt, plan och byggorder som 209:s självtest.
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget where true;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Mjuk varning självtest 216', jsonb_build_object(
      'problem', 'Bygget stoppas hårt vid taket och arbetet går förlorat.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/216')),
      'konkurrenter', 'Inga', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 216: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. Varningen sparas på försöket (okända nycklar tas bort).
    msg := null;
    f1 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'fel', 'Bygget stoppades: CI är röd', 'minuter', 12, 'steg', 33,
             'tak', jsonb_build_object('sek', 5, 'min', 15, 'steg', 40),
             'mjuk_varning', jsonb_build_object('typ', 'kostnad', 'varv', 31, 'varde', 4.1, 'tak', 5, 'okand', 'tas bort')));
    if (select mjuk_varning from zeus_forsok where id = f1)
         is distinct from jsonb_build_object('typ', 'kostnad', 'varv', 31, 'varde', 4.1, 'tak', 5) then
      msg := 'varningen sparades fel: ' || coalesce((select mjuk_varning from zeus_forsok where id = f1)::text, 'null');
    end if;
    test := 'mjuk_varning i p_utfall sparas på försöket';
    ok := msg is null; detalj := msg; return next;

    -- 2. En okänd typ eller ett annat format nekas; ett försök utan varning eller med null ger ingen.
    msg := null;
    begin
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'mjuk_varning', jsonb_build_object('typ', 'pengar', 'varv', 3, 'varde', 1, 'tak', 2)));
      msg := 'typen pengar godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: mjuk_varning%' then msg := 'fel spärr för typen: ' || sqlerrm; end if;
    end;
    if msg is null then
      begin
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'mjuk_varning', 'kostnad'));
        msg := 'en text godtogs som varning';
      exception when others then
        if sqlerrm not like 'zeus_spärr: mjuk_varning%' then msg := 'fel spärr för texten: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'mjuk_varning', jsonb_build_object('typ', 'tid', 'varv', 0, 'varde', 1, 'tak', 2)));
        msg := 'varv 0 godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr: mjuk_varning%' then msg := 'fel spärr för varvet: ' || sqlerrm; end if;
      end;
    end if;
    f2 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'fel', 'Bygget stoppades: CI är röd', 'minuter', 3, 'steg', 4,
             'mjuk_varning', null));
    if msg is null and (select mjuk_varning from zeus_forsok where id = f2) is not null then
      msg := 'ett försök med mjuk_varning null fick en varning';
    end if;
    test := 'en okänd typ, en text och varv 0 nekas; null ger ingen varning';
    ok := msg is null; detalj := msg; return next;

    -- 3. Tidslinjen visar varningen i försökets resultat.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    select * into rad from zeus_projekt_tidslinje(p) z where z.typ = 'forsok' and z.kalla_id = f1::text;
    if rad.typ is null then
      msg := 'försöket saknas i tidslinjen';
    elsif rad.resultat #>> '{mjuk_varning,typ}' is distinct from 'kostnad' or (rad.resultat #>> '{mjuk_varning,varv}')::int <> 31
          or rad.resultat ->> 'mjuk_varning_text' is distinct from 'Mjuk varning vid 80 % av kostnadstaket i steg 31 (4.1 av 5 kr).' then
      msg := 'tidslinjen visar inte varningen: ' || rad.resultat::text;
    end if;
    test := 'tidslinjen visar varningen och texten i försökets resultat';
    ok := msg is null; detalj := coalesce(msg, rad.resultat ->> 'mjuk_varning_text'); return next;

    -- 4. Ett försök utan varning är som före 216; bara de två nya nycklarna, tomma.
    msg := null;
    select * into rad from zeus_projekt_tidslinje(p) z where z.typ = 'forsok' and z.kalla_id = f2::text;
    if rad.typ is null then
      msg := 'försöket utan varning saknas i tidslinjen';
    elsif rad.resultat -> 'mjuk_varning' <> 'null'::jsonb or rad.resultat -> 'mjuk_varning_text' <> 'null'::jsonb then
      msg := 'försöket utan varning visar en varning: ' || rad.resultat::text;
    elsif (select array_agg(k order by k) from jsonb_object_keys(rad.resultat - 'mjuk_varning' - 'mjuk_varning_text') k)
          <> nycklar_210 or rad.resultat ->> 'utfall' <> 'fel' or (rad.resultat ->> 'minuter')::numeric <> 3 then
      msg := 'försöket utan varning har ändrats: ' || rad.resultat::text;
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'ett försök utan varning är oförändrat i tidslinjen';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_mjuk_varning() from public, anon, authenticated;
grant execute on function zeus_selftest_mjuk_varning() to service_role;
