-- 245: körningstaket räcker för ett riktigt bygge, och Zeus kör om en gång själv när taket stoppar
-- (Tobias 2026-11-06: ja till att bygga det; driften kräver ett eget ja).
--
-- Läget i drift 2026-11-06: byggförsök stoppas vid kostnadstaket långt under vad ett bygge kostar. Taket är
-- 1,5 × förbedömningens prognos (203), minst dubbla kostnaden för ordens tidigare stopp vid taket (205), aldrig mer än
-- det som är kvar av orderns budget. Prognoserna är för låga (0,26 kr för en del som kostade 4,49 kr), så taken blev
-- 0,39, 1,73 och 3,83 kr för samma order (a69c8518) medan avslutade byggen med samma modell kostar 4–9 kr. Varje stopp
-- lade en fråga i beslutskön (fragat_av korningstak, felsignatur kostnadstak; kontrollerat i drift: zeus_felsignatur
-- ger 'kostnadstak' för "Stoppad vid kostnadstak", och det är samma försök som frågorna gäller).
--
-- 1. Golvet ser på modellens verkliga kostnad. zeus_forsok_tak_golv(order, leverantör, modell, klass) är det största av
--    a) 205:s regel: 2 × den högsta kostnaden för ett försök på ordern som stoppades vid kostnadstaket;
--    b) 1,5 × snittkostnaden för avslutade byggförsök (zeus_forsok: roll och uppgiftstyp bygg, inte provuppgifter,
--       resultat godkand eller underkand) med samma leverantör och modell de senaste 14 dagarna, när de är minst 3;
--    c) annars 1,5 × snittet för avslutade byggförsök på ordrar i samma klass (koda-liten eller koda-stor), minst 3;
--    d) annars 0 (205:s regel ensam).
--    Källan är zeus_forsok och inte zeus_vaxel_log: zeus_forsok.kostnad_sek är hela försökets kostnad (summan av
--    växelns klara anrop sedan försökets start, 204), medan växelns logg har ett anrop per rad. Avslutade försök är de
--    där byggaren blev klar och granskaren dömde (godkand eller underkand); stoppade, felade och förbedömningens stopp
--    (0,03 kr) räknas inte, och ett stopp vid taket är bara en nedre gräns för vad bygget hade kostat.
--    Golvet för ett nytt försök läses med den modell förbedömningen just valt (zeus_byggorder_forbedomning_spara,
--    229:s funktion kopierad i sin helhet; ändringen är taket med leverantör, modell och klass). Sedan gäller som förut
--    least(greatest(1,5 × prognosen, golvet), det som är kvar av orderns budget): orderns budget begränsar alltid.
--    Ett golv per klass ur inställningarna (229:s 15 och 50 kr) används inte: de är orderns minsta budget, och som golv
--    för taket skulle de i praktiken ta bort taket för en ny modell. Klassens egen historik är ett försiktigare golv.
--    zeus_forsok_tak(prognos, kvar, order) och zeus_forsok_tak_golv(order) finns kvar med samma signatur och läser
--    orderns sparade modell och klass.
-- 2. Zeus kör om en gång själv. zeus_forsok_logga (216:s funktion, kopierad i sin helhet): stoppas ett försök vid
--    kostnadstaket, ordern har budget kvar (mer än det stoppade försöket kostade) och Zeus inte redan kört om ordern
--    efter ett sådant stopp, läggs ingen fråga. Händelsen korningstak_omforsok (order, försök, tak, kostnad, kvar)
--    sparas i stället. Ett andra stopp vid taket på samma order, och tids- och stegtaket, går till beslutskön som förut.
--    Återstarten görs av zeus_korningstak_omforsok_svep, som 229:s svep (zeus_byggorder_budget_svep, kopierad i sin
--    helhet) kör först, före budgethöjningarna. Molnet loggar försöket efter att uppdraget satts till failed och innan
--    molnkörningen är klar, så återstarten väntar till stoppvakten. Svepet startar om uppdraget med
--    zeus_byggorder_kor_igen (229, 208:s vakter: failed och i_felko; händelsen felko_kor_igen, via korningstak_omforsok)
--    när ordern är planerad eller byggs i en godkänd plan, inget nyare försök finns, ingen körning är begärd eller
--    startad och projektet inte pausar. Budgeten höjs inte. Väntar något tillfälligt (paus, körning) väntar svepet. Kan
--    ordern inte köras om och ligger uppdraget kvar i felkön ställs frågan som förut (zeus_korningstak_fraga, samma
--    text som 216). Varje utfall loggas som korningstak_omforsok_klar (startad, fragad eller hanterad). Väntande stopp
--    prövas sist, och ett fel i ett stopp rullar bara tillbaka det stoppet (händelsen korningstak_omforsok_fel).
--    En omstart per order, någonsin: händelsen korningstak_omforsok finns högst en gång per order, även om ägaren
--    senare kör ordern igen. När den är använd (zeus_korningstak_omforsok_anvand: händelsen finns och ordens senaste
--    försök stoppades vid kostnadstaket) hoppar 229:s budgethöjning i svepet över ordern, så att ett andra stopp, eller
--    ett första som Zeus inte kunde köra om, bara ger ägarens fråga och ingen höjning med omstart som gör frågan
--    inaktuell. Ett stopp utan budget kvar ger ingen händelse, och 229:s höjning gäller då som förut.
--    229:s zeus_byggorder_kor_igen skriver "Körs igen: orderns budget höjdes (229, korningstak_omforsok)" i felköns
--    orsak. Texten är missvisande här (budgeten höjs inte), men 229:s funktion ändras inte i 245; händelsen
--    felko_kor_igen med via korningstak_omforsok och korningstak_omforsok_klar visar vad som hände.
--    Äldre självtester (190–244) slår av omstarten och historikens golv med zeus.modellbudget_prov (201), som 229 gör
--    med sitt golv, så att de prövar det de prövade förut.
-- 3. zeus_selftest_korningstak_245(): prov i en återrullad transaktion. tests/db/korningstak_245.sql kör det med
--    mutationsprov.
--
-- Driftordning: kör efter 229 och 230 (spärr överst: 229:s svep, kör om, förbedömning och 230:s stoppvakt med svepet
-- måste finnas, och zeus_forsok_logga måste vara 216:s). Körningstaket är klass C (docs/zeus/AUTONOMI.md): drift kräver
-- Tobias ja. Inga befintliga rader ändras; nya funktioner och en ny händelsetyp. Inga nya rättigheter för API-rollerna.

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_byggorder_budget_svep()') is null
     or to_regprocedure('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)') is null
     or to_regprocedure('zeus_byggorder_paus(zeus_byggorder,uuid,text,text,text,text,jsonb,numeric)') is null
     or to_regprocedure('zeus_forsok_tak(numeric,numeric,uuid)') is null
     or to_regprocedure('zeus_forsok_tak_golv(uuid)') is null
     or pg_get_functiondef('zeus_stoppvakt()'::regprocedure) not like '%zeus_byggorder_budget_svep()%'
     or pg_get_functiondef('zeus_forsok_logga(uuid,jsonb)'::regprocedure) not like '%mjuk_varning%'
     or pg_get_functiondef('zeus_forsok_logga(uuid,jsonb)'::regprocedure) not like '%''korningstak''%'
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure) not like '%zeus_forsok_tak(k.prognos, v_kvar, o.id)%'
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure) not like '%zeus_byggorder_budget_sjalv(%'
     or pg_get_functiondef('zeus_byggorder_budget_svep()'::regprocedure) not like '%zeus_byggorder_budget_sjalv_felko(%' then
    raise exception '245 kräver 229 och 230 (svepet, kör om, förbedömningen med Zeus höjning, stoppvakten med svepet) och 216:s försökslogg: kör dem först';
  end if;
