-- 531: ett tidsbegränsat, privat prov av supporten för ett projekt som är pausat (ägarbeslut 2026-12-29).
--
-- Supporten (417) tar bara emot frågor för aktiva projekt och svarar bara med text. Provet behöver tre saker, och 531
-- lägger till dem och inget annat:
--   1. Ett provtillstånd per projekt: högst 14 dagar och högst 10 ärenden, med en egen nyckel som sparas som sha256.
--      Tillståndet släpper igenom supportagenten och supportchefen för just provets ärenden. Projektet förblir pausat:
--      planering, bygge, publicering och alla andra roller nekas som förut. Nödstoppet och dygnstaket gäller.
--   2. En fast åtgärd som supporten kan välja, frigor_hamtning eller ingen. Agenten föreslår den, chefen granskar den, och
--      produkten läser den. Zeus skriver aldrig i produktens databas.
--   3. Kvittenser från produkten (frigjord, hamtad), så att hela kedjan går att läsa här.
-- Produkten skickar bara ett slumpat id. Frågans text är fast, så ingen fritext och inga personuppgifter kommer in.
--
-- Två tabeller, åtta funktioner och ett självtest. En befintlig funktion byts, med md5-kontroll före och efter:
-- zeus_roll_vack_415 (pausvillkoret och en rad sist i uppdraget, bara för provets ärenden). Inget tillstånd utfärdas vid
-- installationen. Edge-funktionen support-prov är enda vägen in; den kör de tre API-funktionerna med service_role.
-- Kräver 415 och 417. Kör i en transaktion. Återställning: supabase/rollback/531_support_privat_prov.sql.
-- Prov: tests/db/support_privat_prov_531.sql.

do $sparr531$
begin
  if to_regclass('public.zeus_support_prov_531') is not null then
    raise exception '531: redan installerad';
  end if;
  if to_regclass('public.zeus_support_arende') is null or to_regprocedure('public.zeus_support_agent_vack_417(uuid)') is null then
    raise exception '531: kräver 415 och 417';
  end if;
end $sparr531$;

create table public.zeus_support_prov_531 (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.board_projects(id) on delete cascade,
  nyckel_sha256 text not null check (nyckel_sha256 ~ '^[0-9a-f]{64}$'),
  max_arenden int not null check (max_arenden between 1 and 10),
  created_at timestamptz not null default now(),
  giltig_till timestamptz not null,
  avslutad_at timestamptz,
  check (giltig_till > created_at and giltig_till <= created_at + interval '14 days')
);
create unique index zeus_support_prov_531_ett_oppet on public.zeus_support_prov_531 (project_id) where avslutad_at is null;
comment on table public.zeus_support_prov_531 is
  '531: tidsbegränsat provtillstånd för supporten i ett projekt. Nyckeln sparas bara som sha256.';

create table public.zeus_support_prov_arende_531 (
  support_id uuid primary key references public.zeus_support_arende(id) on delete cascade,
  prov_id uuid not null references public.zeus_support_prov_531(id) on delete cascade,
  extern_ref uuid not null,
  created_at timestamptz not null default now(),
  frigjord_at timestamptz,
  hamtad_at timestamptz,
  unique (prov_id, extern_ref),
  check (hamtad_at is null or frigjord_at is not null)
);
comment on table public.zeus_support_prov_arende_531 is
  '531: provets supportärenden och produktens kvittenser. extern_ref är ett slumpat id från produkten.';

alter table public.zeus_support_prov_531 enable row level security;
alter table public.zeus_support_prov_arende_531 enable row level security;
revoke all on table public.zeus_support_prov_531, public.zeus_support_prov_arende_531 from public, anon, authenticated, service_role;
grant select on table public.zeus_support_prov_531, public.zeus_support_prov_arende_531 to authenticated;
create policy zeus_support_prov_531_agare on public.zeus_support_prov_531 for select to authenticated using (public.is_admin());
create policy zeus_support_prov_arende_531_agare on public.zeus_support_prov_arende_531 for select to authenticated using (public.is_admin());

