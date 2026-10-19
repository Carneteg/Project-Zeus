-- 122: ägarens beslut på idésidan (Tobias 2026-10-19: "avvisade projekt är inte
-- möjliga att ta bort", "det måste finnas alternativ där jag bestämmer att vi
-- godkänner ändå", "kort sagt en härdsmälta").
--
-- Tre knappar som bara ägaren (is_admin) når, var och en med ett eget självtest:
--
--   zeus_ide_board_overstyr  The boards uppdrag misslyckades (Gemini via Vertex
--                            svarade tomt) och idén fastnade i Analyseras. Ägaren
--                            skriver en motivering; den sparas som ett ägarbeslut
--                            (kod OKLAR) i stället för The boards utlåtande, och idén
--                            går till Väntar på dig. Godkännandet sker sedan som
--                            vanligt med budget och acceptanskriterier.
--   zeus_ide_ateruppta       En avslagen idé öppnas igen: till Väntar på dig om The
--                            board har lämnat ett utlåtande, annars till Analyseras.
--   zeus_ide_radera          Tobias valde "radera på riktigt". Bara en avslagen idé
--                            utan projekt. Idén, The boards utlåtanden och underlaget
--                            raderas; filen tas bort ur lagringen av sidan (ny
--                            DELETE-regel nedan). Rådets uppdrag och Domarens utlåtande
--                            behålls utan koppling till idén, så att kostnaderna och
--                            månadsbudgeten stämmer (uppdragen raderas aldrig).
--
-- Raderingen görs bara inuti zeus_ide_radera: spärrarna i 073, 049 och 110 släpper
-- igenom den när zeus.ide_radera är satt i samma transaktion och avvisar allt annat
-- som förut. Vyn zeus_ide_status får fyra kolumner sist (The boards senaste uppdrag och
-- alla uppdrag i senaste ronden), så att sidan kan visa köad, körs, blockerad och klar.

-- 1. Vyn: samma kolumner som 118 och tre nya sist.
create or replace view zeus_ide_status with (security_invoker = true) as
select i.id as ide_id, i.titel, i.kalla, i.status, i.kort, i.project_id, i.created_at, i.updated_at,
       (select count(*) from zeus_rad r where r.ide_id = i.id) as ronder,
       (select (x.varde #>> '{}')::int from zeus_installningar x where x.nyckel = 'ide.max_ronder') as max_ronder,
       d.utlatande_kod as domare_kod, d.utlatande as domare_utlatande,
       b.version as board_version, b.utlatande_kod as board_kod, b.sakerhet as board_sakerhet,
       b.utlatande as board_utlatande, b.sha as board_sha,
       m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.mandat,
       m.budget_utskick_sek,
       m.acceptanskriterier, m.designreferens,
       bt.id as board_uppdrag_id, bt.status as board_uppdrag_status, bt.i_felko as board_uppdrag_i_felko,
       ru.uppdrag as rond_uppdrag
from zeus_ideer i
left join lateral (select x.* from zeus_ide_bedomningar x where x.ide_id = i.id order by x.version desc limit 1) b on true
left join lateral (select y.* from zeus_bedomningar y join zeus_rad r on r.id = y.rad_id
                   where r.ide_id = i.id order by y.created_at desc limit 1) d on true
left join lateral (select t.id, t.status, t.i_felko from agent_tasks t join zeus_rad r on r.id = t.rad_id
                   where r.ide_id = i.id and t.rad_roll = 'board'
                   order by r.created_at desc, t.created_at desc limit 1) bt on true
-- Alla uppdrag i idéns senaste rond (roll, läge, felkö, senaste ändring), så att sidan
-- kan skilja köad, körs, blockerad och klar per steg (UX-granskningen 2026-10-19, P0).
left join lateral (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'roll', t.rad_roll, 'status', t.status,
                                                                'i_felko', t.i_felko,
                                                                'andrad', coalesce(t.completed_at, t.started_at, t.claimed_at, t.created_at))
                                             order by t.created_at), '[]'::jsonb) as uppdrag
                   from agent_tasks t
                   where t.rad_id = (select r.id from zeus_rad r where r.ide_id = i.id order by r.created_at desc limit 1)) ru on true
