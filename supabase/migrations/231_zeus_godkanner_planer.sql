-- körs efter: 284
-- 231: Zeus godkänner en byggplan själv inom ägarens mandat (#558, ombyggd efter #681). Tobias 2026-11-11: "ta nästa
-- PR, 558" och valet "Bygg om 231 enligt #681". Ersätter den parkerade 231–232 (aldrig i drift). 232 (interna stopp)
-- byggs inte: 251 (utredning vid samma fel), 253 (tekniska stopp blir ärenden) och 224 (tid inom gränsen) täcker den.
--
-- Varför ombyggd: den gamla 231 godkände en plan när en AI från en annan leverantör sa godkand. Enligt ägarbeslutet
-- #681 (274) är ett AI-utlåtande aldrig ett kvalitetskvitto. Här finns ingen AI i beslutet: en deterministisk planlint,
-- ägarens mandat och samma godkännande som ägarens knapp (zeus_byggplan_godkann_intern, 189/229).
--
-- 1. Mandatet (253) får åtgärden byggplan, till de åtgärder som finns när 231 körs. Rutinmandatet (253, i drift sedan
--    2026-11-07) har inte byggplan. Inget godkänns alltså automatiskt förrän Tobias ger ett mandat med byggplan
--    (zeus_mandat_satt), och han återkallar det när han vill.
-- 2. zeus_byggplan_lint(plan): en kontroll utan modell. Fynd (varje fynd gör planen till ägarens beslut):
--      budget     planen kostar mer än bygge.plan_auto_max_sek (standard 500 kr; 0 = av);
--      c_lista    i Zeus egen cell: en sökväg i C-listan (AUTONOMI.md; .github/, .claude/, supabase/, scripts/,
--                 cloud/, contracts/, sites-admin/, docs/zeus/, docs/cloud/, styrdokumenten, varje fil i roten) eller
--                 ett mönster med *;
--      skyddat    i ett importerat projekt: en sökväg som träffar projektets skyddade sökvägar (237);
--      hemlighet  en sökväg med secret, hemlig, nyckel, vault, credential, .env, .pem, .key, id_rsa eller key(s);
--      bk_b       titel, mål eller klart-när nämner publicering, utskick, mejl, betalning, pris, faktura, annons,
--                 avtal, villkor, personuppgifter, kontakt, kunder, marknadsföring, domän eller deploy (BK-B);
--      avsikt     en del som väntar på ägarens avsikt (265) eller pekar på ett gapsteg (237).
-- 3. Triggern zeus_byggplan_auto_231 (AFTER UPDATE OF byggplan_id på zeus_agarbeslut): när 230:s
--    zeus_byggplan_ur_uppdrag har lagt frågan "Godkänn byggplanen ..." (fragat_av zeus) prövar Zeus hindren
--    (zeus_byggplan_auto_hinder): nödstoppet av, projektet aktivt, ett aktivt mandat med byggplan för projektet, i Zeus
--    egen cell också sjalvbygge.pa, planen ett förslag från Zeus planering (foreslagen_av_task), inte projektets
--    första plan (den lägger byggbudgeten till arbetsytan, 186), ingen annan godkänd plan i projektet (en ersättning
--    är ägarens beslut), planen inte ångrad förut, och linten utan fynd.
--    Håller allt: zeus_byggplan_godkann_intern (samma väg som ägarens ja), frågan blir verkstalld med "Zeus beslutade
--    inom mandat N (231)", en rad i zeus_sjalvandring (vad byggplan) och händelsen byggplan_godkand_auto. Ägarens svar
--    (svar, svar_av, 253) skrivs inte. Annars står frågan kvar hos ägaren och orsaken loggas i zeus_byggplan_auto.
--    Ett fel i prövningen stoppar aldrig förslaget: frågan står då kvar hos ägaren.
-- 4. Ångra: zeus_sjalvandring_angra (261, kopierad i sin helhet; tillägget märkt 231) ångrar ett automatiskt
--    godkännande så länge ingen del har börjat byggas: planen blir förslag igen, dess ordrar stoppas och en ny
--    fråga "Godkänn byggplanen ..." (fragat_av agaren) läggs i kön. En ångrad plan godkänns aldrig automatiskt igen.
-- 5. zeus_selftest_byggplan_auto_231(): prov i åtta delar i en återrullad transaktion.
--
-- Inga rader raderas och inga befintliga rader ändras vid installationen. Inställningen bygge.plan_auto_max_sek
-- läggs till (ingen ändring av befintliga). Körs efter 284 (första raden); spärren överst kräver 230, 253 och 261.
-- Kör: select * from zeus_selftest_byggplan_auto_231();

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('public.zeus_byggplan_godkann_intern(uuid,text)') is null
     or to_regprocedure('public.zeus_byggplan_ur_uppdrag()') is null
     or to_regprocedure('public.zeus_mandat_aktivt(text,uuid)') is null
     or to_regprocedure('public.zeus_utredning_angra(zeus_sjalvandring)') is null
     or to_regprocedure('public.zeus_projekt_skyddad_traff(uuid,text[])') is null
     or pg_get_functiondef('zeus_sjalvandring_angra(bigint)'::regprocedure) not like '%261%' then
    raise exception '231 kräver 230 (planen ur uppdraget), 237 (skyddade sökvägar), 253 (mandatet) och 261 (ångra)';
  end if;
end $ordning$;

-- ================================================================ 1. mandatet och självändringen

-- Åtgärden byggplan i mandatet, till de åtgärder som finns nu (som 286 gör med automerge).
do $atgard$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_mandat_atgarder_check' and c.conrelid = 'zeus_mandat'::regclass;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(coalesce(v_def, ''), '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 or not ('merge' = any (v_vals)) then
    raise exception '231: zeus_mandat_atgarder_check har oväntad form: %', v_def;
  end if;
  if 'byggplan' = any (v_vals) then
    return;
  end if;
  v_vals := v_vals || 'byggplan'::text;
  execute 'alter table zeus_mandat drop constraint zeus_mandat_atgarder_check';
  execute format('alter table zeus_mandat add constraint zeus_mandat_atgarder_check check (cardinality(atgarder) >= 1 '
                 || 'and atgarder <@ array[%s]::text[])',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $atgard$;

-- Värdet byggplan i zeus_sjalvandring_vad_check, till de värden som finns nu (som 243, 261 och 264).
do $vad$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_sjalvandring_vad_check' and c.conrelid = 'zeus_sjalvandring'::regclass;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(coalesce(v_def, ''), '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 or not ('autonomi' = any (v_vals)) then
    raise exception '231: zeus_sjalvandring_vad_check har oväntad form: %', v_def;
  end if;
  if 'byggplan' = any (v_vals) then
    return;
  end if;
  v_vals := v_vals || 'byggplan'::text;
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $vad$;

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.plan_auto_max_sek', '500', '500', 'heltal', 0, 5000, null, 'kr',
   'Den dyraste byggplan som Zeus godkänner själv inom ditt mandat för byggplaner (231). Dyrare planer går till dig. 0 = av. Utan ett mandat med byggplan godkänner Zeus ingen plan alls.')
on conflict (nyckel) do nothing;

-- ================================================================ 2. loggen

create table if not exists zeus_byggplan_auto (
  id bigint generated always as identity primary key,
  plan_id uuid not null references zeus_byggplaner(id),
  fraga_id uuid not null references zeus_agarbeslut(id),
  beslut text not null check (beslut in ('zeus', 'agaren')),
  orsak text not null check (length(orsak) between 3 and 2000),
  lint jsonb,
  mandat_id bigint references zeus_mandat(id),
  sjalvandring_id bigint references zeus_sjalvandring(id),
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_byggplan_auto_plan on zeus_byggplan_auto (plan_id, skapad_at desc);
alter table zeus_byggplan_auto enable row level security;
drop policy if exists zeus_byggplan_auto_agaren_laser on zeus_byggplan_auto;
create policy zeus_byggplan_auto_agaren_laser on zeus_byggplan_auto for select to authenticated using (public.is_admin());
revoke all on zeus_byggplan_auto from public, anon, authenticated, service_role;
grant select on zeus_byggplan_auto to authenticated;

-- Loggen ändras aldrig och tas aldrig bort.
create or replace function zeus_byggplan_auto_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  raise exception 'zeus_spärr: loggen för Zeus godkännanden av byggplaner ändras aldrig (231)';
end $$;
revoke all on function zeus_byggplan_auto_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggplan_auto_guard on zeus_byggplan_auto;
create trigger zeus_byggplan_auto_guard before update or delete on zeus_byggplan_auto
  for each row execute function zeus_byggplan_auto_guard();

-- ================================================================ 3. planlinten

-- C-listan för Zeus egen cell (AUTONOMI.md, som scripts/merge_vakt.py; vid tvekan den strängare läsningen).
create or replace function zeus_byggplan_c_sokvag(p text)
returns boolean language sql immutable set search_path = public as $$
  select p is null or position('*' in p) > 0 or position('/' in p) = 0
      or lower(p) like any (array['.github/%', '.claude/%', 'supabase/%', 'scripts/%', 'cloud/%', 'contracts/%',
                                   'sites-admin/%', 'docs/zeus/%', 'docs/cloud/%'])
      or lower(p) in ('docs/samarbete.md', 'docs/zeus-uppdrag.md', 'docs/beslutsko.md')
$$;
revoke all on function zeus_byggplan_c_sokvag(text) from public, anon, authenticated, service_role;

create or replace function zeus_byggplan_hemlig_sokvag(p text)
returns boolean language sql immutable set search_path = public as $$
  select p is null
      or lower(p) ~ '(^|/)[^/]*(secret|hemlig|nyckel|vault|credential|\.pem|\.key|id_rsa|id_ed25519)[^/]*(/|$)'
      or lower(p) ~ '(^|/)\.env[^/]*(/|$)'
      or lower(p) ~ '(^|[/_.-])keys?([/_.-]|$)'
$$;
revoke all on function zeus_byggplan_hemlig_sokvag(text) from public, anon, authenticated, service_role;

create or replace function zeus_byggplan_lint(p_plan uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  s text;
  v_text text;
  v_max numeric;
  v_sjalv boolean;
  v_traff text;
  fynd jsonb := '[]'::jsonb;
begin
  select * into pl from zeus_byggplaner where id = p_plan;
  if pl.id is null then
    return jsonb_build_object('ok', false, 'fynd', jsonb_build_array(jsonb_build_object('regel', 'plan', 'text', 'planen finns inte')));
  end if;
  v_max := coalesce((zeus_installning('bygge.plan_auto_max_sek') #>> '{}')::numeric, 0);
  if v_max <= 0 or pl.total_sek > v_max then
    fynd := fynd || jsonb_build_object('regel', 'budget', 'text',
      'planen kostar ' || pl.total_sek || ' kr; gränsen för Zeus egna godkännanden är ' || v_max || ' kr');
  end if;
  v_sjalv := exists (select 1 from zeus_projekt_infra i where i.project_id = pl.project_id and i.sjalv);
  for d in select x from jsonb_array_elements(pl.delar) x loop
    for s in select y from jsonb_array_elements_text(coalesce(d -> 'sokvagar', '[]'::jsonb)) y loop
      if v_sjalv and zeus_byggplan_c_sokvag(s) then
        fynd := fynd || jsonb_build_object('regel', 'c_lista', 'del', d -> 'nr', 'text', left(s, 200));
      end if;
      if zeus_byggplan_hemlig_sokvag(s) then
        fynd := fynd || jsonb_build_object('regel', 'hemlighet', 'del', d -> 'nr', 'text', left(s, 200));
      end if;
    end loop;
    if not v_sjalv then
      v_traff := zeus_projekt_skyddad_traff(pl.project_id,
                   array(select y from jsonb_array_elements_text(coalesce(d -> 'sokvagar', '[]'::jsonb)) y));
      if v_traff is not null then
        fynd := fynd || jsonb_build_object('regel', 'skyddat', 'del', d -> 'nr', 'text', left(v_traff, 200));
      end if;
    end if;
    v_text := lower(coalesce(d ->> 'titel', '') || ' ' || coalesce(d ->> 'mal', '') || ' '
                    || coalesce((d -> 'klart_nar')::text, ''));
    if v_text ~ ('\m(publicer\w*|lansering\w*|lanser\w*|utskick\w*|mejl\w*|e-?post\w*|nyhetsbrev\w*|sms|betal\w*|'
                 || 'pris(et|er|erna)?|faktur\w*|stripe|annons\w*|avtal(et)?|villkor(en)?|personuppgift\w*|'
                 || 'kontakt\w*|kund(en|er|erna)?|marknadsför\w*|domän\w*|deploy\w*)\M') then
      fynd := fynd || jsonb_build_object('regel', 'bk_b', 'del', d -> 'nr', 'text', left(coalesce(d ->> 'titel', ''), 200));
    end if;
    if d ? 'avsikt' or d ? 'gap_steg' then
      fynd := fynd || jsonb_build_object('regel', 'avsikt', 'del', d -> 'nr',
                                         'text', 'delen väntar på ägarens avsikt eller pekar på ett gapsteg');
    end if;
  end loop;
  return jsonb_build_object('ok', jsonb_array_length(fynd) = 0, 'fynd', fynd);
end $$;
revoke all on function zeus_byggplan_lint(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. hindren och beslutet

-- null när Zeus får godkänna planen i frågan själv, annars orsaken (en rad).
create or replace function zeus_byggplan_auto_hinder(p_fraga uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  q zeus_agarbeslut;
  pl zeus_byggplaner;
  v_lint jsonb;
begin
  select * into q from zeus_agarbeslut where id = p_fraga;
  if q.id is null or q.byggplan_id is null or q.status <> 'vantar' or q.fragat_av is distinct from 'zeus' then
    return 'frågan är ingen väntande planfråga från Zeus planering';
  end if;
  select * into pl from zeus_byggplaner where id = q.byggplan_id;
  if pl.id is null or pl.status <> 'forslag' or pl.foreslagen_av_task is null then
    return 'planen är inget förslag från Zeus planering';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nödstoppet är på';
  end if;
  if not exists (select 1 from board_projects p where p.id = pl.project_id and p.status = 'aktiv') then
    return 'projektet är inte aktivt';
  end if;
  if zeus_mandat_aktivt('byggplan', pl.project_id) is null then
    return 'inget aktivt mandat för byggplan (Tobias sätter det med zeus_mandat_satt; rutinmandatet räcker inte)';
  end if;
  if exists (select 1 from zeus_projekt_infra i where i.project_id = pl.project_id and i.sjalv)
     and not coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false) then
    return 'Zeus egen cell: sjalvbygge.pa är av';
  end if;
  -- Projektets första plan lägger byggbudgeten till arbetsytan (186, zeus_byggplan_infra): ägarens beslut.
  if not exists (select 1 from zeus_projektbyggen b where b.project_id = pl.project_id) then
    return 'projektets första byggplan (byggbudgeten läggs till arbetsytan) är ägarens beslut';
  end if;
  if exists (select 1 from zeus_byggplaner x where x.project_id = pl.project_id and x.status = 'godkand') then
    return 'projektet har redan en godkänd plan; att ersätta den är ägarens beslut';
  end if;
  if exists (select 1 from zeus_sjalvandring s where s.vad = 'byggplan' and s.nyckel = 'byggplan:' || pl.id
             and s.angrad_at is not null) then
    return 'ägaren har ångrat Zeus godkännande av planen förut';
  end if;
  v_lint := zeus_byggplan_lint(pl.id);
  if not coalesce((v_lint ->> 'ok')::boolean, false) then
    return left('planlinten: ' || (select string_agg((f ->> 'regel') || coalesce(' del ' || (f ->> 'del'), '') || ' ('
                                                    || (f ->> 'text') || ')', '; ')
                                    from jsonb_array_elements(v_lint -> 'fynd') f), 2000);
  end if;
  return null;
end $$;
revoke all on function zeus_byggplan_auto_hinder(uuid) from public, anon, authenticated, service_role;

-- Prövar frågan och godkänner planen när inget hinder finns. Loggar alltid utfallet i zeus_byggplan_auto.
create or replace function zeus_byggplan_auto(p_fraga uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  q zeus_agarbeslut;
  pl zeus_byggplaner;
  v_hinder text;
  v_lint jsonb;
  v_mandat bigint;
  v_ersatt uuid;
  r jsonb;
  v_sj bigint;
begin
  select * into q from zeus_agarbeslut where id = p_fraga for update;
  v_hinder := zeus_byggplan_auto_hinder(p_fraga);
  if q.id is null or q.byggplan_id is null then
    return jsonb_build_object('beslut', 'ingen', 'orsak', coalesce(v_hinder, 'ingen planfråga'));
  end if;
  select * into pl from zeus_byggplaner where id = q.byggplan_id;
  v_lint := zeus_byggplan_lint(pl.id);
  if v_hinder is not null then
    insert into zeus_byggplan_auto (plan_id, fraga_id, beslut, orsak, lint)
    values (pl.id, q.id, 'agaren', left(v_hinder, 2000), v_lint);
    return jsonb_build_object('beslut', 'agaren', 'orsak', v_hinder);
  end if;
  v_mandat := zeus_mandat_aktivt('byggplan', pl.project_id);
  select x.id into v_ersatt from zeus_byggplaner x where x.project_id = pl.project_id and x.status = 'godkand';
  r := zeus_byggplan_godkann_intern(pl.id, pl.sha256);
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('byggplan', pl.project_id, 'byggplan:' || pl.id, 'forslag', 'godkand',
          'Zeus godkände byggplanen version ' || pl.version || ' inom mandat ' || v_mandat
          || ' (231): planlinten utan fynd, ' || pl.total_sek || ' kr.',
          jsonb_build_object('fraga', q.id, 'mandat', v_mandat, 'lint', v_lint, 'sha256', pl.sha256,
                             'total_sek', pl.total_sek, 'forsta_order', r -> 'forsta_order', 'ersatt_plan', v_ersatt))
  returning id into v_sj;
  update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
         resultat = left('Zeus beslutade inom mandat ' || v_mandat || ' (231): byggplanen version ' || pl.version
                         || ' godkänd (' || pl.total_sek || ' kr, planlinten utan fynd). Första ordern: '
                         || coalesce(r ->> 'forsta_order', 'ingen') || '. Du kan ångra med självändring ' || v_sj
                         || ' så länge ingen del har börjat byggas.', 2000)
   where id = q.id;
  insert into zeus_byggplan_auto (plan_id, fraga_id, beslut, orsak, lint, mandat_id, sjalvandring_id)
  values (pl.id, q.id, 'zeus', 'Zeus beslutade inom mandat ' || v_mandat || ' (231).', v_lint, v_mandat, v_sj);
  insert into agent_events (task_id, event_type, data)
  values (pl.foreslagen_av_task, 'byggplan_godkand_auto',
          jsonb_build_object('plan_id', pl.id, 'fraga', q.id, 'mandat', v_mandat, 'sjalvandring', v_sj));
  return jsonb_build_object('beslut', 'zeus', 'plan_id', pl.id, 'mandat', v_mandat, 'sjalvandring', v_sj,
                            'forsta_order', r -> 'forsta_order');
end $$;
revoke all on function zeus_byggplan_auto(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_byggplan_auto_trigger()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- Ett fel i prövningen stoppar aldrig förslaget: frågan står då kvar hos ägaren.
  begin
    perform zeus_byggplan_auto(new.id);
  exception when others then
    begin
      insert into zeus_byggplan_auto (plan_id, fraga_id, beslut, orsak)
      values (new.byggplan_id, new.id, 'agaren', left('prövningen misslyckades: ' || sqlerrm, 2000));
    exception when others then
      null;
    end;
  end;
  return null;
end $$;
revoke all on function zeus_byggplan_auto_trigger() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggplan_auto_231 on zeus_agarbeslut;
create trigger zeus_byggplan_auto_231 after update of byggplan_id on zeus_agarbeslut
  for each row when (old.byggplan_id is null and new.byggplan_id is not null and new.status = 'vantar'
                     and new.fragat_av = 'zeus')
  execute function zeus_byggplan_auto_trigger();

-- ================================================================ 5. ångra

-- Ägarens ångra av ett automatiskt godkännande (anropas av zeus_sjalvandring_angra, som prövar is_admin).
create or replace function zeus_byggplan_auto_angra(s zeus_sjalvandring)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_namn text;
  v_fraga uuid;
begin
  if s.vad <> 'byggplan' or s.nyckel !~ '^byggplan:[0-9a-f-]{36}$' or s.angrad_at is not null then
    raise exception 'zeus_spärr: självändringen är inget godkännande av en byggplan eller är redan ångrad';
  end if;
  select * into pl from zeus_byggplaner where id = substr(s.nyckel, 10)::uuid for update;
  if pl.id is null or pl.status <> 'godkand' then
    raise exception 'zeus_spärr: planen är inte längre godkänd; godkännandet kan inte ångras';
  end if;
  if exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
             and o.status in ('byggs', 'granskas', 'godkand', 'underkand'))
     or exists (select 1 from zeus_byggorder o join agent_tasks t on t.id = o.task_id
                where o.plan_id = pl.id and t.status in ('claimed', 'running', 'waiting_approval'))
     or exists (select 1 from zeus_byggorder o join zeus_moln_korningar k on k.byggorder_id = o.id
                where o.plan_id = pl.id and k.status in ('begard', 'startad')) then
    raise exception 'zeus_spärr: en del av planen har börjat byggas; godkännandet kan inte ångras';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', uppdaterad_at = now(),
         utfall = 'Ägaren ångrade Zeus godkännande av planen (231, självändring ' || s.id || ').'
   where plan_id = pl.id and status = 'planerad';
  update zeus_byggplaner set status = 'forslag', beslutad_at = null where id = pl.id;
  perform set_config('zeus.byggorder_fn', '', true);
  select name into v_namn from board_projects where id = pl.project_id;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av)
  values ('ovrigt', left('Godkänn byggplanen för ' || coalesce(v_namn, 'projektet') || ' (version ' || pl.version || ')', 200),
          left('Du ångrade Zeus godkännande av planen (231, självändring ' || s.id || '). Planen är ett förslag igen: '
               || jsonb_array_length(pl.delar) || ' delar för totalt ' || pl.total_sek || ' kr.', 4000),
          'Planen godkänns i exakt den här versionen. Zeus ger första ordern och bygger del för del inom budgeten.',
          'Planen avslås. Med en kommentar föreslår Zeus en ny inom ett dygn.',
          pl.total_sek, 'agaren')
  returning id into v_fraga;
  if v_fraga is not null then
    update zeus_agarbeslut set byggplan_id = pl.id where id = v_fraga;
  end if;
  insert into agent_events (task_id, event_type, data)
  values (pl.foreslagen_av_task, 'byggplan_auto_angrad',
          jsonb_build_object('plan_id', pl.id, 'sjalvandring', s.id, 'fraga', v_fraga, 'aktor', zeus_owner_actor()));
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', 'forslag', 'plan_id', pl.id, 'fraga', v_fraga);
end $$;
revoke all on function zeus_byggplan_auto_angra(zeus_sjalvandring) from public, anon, authenticated, service_role;

-- 261:s funktion, kopierad i sin helhet; tillägget (231) är märkt 231.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  o zeus_byggorder;  -- 229
  v_fas text;  -- 230
  r jsonb;  -- 231
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  -- 261: utredning, 251:s utredningsorder (nasta_atgard) och omkörningar (omforsok) ångras av 261.
  if s.id is not null and (s.vad = 'utredning' or (s.vad = 'nasta_atgard' and s.nyckel like 'utredning:%') or s.vad = 'omforsok') then
    return zeus_utredning_angra(s);
  end if;
  -- 231: Zeus godkännande av en byggplan inom mandat.
  if s.id is not null and s.vad = 'byggplan' then
    r := zeus_byggplan_auto_angra(s);
    update zeus_sjalvandring set angrad_at = now() where id = s.id;
    return r;
  end if;
  if s.id is null or s.angrad_at is not null
     or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')
             or (s.vad = 'budget' and s.nyckel like 'byggorder:%')  -- 229
             or (s.vad = 'fas' and s.project_id is not null)) then  -- 230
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
  elsif s.vad = 'fas' then
    -- 230: Zeus automatiska fassteg ångras bara om projektet står kvar i fasen som Zeus satte.
    select phase into v_fas from board_projects where id = s.project_id for update;
    if v_fas is distinct from s.till then
      raise exception 'zeus_spärr: projektet står inte längre i fasen % (fas %); fassteget kan inte ångras', s.till, v_fas;
    end if;
    update board_projects set phase = s.fran where id = s.project_id;
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (s.project_id, s.till, s.fran, 'Fasgrinden (230): ägaren ångrade Zeus fassteg, självändring ' || s.id);
  elsif s.vad = 'autonomi' then
    update zeus_autonomi set niva = s.fran, andrad_av = 'agaren', andrad_at = now(), motivering = 'Ägaren ångrade självändring ' || s.id
     where project_id = s.project_id and uppgiftstyp = s.nyckel;
  else
    update zeus_initiativ set brief_produkt = s.fran::jsonb ->> 'produkt', brief_teknik = s.fran::jsonb ->> 'teknik',
                              brief_uppdaterad_at = now()
     where id = substr(s.nyckel, 7)::uuid;
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran);
end $$;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon, service_role;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;

-- ================================================================ 6. självtest

-- Kör: select * from zeus_selftest_byggplan_auto_231();  Allt rullas tillbaka. Utgångsläget är 211:s självtest.
create or replace function zeus_selftest_byggplan_auto_231()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  zc uuid; v_moln uuid; v_ws uuid; v_task uuid; q uuid; q2 uuid; v_plan uuid; v_mandat bigint; v_sj bigint;
  r jsonb; msg text; h text; fall jsonb; v_rad zeus_agarbeslut; v_orsak text;
  del1 jsonb := jsonb_build_object('nr', 1, 'titel', 'Prov ett', 'mal', 'En rad i en dokumentfil om planerna.',
                                   'klart_nar', jsonb_build_array('CI grön'),
                                   'sokvagar', jsonb_build_array('docs/plan/plan-prov-231.md'), 'uppskattad_sek', 5);
  del2 jsonb := jsonb_build_object('nr', 2, 'titel', 'Prov två', 'mal', 'En rad till i samma dokumentfil.',
                                   'klart_nar', jsonb_build_array('CI grön'),
                                   'sokvagar', jsonb_build_array('docs/plan/plan-prov-231.md'), 'uppskattad_sek', 5);
begin
  begin
    -- Utgångsläge som i 211: Zeus egen cell aktiv, molnet av, inga riktiga anrop. Inga planer eller mandat från drift
    -- påverkar provet (allt rullas tillbaka).
    select i.project_id into zc from zeus_projekt_infra i where i.sjalv;
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where enabled;
    update zeus_installningar set varde = 'false'
     where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'sjalvbygge.pa';
    update zeus_installningar set varde = standard where nyckel = 'bygge.plan_auto_max_sek';
    update board_projects set status = 'aktiv' where id = zc;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', utfall = 'självtest 231' where project_id = zc
       and status in ('planerad', 'byggs', 'granskas');
    update zeus_byggplaner set status = 'ersatt', beslutad_at = now() where project_id = zc and status in ('forslag', 'godkand');
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.mandat_fn', '1', true);
    update zeus_mandat set aterkallad_at = now(), aterkallad_skal = 'självtest 231' where aterkallad_at is null;
    -- Som rutinmandatet i drift (253): utan byggplan. Det får aldrig räcka.
    insert into zeus_mandat (namn, atgarder, kontroller, policy_version, beslut_ref, skapad_av)
    values ('Självtest 231 rutin', array['merge', 'migration_icke_destruktiv', 'edge_deploy', 'omstart', 'modellbyte'],
            array['ci'], 'prov-231', 'Självtest 231, som rutinmandatet, rullas tillbaka.', 'självtest');
    perform set_config('zeus.mandat_fn', '', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('[TEXTLÄGE] [BYGGPLAN ' || zc || '] självtest 231', v_ws, 'cancelled') returning id into v_task;
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 1. Bara rutinmandatet: frågan står kvar hos ägaren, och orsaken loggas.
    r := zeus_byggplan_foresla(zc, jsonb_build_array(del1, del2), 'Selftest 231: två små delar i dokumentationen.', v_task);
    q := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (version ' || (r ->> 'version') || ')',
                               'Selftest 231.', 'Gör.', 'Vänta.', null, null, (r ->> 'total_sek')::numeric, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = q;
    select * into v_rad from zeus_agarbeslut where id = q;
    select a.orsak into v_orsak from zeus_byggplan_auto a where a.fraga_id = q order by a.id desc limit 1;
    test := 'bara rutinmandatet (utan byggplan): frågan står kvar hos ägaren, orsaken loggas';
    ok := v_rad.status = 'vantar' and (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'forslag'
          and coalesce(v_orsak, '') like 'inget aktivt mandat för byggplan%';
    detalj := v_rad.status || ' / ' || coalesce(v_orsak, 'ingen logg'); return next;

    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.mandat_fn', '1', true);
    insert into zeus_mandat (namn, atgarder, kontroller, policy_version, beslut_ref, skapad_av)
    values ('Självtest 231', array['byggplan'], array['planlint'], 'prov-231', 'Självtest 231, rullas tillbaka.', 'självtest')
    returning id into v_mandat;
    perform set_config('zeus.mandat_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 1b. Projektets första plan (ingen rad i zeus_projektbyggen, 186): ägarens beslut även med mandatet.
    if not exists (select 1 from zeus_projektbyggen where project_id = zc) then
      r := zeus_byggplan_foresla(zc, jsonb_build_array(del1, del2), 'Selftest 231: projektets första plan.', v_task);
      q2 := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (version ' || (r ->> 'version') || ')',
                                  'Selftest 231.', 'Gör.', 'Vänta.', null, null, (r ->> 'total_sek')::numeric, 'zeus');
      update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = q2;
      select a.orsak into v_orsak from zeus_byggplan_auto a where a.fraga_id = q2 order by a.id desc limit 1;
      test := 'projektets första byggplan (budgeten läggs till arbetsytan): ägarens beslut även med mandatet';
      ok := (select status from zeus_agarbeslut where id = q2) = 'vantar' and coalesce(v_orsak, '') like '%första byggplan%';
      detalj := coalesce(v_orsak, 'ingen logg'); return next;
    end if;
    -- Cellen har haft en godkänd plan förut (186: byggbudgeten finns redan i arbetsytan).
    perform set_config('zeus.projekt_fn', '1', true);
    insert into zeus_projektbyggen (project_id, slug)
    values (zc, coalesce((select slug from board_projects where id = zc), 'project-zeus')) on conflict (project_id) do nothing;
    perform set_config('zeus.projekt_fn', '', true);

    -- 2. Planlinten: varje regel gör planen till ägarens beslut.
    msg := null;
    for h, fall in select * from (values
        ('c_lista', jsonb_set(del1, '{sokvagar}', '[".github/workflows/x.yml"]')),
        ('c_lista', jsonb_set(del1, '{sokvagar}', '["README.md"]')),
        ('c_lista', jsonb_set(del1, '{sokvagar}', '["docs/**"]')),
        ('hemlighet', jsonb_set(del1, '{sokvagar}', '["docs/plan/api-keys.md"]')),
        ('hemlighet', jsonb_set(del1, '{sokvagar}', '["docs/plan/.env.prov"]')),
        ('bk_b', jsonb_set(del1, '{titel}', '"Publicera sidan"')),
        ('bk_b', jsonb_set(del1, '{mal}', '"Skicka ett mejl till kunderna om nyheten."')),
        ('budget', jsonb_set(del1, '{uppskattad_sek}', '501')),
        ('avsikt', del1 || '{"avsikt": "syfte"}'::jsonb)) x(a, b) loop
      begin
        r := zeus_byggplan_foresla(zc, jsonb_build_array(fall), 'Selftest 231: planlinten, regeln ' || h || '.', v_task);
        q2 := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (version ' || (r ->> 'version') || ')',
                                    'Selftest 231.', 'Gör.', 'Vänta.', null, null, (r ->> 'total_sek')::numeric, 'zeus');
        update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = q2;
        select a.orsak into v_orsak from zeus_byggplan_auto a where a.fraga_id = q2 order by a.id desc limit 1;
        if (select status from zeus_agarbeslut where id = q2) <> 'vantar' or coalesce(v_orsak, '') not like '%' || h || '%' then
          msg := coalesce(msg || '; ', '') || h || ': ' || coalesce(v_orsak, 'godkändes');
        end if;
      exception when others then
        if sqlerrm like 'zeus_spärr%' and (h = 'avsikt' or sqlerrm like '%otillåten sökväg%') then
          null;  -- 185:s eller 265:s kontroll nekar delen redan i förslaget; då når den aldrig Zeus godkännande.
        else
          msg := coalesce(msg || '; ', '') || h || ' fel: ' || sqlerrm;
        end if;
      end;
    end loop;
    test := 'planlinten: C-lista, hemlighet, BK-B, budget och avsikt gör planen till ägarens beslut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Spärrarna: nödstopp, sjalvbygge.pa av och ett pausat projekt.
    msg := null;
    for h in select unnest(array['nodstopp', 'sjalvbygge', 'paus']) loop
      perform set_config('request.jwt.claims', '', true);
      if h = 'nodstopp' then update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      elsif h = 'sjalvbygge' then update zeus_installningar set varde = 'false' where nyckel = 'sjalvbygge.pa';
      end if;
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_byggplan_foresla(zc, jsonb_build_array(del1, del2), 'Selftest 231: spärren ' || h || '.', v_task);
      q2 := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (version ' || (r ->> 'version') || ')',
                                  'Selftest 231.', 'Gör.', 'Vänta.', null, null, (r ->> 'total_sek')::numeric, 'zeus');
      perform set_config('request.jwt.claims', '', true);
      if h = 'paus' then update board_projects set status = 'pausad' where id = zc; end if;
      update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = q2;
      if (select status from zeus_agarbeslut where id = q2) <> 'vantar' then
        msg := coalesce(msg || '; ', '') || h || ' godkändes';
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'true' where nyckel = 'sjalvbygge.pa';
      update board_projects set status = 'aktiv' where id = zc;
      perform set_config('request.jwt.claims', agent_claims, true);
    end loop;
    test := 'spärrar: nödstopp, sjalvbygge.pa av och pausat projekt gör planen till ägarens beslut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Med mandatet och en ren plan: Zeus godkänner, frågan blir verkställd, inget ägarsvar skrivs.
    r := zeus_byggplan_foresla(zc, jsonb_build_array(del1, del2), 'Selftest 231: två små delar i dokumentationen.', v_task);
    v_plan := (r ->> 'plan_id')::uuid;
    q := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (version ' || (r ->> 'version') || ')',
                               'Selftest 231.', 'Gör.', 'Vänta.', null, null, (r ->> 'total_sek')::numeric, 'zeus');
    update zeus_agarbeslut set byggplan_id = v_plan where id = q;
    select * into v_rad from zeus_agarbeslut where id = q;
    select a.sjalvandring_id into v_sj from zeus_byggplan_auto a where a.fraga_id = q and a.beslut = 'zeus';
    test := 'med mandat för byggplan: planen godkänns, frågan verkställd med "Zeus beslutade inom mandat", självändring, inget ägarsvar';
    ok := v_rad.status = 'verkstalld' and v_rad.resultat like 'Zeus beslutade inom mandat ' || v_mandat || ' (231)%'
          and (to_jsonb(v_rad) ->> 'svar') is null and (to_jsonb(v_rad) ->> 'svar_av') is null
          and (select status from zeus_byggplaner where id = v_plan) = 'godkand'
          and exists (select 1 from zeus_byggorder o where o.plan_id = v_plan and o.status = 'planerad')
          and exists (select 1 from zeus_sjalvandring s where s.id = v_sj and s.vad = 'byggplan'
                      and s.nyckel = 'byggplan:' || v_plan and (s.bevis ->> 'mandat')::bigint = v_mandat)
          and exists (select 1 from agent_events e where e.task_id = v_task and e.event_type = 'byggplan_godkand_auto');
    detalj := v_rad.status || ' / ' || coalesce(left(v_rad.resultat, 120), ''); return next;

    -- 5. En godkänd plan finns: en ny plan är ägarens beslut (ersättning), även med mandatet.
    r := zeus_byggplan_foresla(zc, jsonb_build_array(del1, del2), 'Selftest 231: en ersättande plan.', v_task);
    q2 := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (version ' || (r ->> 'version') || ')',
                                'Selftest 231.', 'Gör.', 'Vänta.', null, null, (r ->> 'total_sek')::numeric, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = q2;
    select a.orsak into v_orsak from zeus_byggplan_auto a where a.fraga_id = q2 order by a.id desc limit 1;
    test := 'en godkänd plan finns: en ersättande plan är ägarens beslut';
    ok := (select status from zeus_agarbeslut where id = q2) = 'vantar' and coalesce(v_orsak, '') like '%redan en godkänd plan%';
    detalj := coalesce(v_orsak, 'ingen logg'); return next;
    -- Förslaget ersätts inte av provet: den ersättande planen avslås här, så att ångra prövas på den godkända.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'avslagen', beslutad_at = now() where id = (r ->> 'plan_id')::uuid;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_agarbeslut set status = 'inaktuell' where id = q2;

    -- 6. Ångra: nekas när en del byggs; annars blir planen förslag igen med en ny ägarfråga, och aldrig automatiskt igen.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where plan_id = v_plan and status = 'planerad';
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_sjalvandring_angra(v_sj);
      msg := 'ångra godtogs medan en del byggdes';
    exception when others then
      if sqlerrm not like '%börjat byggas%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where plan_id = v_plan and status = 'byggs';
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      r := zeus_sjalvandring_angra(v_sj);
      q2 := (r ->> 'fraga')::uuid;
      if (select status from zeus_byggplaner where id = v_plan) <> 'forslag'
         or exists (select 1 from zeus_byggorder o where o.plan_id = v_plan and o.status = 'planerad')
         or (select angrad_at from zeus_sjalvandring where id = v_sj) is null
         or not exists (select 1 from zeus_agarbeslut a where a.id = q2 and a.status = 'vantar' and a.byggplan_id = v_plan
                        and a.fragat_av = 'agaren') then
        msg := 'ångra gav fel läge: ' || r::text;
      end if;
      begin
        perform zeus_sjalvandring_angra(v_sj);
        msg := coalesce(msg || '; ', '') || 'ångra två gånger godtogs';
      exception when others then null;
      end;
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null then
      -- En ny fråga från Zeus om samma plan godkänns inte automatiskt igen.
      q := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplanen för Zeus (igen)', 'Selftest 231.', 'Gör.', 'Vänta.',
                                 null, null, 10, 'zeus');
      update zeus_agarbeslut set byggplan_id = v_plan where id = q;
      if (select status from zeus_agarbeslut where id = q) <> 'vantar' then
        msg := 'en ångrad plan godkändes automatiskt igen';
      end if;
    end if;
    test := 'ångra: nekas när en del byggs; planen blir förslag igen med en ny ägarfråga och godkänns aldrig automatiskt igen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Loggen.
    perform set_config('request.jwt.claims', '', true);
    test := 'loggen ändras aldrig, och bara Zeus egna funktioner skriver den';
    msg := null;
    begin
      update zeus_byggplan_auto set orsak = 'ändrad' where fraga_id = q;
      if found then msg := 'loggen ändrades'; end if;
    exception when others then null;
    end;
    begin
      delete from zeus_byggplan_auto where fraga_id = q;
      if found then msg := coalesce(msg || '; ', '') || 'loggen togs bort'; end if;
    exception when others then null;
    end;
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes inte till slut'; ok := false; detalj := left(sqlerrm, 500); return next;
    end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);

  -- 8. Rättigheter: ingen API-roll når linten, hindren, beslutet eller ångra-hjälpen; ägaren läser loggen.
  test := 'rättigheter: ingen API-roll når 231:s funktioner; loggen är bara läsbar för ägaren';
  ok := not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) roll,
                      unnest(array['zeus_byggplan_lint(uuid)', 'zeus_byggplan_auto_hinder(uuid)', 'zeus_byggplan_auto(uuid)',
                                   'zeus_byggplan_auto_angra(zeus_sjalvandring)', 'zeus_byggplan_auto_trigger()']) fn
                    where has_function_privilege(roll, fn, 'execute'))
        and not has_table_privilege('service_role', 'zeus_byggplan_auto', 'insert')
        and not has_table_privilege('authenticated', 'zeus_byggplan_auto', 'insert')
        and not has_table_privilege('anon', 'zeus_byggplan_auto', 'select')
        and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
        and not has_function_privilege('anon', 'zeus_sjalvandring_angra(bigint)', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_byggplan_auto_231() from public, anon, authenticated;