-- Gäller tillståndet för just det här uppdraget? Bara supportens två roller och bara provets egna ärenden.
create function public.zeus_support_prov_galler_531(p_project uuid, p_roll text, p_ref jsonb) returns boolean
language sql stable security definer set search_path = public, pg_temp as $fn$
  select coalesce(p_roll in ('supportagent', 'supportchef'), false) and exists (
    select 1 from zeus_support_prov_arende_531 a
      join zeus_support_prov_531 p on p.id = a.prov_id
      join zeus_support_arende s on s.id = a.support_id
     where a.support_id::text = p_ref ->> 'support_id' and s.project_id = p_project and p.project_id = p_project
       and p.avslutad_at is null and p.giltig_till > now())
$fn$;

-- Raden sist i uppdraget. Tom för allt utom provets ärenden.
create function public.zeus_support_prov_regel_531(p_project uuid, p_roll text, p_ref jsonb) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  select case when not zeus_support_prov_galler_531(p_project, p_roll, p_ref) then ''
    when p_roll = 'supportagent' then E'\n\n'
      || 'Regel för det här provet: när ett lag har tagit en hämtning och tiden har gått ut utan att den markerats som hämtad '
      || 'får hämtningen släppas, så att givaren väljer en ny tid. Det är en enskild händelse och ingen bugg: klassen är fraga. '
      || 'Hela intern_atgard ska vara exakt ATGARD:frigor_hamtning om hämtningen ska släppas, annars exakt ATGARD:ingen. '
      || 'Skriv inget mer i det fältet, varken skäl eller punkt. '
      || 'Appen utför åtgärden först när supportchefen har godkänt den. Skriv därför inte att den redan är gjord.'
    else E'\n\n'
      || 'Regel för det här provet: när ett lag har tagit en hämtning och tiden har gått ut utan att den markerats som hämtad '
      || 'får hämtningen släppas, så att givaren väljer en ny tid. Hela den interna åtgärden ska vara exakt ATGARD:frigor_hamtning '
      || 'eller ATGARD:ingen. Ditt GODKANN eller ANDRA godkänner också åtgärden, och appen utför den då. Skriv STOPPA om åtgärden är '
      || 'fel, saknas eller säger emot svaret till kunden.' end
$fn$;

do $byt531$
declare
  r record;
  k text;
  i int;
begin
  for r in select * from (values
    ('public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)', 'aa368645acdfd453d4d2469a45b8f2b5', '6f15ff969d364340a944a7ef46c828d2', array[
      $a$    when p.status is distinct from 'aktiv' then 'projektet är inte aktivt'$a$,
      $b$    when p.status is distinct from 'aktiv' and not zeus_support_prov_galler_531(p_project, p_roll, p_ref) then 'projektet är inte aktivt'$b$,
      $a$|| p_rollpaket || E'\n\n' || p_text,$a$,
      $b$|| p_rollpaket || E'\n\n' || p_text || zeus_support_prov_regel_531(p_project, p_roll, p_ref),$b$])
    ) v(fn, fore, efter, byten) loop
    k := pg_get_functiondef(r.fn::regprocedure);
    if md5(k) <> r.fore then
      raise exception '531: oväntad version av % (%)', r.fn, md5(k);
    end if;
    for i in 1..cardinality(r.byten) by 2 loop
      if (length(k) - length(replace(k, r.byten[i], ''))) <> length(r.byten[i]) then
        raise exception '531: texten finns inte exakt en gång i %', r.fn;
      end if;
      k := replace(k, r.byten[i], r.byten[i + 1]);
    end loop;
    execute k;
    if md5(pg_get_functiondef(r.fn::regprocedure)) <> r.efter then
      raise exception '531: fick inte den väntade versionen av % (%)', r.fn, md5(pg_get_functiondef(r.fn::regprocedure));
    end if;
  end loop;
end $byt531$;

-- Utfärdar tillståndet. Ingen webbroll har körrätt, så i drift körs den och avsluta_531 av databasens ägare i SQL efter
-- Tobias ja. Bara hashen lämnas, aldrig nyckeln.
create function public.zeus_support_prov_skapa_531(p_project uuid, p_nyckel_sha256 text, p_dagar int, p_max int) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_id uuid;
begin
  if session_user <> 'postgres' and not public.is_admin() then
    raise exception 'zeus_spärr: 531: bara ägaren utfärdar provtillståndet';
  end if;
  if p_dagar is null or p_dagar not between 1 and 14 then
    raise exception 'zeus_spärr: 531: provet gäller 1-14 dagar';
  end if;
  if not exists (select 1 from board_projects where id = p_project and status = 'pausad' and projektklass = 'prov') then
    raise exception 'zeus_spärr: 531: tillståndet gäller bara ett pausat projekt i klassen prov';
  end if;
  insert into zeus_support_prov_531 (project_id, nyckel_sha256, max_arenden, giltig_till)
  values (p_project, p_nyckel_sha256, p_max, now() + make_interval(days => p_dagar))
  returning id into v_id;
  return v_id;