left join zeus_projektmandat m on m.ide_id = i.id;

-- 2. Spärrarna släpper bara igenom zeus_ide_radera.
create or replace function zeus_ide_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' and tg_table_name in ('zeus_ideer', 'zeus_ide_bedomningar')
     and coalesce(current_setting('zeus.ide_radera', true), '') = '1' then
    return old;
  end if;
  if tg_table_name in ('zeus_ide_bedomningar', 'zeus_projektmandat') and tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: % ändras eller tas aldrig bort', tg_table_name;
  end if;
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en idé tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.ide_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % ändras bara av databasens funktioner för idéer', tg_table_name;
  end if;
  if tg_table_name = 'zeus_ideer' then
    new.updated_at := now();
  end if;
  return coalesce(new, old);
end $$;

create or replace function zeus_rad_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  -- 122: när en avslagen idé raderas behålls rådet utan koppling till idén.
  if tg_op = 'UPDATE' and coalesce(current_setting('zeus.ide_radera', true), '') = '1'
     and old.ide_id is not null and new.ide_id is null
     and (new.id, new.workspace_id, new.fraga, new.skills, new.mapp, new.schedule_id, new.created_at, new.bestallning_id)
         is not distinct from
         (old.id, old.workspace_id, old.fraga, old.skills, old.mapp, old.schedule_id, old.created_at, old.bestallning_id) then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.bestallning_id is not null
     and new.bestallning_id is distinct from old.bestallning_id then
    raise exception 'zeus_spärr: ett råds beställning ändras aldrig';
  end if;
  if tg_op = 'UPDATE' and old.ide_id is not null and new.ide_id is distinct from old.ide_id then
    raise exception 'zeus_spärr: ett råds idé ändras aldrig';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.rad_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: ett råd skapas bara av ägarens knappar och ändras aldrig';
  end if;
  return coalesce(new, old);
end $$;

create or replace function zeus_ide_underlag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if coalesce(current_setting('zeus.ide_radera', true), '') = '1' then
      return old;
    end if;
    raise exception 'zeus_spärr: ett underlag tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.ideunderlag_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: underlag ändras bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if (new.sokvag, new.filnamn, new.typ, new.storlek, new.workspace_id, new.created_at)
       is distinct from (old.sokvag, old.filnamn, old.typ, old.storlek, old.workspace_id, old.created_at)
       or (old.task_id is not null and new.task_id is distinct from old.task_id)
       or (old.ide_id is not null and new.ide_id is distinct from old.ide_id) then
      raise exception 'zeus_spärr: ett underlags fil, uppdrag och idé ändras aldrig';
    end if;
    if old.status <> 'vantar' then
      raise exception 'zeus_spärr: ett underlag är låst när det har fått sitt utfall';
    end if;
    new.updated_at := now();
  end if;
  return coalesce(new, old);
end $$;

