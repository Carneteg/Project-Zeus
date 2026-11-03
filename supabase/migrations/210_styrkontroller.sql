-- 210: ägarens fyra kontroller (styrningsgrinden C). Tobias krav: ägaren ska kunna korrigera riktning,
-- överstyra ett beslut (med orsak och spårbar historik), pausa efter ett säkert checkpoint och ångra eller
-- återställa till senast verifierade version av kod, plan eller autonomi. En överstyrning skriver aldrig över
-- historik: den läggs till och ersätter, och det som Zeus gjorde ligger kvar orört.
--
-- 1. zeus_overstyrningar: en rad per kontroll (riktning, overstyr, paus, aterstall) med källa, från, till,
--    orsak (minst 10 tecken), vem och när. Raderna ändras och tas aldrig bort (triggern
--    zeus_overstyrningar_guard); bara ersatt_av och resultat (kvittot) sätts, en gång var. Bara ägaren läser
--    (RLS is_admin, och tidslinjen).
-- 2. zeus_riktning_korrigera(projekt, instruktion): ägarens instruktion läggs först i 189:s planeringsuppdrag
--    ([TEXTLÄGE] [BYGGPLAN <projekt>], zeus_byggplan_planeringsmal), så att Zeus föreslår en ny planversion
--    (zeus_byggplan_ur_uppdrag, oförändrad) som ägaren godkänner. Den godkända planen gäller tills dess; inget
--    byggs på den nya riktningen före ja.
-- 3. zeus_beslut_overstyr(kalla, id, nytt, orsak), kalla forbedomning eller byggorder: ägarens val (leverantor och
--    modell, godkand_min, dela) loggas med från (förbedömningens eller orderns val) och till (ägarens hela val,
--    sammanslaget med ett tidigare). zeus_byggorder_agarval(order) läser det gällande valet för ordern eller en
--    föregående order i samma del (rättningar ärver). zeus_byggorder_forbedomning_spara är 207:s funktion,
--    kopierad i sin helhet; tillägget är att ägarens modell väljs i stället för trappans billigaste (budget, tak,
--    anropbarhet och granskare från en annan leverantör kontrolleras som förut), att ägarens dela gäller före
--    modellens, och att ägarens godkända tid gäller utan ny fråga. Förbedömningarna och försöken ligger kvar
--    orörda; nästa förbedömning blir en ny rad med ägarens val (val.agarval).
-- 4. zeus_projekt_pausa_checkpoint(projekt) och zeus_projekt_ateruppta(projekt): pausen lagras i en egen tabell,
--    zeus_projekt_paus (lage pausar, pausad eller aktiv, och fasen före pausen). board_projects.status och
--    fasen ändras först när inget pågår (ingen order som byggs eller granskas, ingen molnkörning som är begärd
--    eller startad, inget projektuppdrag som är taget eller körs): då blir status pausad (fas Pausat, som 081 och
--    208 redan läser). Medan projektet pausar får zeus_byggorder_nasta (185) ingen ny order,
--    zeus_moln_nasta_bygge (190) väljer ingen order i projektet, zeus_projekt_dispatch (143) lägger inget lokalt
--    projektuppdrag, zeus_moln_nasta_uppdrag (174) väljer inget uppdrag i projektet och stoppvakten (208) frågar
--    inte om det; alla fem är kopierade i sin helhet med ett villkor till. Triggrar på zeus_byggorder,
--    zeus_moln_korningar och agent_tasks gör pausen klar när det sista pågående blir klart; stoppvakten gör det
--    också i sitt svep.
--    Väntande uppdrag avbryts inte (081:s pausa avbryter dem, vilket stoppar en planerad order). Återuppta
--    sätter status aktiv och fasen tillbaka och ger nästa order.
-- 5. zeus_aterstall_forhandsvisa(projekt, typ, mal) och zeus_aterstall(projekt, typ, mal, orsak):
--    kod: målet måste vara verifierad_sha (209) för en godkänd order i projektet. En begäran läggs i
--    zeus_kod_aterstallningar; molnet (cloud/aterstall.py) skapar en gren från main, tar målets träd i en ny
--    commit och öppnar en PR. Aldrig force-push, aldrig direkt mot main. Molnet hämtar begäran med
--    zeus_kod_aterstallning_ta() och lämnar kvittot med zeus_kod_aterstallning_klar(id, utfall).
--    plan: en ersatt plan blir ett nytt förslag (ny rad och version, samma delar); de gamla raderna ändras inte
--    och ägarens ja krävs som för andra planer (en fråga i beslutskön med byggplan_id).
--    autonomi: Zeus senaste självändring av nivån ångras med zeus_sjalvandring_angra (203).
--    Varje återställning loggas i zeus_overstyrningar med kvittot i resultat.
-- 6. zeus_projekt_tidslinje är 209:s funktion, kopierad i sin helhet, med steg-typen overstyrning.
-- 7. zeus_selftest_styrkontroller().
--
-- Inga befintliga data ändras: tre nya tabeller, nya funktioner och triggrar, och sju ersatta funktioner.
-- Kör: select * from zeus_selftest_styrkontroller();

-- ================================================================ 1. överstyrningarna

create table if not exists zeus_overstyrningar (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects(id),
  kontroll text not null check (kontroll in ('riktning', 'overstyr', 'paus', 'aterstall')),
  kalla text not null check (kalla ~ '^[a-z_]{2,40}$'),
  kalla_id text check (kalla_id is null or length(kalla_id) between 1 and 100),
  order_id uuid references zeus_byggorder(id),
  fran jsonb not null default '{}'::jsonb check (jsonb_typeof(fran) = 'object' and length(fran::text) <= 20000),
  till jsonb not null default '{}'::jsonb check (jsonb_typeof(till) = 'object' and length(till::text) <= 20000),
  orsak text not null check (length(btrim(orsak)) between 10 and 2000),
  skapad_at timestamptz not null default now(),
  skapad_av text not null check (length(skapad_av) between 1 and 200),
  ersatt_av bigint references zeus_overstyrningar(id),
  resultat jsonb check (resultat is null or (jsonb_typeof(resultat) = 'object' and length(resultat::text) <= 20000)),
  check (ersatt_av is null or ersatt_av <> id)
);
create index if not exists zeus_overstyrningar_projekt on zeus_overstyrningar (project_id, skapad_at);
create index if not exists zeus_overstyrningar_order on zeus_overstyrningar (order_id) where order_id is not null;
comment on table zeus_overstyrningar is
  'Ägarens kontroller (210): riktning, överstyrning, paus och återställning med från, till och orsak. Läggs bara till; ersatt_av och resultat sätts en gång. Tas aldrig bort.';
alter table zeus_overstyrningar enable row level security;
drop policy if exists zeus_overstyrningar_agaren_laser on zeus_overstyrningar;
create policy zeus_overstyrningar_agaren_laser on zeus_overstyrningar for select to authenticated using (public.is_admin());
revoke all on zeus_overstyrningar from public, anon, authenticated, service_role;
grant select on zeus_overstyrningar to authenticated;

