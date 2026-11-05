-- 232: interna stopp avgörs i databasen (beslutsklass BK-A, docs/zeus/AUTONOMI.md).
--
-- Tobias 2026-11-05: Zeus fattar interna beslut själv; beslutskön får bara frågor i BK-B och BK-C, och en BK-A-fråga
-- i kön räknas som ett fel. Han godkände planen (refactored-knitting-melody, fas 1 punkt 4) och bad om 232 samma
-- dag. Tobias har också gett sitt ja till punkt 6 nedan, att gamla öppna BK-A-frågor i kön stängs med motiveringen
-- "Zeus beslutade" (en ändring av befintliga rader i zeus_agarbeslut, SQL-villkoret i docs/ZEUS-UPPDRAG.md); den
-- görs bara med markören zeus.drift_ja ('232 …') och loggas per fråga.
--
-- I dag lägger förbedömningen (203), körningstaket (203/204) och tidsestimatet (207/224) en fråga i beslutskön
-- (zeus_byggorder_paus), och "kör igen", "dela" och "godkänn tiden" väntar på ägaren eller på Claude.
--
-- 1. Beslutsklassen. zeus_beslutsklass(typ, fragat_av, text) ger A, B eller C för en fråga. C: merge och drift
--    (merge_pr, drift_migration), DDL- och mergevakten, skyddsreglerna och allt som rör nycklar, konton, lösenord,
--    radering och destruktiv SQL, nödstoppet, totaltaket, pengar ut eller juridik. B: fasgrinden (Lansering och
--    uppåt) och allt som rör publicering, utskick, annonser, betalning, pris, avtal, villkor, personuppgifter,
--    kunder eller kontakt. Annars A. Vid tvekan den strängare klassen (ordet räcker).
-- 2. Åtgärden. Bara tre interna stopp avgörs: kor_igen (förbedömningen eller körningstaket rekommenderar "Kör
--    igen"), dela ("Godkänn delningen" eller "Dela delen") och tid (tidsestimatet "godkänn N min" med N högst
--    bygge.tid_zeus_max_min, standard 60). Allt annat går till kön som förut, även i klass A (till exempel
--    stoppvaktens frågor och eskaleringarna "Claude utreder", som är skyddet mot loopar).
-- 3. En ny fråga i klass A med en åtgärd skapas inte som ägarfråga: triggern före insert sätter status ja,
--    besvarad_at och kommentaren "Zeus beslutade (232): …". Beslutet loggas i zeus_sjalvandring (vad beslut) och i
--    händelsen zeus_beslut_a, och raden i zeus_beslut_zeus följer verkställningen. Spärrar: beslut.zeus_a_auto,
--    nödstoppet, projektet aktivt och inte pausat, Zeus egen cell bara med sjalvbygge.pa (211), kor_igen högst
--    beslut.zeus_kor_igen_max gånger per order (standard 2, högst 2: governance attempts) och dela en gång per order.
-- 4. Verkställningen (zeus_beslut_zeus_verkstall) körs när frågan skapas, när uppdraget hamnar i felkön, när
--    tidsbeslutet sparas (207) och i svepet zeus_beslut_zeus_svep (pg_cron zeus-beslut-svep, var tionde minut):
--    kor_igen gör uppdraget pending som ägarens Kör igen (208: felkön tömd, försöken nollställda, händelsen
--    felko_kor_igen med aktor zeus); tid sätter orderns godkända tid och kör igen som 207:s ja; dela lägger ett
--    planeringsuppdrag för en ny version av planen där delen delas (231:s zeus_byggdel_ny_version, med dess
--    spärrar och tak). Frågan blir verkstalld med "Zeus beslutade (232): …". Går beslutet inte att verkställa
--    (taket, spärren, en tid över gränsen, eller inget hände på två dygn) går frågan tillbaka till kön som väntande.
-- 5. Ångra: zeus_sjalvandring_angra (kopierad i sin helhet från 231) ångrar ett beslut så länge det inte har börjat:
--    uppdraget går tillbaka till felkön, den tidigare tiden återställs, planeringsuppdraget avbryts, och frågan
--    öppnas för ägaren.
-- 6. Gamla öppna frågor som enligt punkt 1–3 hör till klass A med en åtgärd stängs: zeus_beslut_a_stang_gamla(markör)
--    beslutar dem som en ny fråga (status ja, "Zeus beslutade (232)", loggat per fråga i zeus_sjalvandring med
--    markören som bevis, och händelsen agarbeslut_a_stangda_232). Migrationen anropar den bara när zeus.drift_ja
--    börjar med 232. Frågor i B och C och frågor utan åtgärd rörs inte.
-- 7. zeus_selftest_beslut_232() och mutationsproven tests/db/beslut_232.sql.
--
-- Inga rader raderas. Utom punkt 6 ändras inga befintliga rader. Kör efter 231; en spärr överst avbryter om 231
-- saknas.
-- Kör: select * from zeus_selftest_beslut_232();

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_byggdel_ny_version(uuid,text,text)') is null
     or to_regprocedure('zeus_byggplan_godkann_auto(bigint)') is null
     or pg_get_functiondef('zeus_sjalvandring_angra(bigint)'::regprocedure) not like '%231%' then
    raise exception '232: kör 231 först; 232 bygger på 231:s nya version av en del och ångra';
  end if;
end $ordning$;

-- ================================================================ inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('beslut.zeus_a_auto', 'true', 'true', 'bool', null, null, null, null,
   'På: interna stopp i klass A (kör igen, dela och tid inom gränsen) avgörs av Zeus och blir loggade beslut i stället för frågor i beslutskön (232). Av: de går till kön som förut.'),
  ('beslut.zeus_kor_igen_max', '2', '2', 'heltal', 0, 2, null, 'gånger',
   'Så många gånger per byggorder kör Zeus själv igen efter ett stopp i förbedömningen eller körningstaket (232). Högst 2 (två försök, sedan eskalering). 0 = av.'),
  ('bygge.tid_zeus_max_min', '60', '60', 'heltal', 0, 180, null, 'min',
   'Zeus godkänner själv ett tidsestimat för en del upp till så här många minuter (232). Längre tid går till dig. 0 = av.')
on conflict (nyckel) do nothing;

-- ================================================================ självändringen 'beslut'

alter table zeus_sjalvandring drop constraint if exists zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'budget', 'fas', 'byggplan', 'beslut'));

-- ================================================================ tabellen