end $ordning$;

-- ================================================================ 1. golvet

-- Snittkostnaden för avslutade byggförsök de senaste 14 dagarna: modellen om den har minst 3, annars klassen om den
-- har minst 3, annars null. Avslutade: byggaren blev klar och granskaren dömde (godkand eller underkand).
create or replace function zeus_forsok_snittkostnad(p_leverantor text, p_modell text, p_klass text)
returns numeric language sql stable set search_path = public as $$
  select coalesce(
    (select avg(f.kostnad_sek) from zeus_forsok f
      where f.provider = p_leverantor and f.model = p_modell and f.roll = 'bygg' and f.uppgiftstyp = 'bygg' and not f.testfall
        and f.resultat in ('godkand', 'underkand') and f.kostnad_sek is not null and f.skapad_at > now() - interval '14 days'
     having count(*) >= 3),
    (select avg(f.kostnad_sek) from zeus_forsok f join zeus_byggorder o on o.id = f.order_id
      where o.klass = p_klass and f.roll = 'bygg' and f.uppgiftstyp = 'bygg' and not f.testfall
        and f.resultat in ('godkand', 'underkand') and f.kostnad_sek is not null and f.skapad_at > now() - interval '14 days'
     having count(*) >= 3))
$$;
revoke all on function zeus_forsok_snittkostnad(text, text, text) from public, anon, authenticated, service_role;

-- Golvet: det största av 205:s regel (2 × ordens högsta stopp vid kostnadstaket) och 1,5 × snittkostnaden för modellen
-- (eller klassen). 0 i äldre självtester (zeus.modellbudget_prov, 201), som 229:s golv.
create or replace function zeus_forsok_tak_golv(p_order uuid, p_leverantor text, p_modell text, p_klass text)
returns numeric language sql stable set search_path = public as $$
  select greatest(
    coalesce((select 2 * max(f.kostnad_sek) from zeus_forsok f where f.order_id = p_order and f.felsignatur = 'kostnadstak'), 0),
    case when coalesce(current_setting('zeus.modellbudget_prov', true), '') = '1' then 0
         else coalesce(1.5 * zeus_forsok_snittkostnad(p_leverantor, p_modell, p_klass), 0) end)
$$;
revoke all on function zeus_forsok_tak_golv(uuid, text, text, text) from public, anon, authenticated, service_role;

-- 205:s signatur: orderns sparade modell och klass.
create or replace function zeus_forsok_tak_golv(p_order uuid)
returns numeric language sql stable set search_path = public as $$
  select zeus_forsok_tak_golv(p_order, o.bygg_leverantor, o.bygg_modell, o.klass)
    from (select 1) x left join zeus_byggorder o on o.id = p_order
$$;
revoke all on function zeus_forsok_tak_golv(uuid) from public, anon, authenticated, service_role;

-- Taket för ett försök: 1,5 × prognosen, minst golvet, aldrig mer än det som är kvar (207:s regel; golvet med modellen).
create or replace function zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric, p_order uuid,
                                           p_leverantor text, p_modell text, p_klass text)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('sek', round(greatest(0, least(greatest(coalesce(p_prognos_sek * 1.5, p_kvar_sek),
                                                                    zeus_forsok_tak_golv(p_order, p_leverantor, p_modell, p_klass)),
                                                           p_kvar_sek)), 2),
                            'min', coalesce((select zeus_tid_tak_min(o.godkand_min) from zeus_byggorder o where o.id = p_order), 15),
                            'steg', 40)
$$;
revoke all on function zeus_forsok_tak(numeric, numeric, uuid, text, text, text) from public, anon, authenticated, service_role;

-- 207:s signatur: orderns sparade modell och klass.
create or replace function zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric, p_order uuid)
returns jsonb language sql stable set search_path = public as $$
  select zeus_forsok_tak(p_prognos_sek, p_kvar_sek, p_order, o.bygg_leverantor, o.bygg_modell, o.klass)
    from (select 1) x left join zeus_byggorder o on o.id = p_order
$$;
revoke all on function zeus_forsok_tak(numeric, numeric, uuid) from public, anon, authenticated, service_role;

-- ================================================================ 2. Zeus kör om en gång

-- Får ett stopp vid kostnadstaket köras om av Zeus i stället för att frågas? Ordern har budget kvar (mer än det
-- stoppade försöket kostade) och Zeus har inte redan kört om den efter ett stopp vid taket. Av i äldre självtester.
create or replace function zeus_korningstak_omforsok_tillatet(p_order uuid, p_kostnad numeric)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
     and coalesce(zeus_byggorder_kvar_sek(p_order), 0) > coalesce(p_kostnad, 0)
     and not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = p_order::text)
$$;
revoke all on function zeus_korningstak_omforsok_tillatet(uuid, numeric) from public, anon, authenticated, service_role;

-- Har Zeus redan använt sin enda omstart för ordern, och är det senaste försöket ett stopp vid kostnadstaket? Då
-- gäller bara ägarens fråga: 229:s svep höjer inte budgeten och kör inte om (en omstart per order, någonsin).
create or replace function zeus_korningstak_omforsok_anvand(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = p_order::text)
     and coalesce((select f.felsignatur from zeus_forsok f where f.order_id = p_order order by f.id desc limit 1), '') = 'kostnadstak'
$$;
revoke all on function zeus_korningstak_omforsok_anvand(uuid) from public, anon, authenticated, service_role;

-- Frågan när Zeus inte kan köra om: samma fråga som 216:s försökslogg ställer, ur försökets rad.
create or replace function zeus_korningstak_fraga(o zeus_byggorder, p_task uuid, f zeus_forsok)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  return zeus_byggorder_paus(o, p_task, 'korningstak', 'stoppad vid ' || f.felsignatur,
    'Försöket stoppades vid ' || case f.felsignatur when 'kostnadstak' then 'kostnadstaket (' || coalesce(f.tak_sek::text, '?') || ' kr)'
                                                     when 'tidstak' then 'tidstaket (' || coalesce(f.tak_min::text, '?') || ' min)'
                                                     else 'stegtaket (' || coalesce(f.tak_steg::text, '?') || ' modellsteg)' end
      || ' med ' || coalesce(f.provider || '/' || f.model, 'okänd modell') || '. Kostnad ' || round(coalesce(f.kostnad_sek, 0), 2) || ' kr.',
    case f.felsignatur when 'tidstak' then 'Dela delen så att långa körningar får ett eget steg.'
                       else 'Kör igen: förbedömningen ser försöket och väljer nästa steg i trappan.' end,
    jsonb_build_array('Kör igen', 'Dela delen', 'Avbryt delen'), f.tak_sek);
