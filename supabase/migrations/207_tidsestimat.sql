-- 207: ingen fast tidsgräns för ett bygge. Zeus uppskattar tiden och ägaren godkänner den (Tobias 2026-11-02:
--   "Ta bort begränsningen hur lång tid det tar, estimera istället hur lång tid det tar och återkom där jag
--   godkänner, detta är en ny standard som gäller för alla projekt").
--
-- Förut: byggaren stoppades efter 15 minuter (cloud/projektbygge.py), förbedömningen stoppade en del som väntades
-- ta mer än 12 minuter, och molnjobbet fick köra 30 minuter. Polymorphic Del 4 stoppades vid 15 minuter efter 24
-- av 40 steg.
-- Nu:
--   * zeus_forsok_tid_prognos(order, minuter): väntad tid = det största av modellens bedömning och orderns egen
--     historik (ett försök som stoppades vid tidstaket räknas upp till alla 40 steg), högst 180 minuter.
--   * Förbedömningen frågar ägaren (fragat_av tidsestimat, "Rekommendation: Ja – godkänn N min") när ordern saknar
--     en godkänd tid som räcker. Inget byggs och inget kostar förrän ägaren svarat.
--   * Ägarens ja verkställs direkt (triggern zeus_tidsbeslut_svar): zeus_byggorder.godkand_min sätts och delen
--     körs igen. Nej: delen står still.
--   * Tidstaket för försöket blir den godkända tiden plus 20 % (zeus_tid_tak_min), högst 200 minuter. Utan godkänd
--     tid gäller 15 minuter som förut.
--   * Molnsvepet avslutar en körning först efter dess egen tidsgräns (godkänt tak plus 15 minuter för CI och
--     granskning, minst 30) i stället för fasta 30 minuter.
--   * De självtester som kör förbedömningen (203, 205) får en godkänd tid på sin testorder; inget annat ändras i dem.
-- Molnet (cloud/projektbygge.py: inget fast 15-minuterstak när förbedömningen ger ett tak; cloud/forbedomning.py:
-- prompten nämner ingen fast tidsgräns; .github/workflows/zeus-project-build.yml: timeout 240 min) gäller från merge.
-- Inga befintliga data ändras utom att kolumnen godkand_min läggs till (tom).

-- ================================================================ 1. godkänd tid och beslut

alter table zeus_byggorder add column if not exists godkand_min numeric
  check (godkand_min is null or godkand_min between 1 and 180);

create table if not exists zeus_tidsbeslut (
  agarbeslut_id uuid primary key references zeus_agarbeslut(id) on delete cascade,
  order_id uuid not null references zeus_byggorder(id) on delete cascade,
  task_id uuid references agent_tasks(id) on delete set null,
  minuter numeric not null check (minuter between 1 and 180),
  skapad_at timestamptz not null default now()
);
alter table zeus_tidsbeslut enable row level security;
drop policy if exists zeus_tidsbeslut_agaren_laser on zeus_tidsbeslut;
create policy zeus_tidsbeslut_agaren_laser on zeus_tidsbeslut for select to authenticated using (public.is_admin());
revoke all on zeus_tidsbeslut from anon, authenticated;
grant select on zeus_tidsbeslut to authenticated;

-- Väntad tid för ett försök på ordern.
create or replace function zeus_forsok_tid_prognos(p_order uuid, p_minuter numeric)
returns numeric language sql stable set search_path = public as $$
  select least(180, greatest(1, ceil(greatest(
           coalesce(p_minuter, 0),
           coalesce((select max(f.minuter * 40.0 / f.steg) from zeus_forsok f
                      where f.order_id = p_order and f.felsignatur = 'tidstak' and f.steg > 0), 0),
           coalesce((select max(f.minuter) from zeus_forsok f
                      where f.order_id = p_order and f.resultat in ('godkand', 'underkand')), 0)))))
$$;
revoke all on function zeus_forsok_tid_prognos(uuid, numeric) from public, anon, authenticated, service_role;

-- Tidstaket för ett försök: den godkända tiden plus 20 %, högst 200 minuter.
create or replace function zeus_tid_tak_min(p_godkand numeric)
returns numeric language sql immutable set search_path = public as $$
  select case when p_godkand is null then null else least(200, ceil(p_godkand * 1.2)) end
$$;
revoke all on function zeus_tid_tak_min(numeric) from public, anon, authenticated, service_role;

-- Molnkörningens tidsgräns: godkänt tak plus 15 minuter för CI och granskning, minst 30 minuter.
create or replace function zeus_moln_order_timeout_min(p_order uuid)
returns int language sql stable set search_path = public as $$
  select greatest(zeus_moln_timeout_min(),
                  coalesce((select zeus_tid_tak_min(o.godkand_min)::int + 15 from zeus_byggorder o where o.id = p_order), 0))
$$;
create or replace function zeus_moln_korning_timeout_min(p_korning uuid)
returns int language sql stable set search_path = public as $$
  select coalesce((select zeus_moln_order_timeout_min(k.byggorder_id) from zeus_moln_korningar k where k.id = p_korning),
                  zeus_moln_timeout_min())
$$;
revoke all on function zeus_moln_order_timeout_min(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_korning_timeout_min(uuid) from public, anon, authenticated, service_role;

-- Taket för ett försök (205): kostnaden som förut; tiden är ägarens godkända tid plus 20 %, annars 15 minuter.
create or replace function zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric, p_order uuid)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('sek', round(greatest(0, least(greatest(coalesce(p_prognos_sek * 1.5, p_kvar_sek), zeus_forsok_tak_golv(p_order)),
                                                         p_kvar_sek)), 2),
                            'min', coalesce((select zeus_tid_tak_min(o.godkand_min) from zeus_byggorder o where o.id = p_order), 15),
                            'steg', 40)
$$;
revoke all on function zeus_forsok_tak(numeric, numeric, uuid) from public, anon, authenticated, service_role;

-- ================================================================ 2. förbedömningen (205:s funktion)
-- Ändrat från 205: stoppet för väntad tid över 12 minuter är borta; när ordern saknar en godkänd tid som räcker
-- frågar Zeus ägaren i stället (tidsestimat) och bygger inte.
create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_est numeric;  -- 207: väntad tid i minuter (modellens bedömning och orderns egen historik)
  v_bid uuid;
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg(o.id, v_niva);
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand' order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;

  if v_dela then
    v_orsak := 'Förbedömningen: delen bör delas. ' || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva then
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  elsif v_steg > 3 then
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    if k.model is null then
      v_orsak := 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.';
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) or gr is null then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet, eller ingen granskare från en annan leverantör kan anropas.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
      end if;
    end if;
  end if;

  -- 207: ingen fast tidsgräns. Zeus uppskattar tiden och ägaren godkänner den innan delen byggs.
  if v_orsak is null then
    v_est := zeus_forsok_tid_prognos(o.id, v_min);
    if o.godkand_min is null or o.godkand_min < v_est then
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', 'tidsestimat', 'minuter', v_est));
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
        jsonb_build_object('order', o.id, 'orsak', 'tidsestimat', 'minuter', v_est));
      v_bid := zeus_byggorder_paus(o, p_task, 'tidsestimat', 'väntar på ditt ja till tiden',
        'Rekommendation: Ja – godkänn ' || v_est || ' min.' || chr(10)
        || 'Varför: ' || k.provider || '/' || k.model || ' väntas behöva ' || v_est || ' min'
        || case when v_est > v_min then ' (tidigare försök på delen tog längre än modellens egen bedömning, ' || v_min || ' min)' else '' end
        || '. Kostnaden väntas bli ' || k.prognos || ' kr.' || chr(10)
        || 'Vid ja körs delen med högst ' || zeus_tid_tak_min(v_est) || ' min.',
        'Ja – godkänn ' || v_est || ' min',
        jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), k.prognos);
      if v_bid is not null then
        insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (v_bid, o.id, p_task, v_est);
      end if;
      return jsonb_build_object('bygg', false, 'orsak', 'Förbedömningen: väntar på ägarens ja till tiden (' || v_est || ' min).',
                                'rekommendation', 'Godkänn ' || v_est || ' min',
                                'alternativ', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'),
                                'delningsforslag', v_forslag, 'minuter', v_est);
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_est, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left('Zeus förbedömning (203): ' || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). Billigast per godkänt resultat: '
                              || k.provider || '/' || k.model || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true, 'tidigare', v_tidigare);