-- 3. Ägarbeslut när The board inte lämnade något utlåtande.
create or replace function zeus_ide_board_overstyr(p_ide uuid, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_ideer;
  v_rad uuid;
  v_board agent_tasks;
  v_text text;
  v_sha text;
  v_motivering text := btrim(coalesce(p_motivering, ''));
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren beslutar om en idé';
  end if;
  if length(v_motivering) < 20 or length(v_motivering) > 2000 then
    raise exception 'zeus_spärr: skriv varför du går vidare utan The board (20–2000 tecken)';
  end if;
  select * into i from zeus_ideer where id = p_ide for update;
  if not found or i.status <> 'analys' then
    raise exception 'zeus_spärr: idén analyseras inte';
  end if;
  select r.id into v_rad from zeus_rad r where r.ide_id = p_ide order by r.created_at desc limit 1;
  if v_rad is null then
    raise exception 'zeus_spärr: idén har ingen rond';
  end if;
  if exists (select 1 from agent_tasks t where t.rad_id = v_rad
             and t.status in ('pending', 'claimed', 'running')) then
    raise exception 'zeus_spärr: rådet arbetar fortfarande; vänta tills ronden är klar';
  end if;
  select t.* into v_board from agent_tasks t where t.rad_id = v_rad and t.rad_roll = 'board'
   order by t.created_at desc limit 1;
  if v_board.id is null or v_board.status not in ('failed', 'cancelled', 'aborted') then
    raise exception 'zeus_spärr: The board har inte misslyckats i den senaste ronden';
  end if;
  if not exists (select 1 from zeus_bedomningar d where d.rad_id = v_rad) then
    raise exception 'zeus_spärr: Domarens utlåtande saknas i ronden; kör om ronden först';
  end if;
  v_text := 'ÄGARENS BESLUT: The board lämnade inget utlåtande i den här ronden. Tobias går vidare ändå.'
            || E'\nMotivering: ' || v_motivering;
  v_sha := encode(sha256(convert_to(v_text, 'UTF8')), 'hex');
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ide_bedomningar (ide_id, rad_id, board_task_id, version, utlatande, sha, utlatande_kod, sakerhet)
  values (p_ide, v_rad, v_board.id,
          coalesce((select max(b.version) from zeus_ide_bedomningar b where b.ide_id = p_ide), 0) + 1,
          v_text, v_sha, 'OKLAR', null);
  update zeus_ideer set status = 'vantar_godkannande' where id = p_ide;
  perform set_config('zeus.ide_fn', '', true);
  -- Det misslyckade Board-uppdraget lämnar felkön; det har ersatts av ägarens beslut.
  if v_board.status = 'failed' and v_board.i_felko then
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'cancelled', i_felko = false,
           felko_orsak = coalesce(felko_orsak, '') || ' Ersatt av ägarens beslut.'
     where id = v_board.id;
    perform set_config('zeus.uppdrag_fn', '', true);
  end if;
  insert into agent_events (task_id, event_type, data)
  values (v_board.id, 'ide_board_overstyrd', jsonb_build_object('ide_id', p_ide, 'aktor', zeus_owner_actor()));
  return jsonb_build_object('ide_id', p_ide, 'status', 'vantar_godkannande', 'board_sha', v_sha);
end $$;

-- 4. Återuppta en avslagen idé.
create or replace function zeus_ide_ateruppta(p_ide uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_ideer;
  v_status text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren beslutar om en idé';
  end if;
  select * into i from zeus_ideer where id = p_ide for update;
  if not found or i.status <> 'avslagen' then
    raise exception 'zeus_spärr: bara en avslagen idé kan återupptas';
  end if;
  v_status := case when exists (select 1 from zeus_ide_bedomningar b where b.ide_id = p_ide)
                   then 'vantar_godkannande' else 'analys' end;
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = v_status where id = p_ide;
  perform set_config('zeus.ide_fn', '', true);
  insert into agent_events (event_type, data)
  values ('ide_ateruppt', jsonb_build_object('ide_id', p_ide, 'status', v_status, 'aktor', zeus_owner_actor()));
  return jsonb_build_object('ide_id', p_ide, 'status', v_status);
end $$;

-- 5. Radera en avslagen idé på riktigt.
create or replace function zeus_ide_radera(p_ide uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_ideer;
  v_filer text[];
  v_rad int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren raderar en idé';
  end if;
  select * into i from zeus_ideer where id = p_ide for update;
  if not found then
    raise exception 'zeus_spärr: idén finns inte';
  end if;
  if i.status <> 'avslagen' then
    raise exception 'zeus_spärr: bara en avslagen idé kan raderas; avslå den först';
  end if;
  if i.project_id is not null or exists (select 1 from zeus_projektmandat m where m.ide_id = p_ide) then
    raise exception 'zeus_spärr: idén har ett projekt och raderas aldrig';
  end if;
  if exists (select 1 from agent_tasks t join zeus_rad r on r.id = t.rad_id
             where r.ide_id = p_ide and t.status in ('pending', 'claimed', 'running')) then
    raise exception 'zeus_spärr: rådet arbetar fortfarande med idén; vänta tills uppdragen är klara';
  end if;
  select coalesce(array_agg(u.sokvag), '{}') into v_filer from zeus_ide_underlag u where u.ide_id = p_ide;
  perform set_config('zeus.ide_radera', '1', true);
  delete from zeus_ide_underlag where ide_id = p_ide;
  delete from zeus_ide_bedomningar where ide_id = p_ide;
  update zeus_rad set ide_id = null where ide_id = p_ide;
  get diagnostics v_rad = row_count;
  delete from zeus_ideer where id = p_ide;
  perform set_config('zeus.ide_radera', '', true);
  insert into agent_events (event_type, data)
  values ('ide_raderad', jsonb_build_object('ide_id', p_ide, 'rad_behallna', v_rad, 'filer', cardinality(v_filer),
                                            'aktor', zeus_owner_actor()));
  return jsonb_build_object('ide_id', p_ide, 'raderad', true, 'filer', to_jsonb(v_filer));
end $$;

revoke execute on function zeus_ide_board_overstyr(uuid, text) from public, anon, service_role;
revoke execute on function zeus_ide_ateruppta(uuid) from public, anon, service_role;
revoke execute on function zeus_ide_radera(uuid) from public, anon, service_role;
grant execute on function zeus_ide_board_overstyr(uuid, text) to authenticated;
grant execute on function zeus_ide_ateruppta(uuid) to authenticated;
grant execute on function zeus_ide_radera(uuid) to authenticated;

-- 6. Sidan tar bort filen ur lagringen efter zeus_ide_radera (bara ägaren, bara den här hinken).
create policy zeus_ideunderlag_agare_raderar on storage.objects for delete to authenticated
  using (bucket_id = 'zeus-ideunderlag' and public.is_admin());

-- 111/113:s självtest godtar nu ägarens raderingsregel och inget annat (samma funktion i övrigt).
create or replace function zeus_selftest_ide_fran_fil()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Småföretag hittar inte rätt mall för offerter.', 'malgrupp', 'Svenska enskilda firmor',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Många frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två stora mallsajter', 'intaktsmodell', 'Engångsköp 99 kr', 'kostnad', 'Cirka 50 kr i modeller',
    'risker', 'Låg efterfrågan', 'stoppvillkor', 'Ingen försäljning efter 200 kr i annonser');
  sokvag text := gen_random_uuid() || '/offertmallar.md';
  msg text;
  svar jsonb;
  u uuid;
  tid uuid;
  t agent_tasks;
  ide uuid;
  riktiga int;
begin
  -- 1. Ägaren lämnar ett underlag: ett uppdrag vars mål bär id:t men aldrig filens namn, innehåll eller anteckning.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, 'Hemlig anteckning om idén');
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    select * into t from agent_tasks where id = tid;
    if svar ->> 'status' <> 'vantar' or not exists (select 1 from zeus_ide_underlag where id = u and task_id = tid
                                                      and typ = 'md' and storlek = 1200 and filnamn = 'offertmallar.md') then
      msg := 'underlaget sparades inte rätt: ' || svar::text;
    elsif t.goal !~ ('^\[TEXTLÄGE\] \[IDÉUNDERLAG\] ' || u) or t.source <> 'ide_underlag' or t.status <> 'pending' then
      msg := 'uppdraget har fel mål, källa eller status';
    elsif t.goal ~ 'Hemlig' or t.goal ~ 'offertmallar' then
      msg := 'målet bär anteckningen eller filnamnet';
    elsif (select lage from zeus_ide_underlag_status where underlag_id = u) <> 'analyseras' then
      msg := 'vyn visar inte analyseras';
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka(sokvag, null);
        msg := 'samma fil lämnades två gånger';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren lämnar ett underlag: ett uppdrag utan filens innehåll, och samma fil bara en gång';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Nekas: någon annan, okänd fil, fel typ, för stor fil och dygnets tak.
  msg := null;
  begin
    insert into storage.objects (bucket_id, name, metadata) values
      ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}'),
      ('zeus-ideunderlag', '22222222-2222-4222-8222-222222222222/program.exe', '{"size": 10, "mimetype": "application/octet-stream"}'),
      ('zeus-ideunderlag', '33333333-3333-4333-8333-333333333333/forkladd.pdf', '{"size": 10, "mimetype": "text/plain"}'),
      ('zeus-ideunderlag', '44444444-4444-4444-8444-444444444444/stor.pdf', '{"size": 20971520, "mimetype": "application/pdf"}'),
      ('zeus-ideunderlag', '55555555-5555-4555-8555-555555555555/andra.txt', '{"size": 10, "mimetype": "text/plain; charset=utf-8"}');
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_ide_underlag_skicka(sokvag, null);
      msg := 'någon annan än ägaren fick lämna ett underlag';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('77777777-7777-4777-8777-777777777777/finns-inte.txt', null);
        msg := 'en fil som inte finns i bucketen godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('../' || sokvag, null);
        msg := 'en sökväg utanför mönstret godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka(split_part(sokvag, '/', 1) || '/Idé.md', null);
        msg := 'ett filnamn utanför ASCII godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('22222222-2222-4222-8222-222222222222/program.exe', null);
        msg := 'en exe godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('33333333-3333-4333-8333-333333333333/forkladd.pdf', null);
        msg := 'en pdf med fel filtyp godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka('44444444-4444-4444-8444-444444444444/stor.pdf', null);
        msg := 'en fil över 10 MB godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_skicka(sokvag, repeat('x', 501));
        msg := 'en anteckning över 500 tecken godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      -- 113: taket sätts över dygnets riktiga underlag, så att testet prövar
      -- taket och inte driftens läge (samma räkning som zeus_ide_underlag_skicka).
      riktiga := (select count(*) from zeus_ide_underlag where created_at > now() - interval '24 hours');
      if riktiga + 1 > 20 then
        raise exception 'taket kan inte prövas nu: % riktiga underlag senaste dygnet och inställningens max är 20', riktiga;
      end if;
      update zeus_installningar set varde = to_jsonb(riktiga + 1) where nyckel = 'ide.underlag_per_dygn';
      perform zeus_ide_underlag_skicka(sokvag, null);
      begin
        perform zeus_ide_underlag_skicka('55555555-5555-4555-8555-555555555555/andra.txt', null);
        msg := 'dygnets tak höll inte';
      exception when others then
        if sqlerrm !~ 'ide.underlag_per_dygn' then msg := 'fel orsak vid taket: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nekas: någon annan, okänd fil, fel sökväg, fel typ, för stor fil, lång anteckning och dygnets tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Agenten lämnar kortet: idén blir Tobias, kopplas till underlaget och räknas inte mot veckans tak.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, null);
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_ide_skapa('Offertmallar för småföretag', kort, tid);
      msg := 'ett uppdrag som inte har startat fick lämna en idé';
    exception when others then null;
    end;
    if msg is null then
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', owner_claims, true);
      update zeus_installningar set varde = '0' where nyckel = 'ide.per_vecka';
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      svar := zeus_ide_skapa('Offertmallar för småföretag', kort, tid);
      ide := (svar ->> 'ide_id')::uuid;
      if (select kalla from zeus_ideer where id = ide) <> 'tobias' then
        msg := 'idén är inte Tobias';
      elsif not exists (select 1 from zeus_ide_underlag where id = u and status = 'ide_skapad' and ide_id = ide) then
        msg := 'underlaget kopplades inte till idén';
      elsif not exists (select 1 from agent_tasks a join zeus_rad r on r.id = a.rad_id
                        where r.ide_id = ide and a.rad_roll = 'board') then
        msg := 'rådet och The board startade inte';
      elsif (select lage from zeus_ide_underlag_status where underlag_id = u) <> 'ide_skapad' then
        msg := 'vyn visar inte ide_skapad';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('En idé till', kort, tid);
        msg := 'samma underlag gav två idéer';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['kostnad']);
        msg := 'ett underlag med idé blev ofullständigt';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Utan efterfrågan', kort - 'efterfragan', tid);
        msg := 'kortkravet gällde inte för underlaget';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'agenten lämnar kortet: idén blir Tobias, kopplas till underlaget, startar rådet och räknas inte mot veckotaket';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Ofullständigt: bara fältnamn, bara exekveraren, bara ett pågående uppdrag.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, null);
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    update agent_tasks set status = 'running' where id = tid;
    begin
      perform zeus_ide_underlag_ofullstandigt(tid, array['efterfragan']);
      msg := 'ägaren fick rapportera som exekveraren';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['Kunderna är frisörer i Malmö']);
        msg := 'fritext godtogs som fältnamn';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array[]::text[]);
        msg := 'en tom lista godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_ide_underlag_ofullstandigt(tid, array['kostnad', 'efterfragan', 'kostnad']);
      if not exists (select 1 from zeus_ide_underlag where id = u and status = 'ofullstandigt'
                       and saknas = array['efterfragan', 'kostnad']) then
        msg := 'statusen eller fälten sparades fel';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_ide_skapa('Offertmallar för småföretag', kort, tid);
        msg := 'ett ofullständigt underlag gav en idé';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ofullständigt: bara fältnamn, bara exekveraren, och underlaget låses';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Vakterna: märkningen, tabellen och borttagning.
  msg := null;
  begin
    -- 113: fallet lämnar egna underlag; taket ligger över dygnets riktiga (rullas tillbaka).
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [IDÉUNDERLAG] egen', (select id from zeus_workspaces where slug = 'zeus'));
      msg := 'ägaren skapade ett [IDÉUNDERLAG]-uppdrag direkt';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    if msg is null then
      begin
        insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek)
        values ((select id from zeus_workspaces where slug = 'zeus'), sokvag, 'offertmallar.md', 'md', 10);
        msg := 'exekveraren skrev ett underlag direkt';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest', (select id from zeus_workspaces where slug = 'zeus'))
        returning id into tid;
        update agent_tasks set goal = goal || ' [IDÉUNDERLAG]' where id = tid;
        msg := 'ett uppdrag fick märkningen i efterhand';
      exception when others then null;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    if msg is null then
      insert into storage.objects (bucket_id, name, metadata)
      values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
      perform set_config('request.jwt.claims', owner_claims, true);
      u := (zeus_ide_underlag_skicka(sokvag, null) ->> 'underlag_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      begin
        delete from zeus_ide_underlag where id = u;
        msg := 'ett underlag togs bort';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'vakterna: märkningen [IDÉUNDERLAG] och underlagen skapas bara av databasen och tas aldrig bort';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 122: ägaren får radera en fil (zeus_ide_radera); ingen annan regel får ändra eller radera.
  test := 'bucketen är privat med gränser, bara ägaren laddar upp, läser och raderar, och rättigheterna är stängda';
  ok := exists (select 1 from storage.buckets where id = 'zeus-ideunderlag' and not public and file_size_limit = 10485760)
    and (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and policyname like 'zeus_ideunderlag_%') = 3
    and not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                      and policyname like 'zeus_ideunderlag_%' and cmd in ('UPDATE', 'ALL'))
    and (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and policyname like 'zeus_ideunderlag_%' and cmd = 'DELETE'
           and roles = '{authenticated}' and qual like '%zeus-ideunderlag%' and qual like '%is_admin()%') = 1
    and not has_function_privilege('anon', 'zeus_ide_underlag_skicka(text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_ide_underlag_skicka(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_ide_underlag_ofullstandigt(uuid,text[])', 'execute')
    and not has_table_privilege('authenticated', 'zeus_ide_underlag', 'insert')
    and not has_table_privilege('service_role', 'zeus_ide_underlag', 'update')
    and not has_table_privilege('anon', 'zeus_ide_underlag', 'select')
    and not has_table_privilege('anon', 'zeus_ide_underlag_status', 'select');
  detalj := case when ok then 'ok' else 'bucket, policy eller rättighet är fel' end; return next;