end $$;
revoke all on function zeus_korningstak_fraga(zeus_byggorder, uuid, zeus_forsok) from public, anon, authenticated, service_role;

-- Svepet: varje stopp som försöksloggen lämnade åt Zeus (korningstak_omforsok utan korningstak_omforsok_klar) körs om
-- när uppdraget ligger i felkön, eller frågas som förut när det inte går. Anropas först i 229:s svep. Returnerar antalet
-- omstartade.
create or replace function zeus_korningstak_omforsok_svep()
returns int language plpgsql security definer set search_path = public as $$
declare
  x record;
  o zeus_byggorder;
  t agent_tasks;
  f zeus_forsok;
  v_hinder text;
  v_vanta boolean;
  v_n int := 0;
  v_order uuid;
  v_forsok bigint;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  -- Ordrar som väntar (projektet pausar, en körning är begärd eller startad) sist, så att de inte tränger undan andra.
  for x in
    select e.id, e.task_id, e.data ->> 'order' as order_txt, e.data ->> 'forsok' as forsok_txt
      from agent_events e left join zeus_byggorder ob on ob.id::text = e.data ->> 'order'
     where e.event_type = 'korningstak_omforsok'
       and not exists (select 1 from agent_events k where k.event_type = 'korningstak_omforsok_klar'
                         and k.data ->> 'handelse' = e.id::text)
     order by (ob.id is not null and (zeus_projekt_pausar(ob.project_id)
                                      or exists (select 1 from zeus_moln_korningar mk where mk.byggorder_id = ob.id
                                                   and mk.status in ('begard', 'startad')))), e.id
     limit 20
  loop
    -- Varje stopp för sig: ett fel rullar bara tillbaka det stoppet och loggas (korningstak_omforsok_fel); övriga prövas.
    begin
      v_order := x.order_txt::uuid;
      v_forsok := x.forsok_txt::bigint;
      perform zeus_byggorder_budget_las(v_order);  -- planen före ordern, som 229:s höjningar
      select * into o from zeus_byggorder where id = v_order for update;
      select * into t from agent_tasks where id = coalesce(o.task_id, x.task_id) for update;
      select * into f from zeus_forsok where id = v_forsok;
      v_hinder := case
        when o.id is null then 'ordern finns inte'
        when t.id is null or not (t.status = 'failed' and coalesce(t.i_felko, false)) then 'uppdraget ligger inte i felkön'
        when exists (select 1 from zeus_forsok g where g.order_id = o.id and g.id > v_forsok) then 'ett nyare försök finns'
        when o.status not in ('planerad', 'byggs') then 'ordern är ' || o.status
        when not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then 'planen är inte godkänd'
      end;
      -- Tillfälligt (projektet pausar, en körning är begärd eller startad): stoppet ligger kvar till nästa svep.
      v_vanta := v_hinder is null
                 and (zeus_projekt_pausar(o.project_id)
                      or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')));
      if v_hinder is null and not v_vanta then
        if zeus_byggorder_kor_igen(t.id, o.id, false, 'zeus', 'korningstak_omforsok') then
          v_n := v_n + 1;
          insert into agent_events (task_id, event_type, data) values (t.id, 'korningstak_omforsok_klar',
            jsonb_build_object('handelse', x.id::text, 'order', o.id, 'forsok', v_forsok, 'utfall', 'startad'));
        else
          v_hinder := 'uppdraget lämnade felkön';
        end if;
      end if;
      -- Zeus kan inte köra om. Ligger uppdraget kvar i felkön frågas ägaren som förut; annars har någon redan hanterat det.
      if v_hinder is not null then
        if o.id is not null and t.id is not null and t.status = 'failed' and coalesce(t.i_felko, false) and f.id is not null then
          perform zeus_korningstak_fraga(o, t.id, f);
          insert into agent_events (task_id, event_type, data) values (t.id, 'korningstak_omforsok_klar',
            jsonb_build_object('handelse', x.id::text, 'order', v_order, 'forsok', v_forsok, 'utfall', 'fragad', 'hinder', v_hinder));
        else
          insert into agent_events (task_id, event_type, data) values (x.task_id, 'korningstak_omforsok_klar',
            jsonb_build_object('handelse', x.id::text, 'order', v_order, 'forsok', v_forsok, 'utfall', 'hanterad', 'hinder', v_hinder));
        end if;
      end if;
    exception when others then
      insert into agent_events (event_type, data) values ('korningstak_omforsok_fel',
        jsonb_build_object('handelse', x.id::text, 'order', x.order_txt, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return v_n;
end $$;
revoke all on function zeus_korningstak_omforsok_svep() from public, anon, authenticated, service_role;

-- 216:s funktion, kopierad i sin helhet; tillägget (245) är att första stoppet vid kostnadstaket med budget kvar inte
-- frågar utan lämnas åt Zeus (händelsen korningstak_omforsok). Allt annat är oförändrat.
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
  -- 245: första stoppet vid kostnadstaket med budget kvar frågar inte; Zeus kör om en gång (zeus_korningstak_omforsok_svep).
  if v_sig = 'kostnadstak' and o.id is not null and zeus_korningstak_omforsok_tillatet(o.id, v_kost) then
    insert into agent_events (task_id, event_type, data) values (p_task, 'korningstak_omforsok',
      jsonb_build_object('order', o.id, 'forsok', v_id, 'tak_sek', (v_tak ->> 'sek')::numeric, 'kostnad_sek', round(v_kost, 4),
                         'kvar_sek', zeus_byggorder_kvar_sek(o.id), 'modell', coalesce(v_prov || '/' || v_mod, 'okänd modell')));
  elsif v_sig in ('kostnadstak', 'tidstak', 'stegtak') and o.id is not null then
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

-- 229:s svep, kopierat i sin helhet; tilläggen (245) är zeus_korningstak_omforsok_svep först och att budgethöjningen
-- hoppar över en order där Zeus redan använt sin omstart och det senaste försöket stoppades vid kostnadstaket.
-- Svepet: ordrar i felkön som stoppades på budget höjs och körs igen av Zeus själv, i stället för att ägaren frågas.
-- Planerade ordrar utan modell där ingen modell rymdes (201) får ett nytt modellval, som höjer budgeten själv.
-- Anropas av stoppvakten före dess frågor; frågan om felkön blir då inaktuell i samma svep. Returnerar antalet.
create or replace function zeus_byggorder_budget_svep()
returns int language plpgsql security definer set search_path = public as $$
declare
  x record;
  v_belopp numeric;
  v_hinder text;
  v_n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  -- 245: stopp vid kostnadstaket som Zeus kör om en gång, före budgethöjningarna nedan (ett omstartat uppdrag ligger
  -- inte längre i felkön). Ett fel här stoppar aldrig svepet.
  begin
    v_n := v_n + zeus_korningstak_omforsok_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('korningstak_omforsok_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;
  for x in
    select o.id from zeus_byggorder o
      join agent_tasks t on t.id = o.task_id and t.status = 'failed' and t.i_felko
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
     where o.status in ('planerad', 'byggs', 'stoppad') and zeus_byggorder_budgetstopp(o.id)
       and not zeus_korningstak_omforsok_anvand(o.id)  -- 245: omstarten är använd; bara ägarens fråga gäller
       and not zeus_projekt_pausar(o.project_id)
     order by o.created_at limit 20
  loop
    v_belopp := zeus_byggorder_budget_behov(x.id);
    if v_belopp is null then
      continue;
    end if;
    begin
      v_hinder := zeus_byggorder_budget_sjalv_felko(x.id, v_belopp,
        'Stoppvakten (229): ordern stoppades på budget och ligger i felkön; Zeus höjer till ' || v_belopp
        || ' kr ur stoppets egen prognos och kör igen.', 'stoppvakt',
        jsonb_build_object('behov_sek', v_belopp));
      if v_hinder is null then v_n := v_n + 1; end if;
    exception when others then
      insert into agent_events (event_type, data) values ('byggorder_budget_sjalv_nekad',
        jsonb_build_object('order', x.id, 'till', v_belopp, 'hinder', left(sqlerrm, 300), 'via', 'stoppvakt'));
    end;
  end loop;
  for x in
    select o.id from zeus_byggorder o
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
     where o.status = 'planerad' and o.bygg_modell is null and not zeus_projekt_pausar(o.project_id)
       and exists (select 1 from agent_events e where e.event_type = 'byggorder_modellval_saknas' and e.data ->> 'order' = o.id::text
                     -- bara en händelse efter orderns senaste försök: ett nytt läge, inte samma läge om och om igen
                     and e.created_at >= coalesce((select max(f.skapad_at) from zeus_forsok f where f.order_id = o.id), '-infinity'::timestamptz)
                     -- och en gång per sådan händelse: svepet har inte redan prövat den
                     and not exists (select 1 from agent_events m where m.event_type = 'byggorder_budget_svep_modellval'
                                       and m.data ->> 'order' = o.id::text and m.created_at >= e.created_at))
     order by o.created_at limit 20
  loop
    insert into agent_events (event_type, data) values ('byggorder_budget_svep_modellval', jsonb_build_object('order', x.id));
    begin
      if zeus_byggorder_valj_auto(x.id) is not null then v_n := v_n + 1; end if;
    exception when others then
      perform set_config('zeus.modellval_auto', '', true);
      perform zeus_byggorder_modellval_saknas_logga(jsonb_build_object('order', x.id, 'orsak', left(sqlerrm, 300)));
    end;
  end loop;
  return v_n;
end $$;
revoke all on function zeus_byggorder_budget_svep() from public, anon, authenticated, service_role;

-- ================================================================ 1b. förbedömningen

-- 229:s funktion, kopierad i sin helhet; ändringen (245) är taket med den valda leverantören, modellen och klassen.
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
  v_auto_max numeric := coalesce((zeus_installning('bygge.tid_auto_max_min') #>> '{}')::numeric, 30);  -- 224
  v_tid uuid;  -- 224
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);  -- 226
  v_tal int;  -- 226: orderns tal 0–99, samma som 189/190
  v_utf boolean := false;  -- 226: valet gjordes genom utforskning
  v_utf_avstod text;  -- 226: utforskningen prövades men modellen rymdes inte
  v_billigast text;  -- 226: trappans billigaste val när utforskningen valde en annan
  u record;  -- 226: den minst prövade kandidaten på steget
  v_provade bigint;  -- 226: avslutade byggförsök för den utforskade modellen
  v_hoj text;  -- 229
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  -- 229: låset för budgethöjningar först, före orderns rad (samma ordning som höjningarna).
  perform zeus_byggorder_budget_las((select x.id from zeus_byggorder x where x.task_id = p_task and x.status in ('planerad', 'byggs') limit 1));
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  -- 226: förbedömningar i samma projekt körs en i taget, så att två syskon inte väljer samma lediga leverantör utan
  -- att se varandras val. Transaktionslåset släpps när förbedömningen avslutas, även vid fel.
  perform pg_advisory_xact_lock(hashtext('zeus_forbedomning_projekt'), hashtext(o.project_id::text));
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
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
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
    -- 227: nivån väljs som förut, utan hänsyn till syskon. Är trappans billigaste val hos en upptagen leverantör
    -- väljs den billigaste lediga modellen på samma nivå som ryms i budget och månadstak. Finns ingen behålls
    -- orderns eget modellval på samma villkor. Annars väntar ordern, tills taket för väntan är nått; då byggs den
    -- som i 226 med trappans val.
    if k.model is not null and k.provider = any(v_upptagna) then
      v_upptagen_billigast := k.provider || '/' || k.model;
      if zeus_byggorder_vantetak(o.id) then
        v_vantetak := true;
      else
        v_x := coalesce(zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, v_kvar),
                        zeus_byggorder_egen_modell(o.id, k.niva, v_tin, v_tout, v_upptagna, v_kvar));
        if v_x is not null then
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := coalesce((v_x ->> 'egen')::boolean, false);
        elsif not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
          v_vanta_av := true;  -- 227: väntan är av (bygge.vanta_pa); trappans val gäller som i 226
        else
          v_vanta := 'Alla leverantörer med en modell på nivå ' || k.niva || ' som ryms i budget och tak har ett syskon '
                     || 'som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || '), och orderns eget val '
                     || coalesce(o.bygg_leverantor || '/' || o.bygg_modell, 'saknas') || ' kan inte användas.';
        end if;
      end if;
    end if;
    -- 229: väntar ordern (eller gäller trappans upptagna val för att väntan är av, bygge.vanta_pa) för att ingen ledig
    -- modell på nivån ryms i budgeten (227), men en ledig modell finns och dess prognos ryms i månadstaket, höjer Zeus
    -- budgeten själv (bristen gånger 1,2, inom planens återstod, månadstaken och 500 kr) och väljer den lediga modellen,
    -- så att ordern inte krockar med 211:s spärr. Ryms höjningen inte gäller 227 som förut. Inte i äldre självtester (201).
    if (v_vanta is not null or v_vanta_av) and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_x := zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, null);
      if v_x is not null and (v_x ->> 'prognos')::numeric > v_kvar
         and zeus_modell_inom_tak(v_x ->> 'provider', v_x ->> 'model', (v_x ->> 'prognos')::numeric) then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil(((v_x ->> 'prognos')::numeric - v_kvar) * 1.2),
          'Förbedömningen (229): ' || (v_x ->> 'provider') || '/' || (v_x ->> 'model') || ' är ledig på nivå ' || k.niva
          || ' men väntas kosta ' || (v_x ->> 'prognos') || ' kr och ' || v_kvar || ' kr är kvar; Zeus höjer i stället för att vänta.',
          'forbedomning_vantan', jsonb_build_object('prognos_sek', (v_x ->> 'prognos')::numeric, 'kvar_sek', v_kvar, 'task', p_task,
                                                    'leverantor', v_x ->> 'provider', 'modell', v_x ->> 'model'));
        if v_hoj is null then
          select * into o from zeus_byggorder where id = o.id;
          v_kvar := zeus_byggorder_kvar_sek(o.id);
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := false;
          v_vanta := null;
          v_vanta_av := false;  -- 229: den lediga modellen gäller, inte den upptagna (211:s spärr)
        end if;
      end if;
    end if;
    -- 226: utforskning. I ungefär bygge.modell_utforska_procent % av ordrarna (samma tal ur orderns id som 189/190)
    -- väljs på steget den minst prövade modellen, med samma villkor som valet ovan. Minst prövad = färst avslutade
    -- byggförsök i zeus_forsok, oavsett resultat (även fel, tidstak och miljöfel); lika många: billigast per godkänt
    -- resultat. Det är utforskning bara när modellen skiljer sig från trappans billigaste val (alltså minst två
    -- kandidater). Inte vid ett omförsök efter ett försök som inte godkändes, på ordern eller på den föregående order
    -- som en rättningsorder pekar på (foregaende). Ryms modellen inte i budget eller månadstak gäller trappans val.
    -- En leverantör som har ett syskon i projektet som bygger, granskas eller har en aktiv körning (med sin
    -- bygg_leverantor eller sitt ägarval, samma villkor som 211:s spärr i zeus_moln_nasta_bygge) utforskas inte;
    -- utforskningen får inte ge två samtidiga byggen hos samma leverantör.
    v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
    if v_tal < v_utforska
       and not exists (select 1 from zeus_forsok x where x.order_id in (o.id, o.foregaende) and x.resultat <> 'godkand') then
      select c.* into u
        from (select f.provider, f.model, f.niva, p.prognos,
                     round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand,
                     (select count(*) from zeus_forsok x
                       where x.provider = f.provider and x.model = f.model and x.uppgiftstyp = 'bygg') as provade
                from zeus_modell_formaga f
                cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
               where f.vag = 'api' and f.niva = k.niva and p.prognos is not null
                 and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                               and r.klass in ('koda-liten', 'koda-stor'))
                 and zeus_modell_anropbar(f.provider, f.model)
                 and not f.provider = any(v_upptagna)) c
       order by c.provade, c.per_godkand, c.prognos, c.provider, c.model
       limit 1;
      if u.model is null then
        v_utf_avstod := 'Alla leverantörer på steget har ett syskon som bygger, granskas eller körs. Trappans billigaste val gäller.';
      elsif (u.provider, u.model) is distinct from (k.provider, k.model) then
        if u.prognos <= v_kvar and zeus_modell_inom_tak(u.provider, u.model, u.prognos) then
          v_billigast := k.provider || '/' || k.model;
          v_provade := u.provade;
          k := u;
          v_utf := true;
          v_egen := false;  -- 227
        else
          v_utf_avstod := u.provider || '/' || u.model || ' (' || u.provade || ' avslutade byggförsök) väntas kosta ' || u.prognos
                          || ' kr; ' || v_kvar || ' kr kvar' ||
                          case when not zeus_modell_inom_tak(u.provider, u.model, u.prognos) then ', och modellens månadstak nås' else '' end
                          || '. Trappans billigaste val gäller.';
        end if;
      end if;
    end if;
    end if;
    -- 227: ingen ledig leverantör. Ordern stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens
    -- rad (vanta, steg, upptagna), uppdraget lämnas tillbaka som väntande och molnets urval (zeus_byggorder_vantar)
    -- startar det inte igen förrän en leverantör med en modell på nivån är ledig och väntetiden har gått.
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', v_vanta, 'vanta', true, 'vanta_nr', v_n, 'upptagna', to_jsonb(v_upptagna)));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0)
       where id = p_task and status = 'running';
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', utfall = left('Väntar på en ledig leverantör (227): ' || v_vanta, 2000),
             uppdaterad_at = now()
       where id = o.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_vantar',
        jsonb_build_object('order', o.id, 'orsak', v_vanta, 'upptagna', to_jsonb(v_upptagna), 'vanta_nr', v_n,
                           'nasta_forsok_at', (select nasta_forsok_at from agent_tasks where id = p_task)));
      return jsonb_build_object('bygg', false, 'vanta', true, 'orsak', 'Förbedömningen: ' || v_vanta,
                                'delningsforslag', v_forslag);
    end if;
    -- 229: ryms modellen inte i orderns återstående budget höjer Zeus budgeten själv med bristen gånger 1,2, inom
    -- planens återstående byggbudget, månadstaken och 500 kr. Höjningen loggas i zeus_sjalvandring och kan ångras;
    -- ingen fråga ställs. Ryms höjningen inte stoppar förbedömningen som förut. Inte i äldre självtester (201).
    if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak(k.provider, k.model, k.prognos)
       and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((k.prognos - v_kvar) * 1.2),
        'Förbedömningen (229): ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta ' || k.prognos
        || ' kr och ' || v_kvar || ' kr är kvar av orderns budget; Zeus höjer med bristen gånger 1,2.',
        'forbedomning', jsonb_build_object('prognos_sek', k.prognos, 'kvar_sek', v_kvar, 'task', p_task,
                                           'leverantor', k.provider, 'modell', k.model));
      if v_hoj is null then
        select * into o from zeus_byggorder where id = o.id;
        v_kvar := zeus_byggorder_kvar_sek(o.id);
      end if;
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
    -- 224: tiden ingår i ägarens ja till planen. En order i en godkänd plan får den väntade tiden som godkänd tid
    -- utan en egen fråga, om tiden är högst bygge.tid_auto_max_min och kostnaden ryms i orderns återstående budget.
    -- Annars frågar Zeus som i 207. Godkänd tid är minst 10 min men aldrig mer än gränsen (v_est <= gränsen, så den
    -- räcker alltid för prognosen; samma krav som 207 ställer på en godkänd tid). En tid som ägaren själv har godkänt (210:s val
    -- eller ett ja på 207:s fråga) höjs aldrig automatiskt: bara en tid som 224 själv har satt (händelsen
    -- byggorder_tid_auto med samma godkand_min) får höjas. Är ägarens tid för kort frågar Zeus som i 207.
    if (o.godkand_min is null
        or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null
            and exists (select 1 from agent_events e where e.event_type = 'byggorder_tid_auto'
                          and e.data ->> 'order' = o.id::text
                          and (e.data ->> 'godkand_min')::numeric = o.godkand_min)))
       and v_auto_max > 0 and v_est <= v_auto_max
       and k.prognos <= v_kvar  -- extra skydd: en prognos över budgeten har redan stoppats ovan (v_orsak)
       and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = least(greatest(v_est, 10), v_auto_max), uppdaterad_at = now() where id = o.id returning * into o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_tid_auto',
        jsonb_build_object('order', o.id, 'plan', o.plan_id, 'minuter', v_est, 'godkand_min', o.godkand_min,
                           'max_min', v_auto_max, 'prognos_sek', k.prognos, 'kvar_sek', v_kvar));
      -- En äldre fråga om tiden för ordern gäller inte längre: ett sent ja får inte ändra den godkända tiden.
      for v_tid in select t.agarbeslut_id from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                    where t.order_id = o.id and a.status = 'vantar' loop
        perform zeus_agarbeslut_verkstall(v_tid, 'inaktuell',
          'Tiden ' || o.godkand_min || ' min ingår i ditt ja till byggplanen (224); frågan behövs inte längre.');
      end loop;
    end if;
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
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen
                              'granskare_leverantor', gr ->> 'leverantor', 'granskare_modell', gr ->> 'modell');  -- 226
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  -- 226: om valet gjordes genom utforskning, och vad det billigaste valet var
  v_val := v_val || jsonb_build_object('utforskning', v_utf);
  if v_utf then
    v_val := v_val || jsonb_build_object('utforskning_billigast', v_billigast, 'utforskning_provade', v_provade,
                                         'utforskning_procent', v_utforska);
  elsif v_utf_avstod is not null then
    v_val := v_val || jsonb_build_object('utforskning_avstod', v_utf_avstod);
  end if;
  -- 227: upptagna leverantörer, trappans upptagna billigaste val, orderns eget val och taket för väntan
  if cardinality(v_upptagna) > 0 then
    v_val := v_val || jsonb_build_object('upptagna', to_jsonb(v_upptagna));
  end if;
  if v_upptagen_billigast is not null then
    v_val := v_val || jsonb_build_object('upptagen_billigast', v_upptagen_billigast, 'egen_modell', v_egen,
                                         'vantetak', v_vantetak, 'vanta_av', v_vanta_av);
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). '
                              || case when v_utf  -- 226
                                      then 'Utforskning (226, ' || v_utforska || ' % av ordrarna prövar den minst prövade modellen): '
                                           || k.provider || '/' || k.model || ' med ' || v_provade || ' avslutade byggförsök i stället för '
                                           || v_billigast
                                      else 'Billigast per godkänt resultat: ' || k.provider || '/' || k.model end
                              || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || coalesce('Utforskning (226) avstod: ' || v_utf_avstod || ' ', '')  -- 226
                              || coalesce('Upptagen leverantör (227): ' || v_upptagen_billigast || ' har ett syskon som kör; '
                                          || case when v_vantetak then 'taket för väntan är nått, trappans val gäller. '
                                                  when v_vanta_av then 'väntan är av, trappans val gäller. '
                                                  when v_egen then 'orderns eget val behölls. '
                                                  else 'billigaste lediga valdes. ' end, '')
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