end $$;


revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- ================================================================ 3. ägarens svar verkställs direkt

create or replace function zeus_tidsbeslut_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  t zeus_tidsbeslut;
  n int := 0;
  v_res text;
begin
  select * into t from zeus_tidsbeslut where agarbeslut_id = new.id;
  if not found then
    return null;
  end if;
  begin
    if new.status = 'ja' then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = t.minuter, uppdaterad_at = now() where id = t.order_id;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0),
             felko_orsak = left(coalesce(felko_orsak, '') || ' Tiden godkänd av ägaren (beslutskön).', 2000)
       where id = t.task_id and i_felko and status = 'failed';
      get diagnostics n = row_count;
      perform set_config('zeus.uppdrag_fn', '', true);
      if n > 0 then
        insert into agent_events (task_id, event_type, data)
        values (t.task_id, 'felko_kor_igen', jsonb_build_object('aktor', zeus_owner_actor(), 'via', 'tidsestimat', 'beslut', new.id));
      end if;
      v_res := 'Tiden ' || t.minuter || ' min är godkänd (tak ' || zeus_tid_tak_min(t.minuter) || ' min). '
               || case when n > 0 then 'Delen körs igen.' else 'Delen byggs med den tiden nästa gång den körs.' end;
    else
      v_res := 'Delen står still; inget körs.';
    end if;
    update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = v_res where id = new.id;
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(), resultat = left(sqlerrm, 2000) where id = new.id;
  end;
  return null;
end $$;
revoke all on function zeus_tidsbeslut_svar() from public, anon, authenticated, service_role;

drop trigger if exists zeus_tidsbeslut_svar on zeus_agarbeslut;
create trigger zeus_tidsbeslut_svar after update of status on zeus_agarbeslut
  for each row when (new.fragat_av = 'tidsestimat' and new.status in ('ja', 'nej') and old.status = 'vantar')
  execute function zeus_tidsbeslut_svar();

-- ================================================================ 4. molnsvepet (172:s funktion)
-- Ändrat från 172: tidsgränsen är körningens egen (zeus_moln_korning_timeout_min).
create or replace function zeus_moln_svep()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  -- Startad längre än tidsgränsen plus 5 minuter: GitHub har stoppat jobbet. Kostnaden bokförs på
  -- tidsgränsen, och uppdraget som molnet hade tagit går den vanliga felvägen i 042 (omförsök eller
  -- felkön). recover_interrupted_tasks tar det aldrig, eftersom zeus-cloud alltid har samma worker-id.
  for h in
    update zeus_moln_korningar k
       set status = 'avbruten', klar_at = now(), sekunder = zeus_moln_korning_timeout_min(k.id) * 60, ore_per_minut = v_ore,
           kostnad_sek = zeus_moln_korning_timeout_min(k.id) * v_ore / 100.0,
           -- Hann körningen inte claima uppdraget kan det begäras igen med samma försök.
           orsak = case when exists (select 1 from agent_tasks t where t.id = k.task_id
                                        and t.status in ('claimed', 'running') and t.claimed_by is not distinct from v_moln)
                        then 'hangd' else 'hangd_fore_claim' end
     where status = 'startad' and startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id) + 5)
    returning id, task_id, zeus_moln_korning_timeout_min(id) as tmin
  loop
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = 'timeout: molnkörningen stoppades vid tidsgränsen (' || h.tmin || ' min)'
     where id = h.task_id and status in ('claimed', 'running') and claimed_by is not distinct from v_moln;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (h.task_id, v_moln, 'moln_hangd', jsonb_build_object('korning_id', h.id));
  end loop;
  -- Begärd men aldrig startad inom 15 minuter: ingen runner kördes, ingen kostnad.
  update zeus_moln_korningar
     set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = v_ore, kostnad_sek = 0,
         orsak = 'start_uteblev'
   where status = 'begard' and begard_at < now() - interval '15 minutes';
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Bästa möjliga, som i zeus_moln_klar: ett fel i nästa begäran får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (event_type, data)
    values ('moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_svep'));
  end;
