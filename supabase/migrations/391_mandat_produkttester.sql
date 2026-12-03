-- 391: nya idémandat låser produktkrav. Historiska mandat och attest-RPC:ns
-- kontrakt ändras inte. Automatisk analys följer den ordinarie rondgränsen.
-- Ett tekniskt ärende efter sista ronden binds till den frysta versionen.
-- Återställning: supabase/rollback/391_mandat_produkttester.sql.

do $kontroll391$
begin
  if (select prosrc from pg_proc where oid = 'public.zeus_ide_auto_rond(uuid)'::regprocedure)
     is distinct from $fore391$
declare
  t agent_tasks;
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_ide uuid;
  v_ronder int;
  v_max int := coalesce((zeus_installning('ide.max_ronder') #>> '{}')::int, 3);
  v_rad uuid;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workern startar en automatisk rond';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.rad_roll is distinct from 'board' or t.status <> 'completed' then
    raise exception 'zeus_spärr: bara ett slutfört Board-uppdrag startar en automatisk rond';
  end if;
  select ide_id into v_ide from zeus_rad where id = t.rad_id;
  if v_ide is null then
    return jsonb_build_object('startad', false, 'orsak', 'inte en idé');
  end if;
  select * into i from zeus_ideer where id = v_ide for update;
  select * into b from zeus_ide_bedomningar where ide_id = v_ide order by version desc limit 1;
  if i.status <> 'vantar_godkannande' or b.board_task_id is distinct from p_task then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'idén väntar inte på det här utlåtandet');
  end if;
  if b.utlatande_kod is distinct from 'ÄNDRA' then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'utlåtandet är ' || coalesce(b.utlatande_kod, 'okänt'));
  end if;
  select count(*) into v_ronder from zeus_rad where ide_id = v_ide;
  if v_ronder >= v_max then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'taket för ronder är nått', 'ronder', v_ronder);
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = 'analys' where id = v_ide;
  perform set_config('zeus.ide_fn', '', true);
  v_rad := zeus_ide_rad_starta(v_ide, left('Rond ' || (v_ronder + 1) || ' startades automatiskt efter The boards ÄNDRA. '
                                          || 'Åtgärda det The board efterfrågar: ' || b.utlatande, 1000));
  insert into agent_events (event_type, task_id, data)
  values ('ide_auto_rond', p_task, jsonb_build_object('ide_id', v_ide, 'rad_id', v_rad, 'rond', v_ronder + 1));
  return jsonb_build_object('ide_id', v_ide, 'startad', true, 'rad_id', v_rad, 'rond', v_ronder + 1);
end $fore391$ then
    raise exception '391: oväntad källa för zeus_ide_auto_rond';
  end if;
end $kontroll391$;