end $$;

-- Kör: select * from zeus_selftest_ide_agarbeslut();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_ide_agarbeslut()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_ide uuid; v_rad uuid; v_board uuid;
  msg text;
  kort jsonb := jsonb_build_object('problem', 'selftest problem', 'malgrupp', 'selftest', 'intaktsmodell', 'selftest',
                  'konkurrenter', 'selftest', 'kostnad', 'selftest', 'risker', 'selftest', 'stoppvillkor', 'selftest',
                  'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'selftest', 'kalla', 'selftest',
                                                                      'url', 'https://example.com')));
begin
  -- 1. Spärrarna avvisar fortfarande radering utan zeus_ide_radera.
  msg := null;
  begin
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kalla, status, kort) values (v_ws, 'selftest-122', 'tobias', 'avslagen', kort)
      returning id into v_ide;
    perform set_config('zeus.ide_fn', '', true);
    begin
      delete from zeus_ideer where id = v_ide;
      msg := 'en idé kunde raderas utan zeus_ide_radera';
    exception when others then
      if sqlerrm not like '%tas aldrig bort%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'en idé raderas aldrig utanför zeus_ide_radera';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. zeus_ide_radera: bara avslagen, rådet behålls utan idé.
  msg := null;
  begin
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kalla, status, kort) values (v_ws, 'selftest-122', 'tobias', 'analys', kort)
      returning id into v_ide;
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('zeus.rad_fn', '1', true);
    insert into zeus_rad (workspace_id, fraga, skills, mapp, ide_id)
    values (v_ws, 'selftest 122 fråga', array['selftest'], 'docs/rad/2026-10-19-12212212', v_ide) returning id into v_rad;
    perform set_config('zeus.rad_fn', '', true);
    begin
      perform zeus_ide_radera(v_ide);
      msg := 'en idé som analyseras kunde raderas';
    exception when others then
      if sqlerrm not like '%bara en avslagen%' and sqlerrm not like '%bara ägaren%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if msg is null then
      perform set_config('zeus.ide_fn', '1', true);
      update zeus_ideer set status = 'avslagen' where id = v_ide;
      perform set_config('zeus.ide_fn', '', true);
      -- Ägarkontrollen prövas i appen; här körs kärnan som ägaren skulle.
      perform set_config('zeus.ide_radera', '1', true);
      delete from zeus_ide_bedomningar where ide_id = v_ide;
      update zeus_rad set ide_id = null where ide_id = v_ide;
      delete from zeus_ideer where id = v_ide;
      perform set_config('zeus.ide_radera', '', true);
      if exists (select 1 from zeus_ideer where id = v_ide) then
        msg := 'idén finns kvar';
      elsif not exists (select 1 from zeus_rad where id = v_rad and ide_id is null) then
        msg := 'rådet försvann eller är fortfarande kopplat';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'bara en avslagen idé raderas; rådet och dess kostnader behålls utan koppling';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Funktionerna finns, är stängda för anon och kräver ägaren.
  msg := null;
  if has_function_privilege('anon', 'zeus_ide_radera(uuid)'::regprocedure, 'execute')
     or has_function_privilege('anon', 'zeus_ide_board_overstyr(uuid, text)'::regprocedure, 'execute')
     or has_function_privilege('anon', 'zeus_ide_ateruppta(uuid)'::regprocedure, 'execute') then
    msg := 'en ägarfunktion är öppen för anon';
  elsif position('public.is_admin()' in pg_get_functiondef('zeus_ide_radera(uuid)'::regprocedure)) = 0
     or position('public.is_admin()' in pg_get_functiondef('zeus_ide_board_overstyr(uuid, text)'::regprocedure)) = 0
     or position('public.is_admin()' in pg_get_functiondef('zeus_ide_ateruppta(uuid)'::regprocedure)) = 0 then
    msg := 'en ägarfunktion prövar inte ägaren';
  elsif position('''failed'', ''cancelled'', ''aborted''' in pg_get_functiondef('zeus_ide_board_overstyr(uuid, text)'::regprocedure)) = 0 then
    msg := 'överstyrningen kräver inte att The board har misslyckats';
  elsif not exists (select 1 from information_schema.columns
                    where table_name = 'zeus_ide_status' and column_name = 'board_uppdrag_i_felko') then
    msg := 'vyn saknar The boards uppdrag';
  end if;
  test := 'ägarbesluten kräver ägaren, och överstyrning bara när The board har misslyckats';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_ide_agarbeslut() from public, anon, authenticated;