end $$;

revoke all on function zeus_moln_svep() from public, anon, authenticated, service_role;

-- ================================================================ 5. självtester som kör förbedömningen
-- 203:s och 205:s självtester; enda ändringen är att testordern får en godkänd tid (godkand_min = 60).

create or replace function zeus_selftest_forbedomning()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  b uuid;
  n int;
  msg text;
  v jsonb;
  m2 text; p2 text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 203: en normal del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Felsignaturer, modellens fel och nivåerna.
  msg := null;
  if zeus_felsignatur('Bygget stoppades: tidsgränsen för bygget') <> 'tidsgrans'
     or zeus_felsignatur('Bygget stoppades: växeln HTTP 403 : x') <> 'miljo'
     or zeus_felsignatur('Bygget stoppades: Förbedömningen stoppade bygget: dela') <> 'forbedomning'
     or zeus_felsignatur('Bygget stoppades: byggaren slutade utan att anropa klar') <> 'ingen_klar' then
    msg := 'felsignaturerna är fel';
  elsif zeus_modell_fel('Bygget stoppades: tidsgränsen för bygget')
        or zeus_modell_fel('Bygget stoppades: Förbedömningen stoppade bygget: x')
        or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar') then
    msg := 'fel klassning av modellens fel';
  elsif (select niva from zeus_modell_formaga where provider = 'openai' and model = 'codex' and vag = 'agent') <> 2
        or (select niva from zeus_modell_formaga where provider = 'anthropic' and model = 'claude-opus-5-5') <> 3
        or (select niva from zeus_modell_formaga where provider = 'anthropic' and model = 'claude-haiku-5-5') <> 1 then
    msg := 'nivåerna stämmer inte med Tobias tabell';
  end if;
  test := 'felsignaturer, modellens fel och nivåerna (Codex nivå 2 som agent)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (slår också av 201:s budgetkontroll i det gamla modellvalet)
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Förbedömning självtest 203', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/203')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 203: en del.');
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
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;  -- 207: tiden är godkänd
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Trappan börjar på lägsta nivån: billigast per godkänt resultat bland nivå 2; granskare från annan leverantör.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    p2 := v ->> 'leverantor'; m2 := v ->> 'modell';
    if not (v ->> 'bygg')::boolean then
      msg := 'ingen byggare valdes: ' || (v ->> 'orsak');
    elsif (v ->> 'niva')::int <> 2 then
      msg := 'trappan började inte på nivå 2: ' || v::text;
    elsif (select granskare_leverantor from zeus_byggorder where id = o) = p2
          or (select valmotivering from zeus_byggorder where id = o) not like 'Zeus förbedömning (203):%' then
      msg := 'granskaren kommer från samma leverantör eller motiveringen saknas';
    elsif (select kostnad_per_niva from zeus_byggorder_forbedomning where order_id = o order by id desc limit 1) ->> '3' is null then
      msg := 'kostnad per nivå saknas';
    end if;
    test := 'trappan börjar på förbedömningens nivå med billigast per godkänt resultat';
    ok := msg is null; detalj := coalesce(msg, v::text); return next;

    -- 3. Två underkända på nivå 2 ger nivå 3, med en kort sammanfattning av vad som gick fel.
    msg := null;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'minuter', 5,
                                                     'fel', 'Granskaren: kraven uppfylls inte', 'sammanfattning', 'testerna saknas'));
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'minuter', 5,
                                                     'fel', 'Granskaren: kraven uppfylls inte', 'sammanfattning', 'testerna saknas igen'));
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not (v ->> 'bygg')::boolean or (v ->> 'niva')::int <> 3 then
      msg := 'två underkända på nivå 2 gav inte nivå 3: ' || v::text;
    elsif coalesce(v ->> 'tidigare', '') not like '%testerna saknas igen%' then
      msg := 'byggaren får ingen sammanfattning av tidigare försök';
    end if;
    test := 'två underkända på samma nivå: ett steg upp, med kort sammanfattning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma fel två gånger i rad på olika nivåer: stopp och ett beslut i det nya formatet (en gång).
    msg := null;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                     'minuter', 9, 'fel', 'Granskaren: kraven uppfylls inte'));
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    perform zeus_byggorder_forbedomning_spara(tk, bed);
    select id into b from zeus_agarbeslut where fragat_av = 'forbedomning' and forklaring like '%' || o || '%';
    if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Samma fel%' then
      msg := 'samma fel på två nivåer stoppade inte: ' || v::text;
    elsif b is null or (select count(*) from zeus_agarbeslut where fragat_av = 'forbedomning' and forklaring like '%' || o || '%') <> 1 then
      msg := 'beslutet saknas eller skapades två gånger';
    elsif not exists (select 1 from zeus_agarbeslut where id = b and rekommendation is not null and risk is not null
                        and jsonb_array_length(alternativ) >= 2 and bunt like 'forbedomning:%') then
      msg := 'beslutet saknar rekommendation, risk, alternativ eller bunt';
    end if;
    test := 'samma fel två gånger på olika nivåer stoppar med ett beslut (rekommendation, risk, alternativ)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Trappan slut, delning och budget stoppar; en tidsgräns räknas inte som underkänd.
    msg := null;
    delete from zeus_forsok where order_id = o;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                     'fel', 'Bygget stoppades: tidsgränsen för bygget'));
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-fable-5-1',
                                                     'fel', 'Bygget stoppades: växeln HTTP 403 : nekad'));
    if zeus_byggorder_trappsteg(o, 3) <> 3 then msg := 'en tidsgräns eller ett miljöfel räknades som underkänd'; end if;
    if msg is null then
      delete from zeus_forsok where order_id = o;
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'fel', 'x'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'fel', 'x'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                       'fel', 'CI är röd: test'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                       'fel', 'Bygget stoppades: byggaren slutade utan att anropa klar'));
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Trappan är slut%' then msg := 'trappan tog inte slut: ' || v::text; end if;
    end if;
    if msg is null then
      v := zeus_byggorder_forbedomning_spara(tk, bed || jsonb_build_object('dela', true));
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Förbedömningen: delen bör delas%' then msg := 'delning stoppade inte'; end if;
    end if;
    if msg is null then
      delete from zeus_forsok where order_id = o;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set budget_sek = 0.01 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Budgeten räcker inte%' or v ->> 'rekommendation' not like 'Höj orderns budget%' then
        msg := 'för liten budget stoppade inte med rekommendation: ' || v::text;
      end if;
    end if;
    test := 'tidsgräns och miljöfel räknas inte; trappan slut, delning och budget stoppar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Autonomitrappan: B för byggen; 10 godkända i rad inom 25 % höjer till C; budgetöverskridande sänker;
    --    ägaren låser och ångrar; varje ändring loggas.
    msg := null;
    if zeus_autonomi_niva(p, 'bygg') <> 'B' or zeus_autonomi_niva(p, 'utskick') <> 'A' then
      msg := 'utgångsnivåerna är fel';
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                               prognos_sek, prognos_min)
      select p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'godkand', 9, 11 from generate_series(1, 9);
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'B' then msg := 'nio leveranser höjde nivån'; end if;
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                               prognos_sek, prognos_min)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'godkand', 9, 11);
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'C'
         or not exists (select 1 from zeus_sjalvandring where project_id = p and vad = 'autonomi' and fran = 'B' and till = 'C') then
        msg := 'tio leveranser inom 25 % höjde inte till C eller loggades inte';
      end if;
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'fel', 'budget');
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'B' then msg := 'budgetöverskridande sänkte inte'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_sjalvandring_angra((select max(id) from zeus_sjalvandring where project_id = p));
      perform zeus_autonomi_las(p, 'bygg', 'A', true);
      perform set_config('request.jwt.claims', '', true);
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'fel', 'budget');
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'A' or not (select last from zeus_autonomi where project_id = p and uppgiftstyp = 'bygg') then
        msg := 'ägarens lås gäller inte';
      elsif not exists (select 1 from zeus_sjalvandring where project_id = p and angrad_at is not null) then
        msg := 'ångra markerades inte';
      end if;
    end if;
    test := 'autonomitrappan: B för byggen, 10 godkända inom 25 % höjer, budget sänker, ägaren låser och ångrar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Beslutsformatet: högst 5 rader, rekommendation, risk och alternativ krävs.
    msg := null;
    begin
      perform zeus_agarbeslut_skapa_v2(jsonb_build_object('rubrik', 'Prov 203', 'forklaring', E'1\n2\n3\n4\n5\n6',
        'rekommendation', 'Ja.', 'risk', 'Ingen.', 'alternativ', jsonb_build_array('Nej'), 'vid_ja', 'Görs.', 'vid_nej', 'Görs inte.'));
      msg := 'sex rader godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_agarbeslut_skapa_v2(jsonb_build_object('rubrik', 'Prov 203', 'forklaring', 'En rad förklaring.',
          'risk', 'Ingen.', 'alternativ', jsonb_build_array('Nej'), 'vid_ja', 'Görs.', 'vid_nej', 'Görs inte.'));
        msg := 'ett beslut utan rekommendation godtogs';
      exception when others then null;
      end;
    end if;
    test := 'beslutsformatet: högst 5 rader och rekommendation, risk och alternativ krävs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Det gamla modellbytet rör inte en förbedömd order; stoppvakten frågar inte om förbedömningens stopp.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    n := (select count(*) from zeus_byggorder_modellfel where order_id = o);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: delen bör delas' where id = tk;
    perform zeus_stoppvakt();
    if (select count(*) from zeus_byggorder_modellfel where order_id = o) <> n then
      msg := 'modellbytet sparade ett fel för en förbedömd order';
    elsif exists (select 1 from zeus_stoppvakt where task_id = tk) then
      msg := 'stoppvakten frågade om förbedömningens stopp';
    end if;
    test := 'det gamla modellbytet och stoppvakten lämnar förbedömningens stopp åt beslutet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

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

  -- 9. Rättigheter.
  test := 'rättigheter: ägaren läser, bara molnbygget sparar och loggar, bara ägaren låser och ångrar';
  ok := (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_byggorder_forbedomning'::regclass, 'zeus_forsok'::regclass,
                                                                     'zeus_autonomi'::regclass, 'zeus_sjalvandring'::regclass,
                                                                     'zeus_modell_formaga'::regclass))
    and has_table_privilege('authenticated', 'zeus_forsok', 'select')
    and not has_table_privilege('authenticated', 'zeus_forsok', 'insert')
    and not has_table_privilege('anon', 'zeus_autonomi', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_agarbeslut_skapa_v2(jsonb)', 'execute')
    and has_function_privilege('authenticated', 'zeus_autonomi_las(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_autonomi_las(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_forbedomning() from public, anon, authenticated;
grant execute on function zeus_selftest_forbedomning() to service_role;

create or replace function zeus_selftest_styrskydd()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ini uuid; m1 uuid; m2 uuid; pr uuid; fs uuid;
  h1 bigint; h2 bigint; fid bigint; kid bigint; rid bigint;
  n int;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 203: en normal del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Styrskydd självtest 203', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/203s')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 203: en del.');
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
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 12.5 where id = o;  -- 207: godkänd tid som ger 203:s tak 15 min
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. F37: taket följer med valet; ett tak stoppar med signatur, sparas i historiken och pausar med ett beslut.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not (v ->> 'bygg')::boolean or (v #>> '{tak,sek}')::numeric <> round(least((v ->> 'prognos_sek')::numeric * 1.5, 200), 2)
       or (v #>> '{tak,min}')::int <> 15 or (v #>> '{tak,steg}')::int <> 40 then
      msg := 'taket saknas eller är fel: ' || v::text;
    elsif zeus_felsignatur('Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 7 kr (tak 7 kr)') <> 'kostnadstak'
          or zeus_felsignatur('Bygget stoppades: Stoppad vid tidstak (15 min)') <> 'tidstak'
          or zeus_felsignatur('Bygget stoppades: Stoppad vid stegtak (40 steg)') <> 'stegtak'
          or zeus_felsignatur('Bygget stoppades: Skyddsregeln pengar blockerade leveransen') <> 'skyddsregel'
          or not zeus_forsok_underkant('fel', 'kostnadstak') or not zeus_forsok_underkant('fel', 'stegtak')
          or zeus_forsok_underkant('fel', 'tidstak') or zeus_forsok_underkant('fel', 'skyddsregel')
          or zeus_modell_fel('Bygget stoppades: Stoppad vid tidstak (15 min)')
          or not zeus_modell_fel('Bygget stoppades: Stoppad vid stegtak (40 steg)') then
      msg := 'takens felsignaturer eller trappans räkning är fel';
    else
      fid := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
               'minuter', 4, 'fel', 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 7,2 kr (tak 7,19 kr)',
               'steg', 12, 'verktyg', jsonb_build_object('read_file', 5, 'run', 3), 'version', 'abc123 zeus_projektbygge_v1'));
      if (select felsignatur from zeus_forsok where id = fid) <> 'kostnadstak'
         or (select tak_sek from zeus_forsok where id = fid) is distinct from (v #>> '{tak,sek}')::numeric
         or (select steg from zeus_forsok where id = fid) <> 12
         or (select verktyg ->> 'run' from zeus_forsok where id = fid) <> '3' then
        msg := 'körhistoriken saknar tak, steg eller verktyg';
      elsif not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                          and a.project_id = p and a.rekommendation is not null and jsonb_array_length(a.alternativ) = 3
                          and a.rubrik like 'Del 1 stoppad vid kostnadstak:%') then
        msg := 'kostnadstaket gav inget beslut i det nya formatet';
      end if;
    end if;
    test := 'F37: tak per körning (kostnad, tid, steg) stoppar med märkning och ett beslut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. F38: ägaren betygsätter och sparar som testfall; Zeus kan inte.
    msg := null;
    begin
      perform zeus_forsok_betygsatt(fid, 'ned', null, false);
      msg := 'molnbygget kunde betygsätta';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara ägaren%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_forsok_betygsatt(fid, 'ned', '', true);
      msg := coalesce(msg, 'testfall utan notering godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ett testfall behöver%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_forsok_betygsatt(fid, 'ned', 'Kostnaden sprang iväg; detta ska stoppas vid taket.', true);
    perform set_config('request.jwt.claims', '', true);
    if msg is null and not exists (select 1 from zeus_forsok where id = fid and betyg = 'ned' and testfall and roll = 'bygg'
                                     and betyg_notering like 'Kostnaden%') then
      msg := 'betyget sparades inte';
    end if;
    test := 'F38: körhistorik med roll, verktyg, version och ägarens betyg och testfall';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. F39: kriterierna; ett godkännande kräver att alla är uppfyllda; låsta kan inte ändras.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    kid := zeus_kriterium_satt(null, p, 'Sidan fungerar på 375 px bredd utan horisontell rullning.', true);
    begin
      perform zeus_kriterium_satt((select min(id) from zeus_kriterier where last), null, 'Ändrad låst text för test.', false);
      msg := 'ett låst kriterium ändrades';
    exception when others then
      if sqlerrm not like 'zeus_spärr: kriteriet finns inte eller är låst%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_kontext(tk);
    if msg is null and (jsonb_array_length(v -> 'kriterier') <> (select count(*) from zeus_kriterier where aktiv and project_id is null) + 1
                        or not exists (select 1 from jsonb_array_elements(v -> 'kriterier') k where (k ->> 'nr')::bigint = kid)) then
      msg := 'kontexten saknar cellens kriterium';
    end if;
    begin
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'godkand', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
               'minuter', 3, 'kriterier', jsonb_build_array(jsonb_build_object('nr', kid, 'uppfyllt', false, 'motivering', 'rullar'))));
      msg := coalesce(msg, 'godkänt trots ett ouppfyllt kriterium');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ett godkännande kräver%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    test := 'F39: kriterier i klartext per cell; granskarens utslag sätter status';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. F36: de låsta reglerna träffar rätt och inte vardag; ägarens regel; träff i leveransen pausar med beslut.
    msg := null;
    select string_agg(namn, ',' order by namn) into msg from zeus_skyddsregler s where s.last and not (
      (s.namn = 'pengar' and 'curl https://api.stripe.com/v1/charges -d amount=100' ~* s.monster)
      or (s.namn = 'externa_meddelanden' and 'curl -X POST https://hooks.slack.com/services/T0/B0/x' ~* s.monster)
      or (s.namn = 'publicering' and 'npx vercel deploy --prod' ~* s.monster)
      or (s.namn = 'radering' and 'rm -rf / ' ~* s.monster and 'DROP TABLE users;' ~* s.monster)
      or (s.namn = 'hemlighet_i_svar' and 'const key = "sk-proj-abcdefghijklmnopqrstuvwxyz123456"' ~* s.monster));
    if msg is not null then
      msg := 'låsta regler träffar inte: ' || msg;
    elsif (select count(*) from zeus_skyddsregler where last) <> 5 then
      msg := 'det ska finnas fem låsta regler';
    elsif exists (select 1 from zeus_skyddsregler s, unnest(array['npm test', 'rm -rf node_modules', 'rm -rf dist/',
                    'class="desk-layout-container-wrapper-x"', 'box-shadow: 0 0 2px', 'git status', 'delete from cart where id = $1;',
                    'import Stripe from "stripe"']) t(x) where s.last and t.x ~* s.monster) then
      msg := 'en låst regel träffar vardaglig kod';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_skyddsregel_satt(jsonb_build_object('project_id', p, 'namn', 'trasig', 'beskrivning', 'Ett trasigt mönster.',
                                                       'plats', jsonb_build_array('output'), 'monster', '(abc', 'utfall', 'varna'));
      msg := coalesce(msg, 'ett ogiltigt mönster godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: mönstret är inte%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_skyddsregel_satt(jsonb_build_object('id', (select min(id) from zeus_skyddsregler where last), 'aktiv', false));
      msg := coalesce(msg, 'en låst regel stängdes av');
    exception when others then
      if sqlerrm not like 'zeus_spärr: regeln finns inte eller är låst%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    rid := zeus_skyddsregel_satt(jsonb_build_object('project_id', p, 'namn', 'inget_konkurrentnamn', 'beskrivning', 'Cellens egen regel: inget konkurrentnamn i koden.',
                                                    'plats', jsonb_build_array('output'), 'monster', 'konkurrent ab', 'utfall', 'varna'));
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_kontext(tk);
    if msg is null and jsonb_array_length(v -> 'skyddsregler') <> 6 then
      msg := 'kontexten ska ha de fem låsta och cellens egen regel';
    end if;
    n := zeus_skyddsbrott_logga(tk, jsonb_build_array(
      jsonb_build_object('regel_id', (select id from zeus_skyddsregler where namn = 'publicering' and last), 'plats', 'verktyg',
                         'kalla', 'run', 'utdrag', 'npx vercel [dolt]')));
    if msg is null and exists (select 1 from zeus_agarbeslut where fragat_av = 'skyddsregel' and project_id = p) then
      msg := 'ett nekat kommando ska inte ge ett beslut';
    end if;
    n := n + zeus_skyddsbrott_logga(tk, jsonb_build_array(
      jsonb_build_object('regel_id', rid, 'plats', 'output', 'kalla', 'diff', 'utdrag', 'namn: [dolt]'),
      jsonb_build_object('regel_id', (select id from zeus_skyddsregler where namn = 'hemlighet_i_svar' and last), 'plats', 'output',
                         'kalla', 'diff', 'utdrag', 'const key = "[dolt]"')));
    if msg is null and (n <> 3 or (select count(*) from zeus_skyddsbrott where task_id = tk) <> 3
                        or not exists (select 1 from zeus_agarbeslut where fragat_av = 'skyddsregel' and project_id = p
                                         and forklaring like 'Skyddsregeln hemlighet_i_svar (output)%')) then
      msg := 'träffarna loggades inte eller den blockerade leveransen gav inget beslut';
    end if;
    begin
      perform zeus_skyddsbrott_logga(tk, jsonb_build_array(jsonb_build_object('regel_id', rid, 'plats', 'verktyg')));
      msg := coalesce(msg, 'en träff på fel plats godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: okänd regel eller plats%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    test := 'F36: skyddsregler på input, verktyg och output; fem låsta; träffar loggas och blockerad leverans frågas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. F66: BRIEF först i kontexten, Zeus ändring loggas och kan ångras; en milstolpe i taget.
    msg := null;
    insert into zeus_initiativ (project_id, titel, hypotes) values (p, 'Första betalande kund', 'Team betalar för snabbare appar.')
    returning id into ini;
    insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium)
    values (ini, p, 'Landningssida', 'En sida som förklarar erbjudandet.', 'Färre än 1 % konverterar') returning id into m1;
    insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium)
    values (ini, p, 'Betalning', 'Kund kan betala.', 'Ingen betalar på 30 dagar') returning id into m2;
    perform zeus_initiativ_brief_satt(ini, 'Produkt: snabb intern app.', 'Teknik: statisk sida på Vercel.', 'Selftest 203: första BRIEF.');
    perform zeus_initiativ_brief_satt(ini, 'Produkt: ändrad.', 'Teknik: ändrad.', 'Selftest 203: andra BRIEF.');
    perform zeus_milstolpe_bygg(m1, true);
    begin
      perform zeus_milstolpe_bygg(m2, true);
      msg := 'två milstolpar byggdes samtidigt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: initiativet bygger redan%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    v := zeus_byggorder_kontext(tk);
    if msg is null and (v #>> '{brief,produkt}' <> 'Produkt: ändrad.' or v #>> '{brief,milstolpe}' not like 'Landningssida:%') then
      msg := 'kontexten saknar BRIEF eller milstolpen: ' || coalesce(v ->> 'brief', 'null');
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_sjalvandring_angra((select max(id) from zeus_sjalvandring where vad = 'kontext' and nyckel = 'brief:' || ini));
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select brief_produkt from zeus_initiativ where id = ini) <> 'Produkt: snabb intern app.' then
      msg := 'ångra återställde inte BRIEF';
    end if;
    update zeus_milstolpar set status = 'nadd', bevis_kalla = 'selftest' where id = m1;
    perform zeus_milstolpe_bygg(m2, true);
    if msg is null and (select i_bygg from zeus_milstolpar where id = m1) then
      msg := 'en nådd milstolpe stod kvar i bygg';
    end if;
    test := 'F66: BRIEF med produkt och teknik i kontexten, självändring som kan ångras, en milstolpe i taget';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. F63: Planera går ett steg i taget; inget byggs före ägarens ja.
    msg := null;
    pr := zeus_protokoll_starta(p, 'planera', 'Betalflödet', ini);
    begin
      perform zeus_protokoll_steg(pr, 'godkannande', '{}'::jsonb);
      msg := 'protokollet hoppade över ett steg';
    exception when others then
      if sqlerrm not like 'zeus_spärr: protokollet går ett steg i taget%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_protokoll_steg(pr, 'milstolpar', jsonb_build_object('intervju', 'Kund vill betala med kort.'));
    v := zeus_protokoll_steg(pr, 'godkannande', jsonb_build_object('milstolpar', jsonb_build_array('Kort', 'Kvitto')));
    perform set_config('zeus.byggorder_fn', '1', true);
    begin
      insert into zeus_byggorder select (jsonb_populate_record(null::zeus_byggorder, to_jsonb(x) || jsonb_build_object('id', gen_random_uuid()))).*
        from zeus_byggorder x where x.id = o;
      msg := coalesce(msg, 'en byggorder skapades före godkännandet');
    exception when others then
      if sqlerrm not like 'zeus_spärr: projektets planering är inte godkänd%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    begin
      perform zeus_protokoll_steg(pr, 'teknisk_plan', '{}'::jsonb);
      msg := coalesce(msg, 'teknisk plan utan ägarens ja');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägaren har inte godkänt%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara((v ->> 'beslut')::uuid, 'ja', 'Selftest 203');
    perform set_config('request.jwt.claims', '', true);
    perform zeus_protokoll_steg(pr, 'teknisk_plan', '{}'::jsonb);
    perform zeus_protokoll_steg(pr, 'bygg', jsonb_build_object('teknisk_plan', repeat('Stripe Checkout via servern, kvitto per e-post. ', 2)));
    if msg is null and (select status from zeus_protokoll where id = pr) <> 'klar' then
      msg := 'planeringen avslutades inte';
    end if;
    test := 'F63: Planera (intervju, milstolpar, godkännande, teknisk plan, bygg); inget byggs före ja';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. F64: Felsök: en fix per hypotes, aldrig samma fix två gånger.
    msg := null;
    fs := zeus_protokoll_starta(p, 'felsok', 'Bygget stannar vid tidstaket', null);
    perform zeus_protokoll_steg(fs, 'undersok', jsonb_build_object('intervju', 'Del 4 stannar efter 15 minuter.'));
    begin
      perform zeus_protokoll_steg(fs, 'hypoteser', '{}'::jsonb);
      msg := 'hypoteser utan undersökning';
    exception when others then
      if sqlerrm not like 'zeus_spärr: undersökningen saknas%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_protokoll_steg(fs, 'hypoteser', jsonb_build_object('undersokning', 'Loggen visar en lång mätning i sista steget.'));
    h1 := zeus_protokoll_hypotes_ny(fs, 'Mätningen tar för lång tid i containern.', 'Kör mätningen ensam och mät tiden.');
    h2 := zeus_protokoll_hypotes_ny(fs, 'Installationen körs om i varje varv.', 'Räkna installationer i loggen.');
    begin
      perform zeus_protokoll_hypotes_ny(fs, '  mätningen tar  för lång tid i containern. ', 'Samma hypotes igen.');
      msg := coalesce(msg, 'samma hypotes lades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: hypotesen finns redan%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_protokoll_fix(h1, 'Lägg mätningen i en egen del.', 'avfardad', null, 'Tiden var densamma.');
    begin
      perform zeus_protokoll_fix(h1, 'Kör mätningen med färre iterationer.', 'bekraftad', null, null);
      msg := coalesce(msg, 'en hypotes prövades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: hypotesen är redan prövad%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_protokoll_fix(h2, 'lägg mätningen i en egen del.', 'bekraftad', null, null);
      msg := coalesce(msg, 'samma fix prövades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: samma fix har redan prövats%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_protokoll_fix(h2, 'Cacha node_modules mellan varven.', 'bekraftad', null, 'Installationen körs en gång.');
    perform zeus_protokoll_steg(fs, 'klar', '{}'::jsonb);
    if msg is null and (select status || '/' || steg from zeus_protokoll where id = fs) <> 'klar/klar' then
      msg := 'felsökningen avslutades inte';
    end if;
    test := 'F64: Felsök (intervju, undersök, hypoteser, en fix per hypotes; samma fix aldrig två gånger)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. F69: skärmdumpar i orderns mapp i en privat lagring, eller en markering.
    msg := null;
    n := zeus_bevis_logga(tk, jsonb_build_array(
      jsonb_build_object('slag', 'skarmdump', 'fas', 'efter', 'enhet', 'mobil', 'tema', 'mork',
                         'sokvag', p || '/' || o || '/efter-mobil-mork.png', 'url', 'https://exempel.vercel.app/'),
      jsonb_build_object('slag', 'saknas', 'fas', 'fore', 'orsak', 'Projektet har ingen webbadress ännu.')));
    begin
      perform zeus_bevis_logga(tk, jsonb_build_array(jsonb_build_object('slag', 'skarmdump', 'fas', 'efter', 'enhet', 'mobil',
        'tema', 'mork', 'sokvag', gen_random_uuid() || '/' || o || '/x.png')));
      msg := 'en skärmdump utanför orderns mapp godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: skärmdumpen ligger utanför%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if msg is null and (n <> 2 or not exists (select 1 from storage.buckets where id = 'zeus-bevis' and not public)) then
      msg := 'bevisen loggades inte eller lagringen är inte privat';
    end if;
    test := 'F69: skärmdumpar som bevis i privat lagring, med markering när de saknas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'styrskydd: oväntat fel'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 9. Rättigheter.
  test := 'rättigheter: ägaren läser och ändrar regler, kriterier och betyg; bara molnbygget loggar';
  ok := (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_kriterier'::regclass, 'zeus_skyddsregler'::regclass,
           'zeus_skyddsbrott'::regclass, 'zeus_protokoll'::regclass, 'zeus_protokoll_hypotes'::regclass, 'zeus_bevis'::regclass))
    and has_table_privilege('authenticated', 'zeus_skyddsbrott', 'select')
    and not has_table_privilege('authenticated', 'zeus_skyddsregler', 'insert')
    and not has_table_privilege('authenticated', 'zeus_kriterier', 'update')
    and not has_table_privilege('anon', 'zeus_bevis', 'select')
    and has_function_privilege('authenticated', 'zeus_forsok_betygsatt(bigint,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_betygsatt(bigint,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_kriterium_satt(bigint,uuid,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_skyddsregel_satt(jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_skyddsbrott_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bevis_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_kontext(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_protokoll_steg(uuid,text,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_kontext(uuid)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_styrskydd() from public, anon, authenticated;
grant execute on function zeus_selftest_styrskydd() to service_role;

create or replace function zeus_selftest_tak_golv()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid;
  t1 numeric; t2 numeric; kvar numeric;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 205: en del med för låg prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Regeln: 1,5 × prognosen utan historik, minst golvet, aldrig mer än det som är kvar.
  test := 'taket: 1,5 × prognosen, minst golvet, högst det som är kvar';
  ok := (zeus_forsok_tak(6.52, 117.56, gen_random_uuid()) ->> 'sek')::numeric = 9.78
    and (zeus_forsok_tak(null, 40, gen_random_uuid()) ->> 'sek')::numeric = 40
    and (zeus_forsok_tak(6.52, 5, gen_random_uuid()) ->> 'sek')::numeric = 5
    and zeus_forsok_tak_golv(gen_random_uuid()) = 0;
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
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Takgolv självtest 205', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/205')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 205: en del.');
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
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;  -- 207: tiden är godkänd
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Första försöket: 1,5 × prognosen. Det stoppas vid taket; nästa försök får minst dubbla kostnaden.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    t1 := (v #>> '{tak,sek}')::numeric;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 7, 'steg', 19, 'fel', 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde ' || t1 || ' kr (tak ' || t1 || ' kr)'));
    -- Försöket kostade lite mer än taket (det sista anropet överskrider), som Del 4: 10,05 kr mot 9,78 kr.
    update zeus_forsok set kostnad_sek = t1 + 0.27 where order_id = o and felsignatur = 'kostnadstak';
    v2 := zeus_byggorder_forbedomning_spara(tk, bed);
    t2 := (v2 #>> '{tak,sek}')::numeric;
    kvar := zeus_byggorder_kvar_sek(o);
    if not (v ->> 'bygg')::boolean or t1 <> round(least((v ->> 'prognos_sek')::numeric * 1.5, 200), 2) then
      msg := 'första taket är inte 1,5 × prognosen: ' || v::text;
    elsif not (v2 ->> 'bygg')::boolean then
      msg := 'andra försöket byggdes inte: ' || v2::text;
    elsif t2 <> round(least(greatest((v2 ->> 'prognos_sek')::numeric * 1.5, 2 * (t1 + 0.27)), kvar), 2) or t2 < 2 * t1 then
      msg := 'andra taket följer inte golvet: ' || t2 || ' (första ' || t1 || ')';
    end if;
    test := 'ett försök som stoppats vid kostnadstaket ger nästa försök minst dubbla kostnaden som tak';
    ok := msg is null; detalj := coalesce(msg, t1 || ' kr → ' || t2 || ' kr'); return next;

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

  -- 3. Rättigheter.
  test := 'rättigheter: API-rollerna når inte golvet eller taket; bara molnbygget sparar förbedömningen';
  ok := not has_function_privilege('authenticated', 'zeus_forsok_tak_golv(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_tak(numeric,numeric,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute');
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_tak_golv() from public, anon, authenticated;
grant execute on function zeus_selftest_tak_golv() to service_role;

-- ================================================================ 6. självtest
-- Kör: select * from zeus_selftest_tidsestimat();  Allt rullas tillbaka.
create or replace function zeus_selftest_tidsestimat()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid; b uuid;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'hog', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 207: en mätning som tar tid.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Mätbänk', 'mal', 'Mät motorn vid stor graf.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('bench/'), 'uppskattad_sek', 20));
begin
  test := 'taket för tiden: godkänd tid plus 20 %, högst 200 min; utan godkänd tid 30 min för molnet';
  ok := zeus_tid_tak_min(25) = 30 and zeus_tid_tak_min(180) = 200 and zeus_tid_tak_min(null) is null
    and zeus_moln_order_timeout_min(gen_random_uuid()) = 30 and zeus_moln_korning_timeout_min(gen_random_uuid()) = 30;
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
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Tidsestimat självtest 207', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/207')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 207: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Mätbänk', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- Ett tidigare försök stoppades vid tidstaket: 15 min för 24 av 40 steg. Väntad tid blir 25 min, inte modellens 8.
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
             'minuter', 15, 'steg', 24, 'fel', 'Bygget stoppades: Stoppad vid tidstak (15 min)'));
    if zeus_forsok_tid_prognos(o, 8) <> 25 then
      msg := 'väntad tid är inte 25 min: ' || zeus_forsok_tid_prognos(o, 8);
    end if;
    -- Utan godkänd tid byggs inget; Zeus frågar med rekommendation.
    if msg is null then
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      select t.agarbeslut_id into b from zeus_tidsbeslut t where t.order_id = o;
      if (v ->> 'bygg')::boolean then
        msg := 'delen byggdes utan godkänd tid: ' || v::text;
      elsif b is null or not exists (select 1 from zeus_agarbeslut a where a.id = b and a.fragat_av = 'tidsestimat'
                                       and a.status = 'vantar' and a.forklaring like 'Rekommendation: Ja – godkänn 25 min.%') then
        msg := 'ingen fråga om tiden med rekommendation';
      end if;
    end if;
    -- Ägarens ja: tiden sparas och frågan är verkställd; nästa förbedömning bygger med taket 30 min.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'ja', 'Selftest 207');
      perform set_config('request.jwt.claims', '', true);
      if (select godkand_min from zeus_byggorder where id = o) is distinct from 25
         or (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then
        msg := 'ja verkställdes inte: ' || coalesce((select resultat from zeus_agarbeslut where id = b), 'inget resultat');
      else
        v2 := zeus_byggorder_forbedomning_spara(tk, bed);
        if not (v2 ->> 'bygg')::boolean or (v2 #>> '{tak,min}')::numeric <> 30 or (v2 ->> 'prognos_min')::numeric <> 25 then
          msg := 'delen byggdes inte med den godkända tiden: ' || v2::text;
        elsif zeus_moln_order_timeout_min(o) <> 45 then
          msg := 'molnets tidsgräns är inte 45 min: ' || zeus_moln_order_timeout_min(o);
        end if;
      end if;
    end if;
    test := 'utan godkänd tid frågar Zeus; ägarens ja sparar tiden och delen byggs med taket';
    ok := msg is null; detalj := coalesce(msg, '25 min → tak 30 min, molnet 45 min'); return next;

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

  test := 'rättigheter: bara ägaren läser tidsbesluten; API-rollerna når inte prognosen, taket eller triggern';
  ok := not has_table_privilege('anon', 'zeus_tidsbeslut', 'select')
    and not has_table_privilege('authenticated', 'zeus_tidsbeslut', 'insert')
    and not has_function_privilege('authenticated', 'zeus_forsok_tid_prognos(uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_tidsbeslut_svar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_korning_timeout_min(uuid)', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_tidsestimat() from public, anon, authenticated;
grant execute on function zeus_selftest_tidsestimat() to service_role;
