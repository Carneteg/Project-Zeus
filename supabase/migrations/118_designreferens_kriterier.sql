-- 118: designreferens och acceptanskriterier före kod (Tobias 2026-10-18,
-- TikTok-researchen paket 2 spår C, punkt 2 i "bygg punkt 1 och 2").
--
-- Granskningen (085) har hittills tagit fram kriterierna själv ur en allmän
-- omfattning, efter bygget. Nu låser ägaren kriterierna i godkännandet,
-- innan någon kod skrivs:
--   1. zeus_projektmandat.acceptanskriterier: 3-5 kriterier, 10-300 tecken
--      vardera, inga dubbletter. Krävs för varje nytt godkännande.
--   2. zeus_projektmandat.designreferens: en https-länk till en bild eller
--      sida som visar hur det ska se ut. Valfri.
--   3. Ny RPC zeus_ide_godkann_kriterier: samma godkännande som
--      zeus_ide_godkann (077) men med kriterierna och referensen, och den
--      nekar ett godkännande utan kriterier. Mandatet ändras aldrig efteråt
--      (073), så kriterierna är låsta tills ett nytt godkännande görs.
--      zeus_ide_godkann lämnas orörd (äldre självtester anropar den), men
--      webbläsaren får inte längre anropa den: ägaren godkänner bara med
--      kriterier.
--   4. zeus_ide_status (Kommandobryggan) och zeus_projekt_lage (byggaren och
--      granskaren) visar dem.
-- Granskaren får de låsta kriterierna ordagrant, och koden (granskning.py)
-- underkänner ett utlåtande som hoppar över eller inte uppfyller något av dem.
--
-- Mandat som redan finns får null i båda kolumnerna; de granskas som förut.
-- Bara nya kolumner, en ny funktion och create or replace; ingen data tas
-- bort eller skrivs över.