create table if not exists zeus_beslut_zeus (
  agarbeslut_id uuid primary key references zeus_agarbeslut(id),
  atgard text not null check (atgard in ('kor_igen', 'tid', 'dela')),
  order_id uuid references zeus_byggorder(id),
  task_id uuid references agent_tasks(id),
  project_id uuid references board_projects(id),
  minuter numeric,
  status text not null default 'vantar' check (status in ('vantar', 'verkstalld', 'tillbaka', 'inaktuell', 'angrad')),
  resultat text check (resultat is null or length(resultat) <= 2000),
  detalj jsonb not null default '{}'::jsonb,
  sjalvandring_id bigint references zeus_sjalvandring(id),
  skapad_at timestamptz not null default now(),
  verkstalld_at timestamptz
);
create index if not exists zeus_beslut_zeus_task on zeus_beslut_zeus (task_id) where status = 'vantar';
create index if not exists zeus_beslut_zeus_order on zeus_beslut_zeus (order_id);
alter table zeus_beslut_zeus enable row level security;
drop policy if exists zeus_beslut_zeus_agaren_laser on zeus_beslut_zeus;
create policy zeus_beslut_zeus_agaren_laser on zeus_beslut_zeus for select to authenticated using (public.is_admin());
revoke all on zeus_beslut_zeus from public, anon, authenticated, service_role;
grant select on zeus_beslut_zeus to authenticated, service_role;

-- ================================================================ 1–2. klass och åtgärd

create or replace function zeus_beslutsklass(p_typ text, p_fragat_av text, p_text text)
returns text language sql immutable set search_path = public as $$
  select case
    when coalesce(p_typ, '') in ('merge_pr', 'drift_migration')
      or coalesce(p_fragat_av, '') in ('ddl_vakt', 'merge_vakt', 'skyddsregel')
      or lower(coalesce(p_text, '')) ~ ('(nyckel|nycklar|konto|lösenord|hemlig|token|service_role|vault|radera|ta bort data|drop table'
                                        || '|truncate|delete from|nödstopp|totaltak|utbetalning|återbetalning|överföring|bokför'
                                        || '|juridik|\.github/|c-listan)') then 'C'
    when coalesce(p_fragat_av, '') in ('fasgrind', 'utskick', 'publicera', 'stripe', 'annons')
      or lower(coalesce(p_text, '')) ~ ('(publicer|lanser|utskick|mejl|e-post|nyhetsbrev|annons|betal|stripe|faktur|\mpris\M'
                                        || '|avtal|villkor|personuppgift|gdpr|kund|kontakta|outreach)') then 'B'
    else 'A' end
$$;

-- Åtgärden för ett internt stopp, eller null (frågan går då till kön).
create or replace function zeus_beslut_atgard(p_fragat_av text, p_rekommendation text)
returns text language sql immutable set search_path = public as $$
  select case
    when p_fragat_av in ('forbedomning', 'korningstak') and coalesce(p_rekommendation, '') ~* '^\s*kör igen' then 'kor_igen'
    when p_fragat_av in ('forbedomning', 'korningstak')
         and coalesce(p_rekommendation, '') ~* '^\s*(godkänn delningen|dela delen)' then 'dela'
    when p_fragat_av = 'tidsestimat' and coalesce(p_rekommendation, '') ~* 'godkänn\s+[0-9]+([.,][0-9]+)?\s*min' then 'tid'
  end
$$;