end $fn$;

create function public.zeus_support_prov_avsluta_531(p_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  if session_user <> 'postgres' and not public.is_admin() then
    raise exception 'zeus_spärr: 531: bara ägaren avslutar provtillståndet';
  end if;
  update zeus_support_prov_531 set avslutad_at = now() where id = p_id and avslutad_at is null;
end $fn$;

-- Nyckeln prövas och raden låses, så att två samtidiga anrop inte kan gå över taket.
create function public.zeus_support_prov_las_531(p_id uuid, p_nyckel text) returns public.zeus_support_prov_531
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  p zeus_support_prov_531;
begin
  select * into p from zeus_support_prov_531 where id = p_id for update;
  if p.id is null or p_nyckel is null or length(p_nyckel) not between 32 and 512
     or p.nyckel_sha256 <> encode(sha256(convert_to(p_nyckel, 'UTF8')), 'hex')
     or p.avslutad_at is not null or p.giltig_till <= now() then
    raise exception 'zeus_spärr: 531: provet gäller inte';
  end if;
  return p;
end $fn$;

create function public.zeus_support_prov_svar_531(p_id uuid, p_nyckel text, p_ref uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  p zeus_support_prov_531;
  s zeus_support_arende;
  v_kod text;
  v_lage text;
begin
  p := zeus_support_prov_las_531(p_id, p_nyckel);
  select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id
   where a.prov_id = p.id and a.extern_ref = p_ref;
  if s.id is null then
    raise exception 'zeus_spärr: 531: okänt ärende';
  end if;
  -- Åtgärden gäller bara när supportchefen själv har godkänt den, inte efter STOPPA och ett rådslag.
  -- Hela fältet ska vara koden. Text runt den kan säga tvärtom, så allt annat är ett slutligt hinder.
  v_kod := case when s.klass in ('fraga', 'onskemal') and s.utlatande in ('GODKANN', 'ANDRA')
                then substring(btrim(s.intern_atgard, E' \t\r\n') from '^ATGARD:(frigor_hamtning|ingen)$') else 'ingen' end;
  -- Ett hinder som svepet i 417 tar om (samma villkor och tidsgräns) pågår fortfarande. Alla andra hinder är slutliga.
  v_lage := case
    when s.status = 'klar' and v_kod is not null then 'klar'
    when s.status in ('ny', 'klassas', 'granskas', 'radslag') then 'pagar'
    when s.status = 'hinder' and s.created_at > now() - interval '2 days'
      and ((s.klass is null and s.agent_task is null)
           or (s.klass in ('fraga', 'bugg', 'onskemal') and s.chef_task is null and s.utlatande is null)
           or (s.utlatande = 'STOPPA' and s.radslag_id is null)) then 'pagar'
    else 'hinder' end;
  return jsonb_build_object(
    'lage', v_lage, 'atgard', case when v_lage = 'klar' then v_kod end, 'svar', case when v_lage = 'klar' then s.slutligt_svar end);
end $fn$;

create function public.zeus_support_prov_lamna_531(p_id uuid, p_nyckel text, p_ref uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  p zeus_support_prov_531;
  v_id uuid;
begin
  p := zeus_support_prov_las_531(p_id, p_nyckel);
  if p_ref is null then
    raise exception 'zeus_spärr: 531: ärendet saknar id';
  end if;
  if not exists (select 1 from zeus_support_prov_arende_531 where prov_id = p.id and extern_ref = p_ref) then
    if (select count(*) from zeus_support_prov_arende_531 where prov_id = p.id) >= p.max_arenden then
      raise exception 'zeus_spärr: 531: provets ärenden är slut';
    end if;
    perform set_config('zeus.support_fn', '1', true);
    insert into zeus_support_arende (project_id, testperson, kund_ref, fraga)
    values (p.project_id, true, 'prov-' || substr(md5(p_ref::text), 1, 8),
            'Ett lag tog min hämtning, men tiden gick ut och ingen kom. Den står fortfarande som tagen. Jag vill kunna välja en ny tid.')
    returning id into v_id;
    perform set_config('zeus.support_fn', '', true);
    insert into zeus_support_prov_arende_531 (support_id, prov_id, extern_ref) values (v_id, p.id, p_ref);
    perform zeus_support_agent_vack_417(v_id);
  end if;
  return zeus_support_prov_svar_531(p_id, p_nyckel, p_ref);
end $fn$;

create function public.zeus_support_prov_kvittera_531(p_id uuid, p_nyckel text, p_ref uuid, p_handelse text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  p zeus_support_prov_531;
  a zeus_support_prov_arende_531;
begin
  p := zeus_support_prov_las_531(p_id, p_nyckel);
  select * into a from zeus_support_prov_arende_531 where prov_id = p.id and extern_ref = p_ref for update;
  if a.support_id is null then
    raise exception 'zeus_spärr: 531: okänt ärende';
  end if;
  if p_handelse = 'frigjord' then
    if zeus_support_prov_svar_531(p_id, p_nyckel, p_ref) ->> 'atgard' is distinct from 'frigor_hamtning' then
      raise exception 'zeus_spärr: 531: supporten har inte godkänt åtgärden';
    end if;
    update zeus_support_prov_arende_531 set frigjord_at = coalesce(frigjord_at, now()) where support_id = a.support_id;
  elsif p_handelse = 'hamtad' then
    if a.frigjord_at is null then
      raise exception 'zeus_spärr: 531: hämtningen är inte kvitterad som frigjord';
    end if;
    update zeus_support_prov_arende_531 set hamtad_at = coalesce(hamtad_at, now()) where support_id = a.support_id;
  else
    raise exception 'zeus_spärr: 531: okänd händelse';
  end if;
  return jsonb_build_object('kvitterad', true);
end $fn$;

-- Kör hela kedjan med påhittade svar i ett pausat provprojekt och rullar tillbaka allt.
create function public.zeus_selftest_support_privat_prov_531() returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  hemlig constant text := 'selftest-531-selftest-531-selftest-531';
  pid uuid; prov uuid; ref1 uuid := gen_random_uuid(); s zeus_support_arende; r jsonb; j int;
  kedja text[] := '{}'; nekade text[] := '{}'; fel text; v_ovrigt text;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
    update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
    update zeus_installningar set varde = 'true' where nyckel = 'support.pa';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
    values ('Självtest 531', 'Fixtur för självtest 531. Rullas tillbaka.', 'aktiv', 'Bygge', 'Prov för 531.',
            'selftest-531-' || left(md5(random()::text), 6), 'prov') returning id into pid;
    update board_projects set status = 'pausad' where id = pid;
    prov := zeus_support_prov_skapa_531(pid, encode(sha256(convert_to(hemlig, 'UTF8')), 'hex'), 14, 1);
    perform set_config('request.jwt.claims', '', true);

    r := zeus_support_prov_lamna_531(prov, hemlig, ref1);
    kedja := kedja || (r ->> 'lage');
    perform zeus_support_prov_lamna_531(prov, hemlig, ref1);
    kedja := kedja || (select count(*)::text from zeus_support_arende where project_id = pid);
    select * into s from zeus_support_arende where project_id = pid;
    kedja := kedja || (select (goal like '%ATGARD:frigor_hamtning%')::text from agent_tasks where id = s.agent_task);
    update agent_tasks set status = 'completed', completed_at = now(),
           result = E'```json\n{"klass":"fraga","svar":"Du kan snart välja en ny tid.","intern_atgard":"ATGARD:frigor_hamtning","eskalering":"ingen"}\n```'
     where id = s.agent_task;
    select * into s from zeus_support_arende where project_id = pid;
    kedja := kedja || coalesce(zeus_support_prov_svar_531(prov, hemlig, ref1) ->> 'atgard', '-');
    for j in 1..2 loop
      begin
        perform zeus_support_prov_kvittera_531(prov, hemlig, ref1, (array['frigjord', 'hamtad'])[j]);
        nekade := nekade || 'släpptes'::text;
      exception when others then
        nekade := nekade || case when sqlerrm like 'zeus_spärr: 531:%' then 'nekad' else left(sqlerrm, 200) end;
      end;
    end loop;
    update agent_tasks set status = 'completed', completed_at = now(),
           result = E'```json\n{"utlatande":"GODKANN","motivering":"Följer provets regel."}\n```' where id = s.chef_task;
    r := zeus_support_prov_svar_531(prov, hemlig, ref1);
    kedja := kedja || (r ->> 'lage') || (r ->> 'atgard');
    perform zeus_support_prov_kvittera_531(prov, hemlig, ref1, 'frigjord');
    perform zeus_support_prov_kvittera_531(prov, hemlig, ref1, 'hamtad');
    kedja := kedja || (select (frigjord_at is not null and hamtad_at is not null)::text from zeus_support_prov_arende_531 where prov_id = prov);

    -- Fel hemlig, ett ärende över taket och ett avslutat prov nekas.
    for j in 1..3 loop
      begin
        if j = 3 then
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_support_prov_avsluta_531(prov);
          perform set_config('request.jwt.claims', '', true);
        end if;
        case j when 1 then perform zeus_support_prov_svar_531(prov, hemlig || 'x', ref1);
               when 2 then perform zeus_support_prov_lamna_531(prov, hemlig, gen_random_uuid());
               else perform zeus_support_prov_svar_531(prov, hemlig, ref1); end case;
        nekade := nekade || 'släpptes'::text;
      exception when others then
        nekade := nekade || case when sqlerrm like 'zeus_spärr: 531:%' then 'nekad' else left(sqlerrm, 200) end;
      end;
    end loop;

    -- Pausen gäller allt annat: andra roller, provets roller utan provärende och den vanliga mottagningen.
    v_ovrigt := (zeus_roll_vack_415(pid, 'pm', 'skriva', null, repeat('Prov 531. ', 5), jsonb_build_object('support_id', s.id), 'Rollpaket för prov 531') ->> 'lagt')
      || ':' || (zeus_roll_vack_415(pid, 'supportagent', 'skriva', null, repeat('Prov 531. ', 5), '{}', 'Rollpaket för prov 531') ->> 'lagt');
    begin
      perform zeus_support_ta_emot(pid, 'test-531', 'Varför saknas priset i dag?', true);
      v_ovrigt := v_ovrigt || ':släpptes';
    exception when others then
      v_ovrigt := v_ovrigt || case when sqlerrm like '%projektet är inte aktivt%' then ':nekad' else ':' || sqlerrm end;
    end;
    raise exception 'rulla_tillbaka_531';
  exception when others then
    if sqlerrm <> 'rulla_tillbaka_531' then fel := sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.support_fn', '', true);
  test := '1 ett pausat projekts provärende går från rapport till kvitterad hämtning';
  ok := (fel is null and kedja = array['pagar', '1', 'true', '-', 'klar', 'frigor_hamtning', 'true']) is true;
  detalj := coalesce(fel, array_to_string(kedja, ', ')); return next;
  test := '2 kvittens före godkännande, fel hemlig, ärende över taket och avslutat prov nekas';
  ok := (fel is null and nekade = array['nekad', 'nekad', 'nekad', 'nekad', 'nekad']) is true;
  detalj := coalesce(fel, array_to_string(nekade, ', ')); return next;
  test := '3 pausen gäller som förut för allt utanför provet';
  ok := (fel is null and v_ovrigt = 'false:false:nekad') is true;
  detalj := coalesce(fel, v_ovrigt, 'inget svar'); return next;
end $fn$;

revoke all on function public.zeus_support_prov_galler_531(uuid, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_skapa_531(uuid, text, int, int) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_avsluta_531(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_las_531(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_svar_531(uuid, text, uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_lamna_531(uuid, text, uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_kvittera_531(uuid, text, uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_selftest_support_privat_prov_531() from public, anon, authenticated, service_role;
grant execute on function public.zeus_support_prov_svar_531(uuid, text, uuid) to service_role;
grant execute on function public.zeus_support_prov_lamna_531(uuid, text, uuid) to service_role;
grant execute on function public.zeus_support_prov_kvittera_531(uuid, text, uuid, text) to service_role;
