-- 209: projekttidslinjen (styrningsgrinden B). Ägaren ska i efterhand kunna se underlag, beslut, modell,
-- kostnad, effekt och nästa steg för varje autonomt steg i ett projekt (docs/zeus/UPPDRAG.md: efterhandsgranskad
-- autonomi, nivå B, kräver att varje steg går att granska i efterhand).
--
-- 1. zeus_byggorder får pr_nummer, head_sha och verifierad_sha (tomma för befintliga ordrar).
--    verifierad_sha sätts bara av databasen, när delen är godkänd och dess head är känd (triggern
--    zeus_byggorder_verifierad, på samma rad som godkänd-statusen sätts av zeus_byggorder_granskad), och kan
--    sedan inte ändras. Ett försök att skriva den för hand skrivs över. När ett nytt försök startar (status
--    byggs) töms orderns PR och head, så att en head från ett tidigare försök aldrig blir verifierad.
-- 2. zeus_forsok får tester (gröna, röda, ci_url och CI-läget) och försökets egna pr_nummer och head_sha, så att
--    varje försök i tidslinjen visar sin egen PR även när ordern har flera försök.
-- 3. zeus_forsok_logga (204:s funktion, samma signatur) tar emot pr_nummer, head_sha och tester i p_utfall.
--    Befintliga anrop utan fälten fungerar som förut. Fälten kontrolleras (positivt heltal, 40 tecken hex,
--    tester som objekt med heltal och en https://github.com-adress) och sparas på försöket och ordern.
--    Molnet (cloud/projektpr.py, cloud/forbedomning.py) skickar dem från merge; databasen före 209 bortser från dem.
-- 4. zeus_projekt_tidslinje(p_projekt): bara ägaren (is_admin, som zeus_projekt_puls). En rad per steg i
--    tidsordning: planversion, byggorder, försök och ägarbeslut. Varje rad har åtta jsonb-fält:
--    observation, bedomning, alternativ, beslut, atgard (modell, roll, version och sha, PR), resultat (tester,
--    kostnad_sek, minuter, utfall, avvikelse mot prognos), nasta_steg (regeln och det som faktiskt hände sedan)
--    och mandat (budget kvar, autonominivå, regel och tak). Källor: zeus_byggorder_forbedomning, zeus_forsok,
--    zeus_agarbeslut, zeus_byggplaner, zeus_byggorder och zeus_handelselogg. Ingen rå modelltext: bara
--    strukturerade fält, motiveringar och sammanfattningar (kortade), aldrig uppdragets svar eller felmeddelanden.
-- 5. zeus_selftest_tidslinje().
--
-- Inga befintliga data ändras; tre kolumner på zeus_byggorder och tre på zeus_forsok läggs till (tomma).
-- Kör: select * from zeus_selftest_tidslinje();

-- ================================================================ 1. kolumnerna

alter table zeus_byggorder add column if not exists pr_nummer int
  check (pr_nummer is null or pr_nummer > 0);
alter table zeus_byggorder add column if not exists head_sha text
  check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$');
alter table zeus_byggorder add column if not exists verifierad_sha text
  check (verifierad_sha is null or verifierad_sha ~ '^[0-9a-f]{40}$');

alter table zeus_forsok add column if not exists tester jsonb
  check (tester is null or jsonb_typeof(tester) = 'object');
alter table zeus_forsok add column if not exists pr_nummer int
  check (pr_nummer is null or pr_nummer > 0);
alter table zeus_forsok add column if not exists head_sha text
  check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$');

-- verifierad_sha: bara databasen sätter den, när delen är godkänd och head är känd. Sedan är PR, head och
-- verifierad sha låsta på ordern. Ett nytt försök (status byggs) börjar utan PR och head; försöken behåller
-- sina egna i zeus_forsok.
create or replace function zeus_byggorder_verifierad()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.verifierad_sha := null;
  elsif old.verifierad_sha is not null then
    new.verifierad_sha := old.verifierad_sha;
    new.head_sha := old.head_sha;
    new.pr_nummer := old.pr_nummer;
  elsif new.status = 'byggs' and old.status is distinct from 'byggs' then
    new.head_sha := null;
    new.pr_nummer := null;
    new.verifierad_sha := null;
  elsif new.status = 'godkand' and new.head_sha is not null then
    new.verifierad_sha := new.head_sha;
  else
    new.verifierad_sha := null;
  end if;
  return new;
end $$;
revoke all on function zeus_byggorder_verifierad() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggorder_verifierad on zeus_byggorder;
create trigger zeus_byggorder_verifierad before insert or update on zeus_byggorder
  for each row execute function zeus_byggorder_verifierad();

-- ================================================================ 2. försöksloggen

-- 204:s funktion; tillägget är pr_nummer, head_sha och tester (209). Allt annat är oförändrat.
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
                           kriterier, steg, tak_sek, tak_min, tak_steg, tester, pr_nummer, head_sha)
  values (coalesce(o.project_id, t.projekt_id), o.id, p_task, v_typ,
          (select niva from zeus_modell_formaga where provider = v_prov and model = v_mod),
          v_prov, v_mod, round(v_kost, 4), least(greatest((p_utfall ->> 'minuter')::numeric, 0), 1440), v_res,
          v_sig, left(p_utfall ->> 'sammanfattning', 500),
          (fb.val ->> 'prognos_sek')::numeric, fb.minuter, 'bygg',
          case when jsonb_typeof(p_utfall -> 'verktyg') = 'object' then p_utfall -> 'verktyg' else '{}'::jsonb end,
          left(p_utfall ->> 'version', 200), left(p_utfall ->> 'granskare', 200), v_krit,
          least(greatest((p_utfall ->> 'steg')::int, 0), 1000),
          (v_tak ->> 'sek')::numeric, (v_tak ->> 'min')::numeric, (v_tak ->> 'steg')::int, v_test, v_pr, v_head)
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