-- Bedömningen av en fråga: klass, åtgärd, order, uppdrag och hindret (null när Zeus beslutar).
create or replace function zeus_beslut_zeus_bedom(a zeus_agarbeslut)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_klass text := zeus_beslutsklass(a.typ, a.fragat_av,
                    coalesce(a.rubrik, '') || ' ' || coalesce(a.forklaring, '') || ' ' || coalesce(a.rekommendation, '')
                    || ' ' || coalesce(a.alternativ::text, ''));
  v_atgard text := zeus_beslut_atgard(a.fragat_av, a.rekommendation);
  v_order uuid := substring(coalesce(a.forklaring, '') from 'Order ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})')::uuid;
  o zeus_byggorder;
  bp board_projects;
  v_min numeric;
  v_hinder text;
  v_max int := least(greatest(coalesce((zeus_installning('beslut.zeus_kor_igen_max') #>> '{}')::int, 2), 0), 2);
  v_tidmax int := coalesce((zeus_installning('bygge.tid_zeus_max_min') #>> '{}')::int, 60);
begin
  select * into o from zeus_byggorder where id = v_order;
  select * into bp from board_projects where id = coalesce(o.project_id, a.project_id);
  if v_atgard = 'tid' then
    v_min := replace(substring(a.rekommendation from '(?i)godkänn\s+([0-9]+(?:[.,][0-9]+)?)\s*min'), ',', '.')::numeric;
  end if;
  v_hinder := case
    when not coalesce((zeus_installning('beslut.zeus_a_auto') #>> '{}')::boolean, false) then 'beslut.zeus_a_auto är av'
    when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'nödstoppet är på'
    when v_klass <> 'A' then 'frågan är i klass ' || v_klass
    when v_atgard is null then 'ingen åtgärd som Zeus avgör'
    when o.id is null then 'frågan pekar inte ut en byggorder'
    when bp.status is distinct from 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(bp.id)
      then 'projektet är inte aktivt eller pausas'
    when zeus_projekt_sjalv(bp.id) and not coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)
      then 'Zeus egen cell: sjalvbygge.pa är av (211)'
    when v_atgard = 'kor_igen' and (select count(*) from zeus_beslut_zeus z where z.order_id = o.id and z.atgard = 'kor_igen'
                                      and z.status in ('vantar', 'verkstalld')) >= v_max
      then 'taket: Zeus har kört ordern igen ' || v_max || ' gånger (beslut.zeus_kor_igen_max)'
    when v_atgard = 'dela' and exists (select 1 from zeus_beslut_zeus z where z.order_id = o.id and z.atgard = 'dela'
                                         and z.status in ('vantar', 'verkstalld'))
      then 'Zeus har redan delat ordern en gång'
    when v_atgard = 'tid' and (v_min is null or v_tidmax <= 0 or v_min > v_tidmax)
      then 'tiden ' || coalesce(v_min::text, '?') || ' min är över gränsen bygge.tid_zeus_max_min (' || v_tidmax || ' min)'
  end;
  return jsonb_build_object('klass', v_klass, 'atgard', v_atgard, 'order', o.id, 'task', o.task_id, 'project_id', bp.id,
                            'minuter', v_min, 'hinder', v_hinder);
end $$;

-- ================================================================ 3. en ny fråga blir ett beslut

create or replace function zeus_agarbeslut_bk_a()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v jsonb;
begin
  if coalesce(new.status, 'vantar') <> 'vantar' then
    return new;
  end if;
  begin
    v := zeus_beslut_zeus_bedom(new);
  exception when others then
    -- Ett fel i bedömningen stoppar aldrig frågan; den går till ägaren som förut.
    insert into agent_events (event_type, data)
    values ('zeus_beslut_a_fel', jsonb_build_object('fragat_av', new.fragat_av, 'fel', left(sqlerrm, 300)));
    return new;
  end;
  if v ->> 'hinder' is null then
    new.status := 'ja';
    new.besvarad_at := now();
    new.kommentar := left('Zeus beslutade (232): ' || case v ->> 'atgard' when 'kor_igen' then 'kör igen'
                                                                          when 'dela' then 'dela delen'
                                                                          else 'godkänn ' || (v ->> 'minuter') || ' min' end
                          || '. Verkställs av databasen; ångra med zeus_sjalvandring_angra.', 1000);
  end if;
  return new;
end $$;

drop trigger if exists zeus_agarbeslut_a_bk_a on zeus_agarbeslut;
create trigger zeus_agarbeslut_a_bk_a before insert on zeus_agarbeslut
  for each row execute function zeus_agarbeslut_bk_a();

-- Registrerar Zeus beslut: raden i zeus_beslut_zeus, självändringen och händelsen.
create or replace function zeus_beslut_zeus_registrera(p_id uuid, p_markor text)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  a zeus_agarbeslut;
  v jsonb;
  v_sj bigint;
begin
  select * into a from zeus_agarbeslut where id = p_id;
  if a.id is null or exists (select 1 from zeus_beslut_zeus z where z.agarbeslut_id = p_id) then
    return null;
  end if;
  v := zeus_beslut_zeus_bedom(a);
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('beslut', (v ->> 'project_id')::uuid, 'agarbeslut:' || a.id, 'vantar', v ->> 'atgard',
          left('Zeus beslutade (232, BK-A): ' || a.rubrik || '. Rekommendation: ' || coalesce(a.rekommendation, '') || '.', 2000),
          jsonb_build_object('fragat_av', a.fragat_av, 'klass', v ->> 'klass', 'atgard', v ->> 'atgard', 'order', v ->> 'order',
                             'task', v ->> 'task', 'minuter', v -> 'minuter', 'markor', p_markor))
  returning id into v_sj;
  insert into zeus_beslut_zeus (agarbeslut_id, atgard, order_id, task_id, project_id, minuter, sjalvandring_id, detalj)
  values (a.id, v ->> 'atgard', (v ->> 'order')::uuid, (v ->> 'task')::uuid, (v ->> 'project_id')::uuid,
          (v ->> 'minuter')::numeric, v_sj, jsonb_build_object('markor', p_markor));
  insert into agent_events (task_id, event_type, data)
  values ((v ->> 'task')::uuid, 'zeus_beslut_a', jsonb_build_object('agarbeslut', a.id, 'fragat_av', a.fragat_av,
          'atgard', v ->> 'atgard', 'order', v ->> 'order', 'sjalvandring', v_sj, 'klass', 'A', 'markor', p_markor));
  return v_sj;
end $$;

create or replace function zeus_agarbeslut_bk_a_logg()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform zeus_beslut_zeus_registrera(new.id, null);
  exception when others then
    -- Gick beslutet inte att registrera går frågan till ägaren som förut.
    update zeus_agarbeslut set status = 'vantar', besvarad_at = null, kommentar = null where id = new.id and status = 'ja';
    insert into agent_events (event_type, data)
    values ('zeus_beslut_a_fel', jsonb_build_object('agarbeslut', new.id, 'fel', left(sqlerrm, 300)));
    return null;
  end;
  begin
    perform zeus_beslut_zeus_verkstall(new.id);
  exception when others then
    insert into agent_events (event_type, data)
    values ('zeus_beslut_a_fel', jsonb_build_object('agarbeslut', new.id, 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;

drop trigger if exists zeus_agarbeslut_a_bk_a_logg on zeus_agarbeslut;
create trigger zeus_agarbeslut_a_bk_a_logg after insert on zeus_agarbeslut
  for each row when (new.status = 'ja' and new.kommentar like 'Zeus beslutade (232)%')
  execute function zeus_agarbeslut_bk_a_logg();

-- ================================================================ 4. verkställningen

-- Kör ett uppdrag i felkön igen, som ägarens Kör igen (208), med Zeus som aktör.
create or replace function zeus_beslut_kor_igen(p_task uuid, p_beslut uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
         claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
         tidigare_kostnad_sek = coalesce(cost_sek, 0),
         tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0),
         felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen av Zeus (232).', 2000)
   where id = p_task and i_felko and status = 'failed';
  get diagnostics n = row_count;
  perform set_config('zeus.uppdrag_fn', '', true);
  if n > 0 then
    insert into agent_events (task_id, event_type, data)
    values (p_task, 'felko_kor_igen', jsonb_build_object('aktor', 'zeus', 'via', '232', 'beslut', p_beslut));
  end if;
  return n;
end $$;

-- Verkställer Zeus beslut om det går nu. Returnerar radens status efteråt.
create or replace function zeus_beslut_zeus_verkstall(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  z zeus_beslut_zeus;
  t agent_tasks;
  tb record;
  v_res text;
  v_till text;  -- verkstalld, tillbaka, inaktuell eller null (väntar)
  v_uppdrag uuid;
  v_fore numeric;
  v_detalj text;
  v_tidmax int := coalesce((zeus_installning('bygge.tid_zeus_max_min') #>> '{}')::int, 60);
begin
  select * into z from zeus_beslut_zeus where agarbeslut_id = p_id for update;
  if z.agarbeslut_id is null or z.status <> 'vantar' then
    return coalesce(z.status, 'saknas');
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'vantar';
  end if;
  select * into t from agent_tasks where id = z.task_id;
  if z.atgard = 'dela' then
    select coalesce(nullif(fb.delningsforslag::text, '[]'), left(fb.motivering, 1500)) into v_detalj
      from zeus_byggorder_forbedomning fb where fb.order_id = z.order_id order by fb.id desc limit 1;
    v_uppdrag := zeus_byggdel_ny_version(z.order_id, 'dela', coalesce(v_detalj,
                   (select left(forklaring, 1500) from zeus_agarbeslut where id = p_id)));
    if v_uppdrag is null then
      v_till := 'tillbaka';
      v_res := 'Zeus kunde inte dela delen: ' || coalesce((select e.data ->> 'hinder' from agent_events e
                 where e.event_type = 'byggdel_ny_version_hinder' and e.data ->> 'order' = z.order_id::text
                 order by e.created_at desc limit 1), 'okänt hinder') || '.';
    else
      v_till := 'verkstalld';
      v_res := 'delen delas; Zeus lade planeringsuppdraget ' || v_uppdrag || ' (en ny version av planen prövas som andra förslag, 231).';
    end if;
  elsif t.id is null or t.status in ('completed', 'cancelled') then
    v_till := 'inaktuell';
    v_res := 'Uppdraget är ' || coalesce(t.status, 'borta') || '; inget behövde göras.';
  elsif z.atgard = 'kor_igen' then
    if t.i_felko and t.status = 'failed' then
      perform zeus_beslut_kor_igen(t.id, p_id);
      v_till := 'verkstalld';
      v_res := 'uppdraget körs igen (förbedömningen väljer nästa steg i trappan).';
    elsif z.skapad_at < now() - interval '2 days' then
      v_till := case when t.status = 'pending' then 'verkstalld' else 'tillbaka' end;
      v_res := case when t.status = 'pending' then 'uppdraget kördes redan igen.'
                    else 'uppdraget kom aldrig till felkön på två dygn; frågan går till ägaren.' end;
    end if;
  else  -- tid
    select * into tb from zeus_tidsbeslut where agarbeslut_id = p_id;
    if tb.agarbeslut_id is not null and (tb.minuter > v_tidmax or v_tidmax <= 0) then
      v_till := 'tillbaka';
      v_res := 'tiden ' || tb.minuter || ' min är över gränsen bygge.tid_zeus_max_min (' || v_tidmax || ' min).';
    elsif tb.agarbeslut_id is not null and t.i_felko and t.status = 'failed' then
      select godkand_min into v_fore from zeus_byggorder where id = tb.order_id;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = tb.minuter, uppdaterad_at = now() where id = tb.order_id;
      perform set_config('zeus.byggorder_fn', '', true);
      perform zeus_beslut_kor_igen(t.id, p_id);
      update zeus_beslut_zeus set detalj = detalj || jsonb_build_object('godkand_min_fore', v_fore) where agarbeslut_id = p_id;
      v_till := 'verkstalld';
      v_res := 'tiden ' || tb.minuter || ' min är godkänd (tak ' || zeus_tid_tak_min(tb.minuter) || ' min); delen körs igen.';
    elsif z.skapad_at < now() - interval '2 days' then
      v_till := 'tillbaka';
      v_res := 'tidsbeslutet kunde inte verkställas på två dygn; frågan går till ägaren.';
    end if;
  end if;
  if v_till is null then
    return 'vantar';
  end if;
  update zeus_beslut_zeus
     set status = v_till, resultat = left(v_res, 2000), verkstalld_at = now(),
         detalj = detalj || case when v_uppdrag is not null then jsonb_build_object('uppdrag', v_uppdrag) else '{}'::jsonb end
                         || jsonb_build_object('felko_at', t.felko_at)
   where agarbeslut_id = p_id;
  if v_till = 'tillbaka' then
    update zeus_agarbeslut set status = 'vantar', besvarad_at = null, kommentar = null,
           resultat = left('Zeus kunde inte avgöra frågan själv (232): ' || v_res, 2000)
     where id = p_id and status = 'ja';
  else
    update zeus_agarbeslut set status = v_till, verkstalld_at = now(), resultat = left('Zeus beslutade (232): ' || v_res, 2000)
     where id = p_id and status = 'ja';
  end if;
  insert into agent_events (task_id, event_type, data)
  values (z.task_id, 'zeus_beslut_a_' || v_till, jsonb_build_object('agarbeslut', p_id, 'atgard', z.atgard, 'order', z.order_id,
          'resultat', left(v_res, 500), 'klass', 'A'));
  return v_till;
end $$;

-- Uppdraget hamnade i felkön: Zeus väntande beslut för det verkställs.
create or replace function zeus_beslut_zeus_felko()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  for v_id in select z.agarbeslut_id from zeus_beslut_zeus z where z.task_id = new.id and z.status = 'vantar' loop
    begin
      perform zeus_beslut_zeus_verkstall(v_id);
    exception when others then
      insert into agent_events (task_id, event_type, data)
      values (new.id, 'zeus_beslut_a_fel', jsonb_build_object('agarbeslut', v_id, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return null;
end $$;

drop trigger if exists zeus_beslut_zeus_felko on agent_tasks;
create trigger zeus_beslut_zeus_felko after update on agent_tasks
  for each row when (new.i_felko and not old.i_felko and new.status = 'failed')
  execute function zeus_beslut_zeus_felko();

-- Tidsbeslutet (207) sparas efter frågan: verkställ om uppdraget redan ligger i felkön.
create or replace function zeus_beslut_zeus_tidsbeslut()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform zeus_beslut_zeus_verkstall(new.agarbeslut_id);
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.task_id, 'zeus_beslut_a_fel', jsonb_build_object('agarbeslut', new.agarbeslut_id, 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;

drop trigger if exists zeus_beslut_zeus_tidsbeslut on zeus_tidsbeslut;
create trigger zeus_beslut_zeus_tidsbeslut after insert on zeus_tidsbeslut
  for each row execute function zeus_beslut_zeus_tidsbeslut();

-- Svepet: väntande beslut verkställs eller går tillbaka till ägaren efter två dygn.
create or replace function zeus_beslut_zeus_svep()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  n int := 0;
begin
  for v_id in select z.agarbeslut_id from zeus_beslut_zeus z where z.status = 'vantar' order by z.skapad_at limit 100 loop
    begin
      if zeus_beslut_zeus_verkstall(v_id) <> 'vantar' then
        n := n + 1;
      end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('zeus_beslut_a_fel', jsonb_build_object('agarbeslut', v_id, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $$;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-beslut-svep', '*/10 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_beslut_zeus_svep()$c$);
  end if;
end $$;

-- ================================================================ 5. ångra

create or replace function zeus_beslut_zeus_angra(s zeus_sjalvandring)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  z zeus_beslut_zeus;
  t agent_tasks;
  n int := 0;
begin
  select * into z from zeus_beslut_zeus where agarbeslut_id = substr(s.nyckel, 12)::uuid for update;
  if z.agarbeslut_id is null or z.status not in ('vantar', 'verkstalld') then
    raise exception 'zeus_spärr: beslutet finns inte eller har redan gått tillbaka till ägaren (%)', coalesce(z.status, 'saknas');
  end if;
  if z.status = 'verkstalld' then
    select * into t from agent_tasks where id = coalesce(nullif(z.detalj ->> 'uppdrag', '')::uuid, z.task_id) for update;
    if t.id is null or t.status <> 'pending' or t.claimed_by is not null
       or exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                    and k.status in ('begard', 'startad')) then
      raise exception 'zeus_spärr: beslutet har redan börjat verkställas; det kan inte ångras';
    end if;
    perform set_config('zeus.uppdrag_fn', '1', true);
    if z.atgard = 'dela' then
      update agent_tasks set status = 'cancelled' where id = t.id and status = 'pending';
    else
      update agent_tasks set status = 'failed', i_felko = true,
             felko_at = coalesce(nullif(z.detalj ->> 'felko_at', '')::timestamptz, now()),
             felko_orsak = left(coalesce(felko_orsak, '') || ' Ägaren ångrade Zeus beslut (232).', 2000)
       where id = t.id and status = 'pending';
    end if;
    get diagnostics n = row_count;
    perform set_config('zeus.uppdrag_fn', '', true);
    if z.atgard = 'tid' and z.detalj ? 'godkand_min_fore' then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = nullif(z.detalj ->> 'godkand_min_fore', '')::numeric, uppdaterad_at = now()
       where id = z.order_id and status = 'planerad';
      perform set_config('zeus.byggorder_fn', '', true);
    end if;
  end if;
  update zeus_beslut_zeus set status = 'angrad', verkstalld_at = now(),
         resultat = left(coalesce(resultat || ' ', '') || 'Ägaren ångrade beslutet.', 2000)
   where agarbeslut_id = z.agarbeslut_id;
  update zeus_agarbeslut set status = 'vantar', besvarad_at = null, kommentar = null, verkstalld_at = null,
         resultat = 'Ägaren ångrade Zeus beslut (232); frågan väntar på ditt svar.'
   where id = z.agarbeslut_id and status in ('ja', 'verkstalld');
  insert into agent_events (task_id, event_type, data)
  values (z.task_id, 'zeus_beslut_a_angrad', jsonb_build_object('agarbeslut', z.agarbeslut_id, 'atgard', z.atgard,
          'sjalvandring', s.id, 'aktor', zeus_owner_actor()));
  return jsonb_build_object('agarbeslut', z.agarbeslut_id, 'atgard', z.atgard, 'atergick', n > 0);
end $$;

-- 231:s funktion (203 med 229:s och 230:s tillägg), kopierad i sin helhet; tillägget (232) är att Zeus beslut om
-- ett internt stopp (vad beslut) kan ångras.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  v_fas text;
  o zeus_byggorder;  -- 229
  v_extra jsonb := '{}'::jsonb;  -- 231
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.angrad_at is not null
     or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')
             or (s.vad = 'budget' and s.nyckel like 'byggorder:%')  -- 229
             or (s.vad = 'fas' and s.project_id is not null)  -- 230
             or (s.vad = 'byggplan' and s.nyckel like 'byggplan:%')  -- 231
             or (s.vad = 'beslut' and s.nyckel like 'agarbeslut:%')) then  -- 232
    raise exception 'zeus_spärr: självändringen finns inte, är redan ångrad eller kan inte ångras här';
  end if;
  if s.vad = 'budget' then
    -- 229: Zeus höjning av en orders budget. Budgeten återställs om ordern inte byggs och ingen har ändrat den sedan.
    select * into o from zeus_byggorder where id = substr(s.nyckel, 11)::uuid for update;
    if o.id is null or o.status not in ('planerad', 'stoppad') or o.budget_sek <> s.till::numeric
       or exists (select 1 from agent_tasks t where t.id = o.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
       or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')) then
      raise exception 'zeus_spärr: budgeten kan inte ångras nu (ordern byggs, är klar eller har fått en annan budget)';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = s.fran::numeric, uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    if o.task_id is not null then
      perform set_config('zeus.byggorder_budget_task', o.task_id::text, true);
      perform set_config('zeus.byggorder_budget_sek', least(s.fran::numeric, 500)::text, true);
      update agent_tasks set budget_sek = budget_sek where id = o.task_id;
      perform set_config('zeus.byggorder_budget_task', '', true);
      perform set_config('zeus.byggorder_budget_sek', '', true);
    end if;
    insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_angrad',
      jsonb_build_object('order', o.id, 'fran', s.till, 'till', s.fran, 'sjalvandring', s.id, 'aktor', zeus_owner_actor()));
  elsif s.vad = 'autonomi' then
    update zeus_autonomi set niva = s.fran, andrad_av = 'agaren', andrad_at = now(), motivering = 'Ägaren ångrade självändring ' || s.id
     where project_id = s.project_id and uppgiftstyp = s.nyckel;
  elsif s.vad = 'fas' then
    -- 230: Zeus automatiska fassteg ångras bara om projektet står kvar i fasen som Zeus satte.
    select phase into v_fas from board_projects where id = s.project_id for update;
    if v_fas is distinct from s.till then
      raise exception 'zeus_spärr: projektet står inte längre i fasen % (fas %); fassteget kan inte ångras', s.till, v_fas;
    end if;
    update board_projects set phase = s.fran where id = s.project_id;
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (s.project_id, s.till, s.fran, 'Fasgrinden (230): ägaren ångrade Zeus fassteg, självändring ' || s.id);
  elsif s.vad = 'byggplan' then
    -- 231: Zeus godkännande av en byggplan.
    v_extra := zeus_byggplan_auto_angra(s);
  elsif s.vad = 'beslut' then
    -- 232: Zeus beslut om ett internt stopp.
    v_extra := zeus_beslut_zeus_angra(s);
  else
    update zeus_initiativ set brief_produkt = s.fran::jsonb ->> 'produkt', brief_teknik = s.fran::jsonb ->> 'teknik',
                              brief_uppdaterad_at = now()
     where id = substr(s.nyckel, 7)::uuid;
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran) || v_extra;
end $$;

-- ================================================================ 6. gamla öppna frågor

-- Stänger öppna frågor som hör till klass A med en åtgärd: de beslutas som en ny fråga (status ja, "Zeus beslutade
-- (232)") och verkställs. Kräver en markör som börjar med 232 (Tobias ja, se huvudet); markören loggas per fråga.
create or replace function zeus_beslut_a_stang_gamla(p_markor text)
returns int language plpgsql security definer set search_path = public as $$
declare
  a zeus_agarbeslut;
  v jsonb;
  n int := 0;
  v_ids jsonb := '[]'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus stänger gamla frågor';
  end if;
  if coalesce(p_markor, '') !~ '^232 ' then
    raise exception 'zeus_spärr: markören saknas (zeus.drift_ja ska börja med "232 ")';
  end if;
  for a in select * from zeus_agarbeslut where status = 'vantar' order by skapad_at for update loop
    v := zeus_beslut_zeus_bedom(a);
    continue when v ->> 'hinder' is not null;
    update zeus_agarbeslut
       set status = 'ja', besvarad_at = now(),
           kommentar = left('Zeus beslutade (232): frågan var i klass A och stängdes (' || p_markor || ').', 1000)
     where id = a.id and status = 'vantar';
    perform zeus_beslut_zeus_registrera(a.id, left(p_markor, 200));
    perform zeus_beslut_zeus_verkstall(a.id);
    n := n + 1;
    v_ids := v_ids || to_jsonb(a.id);
  end loop;
  insert into agent_events (event_type, data)
  values ('agarbeslut_a_stangda_232', jsonb_build_object('antal', n, 'fragor', v_ids, 'markor', left(p_markor, 200)));
  return n;
end $$;

do $stang$
begin
  if coalesce(current_setting('zeus.drift_ja', true), '') ~ '^232 ' then
    perform zeus_beslut_a_stang_gamla(current_setting('zeus.drift_ja', true));
  end if;
end $stang$;

-- ================================================================ äldre självtester

-- 203:s, 207:s och 224:s självtester (zeus_selftest_styrskydd, zeus_selftest_tidsestimat, zeus_selftest_flode_224)
-- prövar ägarens fråga efter ett stopp i körningstaket och tidsestimatet. Sedan 232 avgör Zeus de stoppen själv, så
-- proven slår av beslut.zeus_a_auto inom sin egen återrullade transaktion (första raden i provets block) och prövar
-- det de prövade förut. Funktionerna ändras i drift genom att deras egen definition läses och raden läggs till
-- (samma sätt som 229 ändrade 201:s prov); allt annat i proven är oförändrat. Hittas inte blocket avbryts migrationen.
do $prov$
declare
  f text;
  v_def text;
  v_pos int;
  v_block text := E'\n  begin\n';
  v_rad text := E'    -- 232: provet prövar ägarens fråga som före 232; Zeus eget beslut slås av inom provets transaktion.\n'
                || E'    update zeus_installningar set varde = ''false'' where nyckel = ''beslut.zeus_a_auto'';\n';
begin
  foreach f in array array['zeus_selftest_styrskydd()', 'zeus_selftest_tidsestimat()', 'zeus_selftest_flode_224()'] loop
    continue when to_regprocedure(f) is null;
    v_def := pg_get_functiondef(f::regprocedure);
    continue when position('beslut.zeus_a_auto' in v_def) > 0;
    v_pos := position(v_block in v_def);
    if v_pos = 0 then
      raise exception '232: hittar inte provets block i %', f;
    end if;
    execute overlay(v_def placing v_block || v_rad from v_pos for length(v_block));
  end loop;
end $prov$;

-- ================================================================ rättigheter

revoke all on function zeus_beslutsklass(text, text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_atgard(text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_bedom(zeus_agarbeslut) from public, anon, authenticated, service_role;
revoke all on function zeus_agarbeslut_bk_a() from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_registrera(uuid, text) from public, anon, authenticated, service_role;
revoke all on function zeus_agarbeslut_bk_a_logg() from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_kor_igen(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_verkstall(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_felko() from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_tidsbeslut() from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_svep() from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_zeus_angra(zeus_sjalvandring) from public, anon, authenticated, service_role;
revoke all on function zeus_beslut_a_stang_gamla(text) from public, anon, authenticated;
grant execute on function zeus_beslut_a_stang_gamla(text) to service_role;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;
revoke execute on function zeus_sjalvandring_angra(bigint) from service_role;

-- ================================================================ 7. självtest

-- Kör: select * from zeus_selftest_beslut_232();  Allt rullas tillbaka.
create or replace function zeus_selftest_beslut_232()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; plan1 uuid; o1 uuid; tk uuid; b uuid; b2 uuid; sj bigint;
  ob zeus_byggorder;
  msg text; n int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut med CI.',
                       'klart_nar', jsonb_build_array('sidan svarar'), 'sokvagar', jsonb_build_array('src/a.js'),
                       'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'sjalvbygge.pa', 'bygge.plan_auto_godkann');
    update zeus_installningar set varde = 'true' where nyckel in ('beslut.zeus_a_auto', 'bygge.planera_auto', 'bygge.modellval_auto');
    update zeus_installningar set varde = '2' where nyckel in ('beslut.zeus_kor_igen_max', 'bygge.blockerad_ny_version_max');
    update zeus_installningar set varde = '60' where nyckel = 'bygge.tid_zeus_max_min';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Interna stopp självtest 232', jsonb_build_object(
      'problem', 'Interna stopp väntar på ägaren.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/232')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 232: en del.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    select * into ob from zeus_byggorder where id = o1;

    -- 1. Körningstaket "Kör igen": ingen ägarfråga, loggat beslut, uppdraget körs igen när det hamnar i felkön.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      b := zeus_byggorder_paus(ob, tk, 'korningstak', 'stoppad vid kostnadstak', 'Försöket stoppades vid kostnadstaket (5 kr).',
                               'Kör igen: förbedömningen ser försöket och väljer nästa steg i trappan.',
                               jsonb_build_array('Kör igen', 'Dela delen', 'Avbryt delen'), 5);
      if (select status from zeus_agarbeslut where id = b) <> 'ja'
         or (select kommentar from zeus_agarbeslut where id = b) not like 'Zeus beslutade (232)%' then
        msg := 'frågan skapades som en ägarfråga: ' || coalesce((select status from zeus_agarbeslut where id = b), 'ingen');
      elsif not exists (select 1 from zeus_sjalvandring s where s.vad = 'beslut' and s.nyckel = 'agarbeslut:' || b) then
        msg := 'beslutet loggades inte i zeus_sjalvandring';
      elsif not exists (select 1 from agent_events where event_type = 'zeus_beslut_a' and data ->> 'agarbeslut' = b::text) then
        msg := 'händelsen zeus_beslut_a saknas';
      elsif (select status from zeus_beslut_zeus where agarbeslut_id = b) <> 'vantar' then
        msg := 'beslutet verkställdes innan uppdraget låg i felkön';
      end if;
      if msg is null then
        update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: Stoppad vid kostnadstak (5 kr)' where id = tk;
        if (select status from agent_tasks where id = tk) <> 'pending'
           or (select status from zeus_beslut_zeus where agarbeslut_id = b) <> 'verkstalld'
           or (select status from zeus_agarbeslut where id = b) <> 'verkstalld'
           or (select resultat from zeus_agarbeslut where id = b) not like 'Zeus beslutade (232)%'
           or not exists (select 1 from agent_events where task_id = tk and event_type = 'felko_kor_igen' and data ->> 'aktor' = 'zeus') then
          msg := 'kör igen verkställdes inte: uppdraget ' || (select status from agent_tasks where id = tk)
                 || ', beslutet ' || (select status from zeus_beslut_zeus where agarbeslut_id = b);
        end if;
      end if;
      -- Taket: två gånger per order, sedan till ägaren.
      if msg is null then
        b2 := zeus_byggorder_paus(ob, tk, 'korningstak', 'stoppad vid stegtak', 'Försöket stoppades vid stegtaket.',
                                  'Kör igen: förbedömningen väljer nästa steg.', jsonb_build_array('Kör igen', 'Avbryt delen'), 5);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation)
        values ('ovrigt', 'Del 1 stoppad vid stegtak: Skelett', 'Försöket stoppades igen.' || E'\nOrder ' || o1 || '.',
                'Kör igen.', 'Står still.', 'korningstak', p, 'Kör igen: tredje gången.')
        returning id into b;
        if (select status from zeus_agarbeslut where id = b2) <> 'ja' or (select status from zeus_agarbeslut where id = b) <> 'vantar' then
          msg := 'taket beslut.zeus_kor_igen_max höll inte (andra ' || (select status from zeus_agarbeslut where id = b2)
                 || ', tredje ' || (select status from zeus_agarbeslut where id = b) || ')';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '1. körningstaket "kör igen": ingen ägarfråga, loggat beslut, pending i felkön, taket två gånger per order';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Förbedömningen "dela": ett planeringsuppdrag för en ny version av planen.
    msg := null;
    begin
      b := zeus_byggorder_paus(ob, tk, 'forbedomning', 'pausad', 'Förbedömningen: delen bör delas. Två oberoende vyer.',
                               'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.',
                               jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen'), 0);
      if (select status from zeus_agarbeslut where id = b) <> 'verkstalld'
         or (select status from zeus_beslut_zeus where agarbeslut_id = b) <> 'verkstalld'
         or not exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || '] Föreslå en ny version%'
                          and goal like '%bör delas%' and status = 'pending') then
        msg := 'delningen gav inget planeringsuppdrag: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = b), 'ingen');
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '2. förbedömningen "dela": Zeus lägger ett planeringsuppdrag och frågan stängs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Tidsestimatet inom gränsen godkänns; över gränsen går till ägaren.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      b := zeus_byggorder_paus(ob, tk, 'tidsestimat', 'väntar på ditt ja till tiden', 'Väntad tid 45 min.',
                               'Ja – godkänn 45 min', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), 5);
      insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (b, o1, tk, 45);
      update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på tiden' where id = tk;
      if (select godkand_min from zeus_byggorder where id = o1) is distinct from 45
         or (select status from agent_tasks where id = tk) <> 'pending'
         or (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then
        msg := 'tiden inom gränsen godkändes inte: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = b), '');
      end if;
      if msg is null then
        b2 := zeus_byggorder_paus(ob, tk, 'tidsestimat', 'väntar på ditt ja till tiden igen', 'Väntad tid 90 min.',
                                  'Ja – godkänn 90 min', jsonb_build_array('Godkänn tiden', 'Avbryt delen'), 5);
        if (select status from zeus_agarbeslut where id = b2) <> 'vantar' or exists (select 1 from zeus_beslut_zeus where agarbeslut_id = b2) then
          msg := 'en tid över bygge.tid_zeus_max_min avgjordes av Zeus';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '3. tidsestimatet: inom bygge.tid_zeus_max_min godkänns och körs igen, över gränsen går till ägaren';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. B och C avgörs aldrig automatiskt.
    msg := null;
    begin
      for r in select * from (values
          (jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'forbedomning', 'rek', 'Kör igen: modellen saknar nyckel.', 'forkl', 'Lägg till nyckel för leverantören.')),
          (jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'korningstak', 'rek', 'Kör igen.', 'forkl', 'Delen bygger betalningen med Stripe.')),
          (jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'korningstak', 'rek', 'Kör igen.', 'forkl', 'Delen publicerar sidan på domänen.')),
          (jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'skyddsregel', 'rek', 'Kör igen.', 'forkl', 'Skyddsregeln blockerade leveransen.')),
          (jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'fasgrind', 'rek', 'Kör igen.', 'forkl', 'Steg upp till Lansering.')),
          (jsonb_build_object('typ', 'merge_pr', 'fragat_av', 'korningstak', 'rek', 'Kör igen.', 'forkl', 'Merga PR:en.')),
          (jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'forbedomning', 'rek', 'Kör igen.', 'forkl', 'Radera data i tabellen först.'))) v(r)
      loop
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation, pr_nummer)
        values (r ->> 'typ', 'Del 1 stoppad: Skelett', (r ->> 'forkl') || E'\nOrder ' || o1 || '.', 'Kör igen.', 'Står still.',
                r ->> 'fragat_av', p, r ->> 'rek', case when r ->> 'typ' = 'merge_pr' then 999232 end)
        returning id into b;
        if (select status from zeus_agarbeslut where id = b) <> 'vantar' or exists (select 1 from zeus_beslut_zeus where agarbeslut_id = b) then
          msg := coalesce(msg || '; ', '') || 'avgjordes automatiskt: ' || (r ->> 'fragat_av') || ' / ' || (r ->> 'forkl');
        end if;
      end loop;
      if zeus_beslutsklass('ovrigt', 'korningstak', 'Skicka mejl till kunden') <> 'B'
         or zeus_beslutsklass('ovrigt', 'forbedomning', 'API-nyckel saknas') <> 'C'
         or zeus_beslutsklass('drift_migration', 'claude', 'Kör 232') <> 'C'
         or zeus_beslutsklass('ovrigt', 'korningstak', 'Försöket stoppades vid kostnadstaket') <> 'A'
         or zeus_beslutsklass('merge_pr', 'korningstak', 'Kör igen') <> 'C'
         or zeus_beslutsklass('ovrigt', 'skyddsregel', 'Kör igen') <> 'C'
         or zeus_beslutsklass('ovrigt', 'merge_vakt', 'Kör igen') <> 'C'
         or zeus_beslutsklass('ovrigt', 'fasgrind', 'Kör igen') <> 'B' then
        msg := coalesce(msg || '; ', '') || 'zeus_beslutsklass klassar fel';
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '4. B och C (nycklar, betalning, publicering, skyddsregel, fasgrind, merge, radering) går alltid till kön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Spärrar: beslut.zeus_a_auto av, nödstopp och pausat projekt ger en ägarfråga.
    msg := null;
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'beslut.zeus_a_auto';
      b := zeus_byggorder_paus(ob, tk, 'korningstak', 'stoppad vid kostnadstak', 'Försöket stoppades.', 'Kör igen.',
                               jsonb_build_array('Kör igen'), 5);
      if (select status from zeus_agarbeslut where id = b) <> 'vantar' then msg := 'beslut.zeus_a_auto av spärrade inte'; end if;
      update zeus_installningar set varde = 'true' where nyckel = 'beslut.zeus_a_auto';
      update board_projects set phase = 'Pausat' where id = p;
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation)
      values ('ovrigt', 'Del 1 stoppad vid stegtak: Skelett', 'Stoppad.' || E'\nOrder ' || o1 || '.', 'Kör igen.', 'Står still.',
              'korningstak', p, 'Kör igen.') returning id into b;
      if msg is null and (select status from zeus_agarbeslut where id = b) <> 'vantar' then msg := 'ett pausat projekt spärrade inte'; end if;
      update board_projects set phase = 'Idé' where id = p;
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      if msg is null and (zeus_beslut_zeus_bedom((select a from zeus_agarbeslut a where a.id = b)) ->> 'hinder') is null then
        msg := 'nödstoppet spärrade inte';
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '5. spärrarna: beslut.zeus_a_auto, paus och nödstopp ger en ägarfråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Gamla öppna frågor: stängs bara med markören, loggas; B och C rörs inte.
    msg := null;
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'beslut.zeus_a_auto';
      b := zeus_byggorder_paus(ob, tk, 'korningstak', 'stoppad vid kostnadstak', 'Försöket stoppades.', 'Kör igen.',
                               jsonb_build_array('Kör igen'), 5);
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation)
      values ('ovrigt', 'Del 1 stoppad: Skelett', 'Lägg till nyckel.' || E'\nOrder ' || o1 || '.', 'Kör igen.', 'Står still.',
              'forbedomning', p, 'Kör igen.') returning id into b2;
      update zeus_installningar set varde = 'true' where nyckel = 'beslut.zeus_a_auto';
      begin
        perform zeus_beslut_a_stang_gamla('utan markör');
        msg := 'gamla frågor stängdes utan markör';
      exception when others then
        null;
      end;
      if msg is null then
        n := zeus_beslut_a_stang_gamla('232 självtest');
        if n < 1 or (select status from zeus_agarbeslut where id = b) <> 'ja'
           or (select kommentar from zeus_agarbeslut where id = b) not like 'Zeus beslutade (232)%'
           or not exists (select 1 from zeus_sjalvandring s where s.nyckel = 'agarbeslut:' || b and s.bevis ->> 'markor' = '232 självtest')
           or not exists (select 1 from agent_events where event_type = 'agarbeslut_a_stangda_232' and data -> 'fragor' ? b::text) then
          msg := 'den gamla A-frågan stängdes inte med markör och loggning';
        elsif (select status from zeus_agarbeslut where id = b2) <> 'vantar' then
          msg := 'en gammal C-fråga stängdes';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '6. gamla öppna A-frågor stängs bara med markören 232 och loggas; C-frågor rörs inte';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Ångra: ägaren ångrar ett verkställt kör igen; uppdraget går tillbaka till felkön och frågan öppnas.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      b := zeus_byggorder_paus(ob, tk, 'korningstak', 'stoppad vid kostnadstak', 'Försöket stoppades vid kostnadstaket (5 kr).',
                               'Kör igen: förbedömningen väljer nästa steg.', jsonb_build_array('Kör igen', 'Avbryt delen'), 5);
      update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: Stoppad vid kostnadstak (5 kr)' where id = tk;
      select sjalvandring_id into sj from zeus_beslut_zeus where agarbeslut_id = b;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_sjalvandring_angra(sj);
      perform set_config('request.jwt.claims', '', true);
      if (select status from agent_tasks where id = tk) <> 'failed' or not (select i_felko from agent_tasks where id = tk)
         or (select status from zeus_agarbeslut where id = b) <> 'vantar'
         or (select status from zeus_beslut_zeus where agarbeslut_id = b) <> 'angrad' then
        msg := 'ångra återställde inte uppdraget och frågan: ' || r::text;
      end if;
      if msg is null then
        perform zeus_beslut_zeus_svep();
        if (select status from zeus_agarbeslut where id = b) <> 'vantar' then
          msg := 'svepet beslutade om en ångrad fråga';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '7. ångra: uppdraget går tillbaka till felkön, frågan öppnas för ägaren och beslutas inte igen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet 232 kunde inte köras'; ok := false; detalj := left(sqlerrm, 500); return next;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := '8. rättigheter: bedömning, verkställning och svep är interna; stängningen bara för service_role; ångra bara för ägaren';
  ok := not has_function_privilege('authenticated', 'zeus_beslut_zeus_verkstall(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_beslut_zeus_verkstall(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_beslut_zeus_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_beslutsklass(text,text,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_beslut_a_stang_gamla(text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_beslut_a_stang_gamla(text)', 'execute')
    and not has_function_privilege('anon', 'zeus_beslut_a_stang_gamla(text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_beslut_zeus', 'insert')
    and not has_table_privilege('anon', 'zeus_beslut_zeus', 'select')
    and not has_function_privilege('authenticated', 'zeus_selftest_beslut_232()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function zeus_selftest_beslut_232() from public, anon, authenticated;
grant execute on function zeus_selftest_beslut_232() to service_role;