create or replace function zeus_acceptanskriterier_giltiga(p jsonb)
returns boolean language sql immutable set search_path = public as $$
  select jsonb_typeof(p) = 'array'
     and jsonb_array_length(p) between 3 and 5
     and not exists (select 1 from jsonb_array_elements(p) e
                     where jsonb_typeof(e) <> 'string' or length(btrim(e #>> '{}')) not between 10 and 300)
     and (select count(distinct lower(btrim(e #>> '{}'))) from jsonb_array_elements(p) e) = jsonb_array_length(p);
$$;

-- Kraven på kriterier och designreferens, en gång för godkännandet och självtestet.
create or replace function zeus_ide_godkann_krav(p_acceptanskriterier jsonb, p_designreferens text)
returns void language plpgsql immutable set search_path = public as $$
declare
  v_ref text := nullif(btrim(coalesce(p_designreferens, '')), '');
begin
  if p_acceptanskriterier is null or not zeus_acceptanskriterier_giltiga(p_acceptanskriterier) then
    raise exception 'zeus_spärr: ange 3-5 acceptanskriterier, 10-300 tecken vardera och inga dubbletter (118)';
  end if;
  if v_ref is not null and (v_ref !~ '^https://[^\s]+$' or length(v_ref) > 2000) then
    raise exception 'zeus_spärr: designreferensen ska vara en https-länk (118)';
  end if;
end $$;

alter table zeus_projektmandat add column if not exists acceptanskriterier jsonb
  check (acceptanskriterier is null or zeus_acceptanskriterier_giltiga(acceptanskriterier));
alter table zeus_projektmandat add column if not exists designreferens text
  check (designreferens is null or (designreferens ~ '^https://[^\s]+$' and length(designreferens) <= 2000));

create or replace function zeus_ide_godkann_kriterier(p_ide uuid, p_board_sha text, p_budget_bygge_sek numeric,
                                                      p_budget_verktyg_sek numeric, p_budget_annonser_sek numeric,
                                                      p_budget_utskick_sek numeric, p_mandat text[],
                                                      p_acceptanskriterier jsonb, p_designreferens text default null,
                                                      p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_projekt uuid;
  v_utskick numeric := coalesce(p_budget_utskick_sek, 0);
  v_kriterier jsonb;
  v_ref text := nullif(btrim(coalesce(p_designreferens, '')), '');
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner en idé';
  end if;
  -- 118: kriterierna låses före bygget; utan dem inget godkännande.
  perform zeus_ide_godkann_krav(p_acceptanskriterier, v_ref);
  select coalesce(jsonb_agg(to_jsonb(btrim(e #>> '{}')) order by n), '[]'::jsonb) into v_kriterier
  from jsonb_array_elements(p_acceptanskriterier) with ordinality x(e, n);
  select * into i from zeus_ideer where id = p_ide for update;
  if not found or i.status <> 'vantar_godkannande' then
    raise exception 'zeus_spärr: idén väntar inte på godkännande';
  end if;
  select x.* into b from zeus_ide_bedomningar x where x.ide_id = p_ide order by x.version desc limit 1;
  if b.sha is distinct from p_board_sha then
    raise exception 'zeus_spärr: godkännandet gäller inte The boards senaste utlåtande';
  end if;
  if b.rad_id is distinct from (select r.id from zeus_rad r where r.ide_id = p_ide order by r.created_at desc limit 1) then
    raise exception 'zeus_spärr: utlåtandet hör inte till idéns senaste rond';
  end if;
  if not exists (select 1 from zeus_bedomningar d where d.rad_id = b.rad_id) then
    raise exception 'zeus_spärr: Domarens utlåtande saknas i ronden';
  end if;
  if p_budget_bygge_sek is null or p_budget_verktyg_sek is null or p_budget_annonser_sek is null
     or least(p_budget_bygge_sek, p_budget_verktyg_sek, p_budget_annonser_sek, v_utskick) < 0 then
    raise exception 'zeus_spärr: ange en budget (0 eller mer) för bygge, verktyg, annonser och utskick';
  end if;
  if p_mandat is null or not (p_mandat <@ array['publicera', 'organiskt', 'annonser', 'salja', 'utskick']::text[]) then
    raise exception 'zeus_spärr: mandatet får bara innehålla publicera, organiskt, annonser, salja och utskick';
  end if;
  if 'annonser' = any(p_mandat) and p_budget_annonser_sek = 0 then
    raise exception 'zeus_spärr: annonser kräver en annonsbudget över 0 kr';
  end if;
  if 'utskick' = any(p_mandat) and v_utskick = 0 then
    raise exception 'zeus_spärr: utskick kräver en utskicksbudget över 0 kr';
  end if;
  insert into board_projects (name, thesis, status)
  values (i.titel, left(coalesce(i.kort ->> 'problem', ''), 2000), 'aktiv')
  returning id into v_projekt;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                  budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar,
                                  acceptanskriterier, designreferens)
  values (v_projekt, p_ide, b.id, b.sha, p_budget_bygge_sek, p_budget_verktyg_sek, p_budget_annonser_sek,
          v_utskick, p_mandat, nullif(btrim(coalesce(p_kommentar, '')), ''), v_kriterier, v_ref);
  update zeus_ideer set status = 'godkand', project_id = v_projekt where id = p_ide;
  perform set_config('zeus.ide_fn', '', true);
  return jsonb_build_object('ide_id', p_ide, 'project_id', v_projekt, 'status', 'godkand',
                            'budget_sek', p_budget_bygge_sek + p_budget_verktyg_sek + p_budget_annonser_sek + v_utskick,
                            'mandat', to_jsonb(p_mandat));
end $$;

revoke execute on function zeus_ide_godkann_kriterier(uuid, text, numeric, numeric, numeric, numeric, text[], jsonb, text, text)
  from public, anon, service_role;
grant execute on function zeus_ide_godkann_kriterier(uuid, text, numeric, numeric, numeric, numeric, text[], jsonb, text, text)
  to authenticated;
-- Ägaren godkänner bara med låsta kriterier; den äldre vägen stängs för webbläsaren.
revoke execute on function zeus_ide_godkann(uuid, text, numeric, numeric, numeric, text[], text, numeric) from authenticated;
revoke execute on function zeus_acceptanskriterier_giltiga(jsonb) from public, anon, authenticated;
revoke execute on function zeus_ide_godkann_krav(jsonb, text) from public, anon, authenticated;

create or replace view zeus_ide_status with (security_invoker = true) as
select i.id as ide_id, i.titel, i.kalla, i.status, i.kort, i.project_id, i.created_at, i.updated_at,
       (select count(*) from zeus_rad r where r.ide_id = i.id) as ronder,
       (select (x.varde #>> '{}')::int from zeus_installningar x where x.nyckel = 'ide.max_ronder') as max_ronder,
       d.utlatande_kod as domare_kod, d.utlatande as domare_utlatande,
       b.version as board_version, b.utlatande_kod as board_kod, b.sakerhet as board_sakerhet,
       b.utlatande as board_utlatande, b.sha as board_sha,
       m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.mandat,
       m.budget_utskick_sek,
       m.acceptanskriterier, m.designreferens
from zeus_ideer i
left join lateral (select x.* from zeus_ide_bedomningar x where x.ide_id = i.id order by x.version desc limit 1) b on true
left join lateral (select y.* from zeus_bedomningar y join zeus_rad r on r.id = y.rad_id
                   where r.ide_id = i.id order by y.created_at desc limit 1) d on true
left join zeus_projektmandat m on m.ide_id = i.id;

create or replace function zeus_projekt_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  return (
    select jsonb_build_object(
      'projekt_id', p.id, 'namn', p.name, 'slug', b.slug, 'typ', t.projekt_typ, 'status', b.status,
      'url', b.url, 'domän', nullif(zeus_installning('projekt.doman') #>> '{}', ''),
      'mandat', to_jsonb(m.mandat), 'budget_bygge_sek', m.budget_bygge_sek,
      'forbrukat_sek', round(zeus_projekt_forbrukat(p.id), 2), 'uppdragets_budget_sek', t.budget_sek,
      'ide', i.kort, 'board_utlatande', left(bd.utlatande, 4000), 'sammanfattning', b.sammanfattning,
      -- 118: ägarens låsta kriterier och designreferens; bygget ska uppfylla dem och granskaren pröva dem.
      'acceptanskriterier', m.acceptanskriterier, 'designreferens', m.designreferens,
      'senaste_granskning', (select jsonb_build_object('utlatande', g.utlatande, 'godkand', g.godkand,
                                                       'blockerande', g.blockerande, 'sammanfattning', g.sammanfattning,
                                                       'datum', g.created_at)
                             from zeus_granskningar g join agent_tasks x on x.id = g.task_id
                             where x.projekt_id = p.id order by g.created_at desc limit 1),
      'komponenter_tillats', zeus_projekt_komponenter_tillats(p.id),
      'komponentkandidater', coalesce((select jsonb_agg(jsonb_build_object('kandidat_id', c.id, 'repo', c.repo, 'status', c.status,
                                                                           'blockerare', c.blockerare, 'datum', c.created_at)
                                                        order by c.created_at desc)
                                       from (select * from zeus_komponentkandidater where project_id = p.id
                                             order by created_at desc limit 20) c), '[]'::jsonb),
      'tidigare', coalesce((select jsonb_agg(jsonb_build_object('typ', x.projekt_typ, 'status', x.status,
                                                                'resultat', left(x.result, 500), 'datum', x.created_at)
                                             order by x.created_at desc)
                            from (select * from agent_tasks where projekt_id = p.id and id <> t.id
                                  order by created_at desc limit 10) x), '[]'::jsonb))
    from board_projects p
    join zeus_projektbyggen b on b.project_id = p.id
    join zeus_projektmandat m on m.project_id = p.id
    join zeus_ideer i on i.id = m.ide_id
    join zeus_ide_bedomningar bd on bd.id = m.ide_bedomning_id
    where p.id = t.projekt_id);
end $$;
revoke execute on function zeus_projekt_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_lage(uuid) to service_role;

-- Kör: select * from zeus_selftest_designreferens();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_designreferens()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
begin
  -- 1. Kriterierna: 3-5 st, 10-300 tecken, text, inga dubbletter.
  msg := null;
  if not zeus_acceptanskriterier_giltiga('["Sidan visar priset ovanför vecket", "Köpknappen leder till Stripe", "Mobilvyn har inga horisontella rullister"]') then
    msg := 'tre giltiga kriterier nekades';
  elsif zeus_acceptanskriterier_giltiga('["Sidan visar priset ovanför vecket", "Köpknappen leder till Stripe"]') then
    msg := 'två kriterier godtogs';
  elsif zeus_acceptanskriterier_giltiga('["a1234567890", "b1234567890", "c1234567890", "d1234567890", "e1234567890", "f1234567890"]') then
    msg := 'sex kriterier godtogs';
  elsif zeus_acceptanskriterier_giltiga('["kort", "Köpknappen leder till Stripe", "Mobilvyn har inga rullister"]') then
    msg := 'ett för kort kriterium godtogs';
  elsif zeus_acceptanskriterier_giltiga('["Köpknappen leder till Stripe", "köpknappen leder till stripe ", "Mobilvyn har inga rullister"]') then
    msg := 'dubbletter godtogs';
  elsif zeus_acceptanskriterier_giltiga('["Köpknappen leder till Stripe", 12345678901, "Mobilvyn har inga rullister"]') then
    msg := 'ett tal godtogs som kriterium';
  elsif zeus_acceptanskriterier_giltiga('{"a": "Köpknappen leder till Stripe"}') then
    msg := 'ett objekt godtogs';
  end if;
  test := 'acceptanskriterier: 3-5 st, 10-300 tecken, inga dubbletter';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Godkännandets krav: inga kriterier, ogiltiga kriterier eller en länk som inte är https nekas.
  msg := null;
  begin
    perform zeus_ide_godkann_krav(null, null);
    msg := 'ett godkännande utan kriterier gick igenom';
  exception when others then if sqlerrm !~ 'acceptanskriterier' then msg := 'fel orsak (saknas): ' || sqlerrm; end if;
  end;
  if msg is null then
    begin
      perform zeus_ide_godkann_krav('["Köpknappen leder till Stripe", "Mobilvyn har inga rullister", "Priset syns ovanför vecket"]',
                                    'http://example.com/bild.png');
      msg := 'en http-länk godtogs som designreferens';
    exception when others then if sqlerrm !~ 'https-länk' then msg := 'fel orsak (länk): ' || sqlerrm; end if;
    end;
  end if;
  if msg is null then
    begin
      perform zeus_ide_godkann_krav('["Köpknappen leder till Stripe", "Mobilvyn har inga rullister", "Priset syns ovanför vecket"]',
                                    'https://example.com/referens.png');
      perform zeus_ide_godkann_krav('["Köpknappen leder till Stripe", "Mobilvyn har inga rullister", "Priset syns ovanför vecket"]', null);
    exception when others then msg := 'giltiga krav nekades: ' || sqlerrm;
    end;
  end if;
  if msg is null and position('zeus_ide_godkann_krav' in pg_get_functiondef(
       'zeus_ide_godkann_kriterier(uuid, text, numeric, numeric, numeric, numeric, text[], jsonb, text, text)'::regprocedure)) = 0 then
    msg := 'zeus_ide_godkann_kriterier prövar inte kraven';
  end if;
  if msg is null and has_function_privilege('authenticated',
       'zeus_ide_godkann(uuid, text, numeric, numeric, numeric, text[], text, numeric)'::regprocedure, 'execute') then
    msg := 'webbläsaren kan fortfarande godkänna utan kriterier (zeus_ide_godkann)';
  end if;
  test := 'ett godkännande kräver kriterier, och designreferensen är en https-länk';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Kolumnerna har sina spärrar och syns i vyn och i projektläget.
  msg := null;
  if (select count(*) from pg_constraint c join pg_class t on t.oid = c.conrelid
      where t.relname = 'zeus_projektmandat' and pg_get_constraintdef(c.oid) ~ '(acceptanskriterier|designreferens)') < 2 then
    msg := 'spärrarna på kolumnerna saknas';
  elsif not exists (select 1 from information_schema.columns where table_name = 'zeus_ide_status' and column_name = 'acceptanskriterier')
     or not exists (select 1 from information_schema.columns where table_name = 'zeus_ide_status' and column_name = 'designreferens') then
    msg := 'zeus_ide_status visar inte kolumnerna';
  elsif position('acceptanskriterier' in pg_get_functiondef('zeus_projekt_lage(uuid)'::regprocedure)) = 0 then
    msg := 'zeus_projekt_lage saknar kriterierna';
  end if;
  test := 'kriterierna har spärrar och syns för Kommandobryggan, byggaren och granskaren';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_designreferens() from public, anon, authenticated;