-- ================================================================ 3. självtest

-- Kör: select * from zeus_selftest_korningstak_245();  Allt rullas tillbaka (zeus_selftest_rollback).
-- Fall: 1 golvet ur modellens historik (prognos 0,4 kr, snitt 4,4 kr ⇒ 6,6 kr, högst det som är kvar), 2 klassens
-- historik och inget golv, 3 förbedömningen läser den valda modellen, 4 första stoppet vid kostnadstaket ger ingen
-- fråga, 5 svepet frågar när det inte går att köra om, 6 svepet kör om en gång utan att höja budgeten, 7 andra stoppet
-- frågar, 8 tidstaket och en order utan budget kvar frågar, 9 äldre självtester (zeus.modellbudget_prov) ser 205:s
-- regel, 10 svepets vakter (nödstopp, paus, körning, plan, nyare försök, trasigt stopp), 11 rättigheter. Fall 5 och 7
-- kör även stoppvakten och visar att 229:s höjning inte gör frågan inaktuell (en omstart per order, någonsin).
create or replace function zeus_selftest_korningstak_245()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid; o2 uuid;
  t1 numeric; kvar numeric; b0 numeric; n int;
  m_lev text; m_mod text; m_klass text;
  msg text; msg_vakt text; v_fall text; v_plan uuid;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 245: en del med för låg prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  stopp text := 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 0.9 kr (tak 0.6 kr)';
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 245 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    -- Fönstret på 14 dagar börjar tomt: befintliga försök flyttas bakåt (återrullas).
    update zeus_forsok set skapad_at = skapad_at - interval '30 days' where skapad_at > now() - interval '15 days';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Körningstak självtest 245', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/245')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 245: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 30, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. Modellens historik: tre avslutade byggförsök på 4,4 kr i snitt (3,4 + 4,4 + 5,4) ger golvet 6,6 kr för en
    --    prognos på 0,4 kr; aldrig mer än det som är kvar. Provuppgifter, stopp och gamla försök räknas inte.
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
    values (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 3.4, 5, 'godkand'),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 4.4, 5, 'underkand'),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 5.4, 5, 'godkand');
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                             felsignatur, testfall, skapad_at)
    values (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 40, 5, 'godkand', null, true, now()),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 0.03, 1, 'stoppad', 'forbedomning', false, now()),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 9, 5, 'fel', 'miljo', false, now()),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 40, 5, 'godkand', null, false, now() - interval '20 days');
    msg := null;
    t1 := (zeus_forsok_tak(0.4, 30, o, 'anthropic', 'selftest-245-modell', 'koda-stor') ->> 'sek')::numeric;
    if t1 <> 6.6 then
      msg := 'taket med historiken är ' || t1 || ' kr, väntade 6,6';
    elsif (zeus_forsok_tak(0.4, 5, o, 'anthropic', 'selftest-245-modell', 'koda-stor') ->> 'sek')::numeric <> 5 then
      msg := 'taket går över det som är kvar';
    elsif zeus_forsok_tak_golv(o, 'anthropic', 'selftest-245-modell', 'koda-stor') <> 6.6 then
      msg := 'golvet är ' || zeus_forsok_tak_golv(o, 'anthropic', 'selftest-245-modell', 'koda-stor');
    elsif (zeus_forsok_tak(8, 30, o, 'anthropic', 'selftest-245-modell', 'koda-stor') ->> 'sek')::numeric <> 12 then
      msg := 'en högre prognos (8 kr ⇒ 12 kr) gäller inte före golvet';
    end if;
    test := 'golvet: prognos 0,4 kr och snitt 4,4 kr för modellen ger taket 6,6 kr, högst det som är kvar';
    ok := msg is null; detalj := coalesce(msg, t1 || ' kr'); return next;

    -- 2. Klassen när modellen har färre än tre: ordern är koda-stor (de tre försöken ovan), så en ny modell får klassens
    --    snitt; en klass utan historik ger 205:s regel ensam.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set klass = 'koda-stor' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
    values (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-ny', 100, 5, 'godkand'),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-ny', 100, 5, 'godkand');
    -- Klassen koda-stor: 3,4 + 4,4 + 5,4 + 100 + 100 (fem avslutade försök på ordern), snitt 42,64 kr.
    if (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-stor') ->> 'sek')::numeric <> round(1.5 * 213.2 / 5, 2) then
      msg := 'en modell med två försök får inte klassens snitt: ' || (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-stor') ->> 'sek');
    elsif (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-liten') ->> 'sek')::numeric <> 0.6 then
      msg := 'en klass utan historik gav ett golv: ' || (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-liten') ->> 'sek');
    elsif (zeus_forsok_tak(0.4, 500, gen_random_uuid()) ->> 'sek')::numeric <> 0.6 or zeus_forsok_tak_golv(gen_random_uuid()) <> 0 then
      msg := 'en order som inte finns fick ett golv';
    end if;
    test := 'golvet: klassens snitt när modellen har färre än tre avslutade försök, annars 205:s regel';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    -- Försöken i provet 1–2 hör inte till resten: de flyttas ut ur fönstret.
    update zeus_forsok set skapad_at = now() - interval '30 days' where order_id = o;

    -- 3. Förbedömningen sätter taket med den modell den just valt, inte orderns sparade.
    msg := null;
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    m_lev := v ->> 'leverantor'; m_mod := v ->> 'modell'; m_klass := v ->> 'klass';
    if not coalesce((v ->> 'bygg')::boolean, false) then
      msg := 'ingen byggare valdes: ' || v::text;
    else
      -- Den valda modellen får historik (snitt 4,4 kr); orderns sparade modell byts mot en med dyr historik.
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
      select p, null, null, 'bygg', 2, m_lev, m_mod, x, 5, 'godkand' from unnest(array[3.4, 4.4, 5.4]) x;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
      select p, null, null, 'bygg', 2, 'anthropic', 'selftest-245-dyr', 20, 5, 'godkand' from generate_series(1, 3);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = 'selftest-245-dyr' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v2 := zeus_byggorder_forbedomning_spara(tk, bed);
      kvar := (v2 ->> 'kvar_sek')::numeric;
      if not coalesce((v2 ->> 'bygg')::boolean, false) or v2 ->> 'modell' is distinct from m_mod then
        msg := 'förbedömningen valde en annan modell andra gången: ' || v2::text;
      elsif (v2 #>> '{tak,sek}')::numeric <> round(least(greatest((v2 ->> 'prognos_sek')::numeric * 1.5, 6.6), kvar), 2) then
        msg := 'taket följer inte den valda modellens historik: ' || (v2 #>> '{tak,sek}') || ' kr (prognos '
               || (v2 ->> 'prognos_sek') || ', kvar ' || kvar || ')';
      elsif (select bygg_modell from zeus_byggorder where id = o) is distinct from m_mod then
        msg := 'ordern fick inte den valda modellen';
      end if;
    end if;
    test := 'förbedömningen: taket ur den valda modellens historik (snitt 4,4 kr ⇒ minst 6,6 kr), inte den sparade';
    ok := msg is null; detalj := coalesce(msg, m_lev || '/' || m_mod || ': ' || (v2 #>> '{tak,sek}') || ' kr'); return next;

    -- 4. Första stoppet vid kostnadstaket: ordern har budget kvar, så ingen fråga; händelsen korningstak_omforsok.
    msg := null;
    b0 := (select budget_sek from zeus_byggorder where id = o);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(), error = stopp where id = tk;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', m_lev, 'modell', m_mod,
                                                     'minuter', 3, 'steg', 9, 'fel', stopp));
    if (select felsignatur from zeus_forsok where order_id = o order by id desc limit 1) is distinct from 'kostnadstak' then
      msg := 'försöket fick inte felsignaturen kostnadstak';
    elsif exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.forklaring like '%' || o || '%') then
      msg := 'första stoppet lade en fråga i beslutskön';
    elsif (select count(*) from agent_events e where e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = o::text) <> 1 then
      msg := 'händelsen korningstak_omforsok saknas';
    elsif not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
      msg := 'uppdraget ligger inte i felkön efter stoppet: ' || (select status || '/' || coalesce(i_felko::text, '-') from agent_tasks where id = tk);
    end if;
    test := 'första stoppet vid kostnadstaket med budget kvar: ingen fråga, Zeus tar det';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- Svepets vakter med stoppet kvar (visas som fall 10): nödstopp, paus och en begärd körning väntar; en plan som inte är
    -- godkänd och ett nyare försök frågar; ett trasigt stopp rullar bara tillbaka sig självt. Varje del rullas tillbaka.
    msg_vakt := null;
    v_plan := (select plan_id from zeus_byggorder where id = o);
    foreach v_fall in array array['nodstopp', 'paus', 'korning', 'plan', 'nyare', 'trasig'] loop
      begin
        if v_fall = 'nodstopp' then
          update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        elsif v_fall = 'paus' then
          perform set_config('zeus.paus_fn', '1', true);
          insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (p, 'pausar', 'Bygge', now())
          on conflict (project_id) do update set lage = 'pausar';
          perform set_config('zeus.paus_fn', '', true);
        elsif v_fall = 'korning' then
          perform set_config('zeus.moln_korning_fn', '1', true);
          insert into zeus_moln_korningar (task_id, forsok, status, byggorder_id) values (tk, 0, 'begard', o);
          perform set_config('zeus.moln_korning_fn', '', true);
        elsif v_fall = 'plan' then
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggplaner set status = 'ersatt' where id = v_plan;
          perform set_config('zeus.byggorder_fn', '', true);
        elsif v_fall = 'nyare' then
          insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, provider, model, kostnad_sek, resultat, felsignatur)
          values (p, o, tk, 'bygg', m_lev, m_mod, 0, 'fel', 'miljo');
        else
          insert into agent_events (task_id, event_type, data)
          values (tk, 'korningstak_omforsok', jsonb_build_object('order', o, 'forsok', 'inte ett tal'));
        end if;
        perform zeus_byggorder_budget_svep();
        if v_fall = 'nodstopp' then
          perform zeus_korningstak_omforsok_svep();  -- även direkt: omstarten har en egen nödstoppsvakt
        end if;
        if v_fall in ('nodstopp', 'paus', 'korning') then
          if exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar' and e.data ->> 'order' = o::text)
             or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
             or (select budget_sek from zeus_byggorder where id = o) <> b0
             or exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.forklaring like '%' || o || '%') then
            msg_vakt := coalesce(msg_vakt || '; ', '') || v_fall || ': svepet väntade inte';
          end if;
        elsif v_fall in ('plan', 'nyare') then
          if not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar'
                           and e.data ->> 'order' = o::text and e.data ->> 'utfall' = 'fragad')
             or exists (select 1 from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
                          and e.data ->> 'via' = 'korningstak_omforsok') then
            msg_vakt := coalesce(msg_vakt || '; ', '') || v_fall || ': svepet körde om eller frågade inte';
          end if;
        elsif not exists (select 1 from agent_tasks where id = tk and status = 'pending')
              or not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_fel' and e.data ->> 'order' = o::text) then
          msg_vakt := coalesce(msg_vakt || '; ', '') || 'trasig: ett trasigt stopp stoppade omstarten av det riktiga';
        end if;
        raise exception 'zeus_selftest_245_inre';
      exception when others then
        perform set_config('zeus.moln_korning_fn', '', true);
        perform set_config('zeus.paus_fn', '', true);
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_selftest_245_inre' then msg_vakt := coalesce(msg_vakt || '; ', '') || v_fall || ': ' || sqlerrm; end if;
      end;
    end loop;

    -- 5. Svepet frågar som förut när ordern inte går att köra om (ordern stoppad), och stoppvakten höjer inte budgeten
    --    och kör inte om efteråt (229:s höjning hoppar över ordern); provet rullas tillbaka.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'stoppad' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      perform zeus_byggorder_budget_svep();
      if not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                       and a.forklaring like '%' || o || '%' and a.forklaring like 'Försöket stoppades vid kostnadstaket%') then
        msg := 'ingen fråga när Zeus inte kunde köra om';
      elsif not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar'
                          and e.data ->> 'order' = o::text and e.data ->> 'utfall' = 'fragad') then
        msg := 'utfallet fragad loggades inte';
      elsif exists (select 1 from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
                      and e.data ->> 'via' = 'korningstak_omforsok') then
        msg := 'en stoppad order kördes om';
      end if;
      if msg is null then
        perform zeus_stoppvakt();
        if (select budget_sek from zeus_byggorder where id = o) <> b0
           or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
           or (select count(*) from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                 and a.forklaring like '%' || o || '%') <> 1 then
          msg := 'stoppvakten höjde budgeten eller körde om efter frågan: budget '
                 || (select budget_sek from zeus_byggorder where id = o) || ', uppdraget '
                 || (select status || '/' || i_felko from agent_tasks where id = tk);
        end if;
      end if;
      raise exception 'zeus_selftest_245_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_245_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'svepet frågar som förut när ordern inte går att köra om';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Svepet kör om en gång (zeus_byggorder_kor_igen), utan att höja budgeten; ett nytt svep gör inget mer.
    msg := null;
    n := zeus_byggorder_budget_svep();
    perform zeus_byggorder_budget_svep();
    if not exists (select 1 from agent_tasks where id = tk and status = 'pending' and not i_felko) then
      msg := 'uppdraget kördes inte om: ' || (select status from agent_tasks where id = tk);
    elsif (select count(*) from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
             and e.data ->> 'via' = 'korningstak_omforsok' and e.data ->> 'aktor' = 'zeus') <> 1 then
      msg := 'händelsen felko_kor_igen (via korningstak_omforsok) saknas eller kom två gånger';
    elsif (select budget_sek from zeus_byggorder where id = o) <> b0 then
      msg := 'budgeten höjdes';
    elsif (select count(*) from agent_events e where e.event_type = 'korningstak_omforsok_klar' and e.data ->> 'order' = o::text) <> 1
          or not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar'
                           and e.data ->> 'order' = o::text and e.data ->> 'utfall' = 'startad') then
      msg := 'utfallet startad loggades inte exakt en gång';
    elsif exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.forklaring like '%' || o || '%') then
      msg := 'en fråga skapades ändå';
    end if;
    test := 'svepet kör om en gång utan att höja budgeten';
    ok := msg is null; detalj := coalesce(msg, n || ' omstartad'); return next;

    -- 7. Andra stoppet vid taket på samma order frågar som förut; Zeus kör inte om igen.
    msg := null;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(), error = stopp where id = tk;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', m_lev, 'modell', m_mod,
                                                     'minuter', 3, 'steg', 9, 'fel', stopp));
    if (select count(*) from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
          and a.forklaring like '%' || o || '%') <> 1 then
      msg := 'andra stoppet frågade inte';
    elsif (select count(*) from agent_events e where e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = o::text) <> 1 then
      msg := 'andra stoppet gav en ny omstart';
    else
      -- Bara frågan: stoppvakten (229:s höjning i svepet) höjer inte budgeten och kör inte om.
      perform zeus_stoppvakt();
      perform zeus_stoppvakt();
      if (select budget_sek from zeus_byggorder where id = o) <> b0
         or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
         or (select count(*) from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
               and a.forklaring like '%' || o || '%') <> 1 then
        msg := 'stoppvakten höjde budgeten eller körde om efter andra stoppet: budget '
               || (select budget_sek from zeus_byggorder where id = o) || ', uppdraget '
               || (select status || '/' || i_felko from agent_tasks where id = tk);
      end if;
    end if;
    test := 'andra stoppet vid taket på samma order går till beslutskön, utan höjning och omstart';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Tidstaket frågar alltid; en order utan budget kvar (mer än försökets kostnad) frågar.
    msg := null;
    if zeus_korningstak_omforsok_tillatet(gen_random_uuid(), 0) then
      msg := 'en order utan budget fick köras om';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status)
    select plan_id, project_id, 2, 1, 'Selftest 245 tid', mal, klart_nar, sokvagar, 30, 'planerad' from zeus_byggorder where id = o
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '', true);
    if msg is null and not zeus_korningstak_omforsok_tillatet(o2, 1) then
      msg := 'en ny order med budget kvar fick inte köras om';
    elsif msg is null and zeus_korningstak_omforsok_tillatet(o2, 31) then
      msg := 'ett försök som kostade mer än det som är kvar fick köras om';
    end if;
    test := 'tidstaket och en order utan budget kvar frågar som förut';
    ok := msg is null and pg_get_functiondef('zeus_forsok_logga(uuid,jsonb)'::regprocedure)
                          like '%if v_sig = ''kostnadstak'' and o.id is not null and zeus_korningstak_omforsok_tillatet(o.id, v_kost) then%';
    detalj := coalesce(msg, 'ok'); return next;

    -- 9. Äldre självtester (zeus.modellbudget_prov) ser 205:s regel och ingen omstart.
    perform set_config('zeus.modellbudget_prov', '1', true);
    test := 'äldre självtester (zeus.modellbudget_prov): inget historikgolv och ingen omstart';
    ok := (zeus_forsok_tak(0.4, 30, o, m_lev, m_mod, m_klass) ->> 'sek')::numeric
            = round(greatest(0.6, coalesce((select 2 * max(f.kostnad_sek) from zeus_forsok f where f.order_id = o and f.felsignatur = 'kostnadstak'), 0)), 2)
      and not zeus_korningstak_omforsok_tillatet(o2, 1);
    detalj := null; return next;
    perform set_config('zeus.modellbudget_prov', '', true);

    test := 'svepets vakter: nödstopp, paus och begärd körning väntar; ej godkänd plan och nyare försök frågar; ett trasigt stopp isoleras';
    ok := msg_vakt is null; detalj := coalesce(msg_vakt, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 11. Rättigheter: inget nytt för API-rollerna; bara molnbygget loggar försök och sparar förbedömningen.
  test := 'rättigheter: API-rollerna når inte golvet, taket, omstarten eller frågan';
  ok := not has_function_privilege('authenticated', 'zeus_forsok_tak_golv(uuid,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_tak(numeric,numeric,uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_forsok_snittkostnad(text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_korningstak_omforsok_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_korningstak_omforsok_tillatet(uuid,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_korningstak_omforsok_anvand(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_korningstak_fraga(zeus_byggorder,uuid,zeus_forsok)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_budget_svep()', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_korningstak_245() from public, anon, authenticated, service_role;