create or replace function zeus_overstyrningar_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op in ('DELETE', 'TRUNCATE') then
    raise exception 'zeus_spärr: en överstyrning tas aldrig bort; historiken skrivs aldrig över';
  end if;
  if coalesce(current_setting('zeus.overstyrning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: överstyrningar skrivs bara av ägarens kontroller (210)';
  end if;
  if tg_op = 'INSERT' then
    new.skapad_at := now();
    new.ersatt_av := null;
    return new;
  end if;
  if (new.id, new.project_id, new.kontroll, new.kalla, new.kalla_id, new.order_id, new.fran, new.till, new.orsak,
      new.skapad_at, new.skapad_av)
     is distinct from (old.id, old.project_id, old.kontroll, old.kalla, old.kalla_id, old.order_id, old.fran, old.till,
                       old.orsak, old.skapad_at, old.skapad_av) then
    raise exception 'zeus_spärr: en överstyrning ändras aldrig; gör en ny som ersätter den';
  end if;
  if old.ersatt_av is not null and new.ersatt_av is distinct from old.ersatt_av then
    raise exception 'zeus_spärr: en överstyrning ersätts bara en gång';
  end if;
  if old.resultat is not null and new.resultat is distinct from old.resultat then
    raise exception 'zeus_spärr: kvittot på en överstyrning sätts bara en gång';
  end if;
  return new;
end $$;
revoke all on function zeus_overstyrningar_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_overstyrningar_guard on zeus_overstyrningar;
create trigger zeus_overstyrningar_guard before insert or update or delete on zeus_overstyrningar
  for each row execute function zeus_overstyrningar_guard();
drop trigger if exists zeus_overstyrningar_guard_truncate on zeus_overstyrningar;
create trigger zeus_overstyrningar_guard_truncate before truncate on zeus_overstyrningar
  for each statement execute function zeus_overstyrningar_guard();

-- Internt: en ny rad (och kvittot om det redan finns), ett kvitto, eller att en rad ersätts av en nyare.
create or replace function zeus_overstyrning_logga(p_projekt uuid, p_kontroll text, p_kalla text, p_kalla_id text,
                                                   p_order uuid, p_fran jsonb, p_till jsonb, p_orsak text, p_resultat jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  v_id bigint;
begin
  perform set_config('zeus.overstyrning_fn', '1', true);
  insert into zeus_overstyrningar (project_id, kontroll, kalla, kalla_id, order_id, fran, till, orsak, skapad_av, resultat)
  values (p_projekt, p_kontroll, p_kalla, p_kalla_id, p_order, coalesce(p_fran, '{}'::jsonb), coalesce(p_till, '{}'::jsonb),
          btrim(p_orsak), left(coalesce(zeus_owner_actor(), 'ägaren'), 200), p_resultat)
  returning id into v_id;
  perform set_config('zeus.overstyrning_fn', '', true);
  return v_id;
end $$;

create or replace function zeus_overstyrning_kvitto(p_id bigint, p_resultat jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.overstyrning_fn', '1', true);
  update zeus_overstyrningar set resultat = p_resultat where id = p_id and resultat is null;
  perform set_config('zeus.overstyrning_fn', '', true);
end $$;

create or replace function zeus_overstyrning_ersatt(p_id bigint, p_ny bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.overstyrning_fn', '1', true);
  update zeus_overstyrningar set ersatt_av = p_ny where id = p_id and ersatt_av is null and id <> p_ny;
  perform set_config('zeus.overstyrning_fn', '', true);
end $$;

revoke all on function zeus_overstyrning_logga(uuid, text, text, text, uuid, jsonb, jsonb, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_overstyrning_kvitto(bigint, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_overstyrning_ersatt(bigint, bigint) from public, anon, authenticated, service_role;

create or replace function zeus_overstyrning_orsak(p_orsak text)
returns text language plpgsql immutable set search_path = public as $$
declare
  v text := btrim(regexp_replace(coalesce(p_orsak, ''), '[[:cntrl:]]+', ' ', 'g'));
begin
  if length(v) < 10 or length(v) > 2000 then
    raise exception 'zeus_spärr: orsaken måste vara 10–2 000 tecken';
  end if;
  return v;
end $$;
revoke all on function zeus_overstyrning_orsak(text) from public, anon, authenticated, service_role;

-- ================================================================ 2. riktningen

create or replace function zeus_riktning_korrigera(p_projekt uuid, p_instruktion text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_instr text;
  pl zeus_byggplaner;
  v_prefix text := '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || '] ';
  v_mal text;
  v_task uuid;
  v_id bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren korrigerar ett projekts riktning';
  end if;
  v_instr := zeus_overstyrning_orsak(p_instruktion);
  if not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                  where p.id = p_projekt and p.status = 'aktiv' and m.budget_bygge_sek > 0) then
    raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like v_prefix || '%'
               and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    raise exception 'zeus_spärr: ett planeringsuppdrag för projektet pågår redan; svara på dess förslag först';
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
  v_mal := zeus_byggplan_planeringsmal(p_projekt);
  if v_mal is null or left(v_mal, length(v_prefix)) <> v_prefix then
    raise exception 'zeus_spärr: planeringsuppdraget kunde inte skrivas';
  end if;
  v_mal := v_prefix || 'ÄGARENS RIKTNING (gäller före allt annat nedan): ' || v_instr
           || E'\nFöreslå en ny version av byggplanen som följer riktningen. Inget byggs på den förrän ägaren har sagt ja.'
           || E'\n\n' || substr(v_mal, length(v_prefix) + 1);
  insert into agent_tasks (goal, workspace_id)
  values (v_mal, (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_task;
  v_id := zeus_overstyrning_logga(p_projekt, 'riktning', 'byggplan', pl.id::text, null,
    case when pl.id is null then jsonb_build_object('plan', null)
         else jsonb_build_object('plan_id', pl.id, 'version', pl.version, 'delar', jsonb_array_length(pl.delar),
                                 'total_sek', pl.total_sek) end,
    jsonb_build_object('instruktion', v_instr, 'uppdrag', v_task),
    v_instr,
    jsonb_build_object('status', 'planering_lagd', 'uppdrag', v_task,
                       'nasta_steg', 'Zeus föreslår en ny planversion; den gäller först efter ägarens ja.'));
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'byggplan_planering', jsonb_build_object('project_id', p_projekt, 'via', 'riktning', 'overstyrning', v_id));
  return jsonb_build_object('overstyrning_id', v_id, 'project_id', p_projekt, 'uppdrag', v_task,
                            'galler_nu', pl.id, 'status', 'planering_lagd');
end $$;

-- ================================================================ 3. överstyrning av ett beslut

-- Ägarens gällande val för ordern, eller för en föregående order i samma del (rättningar ärver valet).
create or replace function zeus_byggorder_agarval(p_order uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with recursive kedja (id, djup) as (
    select p_order, 0
    union all
    select o.foregaende, k.djup + 1
      from kedja k join zeus_byggorder o on o.id = k.id
     where o.foregaende is not null and k.djup < 50)
  select s.till || jsonb_build_object('overstyrning_id', s.id)
    from zeus_overstyrningar s join kedja k on k.id = s.order_id
   where s.kontroll = 'overstyr' and s.ersatt_av is null
   order by k.djup, s.id desc
   limit 1
$$;
revoke all on function zeus_byggorder_agarval(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_beslut_overstyr(p_kalla text, p_id text, p_nytt jsonb, p_orsak text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  fb zeus_byggorder_forbedomning;
  v_orsak text;
  v_nytt jsonb := '{}'::jsonb;
  v_fore jsonb;
  v_fran jsonb;
  v_till jsonb;
  v_id bigint;
  k text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren överstyr ett beslut';
  end if;
  v_orsak := zeus_overstyrning_orsak(p_orsak);
  if coalesce(p_kalla, '') not in ('forbedomning', 'byggorder') then
    raise exception 'zeus_spärr: bara en förbedömning eller en byggorder kan överstyras';
  end if;
  if jsonb_typeof(p_nytt) is distinct from 'object' or p_nytt = '{}'::jsonb then
    raise exception 'zeus_spärr: ange minst ett nytt val (leverantor och modell, godkand_min eller dela)';
  end if;
  for k in select jsonb_object_keys(p_nytt) loop
    if k not in ('leverantor', 'modell', 'godkand_min', 'dela') then
      raise exception 'zeus_spärr: okänt val %', left(k, 40);
    end if;
  end loop;
  if (p_nytt ? 'leverantor') <> (p_nytt ? 'modell') then
    raise exception 'zeus_spärr: leverantor och modell anges tillsammans';
  end if;
  if p_nytt ? 'modell' then
    if jsonb_typeof(p_nytt -> 'modell') <> 'string' or jsonb_typeof(p_nytt -> 'leverantor') <> 'string'
       or not exists (select 1 from zeus_modell_formaga f where f.vag = 'api'
                        and f.provider = p_nytt ->> 'leverantor' and f.model = p_nytt ->> 'modell') then
      raise exception 'zeus_spärr: modellen finns inte bland de modeller som Zeus bygger med';
    end if;
    v_nytt := v_nytt || jsonb_build_object('leverantor', p_nytt ->> 'leverantor', 'modell', p_nytt ->> 'modell');
  end if;
  if p_nytt ? 'godkand_min' then
    if jsonb_typeof(p_nytt -> 'godkand_min') <> 'number' or (p_nytt ->> 'godkand_min')::numeric not between 1 and 180 then
      raise exception 'zeus_spärr: godkand_min måste vara 1–180 minuter';
    end if;
    v_nytt := v_nytt || jsonb_build_object('godkand_min', ceil((p_nytt ->> 'godkand_min')::numeric));
  end if;
  if p_nytt ? 'dela' then
    if jsonb_typeof(p_nytt -> 'dela') <> 'boolean' then
      raise exception 'zeus_spärr: dela är sant eller falskt';
    end if;
    v_nytt := v_nytt || jsonb_build_object('dela', (p_nytt ->> 'dela')::boolean);
  end if;

  if p_kalla = 'forbedomning' then
    if coalesce(p_id, '') !~ '^[1-9][0-9]{0,17}$' then
      raise exception 'zeus_spärr: förbedömningen finns inte';
    end if;
    select * into fb from zeus_byggorder_forbedomning where id = p_id::bigint;
    if fb.id is null then
      raise exception 'zeus_spärr: förbedömningen finns inte';
    end if;
    select * into o from zeus_byggorder where id = fb.order_id for update;
    v_fran := jsonb_build_object('forbedomning_id', fb.id, 'bygg', fb.bygg,
                                 'leverantor', fb.val ->> 'leverantor', 'modell', fb.val ->> 'modell',
                                 'val', (fb.val ->> 'leverantor') || '/' || (fb.val ->> 'modell'),
                                 'niva', fb.val -> 'niva', 'dela', fb.dela, 'minuter', fb.minuter,
                                 'orsak', left(fb.val ->> 'orsak', 300), 'motivering', left(fb.motivering, 300));
  else
    if coalesce(p_id, '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'zeus_spärr: ordern finns inte';
    end if;
    select * into o from zeus_byggorder where id = p_id::uuid for update;
    v_fran := jsonb_build_object('leverantor', o.bygg_leverantor, 'modell', o.bygg_modell,
                                 'val', o.bygg_leverantor || '/' || o.bygg_modell, 'godkand_min', o.godkand_min,
                                 'valmotivering', left(o.valmotivering, 300));
  end if;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if o.status = 'godkand' then
    raise exception 'zeus_spärr: delen är redan godkänd; det finns inget nästa försök att styra';
  end if;
  -- Ett tidigare val av ägaren för ordern slås ihop med det nya och ersätts; det skrivs aldrig över.
  v_fore := zeus_byggorder_agarval(o.id);
  v_till := coalesce(v_fore - 'overstyrning_id', '{}'::jsonb) || v_nytt;
  v_fran := v_fran || jsonb_build_object('status', o.status, 'del_nr', o.del_nr, 'agarval_fore', v_fore);
  if v_nytt ? 'godkand_min' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_nytt ->> 'godkand_min')::numeric where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  v_id := zeus_overstyrning_logga(o.project_id, 'overstyr', p_kalla, p_id, o.id, v_fran, v_till, v_orsak,
    jsonb_build_object('status', 'galler', 'order_id', o.id, 'del_nr', o.del_nr,
                       'galler_fran', 'nästa förbedömning och nästa försök på delen'));
  if (v_fore ->> 'overstyrning_id') is not null then
    perform zeus_overstyrning_ersatt((v_fore ->> 'overstyrning_id')::bigint, v_id);
  end if;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'beslut_overstyrt', jsonb_build_object('order', o.id, 'overstyrning', v_id, 'kalla', p_kalla, 'till', v_till));
  return jsonb_build_object('overstyrning_id', v_id, 'order_id', o.id, 'fran', v_fran, 'till', v_till,
                            'ersatter', v_fore -> 'overstyrning_id');
end $$;

-- ================================================================ förbedömningen (207:s funktion, 210: ägarens val)
-- Kopierad i sin helhet från 207. Tillägget (märkt 210): zeus_byggorder_agarval läses; ägarens modell väljs i
-- stället för trappans steg, ägarens dela gäller före modellens, och ägarens godkända tid gäller utan ny fråga.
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
  v_agar jsonb;  -- 210: ägarens val för ordern (zeus_beslut_overstyr), annars null
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  -- 210: ägarens val gäller före Zeus eget. En godkänd tid från ägaren följer med till en rättningsorder.
  v_agar := zeus_byggorder_agarval(o.id);
  if (v_agar ->> 'godkand_min') is not null and o.godkand_min is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_agar ->> 'godkand_min')::numeric where id = o.id returning * into o;
    perform set_config('zeus.byggorder_fn', '', true);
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

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva then
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and v_steg > 3 then
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  else
    if v_agar ->> 'modell' is not null then
      -- 210: ägarens modell, om den kan anropas. Trappan och billigaste valet styr inte; budget, tak och
      -- granskare från en annan leverantör kontrolleras som för Zeus eget val.
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.provider = v_agar ->> 'leverantor' and f.model = v_agar ->> 'modell'
         and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model);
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
    end if;
    if k.model is null then
      v_orsak := case when v_agar ->> 'modell' is not null
                      then 'Ägarens val (210) ' || (v_agar ->> 'leverantor') || '/' || (v_agar ->> 'modell') || ' kan inte anropas.'
                      else 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.' end;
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
    if o.godkand_min is null or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null) then  -- 210: ägarens tid gäller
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
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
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

-- ================================================================ 4. paus vid säkert checkpoint

create table if not exists zeus_projekt_paus (
  project_id uuid primary key references board_projects(id),
  lage text not null check (lage in ('pausar', 'pausad', 'aktiv')),
  fas_fore text not null,
  begard_at timestamptz not null default now(),
  pausad_at timestamptz,
  upptagen_at timestamptz,
  overstyrning_id bigint references zeus_overstyrningar(id)
);
comment on table zeus_projekt_paus is
  'Ägarens paus vid säkert checkpoint (210): pausar tills inget pågår, sedan pausad (board_projects.status pausad), aktiv efter återuppta. fas_fore är fasen som återställs. Historiken ligger i zeus_overstyrningar.';
alter table zeus_projekt_paus enable row level security;
drop policy if exists zeus_projekt_paus_agaren_laser on zeus_projekt_paus;
create policy zeus_projekt_paus_agaren_laser on zeus_projekt_paus for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_paus from public, anon, authenticated, service_role;
grant select on zeus_projekt_paus to authenticated;

create or replace function zeus_projekt_paus_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en paus tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.paus_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: pausen ändras bara av ägarens kontroller (210)';
  end if;
  return new;
end $$;
revoke all on function zeus_projekt_paus_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_projekt_paus_guard on zeus_projekt_paus;
create trigger zeus_projekt_paus_guard before insert or update or delete on zeus_projekt_paus
  for each row execute function zeus_projekt_paus_guard();

-- Pausar eller är pausat med 210 (en paus som 081:s återstart har hävt räknas inte).
create or replace function zeus_projekt_pausar(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_projekt_paus z join board_projects b on b.id = z.project_id
                  where z.project_id = p_projekt
                    and (z.lage = 'pausar' or (z.lage = 'pausad' and b.status = 'pausad')))
$$;

-- Det som pågår i projektet och får bli klart innan pausen träder i kraft.
create or replace function zeus_projekt_pagaende(p_projekt uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'ordrar', (select coalesce(jsonb_agg(jsonb_build_object('order_id', o.id, 'del_nr', o.del_nr, 'status', o.status) order by o.del_nr), '[]'::jsonb)
                 from zeus_byggorder o where o.project_id = p_projekt and o.status in ('byggs', 'granskas')),
    'korningar', (select count(*) from zeus_moln_korningar k
                    left join zeus_byggorder o on o.id = k.byggorder_id
                    left join agent_tasks x on x.id = k.task_id
                   where k.status in ('begard', 'startad') and (o.project_id = p_projekt or x.projekt_id = p_projekt)),
    'uppdrag', (select count(*) from agent_tasks x where x.projekt_id = p_projekt and x.status in ('claimed', 'running')))
$$;

create or replace function zeus_projekt_pagar(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select jsonb_array_length(v -> 'ordrar') > 0 or (v ->> 'korningar')::int > 0 or (v ->> 'uppdrag')::int > 0
    from (select zeus_projekt_pagaende(p_projekt) as v) x
$$;

-- När inget pågår blir ett projekt som pausar pausat. Returnerar läget.
create or replace function zeus_projekt_paus_slutfor(p_projekt uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  z zeus_projekt_paus;
begin
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if z.lage is distinct from 'pausar' then
    return z.lage;
  end if;
  if zeus_projekt_pagar(p_projekt) then
    return 'pausar';
  end if;
  update board_projects set status = 'pausad' where id = p_projekt and status = 'aktiv';
  perform set_config('zeus.paus_fn', '1', true);
  update zeus_projekt_paus set lage = 'pausad', pausad_at = now() where project_id = p_projekt;
  perform set_config('zeus.paus_fn', '', true);
  perform zeus_overstyrning_kvitto(z.overstyrning_id, jsonb_build_object(
    'status', 'pausad', 'pausad_at', now(),
    'checkpoint', (select jsonb_build_object('order_id', o.id, 'del_nr', o.del_nr, 'status', o.status)
                     from zeus_byggorder o where o.project_id = p_projekt order by o.uppdaterad_at desc, o.created_at desc limit 1)));
  insert into agent_events (event_type, data)
  values ('projekt_pausat_checkpoint', jsonb_build_object('project_id', p_projekt, 'overstyrning', z.overstyrning_id));
  return 'pausad';
end $$;

create or replace function zeus_projekt_pausa_checkpoint(p_projekt uuid, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  bp board_projects;
  z zeus_projekt_paus;
  v_orsak text;
  v_pagar jsonb;
  v_id bigint;
  v_lage text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren pausar ett projekt';
  end if;
  v_orsak := zeus_overstyrning_orsak(coalesce(nullif(btrim(p_orsak), ''), 'Ägaren pausar projektet vid nästa säkra checkpoint.'));
  select * into bp from board_projects where id = p_projekt for update;
  if bp.id is null or not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte eller har inget mandat';
  end if;
  if bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') then
    raise exception 'zeus_spärr: projektet är inte aktivt (status %, fas %)', bp.status, bp.phase;
  end if;
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if z.lage = 'pausar' then
    raise exception 'zeus_spärr: projektet pausas redan vid nästa säkra checkpoint';
  end if;
  v_pagar := zeus_projekt_pagaende(p_projekt);
  v_id := zeus_overstyrning_logga(p_projekt, 'paus', 'projekt', p_projekt::text, null,
    jsonb_build_object('lage', 'aktiv', 'status', bp.status, 'fas', bp.phase),
    jsonb_build_object('lage', 'pausad', 'via', 'pausar', 'pagaende', v_pagar),
    v_orsak, null);
  perform set_config('zeus.paus_fn', '1', true);
  insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at, overstyrning_id)
  values (p_projekt, 'pausar', bp.phase, now(), v_id)
  on conflict (project_id) do update
    set lage = 'pausar', fas_fore = excluded.fas_fore, begard_at = excluded.begard_at, pausad_at = null,
        upptagen_at = null, overstyrning_id = excluded.overstyrning_id;
  perform set_config('zeus.paus_fn', '', true);
  v_lage := zeus_projekt_paus_slutfor(p_projekt);  -- pausad direkt om inget pågår
  return jsonb_build_object('overstyrning_id', v_id, 'project_id', p_projekt, 'lage', v_lage, 'pagaende', v_pagar);
end $$;

create or replace function zeus_projekt_ateruppta(p_projekt uuid, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  bp board_projects;
  z zeus_projekt_paus;
  v_orsak text;
  v_order uuid;
  v_id bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren återupptar ett projekt';
  end if;
  v_orsak := zeus_overstyrning_orsak(coalesce(nullif(btrim(p_orsak), ''), 'Ägaren återupptar projektet efter pausen.'));
  select * into bp from board_projects where id = p_projekt for update;
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if bp.id is null or z.project_id is null or not (z.lage = 'pausar' or (z.lage = 'pausad' and bp.status = 'pausad')) then
    raise exception 'zeus_spärr: projektet är inte pausat med zeus_projekt_pausa_checkpoint';
  end if;
  if z.lage = 'pausad' then
    update board_projects set status = 'aktiv', phase = z.fas_fore where id = p_projekt;
  end if;
  perform set_config('zeus.paus_fn', '1', true);
  update zeus_projekt_paus set lage = 'aktiv', upptagen_at = now() where project_id = p_projekt;
  perform set_config('zeus.paus_fn', '', true);
  -- En paus som aldrig hann träda i kraft får sitt kvitto här.
  perform zeus_overstyrning_kvitto(z.overstyrning_id, jsonb_build_object('status', 'avbruten', 'av', 'ateruppta'));
  v_order := zeus_byggorder_nasta(p_projekt);
  v_id := zeus_overstyrning_logga(p_projekt, 'paus', 'projekt', p_projekt::text, null,
    jsonb_build_object('lage', z.lage, 'status', bp.status, 'fas', bp.phase, 'paus', z.overstyrning_id),
    jsonb_build_object('lage', 'aktiv', 'status', 'aktiv', 'fas', case when z.lage = 'pausad' then z.fas_fore else bp.phase end),
    v_orsak,
    jsonb_build_object('status', 'aktiv', 'nasta_order', v_order));
  return jsonb_build_object('overstyrning_id', v_id, 'project_id', p_projekt, 'lage', 'aktiv', 'nasta_order', v_order);
end $$;

-- Triggrarna: när det sista pågående i ett projekt som pausar blir klart blir projektet pausat. Ett fel här
-- får aldrig stoppa bygget eller molnet; det loggas och stoppvaktens svep försöker igen.
create or replace function zeus_projekt_paus_folj()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_p uuid;
begin
  if tg_table_name = 'zeus_byggorder' then
    v_p := new.project_id;
  elsif tg_table_name = 'zeus_moln_korningar' then
    v_p := coalesce((select o.project_id from zeus_byggorder o where o.id = new.byggorder_id),
                    (select x.projekt_id from agent_tasks x where x.id = new.task_id));
  else
    v_p := new.projekt_id;
  end if;
  if v_p is not null and zeus_projekt_pausar(v_p) then
    begin
      perform zeus_projekt_paus_slutfor(v_p);
    exception when others then
      insert into agent_events (event_type, data)
      values ('projekt_paus_fel', jsonb_build_object('project_id', v_p, 'fel', left(sqlerrm, 300)));
    end;
  end if;
  return null;
end $$;
revoke all on function zeus_projekt_paus_folj() from public, anon, authenticated, service_role;
drop trigger if exists zeus_projekt_paus_folj on zeus_byggorder;
create trigger zeus_projekt_paus_folj after update of status on zeus_byggorder
  for each row when (old.status in ('byggs', 'granskas') and new.status not in ('byggs', 'granskas'))
  execute function zeus_projekt_paus_folj();
drop trigger if exists zeus_projekt_paus_folj on zeus_moln_korningar;
create trigger zeus_projekt_paus_folj after update of status on zeus_moln_korningar
  for each row when (new.status in ('klar', 'misslyckad', 'avbruten') and old.status is distinct from new.status)
  execute function zeus_projekt_paus_folj();
drop trigger if exists zeus_projekt_paus_folj on agent_tasks;
create trigger zeus_projekt_paus_folj after update of status on agent_tasks
  for each row when (old.status in ('claimed', 'running') and new.status not in ('claimed', 'running') and new.projekt_id is not null)
  execute function zeus_projekt_paus_folj();

revoke all on function zeus_projekt_pausar(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_pagaende(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_pagar(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_paus_slutfor(uuid) from public, anon, authenticated, service_role;

-- 185:s funktion, kopierad i sin helhet; tillägget är att ett projekt som pausar inte får en ny order.
create or replace function zeus_byggorder_nasta(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_id uuid;
begin
  -- 210: ett projekt som pausas vid säkert checkpoint får ingen ny byggorder.
  if zeus_projekt_pausar(p_projekt) then
    return null;
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
  if pl.id is null then
    return null;
  end if;
  if exists (select 1 from zeus_byggorder where project_id = p_projekt
               and status in ('planerad', 'byggs', 'granskas', 'stoppad') and plan_id = pl.id) then
    return null;
  end if;
  select min((x ->> 'nr')::int) into v_nr
    from jsonb_array_elements(pl.delar) x
   where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
                       and o.del_nr = (x ->> 'nr')::int and o.status = 'godkand');
  if v_nr is null then
    return null;
  end if;
  select x into d from jsonb_array_elements(pl.delar) x where (x ->> 'nr')::int = v_nr;
  if (d ->> 'uppskattad_sek')::numeric > zeus_byggplan_kvar(p_projekt) then
    return null;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
  values (pl.id, p_projekt, v_nr, d ->> 'titel', d ->> 'mal',
          array(select jsonb_array_elements_text(d -> 'klart_nar')),
          array(select jsonb_array_elements_text(d -> 'sokvagar')),
          (d ->> 'uppskattad_sek')::numeric)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return v_id;
end $$;

revoke all on function zeus_byggorder_nasta(uuid) from public, anon, authenticated, service_role;

-- 190:s urval, kopierat i sin helhet; tillägget är att en order i ett projekt som pausar inte väljs.
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug)
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad'
    and not zeus_projekt_pausar(o.project_id)  -- 210: ingen ny körning när projektet pausas
    and o.bygg_modell is not null and o.granskare_modell is not null
    and zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
    and zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
    and case
          when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
          else t.status = 'pending'
               and not coalesce(t.i_felko, false)
               and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
               and not exists (select 1 from zeus_moln_korningar k
                                where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                                  and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                               where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                              '-infinity'::timestamptz))
        end
  order by o.created_at
  limit 1
$$;

revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;

-- 143:s schema för lokala projektuppdrag (081), kopierat i sin helhet; tillägget är att ett projekt som pausar
-- inte får ett nytt bygg- eller marknadsuppdrag.
create or replace function zeus_projekt_dispatch()
returns int language plpgsql security definer set search_path = public as $$
declare
  p record;
  n int := 0;
  v_vantar int;
  v_orsak jsonb;
  v_version int;
begin
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    return 0;
  end if;
  for p in select b.project_id, b.status from zeus_projektbyggen b
           join board_projects bp on bp.id = b.project_id where bp.status = 'aktiv'
            and not zeus_projekt_pausar(b.project_id) loop  -- 210: inget nytt uppdrag när projektet pausar
    v_vantar := zeus_projekt_tillagg_vantar(p.project_id);
    if zeus_projekt_uppdrag(p.project_id, case when p.status = 'klar' and v_vantar = 0 then 'marknad' else 'bygg' end) is not null then
      n := n + 1;
    elsif v_vantar > 0 then
      v_orsak := zeus_projekt_tillagg_vantar_pa(p.project_id);
      if v_orsak ->> 'kod' in ('mandat', 'budget') then
        v_version := (select max(version) from zeus_projekt_produktkrav where project_id = p.project_id);
        perform zeus_projekt_tillagg_handelse(i.tillagg_id, 'hinder', null, v_version, null, null,
                                              '[' || (v_orsak ->> 'kod') || '] ' || (v_orsak ->> 'forklaring'))
           from zeus_projekt_krav_innehall i
          where i.project_id = p.project_id and i.version = v_version
            and coalesce((zeus_projekt_tillagg_senaste(i.tillagg_id)).status, 'mottagen') in ('mottagen', 'hinder')
            and not exists (select 1 from zeus_projekt_tillagg_handelser h
                             where h.tillagg_id = i.tillagg_id and h.status = 'hinder' and h.kravversion = v_version
                               and h.hinder like '[' || (v_orsak ->> 'kod') || ']%');
      end if;
    end if;
  end loop;
  return n;
end $$;

revoke execute on function zeus_projekt_dispatch() from public, anon, authenticated, service_role;

-- 174:s urval av molnets uppdrag, kopierat i sin helhet; tillägget är att ett uppdrag i ett projekt som pausar
-- inte väljs.
create or replace function zeus_moln_nasta_uppdrag()
returns uuid language sql stable security definer set search_path = public as $$
  select t.id
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  cross join lateral (select id from agent_workers where name = 'zeus-cloud' and enabled limit 1) x
  where (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and not coalesce(t.i_felko, false)
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = 'zeus'
    and w.status = 'aktiv'
    and not (t.projekt_id is not null and zeus_projekt_pausar(t.projekt_id))  -- 210: inte i ett projekt som pausar
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
    and not (t.vantar_pa is not null and zeus_uppdrag_vantar(t.id))
    and not zeus_uppdrag_formaga_saknas(t.source, t.bygg_godkannande_id is not null or t.projekt_id is not null, x.id)
    and (zeus_parkerat_klart(t.id)
         or not exists (select 1 from zeus_moln_korningar k
                         where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                           and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                        where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                       '-infinity'::timestamptz)))
  order by t.created_at
  limit 1
$$;

revoke all on function zeus_moln_nasta_uppdrag() from public, anon, authenticated, service_role;

-- 208:s svep, kopierat i sin helhet; tilläggen (210) är att pauser blir klara i svepet och att delarna b) och c)
-- inte frågar om ett projekt som pausar.
create or replace function zeus_stoppvakt()
returns int language plpgsql security definer set search_path = public as $$
declare
  t record;
  p record;
  v_id uuid;
  v_n int := 0;
  v_timmar int := coalesce((zeus_installning('zeus.stoppvakt_timmar') #>> '{}')::int, 2);
  v_forsok int;
  v_orsak text;
  v_senast timestamptz;
  v_rek text;
  v_varfor text;
  v_mal text;
  v_delar int;
  v_klara int;
  v_plan text;
begin
  -- 210: en paus vid säkert checkpoint blir pausad när inget pågår längre (triggrarna gör det oftast först).
  for t in select z.project_id as id from zeus_projekt_paus z where z.lage = 'pausar' loop
    perform zeus_projekt_paus_slutfor(t.id);
  end loop;

  -- 206: uppdrag i felkön som hör till en ersatt byggplan avfärdas direkt. Planen gäller inte längre,
  -- så det finns inget att fråga om. Frågan som redan ligger i kön blir inaktuell nedan.
  for t in
    select x.id from agent_tasks x
      join zeus_byggorder o on o.task_id = x.id
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'ersatt'
     where x.i_felko and x.status = 'failed'
  loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = coalesce(felko_orsak, '') || ' Avfärdad av stoppvakten: delen hör till en ersatt byggplan.'
     where id = t.id and i_felko and status = 'failed';
    perform set_config('zeus.uppdrag_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'stoppvakt', 'orsak', 'ersatt_plan'));
  end loop;

  -- Frågor som inte längre gäller: uppdraget har lämnat felkön, eller projektet har rört sig.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Uppdraget hanterades på annat sätt (Kör igen eller Avfärda i felkön, eller av Zeus själv).'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'felko' and a.status = 'vantar'
     and not exists (select 1 from agent_tasks x where x.id = s.task_id and x.i_felko and x.status = 'failed'
                       and x.felko_at = s.felko_at);
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet rörde sig igen innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and (exists (select 1 from agent_tasks x where x.projekt_id = s.project_id and x.created_at > s.skapad_at)
          or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                      where o.project_id = s.project_id and k.begard_at > s.skapad_at));

  -- 208: en fråga om ett stillastående projekt gäller inte längre när projektet har pausats, i status eller fas.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet pausades eller avvecklades innan du svarade.'
    from zeus_stoppvakt s, board_projects bp
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and bp.id = s.project_id and (bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat')
                                   or zeus_projekt_pausar(bp.id));  -- 210: pausas vid säkert checkpoint
  -- 208: frågan "inget nästa steg" (c) gäller inte längre när projektet har fått en byggdel att arbeta på.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet fick ett nästa steg innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and s.order_id is null and a.status = 'vantar'
     and a.rubrik like 'Projektet har inget nästa steg:%'
     and exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                  where o.project_id = s.project_id and o.status in ('byggs', 'granskas', 'planerad'));

  -- a) Uppdrag som ligger kvar i felkön, båda arbetsytorna. Zeus egna försök syns i frågan.
  for t in
    select x.id, x.goal, x.error, x.felko_orsak, x.felko_at, x.cost_sek, x.projekt_id, w.slug as arbetsyta
      from agent_tasks x left join zeus_workspaces w on w.id = x.workspace_id
     where x.i_felko and x.status = 'failed' and x.felko_at is not null
       -- 203: förbedömningen, körningstaket och skyddsreglerna har redan frågat
       and coalesce(x.error, '') !~* '(Förbedömningen|Stoppad vid (kostnads|tids|steg)tak|Skyddsregeln)'
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = x.id and s.felko_at = x.felko_at)
     order by x.felko_at
     limit 20
  loop
    select count(*) into v_forsok from agent_events where task_id = t.id and event_type = 'sjalv_omforsok';
    -- 206: rekommendation och varför först, kort (Tobias 2026-11-02).
    v_mal := regexp_replace(regexp_replace(coalesce(t.goal, t.id::text), '^\[BYGGORDER [0-9a-f-]+\]\s*', ''), '\s+', ' ', 'g');
    if zeus_sjalv_fel(t.error) and v_forsok < 2 then
      v_rek := 'Ja – kör igen';
      v_varfor := 'Felet ser tillfälligt ut och Zeus har bara försökt ' || v_forsok || ' gång' || case when v_forsok = 1 then '' else 'er' end || '.';
    elsif zeus_sjalv_fel(t.error) then
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Zeus har själv försökt igen ' || v_forsok || ' gånger utan att lyckas.';
    else
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Felet ligger i uppdraget och försvinner inte av att köra igen. Svara ja bara om orsaken har rättats.';
    end if;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Zeus har stannat: ' || left(v_mal, 140), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_varfor
                 || chr(10) || 'Fel: ' || left(coalesce(t.error, 'inget felmeddelande'), 200)
                 || chr(10) || 'Kostnad hittills: ' || zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)::text || ' kr.', 4000),
            'Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.',
            'Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.',
            'stoppvakt', t.projekt_id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, task_id, felko_at, project_id)
    values ('felko', v_id, t.id, t.felko_at, t.projekt_id);
    v_n := v_n + 1;
  end loop;

  -- b) Aktiva projekt vars nästa byggdel inte har rört sig: en planerad order utan uppdrag i felkön.
  for p in
    select distinct on (bp.id) bp.id, bp.name, o.id as order_id, o.titel, o.del_nr, o.task_id, o.budget_sek,
           o.bygg_leverantor, o.bygg_modell, o.granskare_leverantor, o.granskare_modell, o.uppdaterad_at
      from board_projects bp
      join zeus_byggplaner pl on pl.project_id = bp.id and pl.status = 'godkand'
      join zeus_byggorder o on o.plan_id = pl.id and o.status = 'planerad'
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')  -- 208: fasen pausad eller avvecklad räknas som pausad
       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint
       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.id, o.del_nr
  loop
    v_senast := greatest(p.uppdaterad_at,
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x where x.projekt_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_orsak := zeus_stopp_orsak(p.order_id);
    v_rek := case
      when v_orsak like 'Nödstoppet%' then 'Nej – stäng av nödstoppet först'
      when v_orsak like 'Molnbyggen%' then 'Nej – slå på molnbyggen först'
      when v_orsak like 'Byggbudgeten%' then 'Nej – höj budgeten i Styrning först'
      else 'Ja – starta delen' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet står still: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_orsak
                 || chr(10) || 'Del ' || p.del_nr || ', "' || p.titel || '", har stått still sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.', 4000),
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, p.order_id);
    v_n := v_n + 1;
  end loop;

  -- c) 208: aktiva projekt utan nästa steg. Regeln: ett aktivt projekt har alltid ett körande uppdrag, en
  -- planerad körning eller en synlig blockerare. Saknas allt och har det varit så längre än gränsen, frågar
  -- stoppvakten. Ett projekt vars alla delar är klara har inget nästa steg att ta och frågas inte.
  for p in
    select bp.id, bp.name, bp.created_at
      from board_projects bp
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')
       and not zeus_projekt_pausar(bp.id)  -- 210
       -- ett uppdrag som väntar eller pågår, i projektet eller som planerar det (189)
       and not exists (select 1 from agent_tasks x
                        where (x.projekt_id = bp.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || bp.id || ']%')
                          and x.status in ('pending', 'claimed', 'running', 'waiting_approval'))
       -- en byggorder som byggs, granskas eller är planerad i en godkänd plan
       and not exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                        where o.project_id = bp.id and o.status in ('byggs', 'granskas', 'planerad'))
       -- en molnkörning som är begärd eller startad
       and not exists (select 1 from zeus_moln_korningar k
                         left join zeus_byggorder o on o.id = k.byggorder_id
                         left join agent_tasks x on x.id = k.task_id
                        where k.status in ('begard', 'startad') and (o.project_id = bp.id or x.projekt_id = bp.id))
       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
       -- högst en fråga per projekt och dygn, samma gräns som del b)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.created_at
     limit 20
  loop
    select coalesce(jsonb_array_length(pl.delar), 0),
           (select count(distinct o.del_nr) from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand')
      into v_delar, v_klara
      from zeus_byggplaner pl
     where pl.project_id = p.id and pl.status = 'godkand'
     order by pl.beslutad_at desc nulls last, pl.created_at desc limit 1;
    v_delar := coalesce(v_delar, 0); v_klara := coalesce(v_klara, 0);
    continue when v_delar > 0 and v_klara >= v_delar;
    v_senast := greatest(p.created_at,
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = p.id),
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x
        where x.projekt_id = p.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'),
      (select max(coalesce(b.verkstalld_at, b.besvarad_at, b.skapad_at)) from zeus_agarbeslut b where b.project_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_plan := case when v_delar = 0 then 'Projektet har ingen godkänd byggplan.'
                   else v_klara || ' av ' || v_delar || ' delar är klara, och nästa del har ingen byggorder.' end;
    v_rek := 'Ja – låt Zeus föreslå nästa del';
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet har inget nästa steg: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: projektet är aktivt men inget uppdrag körs, ingen del eller körning är planerad och ingen fråga väntar på dig sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.'
                 || chr(10) || v_plan
                 || chr(10) || 'Vill du inte fortsätta nu: svara nej och pausa projektet i cellens Styrning.', 4000),
            'Zeus lägger ett planeringsuppdrag som föreslår nästa del. Förslaget kommer som en ny fråga till dig.',
            'Inget görs nu. Pausa projektet i Styrning om det ska vila. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, null);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;

-- ================================================================ 5. återställning

create table if not exists zeus_kod_aterstallningar (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects(id),
  overstyrning_id bigint not null references zeus_overstyrningar(id),
  order_id uuid not null references zeus_byggorder(id),
  repo text not null check (repo ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$'),
  mal_sha text not null check (mal_sha ~ '^[0-9a-f]{40}$'),
  status text not null default 'begard' check (status in ('begard', 'pagar', 'klar', 'misslyckad')),
  gren text check (gren is null or gren ~ '^zeus/aterstall-[0-9]{1,18}$'),
  bas_sha text check (bas_sha is null or bas_sha ~ '^[0-9a-f]{40}$'),
  ny_sha text check (ny_sha is null or ny_sha ~ '^[0-9a-f]{40}$'),
  pr_nummer int check (pr_nummer is null or pr_nummer > 0),
  pr_url text check (pr_url is null or (pr_url ~ '^https://github\.com/[A-Za-z0-9._/-]+$' and length(pr_url) <= 300)),
  fel text check (fel is null or length(fel) <= 500),
  skapad_at timestamptz not null default now(),
  startad_at timestamptz,
  klar_at timestamptz,
  check ((status = 'klar') <= (pr_nummer is not null and ny_sha is not null))
);
create unique index if not exists zeus_kod_aterstallningar_en_aktiv on zeus_kod_aterstallningar (project_id)
  where status in ('begard', 'pagar');
comment on table zeus_kod_aterstallningar is
  'Ägarens återställning av ett projekts kod till en verifierad sha (210). Molnet gör en återställnings-PR i projektrepot: ny gren från main, målets träd i en ny commit; aldrig force-push, aldrig direkt mot main. Tas aldrig bort.';
alter table zeus_kod_aterstallningar enable row level security;
drop policy if exists zeus_kod_aterstallningar_agaren_laser on zeus_kod_aterstallningar;
create policy zeus_kod_aterstallningar_agaren_laser on zeus_kod_aterstallningar for select to authenticated using (public.is_admin());
revoke all on zeus_kod_aterstallningar from public, anon, authenticated, service_role;
grant select on zeus_kod_aterstallningar to authenticated;

create or replace function zeus_kod_aterstallning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en återställning tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.kod_aterstallning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: återställningar skrivs bara av ägarens kontroller och molnets kvitto (210)';
  end if;
  if tg_op = 'UPDATE' then
    if old.status in ('klar', 'misslyckad') then
      raise exception 'zeus_spärr: en avslutad återställning ändras aldrig';
    end if;
    if (new.id, new.project_id, new.overstyrning_id, new.order_id, new.repo, new.mal_sha, new.skapad_at)
       is distinct from (old.id, old.project_id, old.overstyrning_id, old.order_id, old.repo, old.mal_sha, old.skapad_at) then
      raise exception 'zeus_spärr: en återställnings mål ändras aldrig';
    end if;
  end if;
  return new;
end $$;
revoke all on function zeus_kod_aterstallning_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_kod_aterstallning_guard on zeus_kod_aterstallningar;
create trigger zeus_kod_aterstallning_guard before insert or update or delete on zeus_kod_aterstallningar
  for each row execute function zeus_kod_aterstallning_guard();

-- Vad en återställning skulle göra, och om den går (hinder). Delas av förhandsvisningen och återställningen.
create or replace function zeus_aterstall_kontroll(p_projekt uuid, p_typ text, p_mal text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  pl zeus_byggplaner;
  nu zeus_byggplaner;
  s zeus_sjalvandring;
  a zeus_autonomi;
  v_repo text;
  v_hinder text;
  v_kand jsonb;
  v_typ text;
  v_summa numeric;
  v_kvar numeric;
begin
  if not exists (select 1 from board_projects where id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if p_typ = 'kod' then
    select coalesce(jsonb_agg(jsonb_build_object('verifierad_sha', x.verifierad_sha, 'order_id', x.id, 'del_nr', x.del_nr,
                                                 'titel', left(x.titel, 200), 'pr_nummer', x.pr_nummer, 'godkand_at', x.uppdaterad_at)
                              order by x.uppdaterad_at desc), '[]'::jsonb)
      into v_kand
      from (select * from zeus_byggorder where project_id = p_projekt and status = 'godkand' and verifierad_sha is not null
             order by uppdaterad_at desc limit 20) x;
    select * into o from zeus_byggorder
     where project_id = p_projekt and status = 'godkand' and verifierad_sha is not null and verifierad_sha = p_mal
     order by uppdaterad_at desc limit 1;
    select i.repo into v_repo from zeus_projekt_infra i
     where i.project_id = p_projekt and i.status = 'klar' and i.repo <> 'Carneteg/zeus-produkter'
       and zeus_projekt_repo_giltigt(i.repo, i.slug);
    v_hinder := case
      when coalesce(p_mal, '') !~ '^[0-9a-f]{40}$' then 'målet är inte en sha med 40 tecken'
      when o.id is null then 'målet är inte en verifierad sha för en godkänd del i projektet'
      when v_repo is null then 'projektet har inget eget repo som är klart'
      when exists (select 1 from zeus_kod_aterstallningar k where k.project_id = p_projekt and k.status in ('begard', 'pagar'))
        then 'en återställning av koden pågår redan'
    end;
    return jsonb_build_object('typ', 'kod', 'giltig', v_hinder is null, 'hinder', v_hinder, 'mal', p_mal,
      'fran', jsonb_build_object('senast_verifierad', v_kand -> 0),
      'till', case when o.id is null then null else jsonb_build_object(
                'typ', 'kod', 'mal_sha', o.verifierad_sha, 'order_id', o.id, 'del_nr', o.del_nr, 'titel', left(o.titel, 200),
                'pr_nummer', o.pr_nummer, 'repo', v_repo,
                'sa_gors', 'Molnet skapar en gren från main, tar målets träd i en ny commit och öppnar en PR. Aldrig force-push, aldrig direkt mot main.') end,
      'kandidater', v_kand, '_order', o.id, '_repo', v_repo);
  elsif p_typ = 'plan' then
    select coalesce(jsonb_agg(jsonb_build_object('plan_id', x.id, 'version', x.version, 'delar', jsonb_array_length(x.delar),
                                                 'total_sek', x.total_sek, 'beslutad_at', x.beslutad_at) order by x.version desc), '[]'::jsonb)
      into v_kand
      from (select * from zeus_byggplaner where project_id = p_projekt and status = 'ersatt' order by version desc limit 20) x;
    if coalesce(p_mal, '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      select * into pl from zeus_byggplaner where id = p_mal::uuid and project_id = p_projekt;
    end if;
    select * into nu from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
    v_kvar := zeus_byggplan_kvar(p_projekt);
    if pl.id is not null then
      begin
        v_summa := zeus_byggplan_kontroll(pl.delar);
      exception when others then
        v_hinder := 'den ersatta planen klarar inte dagens kontroll: ' || left(sqlerrm, 200);
      end;
    end if;
    v_hinder := coalesce(v_hinder, case
      when pl.id is null then 'målet är inte en plan i projektet'
      when pl.status <> 'ersatt' then 'bara en ersatt plan kan återaktiveras (planen är ' || pl.status || ')'
      when v_summa > v_kvar then 'planen kostar ' || v_summa || ' kr men bara ' || round(v_kvar, 2) || ' kr återstår av byggbudgeten'
      when not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                        where p.id = p_projekt and m.budget_bygge_sek > 0) then 'projektet saknar byggbudget'
    end);
    return jsonb_build_object('typ', 'plan', 'giltig', v_hinder is null, 'hinder', v_hinder, 'mal', p_mal,
      'fran', case when nu.id is null then null else jsonb_build_object('plan_id', nu.id, 'version', nu.version,
                                                                        'delar', jsonb_array_length(nu.delar), 'total_sek', nu.total_sek) end,
      'till', case when pl.id is null then null else jsonb_build_object(
                'typ', 'plan', 'fran_plan_id', pl.id, 'fran_version', pl.version,
                'ny_version', (select coalesce(max(version), 0) + 1 from zeus_byggplaner where project_id = p_projekt),
                'delar', jsonb_array_length(pl.delar), 'total_sek', coalesce(v_summa, pl.total_sek), 'kvar_sek', round(v_kvar, 2),
                'sa_gors', 'Planen blir ett nytt förslag med samma delar; de gamla raderna ändras inte. Ägarens ja krävs som för andra planer.') end,
      'kandidater', v_kand);
  elsif p_typ = 'autonomi' then
    v_typ := coalesce(nullif(p_mal, ''), 'bygg');
    if v_typ !~ '^[a-z_-]{2,40}$' then
      return jsonb_build_object('typ', 'autonomi', 'giltig', false, 'hinder', 'okänd uppgiftstyp', 'mal', p_mal,
                                'fran', null, 'till', null, 'kandidater', '[]'::jsonb);
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('sjalvandring', x.id, 'fran', x.fran, 'till', x.till, 'skapad_at', x.skapad_at,
                                                 'motivering', left(x.motivering, 300)) order by x.id desc), '[]'::jsonb)
      into v_kand
      from (select * from zeus_sjalvandring where vad = 'autonomi' and project_id = p_projekt and nyckel = v_typ
               and angrad_at is null order by id desc limit 20) x;
    select * into s from zeus_sjalvandring where vad = 'autonomi' and project_id = p_projekt and nyckel = v_typ
       and angrad_at is null order by id desc limit 1;
    select * into a from zeus_autonomi where project_id = p_projekt and uppgiftstyp = v_typ;
    v_hinder := case
      when s.id is null then 'Zeus har inte ändrat nivån; den är ägarens eller standarden'
      when a.andrad_av = 'agaren' and a.andrad_at > s.skapad_at then 'ägaren har satt nivån efter Zeus senaste ändring'
      when s.fran is null or s.fran not in ('A', 'B', 'C') then 'självändringen saknar en tidigare nivå'
    end;
    return jsonb_build_object('typ', 'autonomi', 'giltig', v_hinder is null, 'hinder', v_hinder, 'mal', v_typ,
      'fran', jsonb_build_object('niva', zeus_autonomi_niva(p_projekt, v_typ), 'last', coalesce(a.last, false)),
      'till', case when s.id is null then null else jsonb_build_object('typ', 'autonomi', 'uppgiftstyp', v_typ, 'niva', s.fran,
                'sjalvandring', s.id, 'zeus_andrade', s.fran || ' → ' || s.till,
                'sa_gors', 'Zeus självändring ångras (zeus_sjalvandring_angra); nivån blir den som gällde före.') end,
      'kandidater', v_kand, '_sjalvandring', s.id);
  end if;
  raise exception 'zeus_spärr: typen är kod, plan eller autonomi';
end $$;
revoke all on function zeus_aterstall_kontroll(uuid, text, text) from public, anon, authenticated, service_role;

create or replace function zeus_aterstall_forhandsvisa(p_projekt uuid, p_typ text, p_mal text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren förhandsvisar en återställning';
  end if;
  return zeus_aterstall_kontroll(p_projekt, p_typ, p_mal) - '_order' - '_repo' - '_sjalvandring';
end $$;

create or replace function zeus_aterstall(p_projekt uuid, p_typ text, p_mal text, p_orsak text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_orsak text;
  kt jsonb;
  pl zeus_byggplaner;
  v_id bigint;
  v_rid bigint;
  v_version int;
  v_sha text;
  v_plan uuid;
  v_fraga uuid;
  v_namn text;
  v_svar jsonb;
  v_kvitto jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren återställer';
  end if;
  v_orsak := zeus_overstyrning_orsak(p_orsak);
  if coalesce(p_typ, '') not in ('kod', 'plan', 'autonomi') then
    raise exception 'zeus_spärr: typen är kod, plan eller autonomi';
  end if;
  kt := zeus_aterstall_kontroll(p_projekt, p_typ, p_mal);
  if not (kt ->> 'giltig')::boolean then
    raise exception 'zeus_spärr: %', kt ->> 'hinder';
  end if;

  if p_typ = 'kod' then
    v_id := zeus_overstyrning_logga(p_projekt, 'aterstall', 'kod', p_mal, (kt ->> '_order')::uuid,
      coalesce(kt -> 'fran', '{}'::jsonb), kt -> 'till', v_orsak, null);
    perform set_config('zeus.kod_aterstallning_fn', '1', true);
    insert into zeus_kod_aterstallningar (project_id, overstyrning_id, order_id, repo, mal_sha)
    values (p_projekt, v_id, (kt ->> '_order')::uuid, kt ->> '_repo', p_mal)
    returning id into v_rid;
    update zeus_kod_aterstallningar set gren = 'zeus/aterstall-' || v_rid where id = v_rid;
    perform set_config('zeus.kod_aterstallning_fn', '', true);
    insert into agent_events (event_type, data)
    values ('kod_aterstallning_begard', jsonb_build_object('project_id', p_projekt, 'aterstallning', v_rid, 'mal', p_mal, 'overstyrning', v_id));
    -- Kvittot (PR och ny sha) skrivs av molnet med zeus_kod_aterstallning_klar.
    return jsonb_build_object('overstyrning_id', v_id, 'typ', 'kod', 'aterstallning_id', v_rid, 'status', 'begard',
                              'gren', 'zeus/aterstall-' || v_rid, 'mal_sha', p_mal);
  elsif p_typ = 'plan' then
    select * into pl from zeus_byggplaner where id = p_mal::uuid;
    select coalesce(max(version), 0) + 1 into v_version from zeus_byggplaner where project_id = p_projekt;
    v_sha := encode(sha256(convert_to(p_projekt::text || '|' || v_version || '|' || pl.delar::text, 'UTF8')), 'hex');
    perform set_config('zeus.byggorder_fn', '1', true);
    -- Som zeus_byggplan_foresla (185): ett äldre förslag som inte har beslutats ersätts. Den godkända planen och
    -- den återaktiverade planen ändras inte.
    update zeus_byggplaner set status = 'ersatt', beslutad_at = now() where project_id = p_projekt and status = 'forslag';
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
    values (p_projekt, v_version, pl.delar, (kt #>> '{till,total_sek}')::numeric, v_sha,
            left('Återställd av ägaren från version ' || pl.version || ': ' || v_orsak, 2000))
    returning id into v_plan;
    perform set_config('zeus.byggorder_fn', '', true);
    select name into v_namn from board_projects where id = p_projekt;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, kostnad_sek, byggplan_id,
                                 rekommendation, risk, alternativ)
    values ('ovrigt',
            left('Godkänn byggplanen för ' || v_namn || ' (version ' || v_version || ', återställd från version ' || pl.version || ')', 200),
            left('Du återställde version ' || pl.version || ' som ett nytt förslag: ' || jsonb_array_length(pl.delar) || ' delar för totalt '
                 || (kt #>> '{till,total_sek}') || ' kr. Orsak: ' || v_orsak, 4000),
            'Planen godkänns i exakt den här versionen. Den godkända planen ersätts och Zeus ger första ordern.',
            'Planen avslås. Den godkända planen gäller som förut.',
            'agaren', p_projekt, (kt #>> '{till,total_sek}')::numeric, v_plan,
            'Ja – godkänn den återställda planen', 'Pågående delar i den godkända planen stoppas vid ja.',
            jsonb_build_array('Godkänn', 'Avslå'))
    returning id into v_fraga;
    v_kvitto := jsonb_build_object('status', 'forslag', 'plan_id', v_plan, 'version', v_version, 'sha256', v_sha,
                                   'fran_plan_id', pl.id, 'fran_version', pl.version, 'agarbeslut', v_fraga);
    v_id := zeus_overstyrning_logga(p_projekt, 'aterstall', 'plan', p_mal, null, coalesce(kt -> 'fran', '{}'::jsonb),
                                    kt -> 'till', v_orsak, v_kvitto);
    return jsonb_build_object('overstyrning_id', v_id, 'typ', 'plan') || v_kvitto;
  else
    v_svar := zeus_sjalvandring_angra((kt ->> '_sjalvandring')::bigint);
    v_kvitto := jsonb_build_object('status', 'klar', 'sjalvandring', kt -> '_sjalvandring', 'angrad', v_svar,
                                   'niva_nu', zeus_autonomi_niva(p_projekt, kt ->> 'mal'));
    v_id := zeus_overstyrning_logga(p_projekt, 'aterstall', 'sjalvandring', kt ->> '_sjalvandring', null,
                                    coalesce(kt -> 'fran', '{}'::jsonb), kt -> 'till', v_orsak, v_kvitto);
    return jsonb_build_object('overstyrning_id', v_id, 'typ', 'autonomi') || v_kvitto;
  end if;
end $$;

-- Molnet tar nästa återställning av kod (en åt gången, äldst först).
create or replace function zeus_kod_aterstallning_ta()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kod_aterstallningar;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet tar en återställning';
  end if;
  select * into k from zeus_kod_aterstallningar where status = 'begard' order by id limit 1 for update skip locked;
  if k.id is null then
    return null;
  end if;
  perform set_config('zeus.kod_aterstallning_fn', '1', true);
  update zeus_kod_aterstallningar set status = 'pagar', startad_at = now() where id = k.id;
  perform set_config('zeus.kod_aterstallning_fn', '', true);
  return jsonb_build_object('id', k.id, 'repo', k.repo, 'mal_sha', k.mal_sha, 'gren', k.gren, 'project_id', k.project_id,
                            'order_id', k.order_id,
                            'orsak', (select left(s.orsak, 500) from zeus_overstyrningar s where s.id = k.overstyrning_id));
end $$;

-- Molnets kvitto: PR, grenens bas (main) och den nya commiten, eller felet. Kvittot hamnar också i överstyrningen.
create or replace function zeus_kod_aterstallning_klar(p_id bigint, p_utfall jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kod_aterstallningar;
  v_ok boolean;
  v_kvitto jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet lämnar kvittot på en återställning';
  end if;
  select * into k from zeus_kod_aterstallningar where id = p_id for update;
  if k.id is null or k.status <> 'pagar' then
    raise exception 'zeus_spärr: återställningen pågår inte';
  end if;
  if jsonb_typeof(p_utfall -> 'ok') is distinct from 'boolean' then
    raise exception 'zeus_spärr: utfallet saknar ok';
  end if;
  v_ok := (p_utfall ->> 'ok')::boolean;
  if v_ok and (coalesce(p_utfall ->> 'pr_nummer', '') !~ '^[1-9][0-9]{0,8}$'
               or coalesce(p_utfall ->> 'ny_sha', '') !~ '^[0-9a-f]{40}$'
               or coalesce(p_utfall ->> 'bas_sha', '') !~ '^[0-9a-f]{40}$'
               or (p_utfall ->> 'pr_url' is not null and (p_utfall ->> 'pr_url' !~ '^https://github\.com/[A-Za-z0-9._/-]+$'
                                                          or length(p_utfall ->> 'pr_url') > 300))) then
    raise exception 'zeus_spärr: kvittot har fel format';
  end if;
  perform set_config('zeus.kod_aterstallning_fn', '1', true);
  update zeus_kod_aterstallningar
     set status = case when v_ok then 'klar' else 'misslyckad' end, klar_at = now(),
         pr_nummer = case when v_ok then (p_utfall ->> 'pr_nummer')::int end,
         pr_url = case when v_ok then p_utfall ->> 'pr_url' end,
         ny_sha = case when v_ok then p_utfall ->> 'ny_sha' end,
         bas_sha = case when coalesce(p_utfall ->> 'bas_sha', '') ~ '^[0-9a-f]{40}$' then p_utfall ->> 'bas_sha' end,
         fel = case when not v_ok then left(coalesce(p_utfall ->> 'fel', 'okänt fel'), 500) end
   where id = k.id
   returning * into k;
  perform set_config('zeus.kod_aterstallning_fn', '', true);
  v_kvitto := jsonb_build_object('status', k.status, 'aterstallning_id', k.id, 'gren', k.gren, 'pr_nummer', k.pr_nummer,
                                 'pr_url', k.pr_url, 'bas_sha', k.bas_sha, 'ny_sha', k.ny_sha, 'mal_sha', k.mal_sha, 'fel', k.fel);
  perform zeus_overstyrning_kvitto(k.overstyrning_id, v_kvitto);
  insert into agent_events (event_type, data) values ('kod_aterstallning_klar', v_kvitto || jsonb_build_object('project_id', k.project_id));
  return v_kvitto;
end $$;

revoke all on function zeus_riktning_korrigera(uuid, text) from public, anon, service_role;
grant execute on function zeus_riktning_korrigera(uuid, text) to authenticated;
revoke all on function zeus_beslut_overstyr(text, text, jsonb, text) from public, anon, service_role;
grant execute on function zeus_beslut_overstyr(text, text, jsonb, text) to authenticated;
revoke all on function zeus_projekt_pausa_checkpoint(uuid, text) from public, anon, service_role;
grant execute on function zeus_projekt_pausa_checkpoint(uuid, text) to authenticated;
revoke all on function zeus_projekt_ateruppta(uuid, text) from public, anon, service_role;
grant execute on function zeus_projekt_ateruppta(uuid, text) to authenticated;
revoke all on function zeus_aterstall_forhandsvisa(uuid, text, text) from public, anon, service_role;
grant execute on function zeus_aterstall_forhandsvisa(uuid, text, text) to authenticated;
revoke all on function zeus_aterstall(uuid, text, text, text) from public, anon, service_role;
grant execute on function zeus_aterstall(uuid, text, text, text) to authenticated;
revoke all on function zeus_kod_aterstallning_ta() from public, anon, authenticated;
grant execute on function zeus_kod_aterstallning_ta() to service_role;
revoke all on function zeus_kod_aterstallning_klar(bigint, jsonb) from public, anon, authenticated;
grant execute on function zeus_kod_aterstallning_klar(bigint, jsonb) to service_role;

-- ================================================================ 6. tidslinjen (209:s funktion, 210: överstyrningarna)
-- Kopierad i sin helhet från 209; tillägget är steg-typen overstyrning (ordning 5).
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

-- ================================================================ 7. självtest

create or replace function zeus_selftest_styrkontroller()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims text := '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  r jsonb; v1 jsonb; v2 jsonb;
  ide uuid; p uuid; o1 uuid; o2 uuid; tk uuid; tm uuid; tr uuid; plan1 uuid; plan2 uuid; plan3 uuid; plan4 uuid;
  fb1 bigint; ov1 bigint; ov2 bigint; rid bigint;
  tz uuid; v_moln uuid; n2 int; q uuid; tq uuid;
  n int; msg text; rad record; anrop text;
  fore text; fb1_fore text; plan1_fore text; fas text;
  py text; my text; bl text; bm text; gl text; gm text;
  sha1 text := repeat('c', 40);
  sha2 text := repeat('d', 40);
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 210: en del med en tydlig prognos.');
  v_delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar en rad.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('form.html'), 'uppskattad_sek', 5));
  v_delar2 jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Annan riktning', 'mal', 'En sida med en annan inriktning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('annan.html'), 'uppskattad_sek', 4));
begin
  begin
    -- Utgångsläge som i 209: ett projekt med en godkänd plan i två delar, ett eget repo och en byggorder med uppdrag.
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    delete from zeus_modell_budget where true;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Styrkontroller självtest 210', jsonb_build_object(
      'problem', 'Ägaren kan inte styra om Zeus när ett beslut är fel.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/210')),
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
    r := zeus_byggplan_foresla(p, v_delar, 'Selftest 210: två delar.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (a) Ett medvetet dåligt beslut: förbedömningen väljer en modell, försöket blir fel, ägaren överstyr.
    msg := null;
    v1 := zeus_byggorder_forbedomning_spara(tk, bed);
    if not coalesce((v1 ->> 'bygg')::boolean, false) then
      raise exception 'förbedömningen byggde inte: %', v1;
    end if;
    select max(id) into fb1 from zeus_byggorder_forbedomning where order_id = o1;
    select to_jsonb(f)::text into fb1_fore from zeus_byggorder_forbedomning f where f.id = fb1;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v1 ->> 'leverantor', 'modell', v1 ->> 'modell',
             'minuter', 4, 'steg', 5, 'fel', 'Bygget stoppades: CI är röd', 'sammanfattning', 'Fel modell för delen.'));
    select f.provider, f.model into py, my from zeus_modell_formaga f
     where f.vag = 'api' and f.niva >= 2 and zeus_modell_anropbar(f.provider, f.model)
       and (f.provider, f.model) is distinct from (v1 ->> 'leverantor', v1 ->> 'modell')
       and zeus_modell_valbar('koda-stor', f.provider, f.model)
       and exists (select 1 from zeus_routing x where x.provider = f.provider and x.model = f.model and x.klass in ('koda-liten', 'koda-stor'))
       and zeus_modell_prognos_tokens_sek(f.provider, f.model, 200000, 20000) <= 100
     order by (f.provider <> v1 ->> 'leverantor') desc, f.niva, f.provider, f.model
     limit 1;
    if my is null then
      raise exception 'ingen annan modell att överstyra till';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_beslut_overstyr('forbedomning', fb1::text, jsonb_build_object('leverantor', py, 'modell', my),
                              'Selftest 210: förbedömningens val var fel för delen.');
    ov1 := (r ->> 'overstyrning_id')::bigint;
    perform set_config('request.jwt.claims', '', true);
    v2 := zeus_byggorder_forbedomning_spara(tk, bed);
    if not coalesce((v2 ->> 'bygg')::boolean, false) or v2 ->> 'leverantor' <> py or v2 ->> 'modell' <> my
       or (v2 #>> '{agarval,overstyrning_id}')::bigint is distinct from ov1 then
      msg := 'nästa förbedömning följde inte ägarens val: ' || v2::text;
    elsif (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o1) <> py || '/' || my
          or (select valmotivering from zeus_byggorder where id = o1) not like 'Ägarens val (210, överstyrning ' || ov1 || ')%'
          or (select granskare_leverantor from zeus_byggorder where id = o1) = py then
      msg := 'ordern fick inte ägarens modell med en granskare från en annan leverantör';
    elsif (select to_jsonb(f)::text from zeus_byggorder_forbedomning f where f.id = fb1) <> fb1_fore
          or (select count(*) from zeus_byggorder_forbedomning where order_id = o1) <> 2
          or (select f.val ->> 'modell' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1) <> my then
      msg := 'förbedömningarnas historik ändrades eller saknar den nya raden';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      if not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'overstyrning' and z.kalla_id = ov1::text
                       and z.beslut #>> '{fran,modell}' = v1 ->> 'modell' and z.beslut #>> '{till,modell}' = my
                       and z.beslut ->> 'orsak' like 'Selftest 210%' and z.beslut ->> 'av' = 'agaren'
                       and z.atgard ->> 'roll' = 'agaren' and jsonb_typeof(z.mandat) = 'object') then
        msg := 'tidslinjen visar inte överstyrningen med från, till och orsak';
      end if;
      -- En andra överstyrning (tiden) slås ihop med modellen och ersätter den första; den första ändras inte i övrigt.
      r := zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('godkand_min', 90), 'Selftest 210: delen behöver mer tid.');
      ov2 := (r ->> 'overstyrning_id')::bigint;
      perform set_config('request.jwt.claims', '', true);
      if msg is null and ((select ersatt_av from zeus_overstyrningar where id = ov1) is distinct from ov2
                          or zeus_byggorder_agarval(o1) ->> 'modell' <> my or (zeus_byggorder_agarval(o1) ->> 'godkand_min')::numeric <> 90
                          or (select godkand_min from zeus_byggorder where id = o1) <> 90) then
        msg := 'den andra överstyrningen slogs inte ihop med den första eller ersatte den inte';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '(a) ett dåligt modellval överstyrs: nästa förbedömning följer ägaren, båda syns i historiken och tidslinjen';
    ok := msg is null; detalj := coalesce(msg, (v1 ->> 'leverantor') || '/' || (v1 ->> 'modell') || ' → ' || py || '/' || my); return next;

    -- (b) Append-only: ingen ändring och ingen radering, inte heller med funktionernas flagga.
    msg := null;
    select to_jsonb(s)::text into fore from zeus_overstyrningar s where s.id = ov1;
    -- Utan flaggan, och sedan med funktionernas flagga satt: varje försök nekas.
    for n in 1..2 loop
      perform set_config('zeus.overstyrning_fn', case when n = 2 then '1' else '' end, true);
      foreach anrop in array array[
        'update zeus_overstyrningar set orsak = ''Selftest 210: skriver över historiken.'' where id = ' || ov1,
        'update zeus_overstyrningar set till = ''{}''::jsonb where id = ' || ov1,
        'update zeus_overstyrningar set resultat = ''{"status": "annat"}''::jsonb where id = ' || ov1,
        'update zeus_overstyrningar set ersatt_av = null where id = ' || ov1,
        'delete from zeus_overstyrningar where id = ' || ov1] loop
        begin
          execute anrop;
          msg := coalesce(msg, 'godtogs (' || case when n = 2 then 'med flaggan' else 'utan flaggan' end || '): ' || anrop);
        exception when others then
          if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, 'fel spärr (' || sqlerrm || '): ' || anrop); end if;
        end;
      end loop;
    end loop;
    perform set_config('zeus.overstyrning_fn', '', true);
    if msg is null and (select to_jsonb(s)::text from zeus_overstyrningar s where s.id = ov1) <> fore then
      msg := 'överstyrningen ändrades';
    end if;
    test := '(b) append-only: en överstyrning kan inte ändras eller tas bort, och kvittot och ersatt_av sätts bara en gång';
    ok := msg is null; detalj := msg; return next;

    -- (c) Paus vid säkert checkpoint.
    msg := null;
    select phase into fas from board_projects where id = p;
    perform zeus_byggorder_starta(o1, tk);
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_projekt_pausa_checkpoint(p);
    perform set_config('request.jwt.claims', '', true);
    if r ->> 'lage' <> 'pausar' or (select status from board_projects where id = p) <> 'aktiv'
       or (select lage from zeus_projekt_paus where project_id = p) <> 'pausar' then
      msg := 'en pågående del gav inte läget pausar: ' || r::text;
    end if;
    -- Den pågående delen får bli klar; ingen ny order ges och projektet blir pausat.
    perform zeus_byggorder_inlamnad(o1, 4);
    r := zeus_byggorder_granskad(o1, true, 'Selftest 210: delen är klar och CI är grön.');
    if msg is null and (r ->> 'status' <> 'godkand' or r ->> 'nasta_order' is not null
                        or exists (select 1 from zeus_byggorder where project_id = p and del_nr = 2)) then
      msg := 'en ny order gavs fast projektet pausar: ' || r::text;
    elsif msg is null and ((select status || '/' || phase from board_projects where id = p) <> 'pausad/Pausat'
                           or (select lage from zeus_projekt_paus where project_id = p) <> 'pausad'
                           or (select s.resultat ->> 'status' from zeus_overstyrningar s
                                where s.project_id = p and s.kontroll = 'paus' order by s.id desc limit 1) <> 'pausad') then
      msg := 'projektet blev inte pausat när den pågående delen var klar';
    end if;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'godkand', 'leverantor', py, 'modell', my, 'minuter', 3, 'steg', 4,
             'pr_nummer', 21, 'head_sha', sha1));
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_projekt_ateruppta(p);
    perform set_config('request.jwt.claims', '', true);
    o2 := (r ->> 'nasta_order')::uuid;
    if msg is null and (o2 is null or (select status || '/' || phase from board_projects where id = p) <> 'aktiv/' || fas
                        or (select lage from zeus_projekt_paus where project_id = p) <> 'aktiv'
                        or (select del_nr from zeus_byggorder where id = o2) <> 2) then
      msg := 'återuppta gav inte aktiv status, fasen tillbaka och nästa order: ' || r::text;
    end if;
    -- Molnet: nästa order väljs, men inte medan projektet pausar, och stoppvakten gör inte pausen klar för tidigt.
    if msg is null then
      if (select bygg_modell from zeus_byggorder where id = o2) is null then
        select x.provider, x.model into bl, bm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
         where x.klass = 'koda-liten' and x.provider = any(w.tillatna_leverantorer) and zeus_modell_anropbar(x.provider, x.model)
         order by x.ordning limit 1;
        select x.provider, x.model into gl, gm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
         where x.klass = 'granska' and x.provider = any(w.tillatna_leverantorer) and x.provider <> bl
           and zeus_modell_anropbar(x.provider, x.model)
         order by x.ordning limit 1;
        perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 210: modellval för del 2.');
      end if;
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
      if zeus_moln_nasta_bygge() is distinct from o2 then
        msg := 'förutsättning: molnet väljer inte del 2 före pausen';
      end if;
    end if;
    if msg is null then
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
      values ('Selftest 210: ett marknadsuppdrag som körs', (select id from zeus_workspaces where slug = 'projekt'),
              'projekt', 1, p, 'marknad', 'running')
      returning id into tm;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_projekt_pausa_checkpoint(p, 'Selftest 210: vila medan marknadsuppdraget blir klart.');
      perform set_config('request.jwt.claims', '', true);
      perform zeus_stoppvakt();
      if r ->> 'lage' <> 'pausar' or zeus_moln_nasta_bygge() is not null or zeus_byggorder_nasta(p) is not null
         or (select lage from zeus_projekt_paus where project_id = p) <> 'pausar' then
        msg := 'molnet eller stoppvakten respekterade inte pausen: ' || r::text;
      end if;
      update agent_tasks set status = 'completed', result = 'Selftest 210: klart.' where id = tm;
      if msg is null and ((select lage from zeus_projekt_paus where project_id = p) <> 'pausad'
                          or (select status from board_projects where id = p) <> 'pausad') then
        msg := 'pausen blev inte klar när uppdraget blev klart';
      end if;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_projekt_ateruppta(p);
      perform set_config('request.jwt.claims', '', true);
      if msg is null and (zeus_moln_nasta_bygge() is distinct from o2 or r ->> 'nasta_order' is not null) then
        msg := 'efter återuppta väljer molnet inte del 2 igen: ' || r::text;
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
    end if;
    -- Varken ett lokalt projektuppdrag (081/143) eller molnets uppdragskörning (172/174) startar medan projektet
    -- pausar. Del 2 byggs (utan uppdrag), så pausen väntar; efter återuppta startar båda (kontrollen att provet biter).
    if msg is null then
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled' where id = tk and status = 'pending';
      update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_byggorder_starta(o2, null);
      select id into v_moln from agent_workers where name = 'zeus-cloud';
      if v_moln is null then
        insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
        returning id into v_moln;
      end if;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_projekt_pausa_checkpoint(p, 'Selftest 210: vila medan del 2 byggs.');
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'lage' <> 'pausar' then
        msg := 'del 2 som byggs gav inte läget pausar: ' || r::text;
      end if;
      -- Ett projekt i zeus-produkter (081, mandat publicera) som pausar medan en molnkörning är begärd.
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_skapa('Styrkontroller självtest 210 lokalt', jsonb_build_object(
        'problem', 'Ägaren kan inte pausa ett lokalt bygge.', 'malgrupp', 'Ägaren',
        'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/210b')),
        'konkurrenter', 'Inga', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
        'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
      ide := (r ->> 'ide_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                            1000, 0, 0, array['publicera']::text[], null, 0);
      q := (r ->> 'project_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = q;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, result)
      values ('[TEXTLÄGE] [PROJEKT] Selftest 210: ett klart bygguppdrag', (select id from zeus_workspaces where slug = 'projekt'),
              'projekt', 1, q, 'bygg', 'completed', 'Klart.')
      returning id into tq;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.moln_korning_fn', '1', true);
      update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov210'
       where status = 'startad';
      update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov210'
       where status = 'begard';
      insert into zeus_moln_korningar (task_id, forsok) values (tq, 0);
      perform set_config('zeus.moln_korning_fn', '', true);
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_projekt_pausa_checkpoint(q, 'Selftest 210: vila medan körningen blir klar.');
      perform set_config('request.jwt.claims', '', true);
      select count(*) into n from agent_tasks where projekt_id = q;
      perform zeus_projekt_dispatch();
      select count(*) into n2 from agent_tasks where projekt_id = q;
      if msg is null and (r ->> 'lage' <> 'pausar' or n2 <> n) then
        msg := 'ett lokalt projektuppdrag lades medan projektet pausar: ' || r::text;
      end if;
      -- Inga andra väntande zeus-uppdrag går före provets uppdrag i molnets kö.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, budget_sek, projekt_id, projekt_typ, status)
      values ('Selftest 210: ett molnuppdrag i projektet', (select id from zeus_workspaces where slug = 'zeus'), 1, p, 'bygg', 'pending')
      returning id into tz;
      perform set_config('zeus.projekt_fn', '', true);
      update agent_workers
         set enabled = true,
             capabilities = array(select distinct c from unnest(coalesce(capabilities, '{}') || array['board', 'cloud']
                                    || coalesce(zeus_uppdrag_kravd_formaga((select x.source from agent_tasks x where x.id = tz), true), 'cloud')) c)
       where id = v_moln;
      if msg is null and zeus_moln_nasta_uppdrag() is not distinct from tz then
        msg := 'molnet valde ett uppdrag i ett projekt som pausar';
      end if;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_ateruppta(p);
      perform set_config('request.jwt.claims', '', true);
      if msg is null and zeus_moln_nasta_uppdrag() is distinct from tz then
        msg := 'förutsättning: molnet väljer inte uppdraget efter återuppta';
      end if;
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'cancelled' where id = tz;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_ateruppta(q);
      perform set_config('request.jwt.claims', '', true);
      perform zeus_projekt_dispatch();
      if msg is null and (select count(*) from agent_tasks where projekt_id = q) <= n2 then
        msg := 'förutsättning: schemat lägger inget lokalt projektuppdrag efter återuppta';
      end if;
    end if;
    test := '(c) paus vid säkert checkpoint: pågående del blir klar, ingen ny order, molnkörning, molnuppdrag eller lokalt projektuppdrag startar, sedan pausad; återuppta fungerar';
    ok := msg is null; detalj := msg; return next;

    -- (d) Återställ kod: bara en verifierad sha för en godkänd del; molnet gör en PR och lämnar kvittot.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_aterstall(p, 'kod', sha2, 'Selftest 210: tillbaka till en okänd version.');
      msg := 'en sha som inte är verifierad godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if msg is null and ((zeus_aterstall_forhandsvisa(p, 'kod', sha2) ->> 'giltig')::boolean
                        or not (zeus_aterstall_forhandsvisa(p, 'kod', sha1) ->> 'giltig')::boolean
                        or zeus_aterstall_forhandsvisa(p, 'kod', sha1) #>> '{till,mal_sha}' <> sha1) then
      msg := 'förhandsvisningen skiljer inte verifierad och okänd sha';
    end if;
    if msg is null then
      r := zeus_aterstall(p, 'kod', sha1, 'Selftest 210: del 2 gick sönder, tillbaka till del 1.');
      rid := (r ->> 'aterstallning_id')::bigint;
      if (select status || ' ' || mal_sha || ' ' || gren from zeus_kod_aterstallningar where id = rid)
           <> 'begard ' || sha1 || ' zeus/aterstall-' || rid
         or (select repo from zeus_kod_aterstallningar where id = rid) not like 'zeus-projekt-prov/%' then
        msg := 'begäran om återställning har fel innehåll';
      end if;
      begin
        perform zeus_aterstall(p, 'kod', sha1, 'Selftest 210: samma återställning en gång till.');
        msg := coalesce(msg, 'två återställningar av koden kunde pågå samtidigt');
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    if msg is null then
      r := zeus_kod_aterstallning_ta();
      if (r ->> 'id')::bigint is distinct from rid or r ->> 'mal_sha' <> sha1 then
        msg := 'molnet fick fel återställning: ' || coalesce(r::text, 'ingen');
      end if;
      r := zeus_kod_aterstallning_klar(rid, jsonb_build_object('ok', true, 'pr_nummer', 31,
             'pr_url', 'https://github.com/zeus-projekt-prov/x/pull/31', 'bas_sha', repeat('e', 40), 'ny_sha', repeat('f', 40)));
      if msg is null and ((select (s.resultat ->> 'pr_nummer')::int from zeus_overstyrningar s
                            where s.id = (select overstyrning_id from zeus_kod_aterstallningar where id = rid)) is distinct from 31
                          or (select status from zeus_kod_aterstallningar where id = rid) <> 'klar') then
        msg := 'kvittot hamnade inte i överstyrningen';
      end if;
    end if;
    test := '(d) återställ kod kräver en verifierad sha, nekar en annan och ger en PR-begäran med kvitto';
    ok := msg is null; detalj := msg; return next;

    -- (e) Återställ plan: den ersatta planen blir en ny version; de gamla raderna ändras inte; ägarens ja krävs.
    msg := null;
    r := zeus_byggplan_foresla(p, v_delar2, 'Selftest 210: en annan riktning.');
    plan2 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_byggplan_godkann(plan2, r ->> 'sha256');
    select to_jsonb(x)::text into plan1_fore from zeus_byggplaner x where x.id = plan1;
    if (zeus_aterstall_forhandsvisa(p, 'plan', plan2::text) ->> 'giltig')::boolean then
      msg := 'en godkänd plan kunde återaktiveras';
    end if;
    r := zeus_aterstall(p, 'plan', plan1::text, 'Selftest 210: den nya riktningen var fel, tillbaka till plan 1.');
    plan3 := (r ->> 'plan_id')::uuid;
    if msg is null and ((select status || ' ' || version from zeus_byggplaner where id = plan3) <> 'forslag 3'
                        or (select x.delar from zeus_byggplaner x where x.id = plan3) <> v_delar
                        or (select to_jsonb(x)::text from zeus_byggplaner x where x.id = plan1) <> plan1_fore
                        or (select status from zeus_byggplaner where id = plan2) <> 'godkand'
                        or exists (select 1 from zeus_byggorder where plan_id = plan3)
                        or not exists (select 1 from zeus_agarbeslut a where a.byggplan_id = plan3 and a.status = 'vantar')) then
      msg := 'återställd plan blev inte en ny version som väntar på ägaren: ' || r::text;
    end if;
    if msg is null and ((zeus_byggplan_godkann(plan3, r ->> 'sha256')) ->> 'forsta_order') is null then
      msg := 'den återställda planen kunde inte godkännas som andra planer';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '(e) återställ plan ger en ny version som ägaren godkänner och lämnar de gamla raderna orörda';
    ok := msg is null; detalj := msg; return next;

    -- Återställ autonomi: Zeus senaste självändring ångras.
    msg := null;
    perform zeus_autonomi_andra(p, 'bygg', 'C', 'Selftest 210: Zeus höjde nivån.', '{}'::jsonb);
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_aterstall(p, 'autonomi', 'bygg', 'Selftest 210: höjningen var inte verifierad.');
    if zeus_autonomi_niva(p, 'bygg') <> 'B' or r ->> 'status' <> 'klar'
       or (select angrad_at from zeus_sjalvandring where id = (r ->> 'sjalvandring')::bigint) is null then
      msg := 'autonominivån återställdes inte: ' || r::text;
    end if;
    begin
      perform zeus_aterstall(p, 'autonomi', 'bygg', 'Selftest 210: en gång till.');
      msg := coalesce(msg, 'en redan ångrad självändring kunde ångras igen');
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    test := 'återställ autonomi: Zeus senaste självändring ångras och nivån blir den före';
    ok := msg is null; detalj := msg; return next;

    -- Riktningen: ett planeringsuppdrag med ägarens instruktion; förslaget byggs inte före ja.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_riktning_korrigera(p, 'Selftest 210: bygg mobilvyn först och betalningen sist.');
    tr := (r ->> 'uppdrag')::uuid;
    if (select goal from agent_tasks where id = tr) not like '[TEXTLÄGE] [BYGGPLAN ' || p || '] ÄGARENS RIKTNING%mobilvyn först%Svara med en kort motivering%' then
      msg := 'planeringsuppdraget saknar ägarens riktning eller planeringsmallen';
    end if;
    begin
      perform zeus_riktning_korrigera(p, 'Selftest 210: en andra riktning samtidigt.');
      msg := coalesce(msg, 'två planeringsuppdrag kunde pågå samtidigt');
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'Mobilvyn först.' || chr(10) || '```json' || chr(10)
      || jsonb_build_object('motivering', 'Selftest 210: mobilvyn först enligt ägarens riktning.', 'delar', v_delar2)::text
      || chr(10) || '```' where id = tr;
    select * into rad from zeus_byggplaner where project_id = p and foreslagen_av_task = tr;
    if msg is null and (rad.id is null or rad.status <> 'forslag' or exists (select 1 from zeus_byggorder where plan_id = rad.id)
                        or (select status from zeus_byggplaner where id = plan3) <> 'godkand'
                        or not exists (select 1 from zeus_overstyrningar s where s.project_id = p and s.kontroll = 'riktning'
                                         and s.till ->> 'uppdrag' = tr::text)) then
      msg := 'riktningen gav inget nytt förslag, eller förslaget byggdes före ja';
    end if;
    test := 'riktningen: ägarens instruktion ger ett nytt planförslag; inget byggs på det före ja';
    ok := msg is null; detalj := msg; return next;

    -- (f) Icke-ägare nekas överallt.
    msg := null;
    perform set_config('request.jwt.claims', annan_claims, true);
    foreach anrop in array array[
      format('select zeus_riktning_korrigera(%L, %L)', p, 'Selftest 210: en annan styr riktningen.'),
      format('select zeus_beslut_overstyr(%L, %L, %L::jsonb, %L)', 'byggorder', o2, '{"dela": false}', 'Selftest 210: en annan överstyr.'),
      format('select zeus_beslut_overstyr(%L, %L, %L::jsonb, %L)', 'forbedomning', fb1, '{"dela": true}', 'Selftest 210: en annan överstyr.'),
      format('select zeus_projekt_pausa_checkpoint(%L)', p),
      format('select zeus_projekt_ateruppta(%L)', p),
      format('select zeus_aterstall_forhandsvisa(%L, %L, %L)', p, 'kod', sha1),
      format('select zeus_aterstall(%L, %L, %L, %L)', p, 'plan', plan1, 'Selftest 210: en annan återställer.'),
      format('select zeus_aterstall(%L, %L, %L, %L)', p, 'kod', sha1, 'Selftest 210: en annan återställer.')] loop
      begin
        execute anrop;
        msg := coalesce(msg, 'en annan användare fick köra: ' || anrop);
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, 'fel spärr (' || sqlerrm || '): ' || anrop); end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    test := '(f) en annan användare nekas överallt (riktning, överstyrning, paus, återuppta, förhandsvisning och återställning)';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.overstyrning_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- Rättigheter.
  test := 'rättigheter: ägarens kontroller för inloggade (ägaren i funktionen), molnets kvitto för service_role, resten internt';
  ok := has_function_privilege('authenticated', 'zeus_riktning_korrigera(uuid,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_beslut_overstyr(text,text,jsonb,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_projekt_pausa_checkpoint(uuid,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_projekt_ateruppta(uuid,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_aterstall_forhandsvisa(uuid,text,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_aterstall(uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_aterstall(uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_beslut_overstyr(text,text,jsonb,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_aterstall(uuid,text,text,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_kod_aterstallning_ta()', 'execute')
    and has_function_privilege('service_role', 'zeus_kod_aterstallning_klar(bigint,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kod_aterstallning_klar(bigint,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_overstyrning_logga(uuid,text,text,text,uuid,jsonb,jsonb,text,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_agarval(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_paus_slutfor(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_aterstall_kontroll(uuid,text,text)', 'execute')
    and not has_table_privilege('anon', 'zeus_overstyrningar', 'select')
    and not has_table_privilege('authenticated', 'zeus_overstyrningar', 'insert')
    and not has_table_privilege('authenticated', 'zeus_overstyrningar', 'update')
    and not has_table_privilege('service_role', 'zeus_overstyrningar', 'delete')
    and (select relrowsecurity from pg_class where oid = 'zeus_overstyrningar'::regclass)
    and (select prosecdef from pg_proc where oid = 'zeus_aterstall(uuid,text,text,text)'::regprocedure);
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_styrkontroller() from public, anon, authenticated;
grant execute on function zeus_selftest_styrkontroller() to service_role;