-- Avvikelse mot prognos: skillnad och procent, och om utfallet låg inom autonomitrappans 25 %.
create or replace function zeus_tidslinje_avvikelse(p_utfall numeric, p_prognos numeric)
returns jsonb language sql immutable set search_path = public as $$
  select case when p_utfall is null or p_prognos is null then null else jsonb_build_object(
    'skillnad', round(p_utfall - p_prognos, 2),
    'procent', case when p_prognos > 0 then round(100 * (p_utfall - p_prognos) / p_prognos, 1) end,
    'inom_25_procent', case when p_prognos > 0 then abs(p_utfall - p_prognos) <= 0.25 * p_prognos end) end
$$;
revoke all on function zeus_tidslinje_avvikelse(numeric, numeric) from public, anon, authenticated, service_role;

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
                              'betyg', f.betyg),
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

-- ================================================================ 4. självtest

create or replace function zeus_selftest_tidslinje()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid;
  f1 bigint; f2 bigint;
  sha1 text := repeat('a', 40);
  sha2 text := repeat('b', 40);
  rad record;
  n int;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 209: en liten del med en tydlig prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  falt text[] := array['observation', 'bedomning', 'alternativ', 'beslut', 'atgard', 'resultat', 'nasta_steg', 'mandat'];
begin
  -- 1. Avvikelsen mot prognos.
  test := 'avvikelsen: skillnad, procent och om utfallet ligger inom 25 %';
  ok := zeus_tidslinje_avvikelse(12, 10) = jsonb_build_object('skillnad', 2, 'procent', 20.0, 'inom_25_procent', true)
    and (zeus_tidslinje_avvikelse(13, 10) ->> 'inom_25_procent')::boolean = false
    and (zeus_tidslinje_avvikelse(8, 10) ->> 'procent')::numeric = -20
    and zeus_tidslinje_avvikelse(null, 10) is null and zeus_tidslinje_avvikelse(3, null) is null
    and (zeus_tidslinje_avvikelse(3, 0) -> 'procent') = 'null'::jsonb;
  detalj := null; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget where true;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Tidslinje självtest 209', jsonb_build_object(
      'problem', 'Ägaren ser inte vad Zeus gjorde i efterhand.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/209')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 209: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, result)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending', 'RÅ-MODELLTEXT-209 som aldrig får synas i tidslinjen')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;  -- 207: tiden är godkänd
    perform set_config('zeus.byggorder_fn', '', true);

    -- Försök 1: förbedömt, CI röd, underkänt. PR och head sparas men delen är inte godkänd.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not coalesce((v ->> 'bygg')::boolean, false) then
      raise exception 'förbedömningen byggde inte: %', v;
    end if;
    f1 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 7.2, 'steg', 9, 'fel', 'Bygget stoppades: CI är röd', 'version', 'abc123 zeus_projektbygge_v1',
             'sammanfattning', 'Skelettet med ett test.', 'pr_nummer', 11, 'head_sha', sha1,
             'tester', jsonb_build_object('grona', 3, 'roda', 1, 'ci_url', 'https://github.com/zeus-projekt/x/commit/' || sha1 || '/checks',
                                          'lage', 'rod', 'okand', 'tas bort')));
    -- Kostnaden ska vara 20 % över prognosen så att avvikelsen går att räkna exakt.
    update zeus_forsok set kostnad_sek = round(prognos_sek * 1.2, 4) where id = f1;
    if (select verifierad_sha from zeus_byggorder where id = o) is not null then
      msg := 'verifierad_sha sattes fast delen inte är godkänd';
    end if;
    -- En hand som försöker sätta verifierad_sha skrivs över av triggern.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set verifierad_sha = sha2 where id = o;
    if msg is null and (select verifierad_sha from zeus_byggorder where id = o) is not null then
      msg := 'verifierad_sha kunde sättas för hand';
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Försök 2 startar: orderns PR och head töms (försök 1 behåller sina).
    perform zeus_byggorder_starta(o, tk);
    if msg is null and (select coalesce(pr_nummer::text, head_sha, verifierad_sha) from zeus_byggorder where id = o) is not null then
      msg := 'ett nytt försök började med förra försökets PR eller head';
    end if;
    -- Grön CI, granskningen godkänner (som molnet: granskad före loggen), loggen ger head.
    perform zeus_byggorder_inlamnad(o, 4);
    perform zeus_byggorder_granskad(o, true, 'Selftest 209: ordern är uppfylld och CI är grön.');
    f2 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'godkand', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 5, 'steg', 6, 'version', 'abc123 zeus_projektbygge_v1', 'pr_nummer', 12, 'head_sha', sha2,
             'tester', jsonb_build_object('grona', 4, 'roda', 0, 'ci_url', null, 'lage', 'gron')));

    -- 2. sha-fälten och testerna sparas; verifierad_sha är godkända försökets head och är sedan låst.
    if msg is null then
      select x.pr_nummer, x.head_sha, x.verifierad_sha, x.status into rad from zeus_byggorder x where x.id = o;
      if rad.status <> 'godkand' or rad.pr_nummer <> 12 or rad.head_sha <> sha2 or rad.verifierad_sha is distinct from sha2 then
        msg := 'ordern fick fel PR eller sha: ' || row_to_json(rad)::text;
      elsif (select tester from zeus_forsok where id = f1)
              <> jsonb_build_object('grona', 3, 'roda', 1, 'ci_url', 'https://github.com/zeus-projekt/x/commit/' || sha1 || '/checks', 'lage', 'rod')
            or (select pr_nummer || ' ' || head_sha from zeus_forsok where id = f1) <> '11 ' || sha1 then
        msg := 'försöket fick fel tester, PR eller head';
      end if;
    end if;
    if msg is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set head_sha = sha1, verifierad_sha = sha1 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select verifierad_sha || head_sha from zeus_byggorder where id = o) <> sha2 || sha2 then
        msg := 'verifierad sha eller head ändrades efter godkännandet';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'head_sha', 'inte-en-sha'));
        msg := 'en ogiltig head_sha godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr för head_sha: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'tester', jsonb_build_object('grona', -1)));
        msg := 'ogiltiga tester godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr för tester: ' || sqlerrm; end if;
      end;
    end if;
    test := 'sha-fälten: PR och head sparas per försök och på ordern; verifierad_sha sätts bara vid godkänt och låses';
    ok := msg is null; detalj := coalesce(msg, 'PR 12, verifierad ' || left(sha2, 7)); return next;

    -- Ett ägarbeslut i projektet.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation, risk, alternativ)
    values ('ovrigt', 'Selftest 209: höj budgeten', 'Rekommendation: Ja.' || chr(10) || 'Varför: prov.', 'Budgeten höjs.',
            'Inget händer.', 'stoppvakt', p, 'Ja – höj budgeten', 'Låg risk.', jsonb_build_array('Höj', 'Avbryt'));

    -- 3. Ett försök med förbedömning ger alla åtta fält, i tidsordning med plan, order och beslut.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    select count(*) into n from zeus_projekt_tidslinje(p);
    select * into rad from zeus_projekt_tidslinje(p) z where z.typ = 'forsok' and z.kalla_id = f1::text;
    if rad.typ is null then
      msg := 'försöket saknas i tidslinjen';
    elsif exists (select 1 from unnest(falt) x
                   where jsonb_typeof((to_jsonb(rad)) -> x) is distinct from 'object' or (to_jsonb(rad) -> x) = '{}'::jsonb) then
      msg := 'ett av de åtta fälten saknas: ' || to_jsonb(rad)::text;
    elsif not (rad.bedomning ->> 'forbedomd')::boolean or rad.bedomning ->> 'motivering' not like 'Selftest 209%'
          or rad.beslut ->> 'val' <> (v ->> 'leverantor') || '/' || (v ->> 'modell') or (rad.beslut ->> 'bygg')::boolean is not true
          or rad.atgard ->> 'modell' <> v ->> 'modell' or rad.atgard ->> 'roll' <> 'bygg'
          or (rad.atgard ->> 'pr_nummer')::int <> 11 or rad.atgard ->> 'head_sha' <> sha1
          or rad.atgard ->> 'version' <> 'abc123 zeus_projektbygge_v1' or rad.atgard -> 'verifierad_sha' <> 'null'::jsonb
          or (rad.resultat #>> '{tester,roda}')::int <> 1 or rad.resultat ->> 'utfall' <> 'fel'
          or (rad.resultat ->> 'minuter')::numeric <> 7.2
          or rad.nasta_steg ->> 'regel' is null or jsonb_typeof(rad.nasta_steg -> 'faktiskt') <> 'object'
          or rad.mandat ->> 'autonomi' not in ('A', 'B', 'C') or (rad.mandat #>> '{tak,sek}') is null
          or (rad.mandat ->> 'budget_kvar_sek') is null or jsonb_typeof(rad.alternativ -> 'kostnad_per_niva') <> 'object' then
      msg := 'försöksraden har fel innehåll: ' || to_jsonb(rad)::text;
    elsif not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'forsok' and z.kalla_id = f2::text
                        and z.atgard ->> 'verifierad_sha' = sha2 and z.resultat ->> 'utfall' = 'godkand') then
      msg := 'det godkända försöket visar inte verifierad sha';
    elsif (select count(distinct z.typ) from zeus_projekt_tidslinje(p) z) <> 4 then
      msg := 'tidslinjen saknar planversion, byggorder, försök eller ägarbeslut';
    elsif exists (select 1 from (select z.tid, lag(z.tid) over (order by z.steg_nr) as fore from zeus_projekt_tidslinje(p) z) x
                   where x.tid < x.fore) then
      msg := 'stegen är inte i tidsordning';
    elsif exists (select 1 from zeus_projekt_tidslinje(p) z where to_jsonb(z)::text like '%RÅ-MODELLTEXT-209%'
                                                                  or to_jsonb(z)::text like '%CI är röd%') then
      msg := 'tidslinjen visar rå modelltext eller felmeddelanden';
    end if;
    test := 'ett steg med förbedömning och försök ger alla åtta fält, i tidsordning med plan, order och beslut';
    ok := msg is null; detalj := coalesce(msg, n || ' steg'); return next;

    -- 4. Avvikelsen mot prognos räknas för försöket.
    msg := null;
    if (rad.resultat #>> '{avvikelse,kostnad,procent}')::numeric <> 20
       or (rad.resultat #>> '{avvikelse,kostnad,skillnad}')::numeric
          <> round((rad.resultat ->> 'kostnad_sek')::numeric - (rad.resultat ->> 'prognos_sek')::numeric, 2)
       or (rad.resultat #>> '{avvikelse,kostnad,inom_25_procent}')::boolean is not true
       or (rad.resultat #>> '{avvikelse,minuter,skillnad}')::numeric <> round(7.2 - (rad.resultat ->> 'prognos_min')::numeric, 2) then
      msg := 'avvikelsen är fel: ' || (rad.resultat -> 'avvikelse')::text;
    end if;
    if msg is null and not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'byggorder'
                                     and (z.resultat #>> '{avvikelse,procent}')::numeric = -20
                                     and (z.resultat ->> 'prognos_sek')::numeric = 5) then
      msg := 'orderns avvikelse räknas inte mot planens uppskattning';
    end if;
    test := 'avvikelsen mot prognos räknas för försökets kostnad och tid och för orderns kostnad mot planen';
    ok := msg is null; detalj := coalesce(msg, (rad.resultat #>> '{avvikelse,kostnad,procent}') || ' %'); return next;

    -- 5. Bara ägaren.
    msg := null;
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}', true);
    begin
      perform zeus_projekt_tidslinje(p);
      msg := 'en annan användare fick läsa tidslinjen';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_projekt_tidslinje(gen_random_uuid());
        msg := 'ett okänt projekt gav ingen spärr';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr för okänt projekt: ' || sqlerrm; end if;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'bara ägaren läser tidslinjen; en annan användare och ett okänt projekt nekas';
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

  -- 6. Rättigheter.
  test := 'rättigheter: bara inloggade når tidslinjen (ägaren i funktionen); avvikelsen och triggern är interna';
  ok := has_function_privilege('authenticated', 'zeus_projekt_tidslinje(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_tidslinje(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_tidslinje(uuid)', 'execute')
    and (select prosecdef from pg_proc where oid = 'zeus_projekt_tidslinje(uuid)'::regprocedure)
    and not has_function_privilege('authenticated', 'zeus_tidslinje_avvikelse(numeric,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_verifierad()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_tidslinje() from public, anon, authenticated;
grant execute on function zeus_selftest_tidslinje() to service_role;