create function public.zeus_ide_kriterietext_391(p_text text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select regexp_replace(btrim(regexp_replace(coalesce(p_text, ''), '[[:space:]]+', ' ', 'g')), '[[:space:].;]+$', '');
$$;

create function public.zeus_ide_standardkriterier_391()
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select array[
    'kostnaden överstiger aldrig den godkända budgeten',
    'inga siffror eller prestandapåståenden publiceras utan källa eller mätning',
    'resultatet redovisas med källor eller mätningar före nästa beslut'
  ];
$$;

-- Återskapa bara stoppfraserna som äldre klienter genererade från den frysta
-- bedömningen. Ett "Stoppa om" som ägaren uttryckt själv är inget textfilter.
create function public.zeus_ide_maskinstopp_391(p_utlatande text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  with stopprader as (
    select public.zeus_ide_kriterietext_391(d.del) as stopp
    from regexp_split_to_table(p_utlatande, E'\\r?\\n') r(rad)
    cross join lateral regexp_match(public.zeus_ide_kriterietext_391(r.rad), '^stoppvillkor[^:]*:[[:space:]]*(.+)$', 'i') m
    cross join lateral regexp_split_to_table(m[1], ';[[:space:]]*') d(del)
  ), maskinfraser as (
    select 'stoppa om ' || lower(stopp) as fras from stopprader where length(stopp) >= 10
  ), klipp as (
    select fras, (regexp_match(left(fras, 300), '^(.*)\. '))[1] as mening from maskinfraser
  )
  select coalesce(array_agg(case when length(fras) <= 300 then fras
                              when length(mening) >= 60 then mening
                              else rtrim(left(fras, 297)) || '…' end), '{}'::text[])
  from klipp;
$$;

-- En uttrycklig Produktprov:-rad. Behåll de prov som redan finns vid omtag.
create function public.zeus_ide_produkttester_391(p_utlatande text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  with prov as (
    select btrim(d.fynd[1], E' \t\r') as kriterium, r.radnr
    from regexp_split_to_table(p_utlatande, E'\\r?\\n') with ordinality r(rad, radnr)
    cross join lateral regexp_match(btrim(r.rad, E' \t\r'),
      '^Produktprov:[[:space:]]*(.+)$', 'i') d(fynd)
  ), giltiga as (
    select kriterium, radnr, lower(public.zeus_ide_kriterietext_391(kriterium)) as nyckel
    from prov where length(kriterium) between 10 and 300
  ), unika as (
    select distinct on (nyckel) kriterium, radnr
    from giltiga
    where nyckel <> ''
      and nyckel <> all(public.zeus_ide_standardkriterier_391() || public.zeus_ide_maskinstopp_391(p_utlatande))
    order by nyckel, radnr
  )
  select coalesce(array_agg(kriterium order by radnr), '{}'::text[]) from unika;
$$;

create function public.zeus_ide_mandat_sakkrav_391(p_kriterier jsonb, p_utlatande text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  with maskin as (
    select public.zeus_ide_standardkriterier_391() || public.zeus_ide_maskinstopp_391(p_utlatande) as fraser
  ), nycklar as (
    select lower(public.zeus_ide_kriterietext_391(k.text)) as nyckel
    from jsonb_array_elements_text(p_kriterier) k(text)
  )
  select bool_and(nyckel <> '')
    and count(*) = count(distinct nyckel)
    and count(*) filter (where nyckel <> all(maskin.fraser)) >= 3
  from nycklar cross join maskin;
$$;

create function public.zeus_ide_mandat_produkttester_391()
returns trigger language plpgsql set search_path = public, pg_temp as $$
declare
  v_utlatande text;
begin
  if new.kalla is distinct from 'ide' or new.acceptanskriterier is null then
    return new;
  end if;
  select b.utlatande into v_utlatande from public.zeus_ide_bedomningar b
  where b.id = new.ide_bedomning_id and b.ide_id = new.ide_id and b.sha = new.board_sha;
  if not public.zeus_ide_mandat_sakkrav_391(new.acceptanskriterier, v_utlatande) then
    raise exception 'zeus_spärr: ange minst tre produkttester utan dubbletter eller invänta Zeus komplettering. Tidigare standardrader och Styrelsens stoppvillkor ersätter inga produktkrav.';
  end if;
  return new;
end $$;

create trigger zeus_ide_mandat_produkttester_391 before insert on public.zeus_projektmandat
  for each row execute function public.zeus_ide_mandat_produkttester_391();

revoke all on function public.zeus_ide_kriterietext_391(text),
  public.zeus_ide_standardkriterier_391(), public.zeus_ide_produkttester_391(text),
  public.zeus_ide_maskinstopp_391(text), public.zeus_ide_mandat_sakkrav_391(jsonb,text),
  public.zeus_ide_mandat_produkttester_391()
  from public, anon, authenticated, service_role;

create or replace function public.zeus_ide_auto_rond(p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_ide uuid;
  v_ronder int;
  v_max int := coalesce((zeus_installning('ide.max_ronder') #>> '{}')::int, 3);
  v_rad uuid;
  v_produktprov text[];
  v_tekniskt_omtag boolean;
  v_fraga text;
  v_arende uuid;
  v_signatur text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workern startar en automatisk rond';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.rad_roll is distinct from 'board' or t.status <> 'completed' then
    raise exception 'zeus_spärr: bara ett slutfört Board-uppdrag startar en automatisk rond';
  end if;
  select ide_id into v_ide from zeus_rad where id = t.rad_id;
  if v_ide is null then
    return jsonb_build_object('startad', false, 'orsak', 'inte en idé');
  end if;
  select * into i from zeus_ideer where id = v_ide for update;
  select * into b from zeus_ide_bedomningar where ide_id = v_ide order by version desc limit 1;
  if i.status <> 'vantar_godkannande' or b.board_task_id is distinct from p_task then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'idén väntar inte på det här utlåtandet');
  end if;
  v_produktprov := public.zeus_ide_produkttester_391(b.utlatande);
  v_tekniskt_omtag := coalesce(b.utlatande_kod in ('KÖR', 'ÄNDRA'), false)
    and cardinality(v_produktprov) not between 3 and 5
    and i.kalla = 'tobias'
    and exists (select 1 from public.zeus_ide_underlag u
      where u.ide_id = i.id and u.task_id = i.bevakning_task_id);
  if b.utlatande_kod is distinct from 'ÄNDRA' and not v_tekniskt_omtag then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'utlåtandet är ' || coalesce(b.utlatande_kod, 'okänt'));
  end if;
  select count(*) into v_ronder from zeus_rad where ide_id = v_ide;
  if v_ronder >= v_max then
    if v_tekniskt_omtag then
      v_signatur := i.id::text || ':' || b.sha;
      select h.id into v_arende from public.zeus_arende h
      where h.kalla = 'ide_produktprov' and h.signatur = v_signatur
      order by h.skapad_at desc limit 1;
      if v_arende is null then
        v_arende := public.zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'ansvarig', 'codex', 'migration', '391',
          'kalla', 'ide_produktprov', 'signatur', v_signatur, 'task_id', p_task,
          'rubrik', 'Komplettera idéns verifierbara produktprov',
          'nasta_atgard', 'Ta fram de produktprov som saknas inom den föreslagna produktens omfattning.',
          'underlag', jsonb_build_object('ide_id', i.id, 'board_sha', b.sha, 'board_version', b.version,
            'board_task_id', p_task, 'produktprov_antal', cardinality(v_produktprov),
            'befintliga_produktprov', to_jsonb(v_produktprov), 'ronder', v_ronder)));
      end if;
      return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'produktprov saknas efter sista ronden',
        'ronder', v_ronder, 'arende_id', v_arende);
    end if;
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'taket för ronder är nått', 'ronder', v_ronder);
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = 'analys' where id = v_ide;
  perform set_config('zeus.ide_fn', '', true);
  if v_tekniskt_omtag then
    v_fraga := 'Komplettera styrelseunderlaget med 3–5 separata rader märkta Produktprov: för samma föreslagna produkt. '
      || 'Bevara de produkttester som redan finns: ' || coalesce(nullif(array_to_string(v_produktprov[1:3], ' | '), ''), 'inga')
      || '. Budget och stoppvillkor anges separat.';
    if b.utlatande_kod = 'ÄNDRA' then
      v_fraga := v_fraga || ' Styrelsens övriga underlag: ' || b.utlatande;
    end if;
  else
    v_fraga := 'Rond ' || (v_ronder + 1) || ' startades automatiskt efter The boards ÄNDRA. '
      || 'Åtgärda det The board efterfrågar: ' || b.utlatande;
  end if;
  v_rad := zeus_ide_rad_starta(v_ide, left(v_fraga, 1000));
  insert into agent_events (event_type, task_id, data)
  values ('ide_auto_rond', p_task, jsonb_build_object('ide_id', v_ide, 'rad_id', v_rad, 'rond', v_ronder + 1,
    'orsak', case when v_tekniskt_omtag then 'produkttester_saknas' else 'styrelsen_andra' end));
  return jsonb_build_object('ide_id', v_ide, 'startad', true, 'rad_id', v_rad, 'rond', v_ronder + 1);
end $$;

create function public.zeus_selftest_mandat_produkttester_391()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  with data as (
    select E'KÖR\nNästa 3 tester: (1) Intervjua målgruppen.\nProduktprov: Vattenstånd visas i centimeter\nProduktprov: Mättiden anges på sidan\nProduktprov: Saknade värden visas tydligt\nStoppvillkor: mätstationen inte kan anges.' as board,
      '["Vattenstånd visas i centimeter", "Mättiden anges på sidan", "Saknade värden visas tydligt"]'::jsonb as krav,
      (select jsonb_agg(k) from unnest(public.zeus_ide_standardkriterier_391()) k) as maskin
  )
  select 'tre uttryckliga produkttester', public.zeus_ide_produkttester_391(board) =
    array['Vattenstånd visas i centimeter', 'Mättiden anges på sidan', 'Saknade värden visas tydligt'], null::text from data
  union all
  select 'ett uttryckligt delprov sparas', public.zeus_ide_produkttester_391(
    E'KÖR\nProduktprov: Vattenstånd visas i centimeter\nProduktprov: Kostnaden överstiger aldrig den godkända budgeten') =
    array['Vattenstånd visas i centimeter'], null from data
  union all
  select 'ren maskinutfyllnad nekas', not public.zeus_ide_mandat_sakkrav_391(maskin, null), null from data
  union all
  select 'teknisk brist med maskinstopp', not public.zeus_ide_mandat_sakkrav_391(
    jsonb_build_array('Stoppa om mätstationen inte kan anges', maskin->>0, maskin->>1), board), null from data
  union all
  select 'delprov plus maskinutfyllnad nekas', not public.zeus_ide_mandat_sakkrav_391(
    jsonb_build_array(krav->>0, maskin->>0, maskin->>1), board), null from data
  union all
  select 'manuell stoppformulering för en produkt bevaras', public.zeus_ide_mandat_sakkrav_391(
    jsonb_build_array(krav->>0, krav->>1, 'Stoppa om sensorn står fel och visa varningen'), board), null from data
  union all
  select 'tre uttryckliga krav med extra budgettext', public.zeus_ide_mandat_sakkrav_391(
    krav || jsonb_build_array(maskin->>0), board), null from data
  union all
  select 'ett produktprov behåller första originaltexten', public.zeus_ide_produkttester_391(
    E'Produktprov: Vattenstånd visas i centimeter.\nProduktprov: VATTENSTÅND VISAS I CENTIMETER ;\nProduktprov: Vattenstånd  visas i centimeter\nProduktprov: ............') =
    array['Vattenstånd visas i centimeter.'], null from data
  union all
  select 'formvarianter kan inte fylla ett nytt mandat', not public.zeus_ide_mandat_sakkrav_391(
    jsonb_build_array(krav->>0, upper(krav->>0) || ' ;', (krav->>0) || '.'), board), null from data
  union all
  select 'formaterad budgetstandard kan inte räknas som sakkrav', not public.zeus_ide_mandat_sakkrav_391(
    jsonb_build_array(krav->>0, krav->>1, 'Kostnaden överstiger  aldrig den godkända budgeten .'), board), null from data
  union all
  select 'vakten gäller endast insert',
    exists (select 1 from pg_trigger where tgrelid = 'public.zeus_projektmandat'::regclass
      and tgname = 'zeus_ide_mandat_produkttester_391' and tgtype = 7), null;
$$;

revoke all on function public.zeus_selftest_mandat_produkttester_391() from public, anon, authenticated, service_role;
