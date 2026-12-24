-- 506: felutredningen (261) stannar inte på en enda rad, och nattens självtester prövar rätt sak igen.
-- Felet: sedan 2026-12-23 08:10 UTC föll varje svep (var tionde minut) med "Ogiltig överlämning". En utredning av en
-- överlämning (476) hade ett svar med tecknet @, som 476 nekar, och svepet saknade felisolering utom för nya
-- utredningar (340). Hela svepet rullades tillbaka och alla andra ärenden stod stilla. Samma fel gjorde sex nattprov röda.
--
-- 506 gör, med exakta textbyten och md5-kontroll före och efter:
-- 1. Avslutet av en utredning rensar texten och lämnar en överlämning öppen; bara 476:s kontrollerbara bevis stänger den.
-- 2. Svepet: varje steg, rad, ägarfråga (269), leveransärende (475) och dagens sammanfattning har ett eget försök. Felet loggas en gång per rad och dygn (zeus_utredning_fel_506).
-- 3. Planeringen (230): ett projekt som saknar ett godkänt förslag efter ägarens svar (466) spärrar inte längre yngre projekt. Ett anrop
--    lägger högst ett uppdrag, men kan ställa 466:s fråga för flera projekt i stället för ett per anrop.
-- 4. Kostnadsposterna får 488:s externa AI-anrop, som budgetens summa redan räknar.
-- 5. Läskvittot (383) godtar ett självtests eget projekt i samma transaktion, med 466:s undantag. Riktiga planer prövas
--    som förut, och 506:s självtest prövar att en plan utan läskvitto nekas.
-- 6. Fixturerna i 334, försäljning, Stripe och projektbygge får 466:s klass, mål och mätkontrakt; 261 stänger
--    överlämningar med bevis; 356 räknar bara provets egna ärenden. Inga kontroller tas bort.
-- 7. Källkontrollerna i 400, 409, 439 och 489 får planeringens nya summa, och 497:s godtar 506:s tre versioner.
-- Inga tabeller, triggrar, policyer eller cron-jobb, och inga rader ändras. Kräver 383, 466, 476, 488, 489 och 497.
-- Kör i en transaktion. Återställning: supabase/rollback/506_felutredning_och_nattprov.sql.
-- Prov: zeus_selftest_natt_506 (6 delar) och tests/db/natt_506.sql.

do $sparr506$
begin
  if to_regprocedure('public.zeus_fixtur_agd_466(uuid,text)') is null or to_regprocedure('public.zeus_register_476()') is null
     or to_regclass('public.zeus_extern_anrop_488') is null or to_regprocedure('public.zeus_teknisk_mottagare_497(uuid,text,text,text)') is null then
    raise exception '506 kräver 466, 476, 488 och 497';
  end if;
  if to_regprocedure('public.zeus_selftest_natt_506()') is not null then
    raise exception '506: redan installerad';
  end if;
  if md5(pg_get_viewdef('public.zeus_kostnadsposter'::regclass)) <> '42a450a110615a1fb87cb27c89d5d428' then
    raise exception '506: okänd källa för zeus_kostnadsposter';
  end if;
end $sparr506$;

create function public.zeus_utredning_fel_506(p_del text, p_rad uuid, p_felkod text, p_fel text)
returns void language sql security definer set search_path = public, pg_temp as $fel506$
  insert into agent_events (event_type, data)
  select 'utredning_261_fel', jsonb_build_object('del', p_del, 'rad', p_rad, 'felkod', p_felkod, 'fel', left(p_fel, 300))
   where not exists (select 1 from agent_events e
                      where e.event_type = 'utredning_261_fel' and e.created_at > now() - interval '24 hours'
                        and e.data ->> 'del' = p_del and e.data ->> 'rad' is not distinct from p_rad::text)
$fel506$;
revoke all on function public.zeus_utredning_fel_506(text, uuid, text, text) from public, anon, authenticated, service_role;

-- Självtesternas mandat med 466:s klass, mål och mätkontrakt. I drift sätter ägaren dem i sin egen session
-- (zeus_matmal_466), vilket nattpasset inte har. Samma rader som zeus_ide_godkann, bara för tre namngivna självtester.
create function public.zeus_prov_mandat_506(p_ide uuid, p_board_sha text, p_bygge numeric, p_verktyg numeric,
                                            p_annonser numeric, p_mandat text[], p_klass text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $mandat506$
declare
  v_kontext text;
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_projekt uuid;
begin
  get diagnostics v_kontext = pg_context;
  if v_kontext !~ 'zeus_selftest_(forsaljning|stripe_rattelser|projektbygge)\(\)' or not is_admin() then
    raise exception 'zeus_spärr: bara tre självtester skapar provmandat (506)';
  end if;
  select * into strict i from zeus_ideer where id = p_ide and status = 'vantar_godkannande' for update;
  select * into strict b from zeus_ide_bedomningar where ide_id = p_ide and sha = p_board_sha;
  insert into board_projects (name, thesis, status, projektklass)
  values (i.titel, left(coalesce(i.kort ->> 'problem', ''), 2000), 'aktiv', p_klass)
  returning id into v_projekt;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                  budget_annonser_sek, budget_utskick_sek, mandat, intakt_modell, primart_matt, mal, matkontrakt)
  values (v_projekt, p_ide, b.id, b.sha, p_bygge, p_verktyg, p_annonser, 0, p_mandat,
          case when p_klass = 'intakt' then 'transaktion' else 'prov_saljs_ej' end, 'prov', 'prov',
          jsonb_build_object('besok', 'prov', 'start', 'prov', 'anmalan', 'prov', 'konto', 'prov', 'aktiv', 'prov',
                             'utm', 'prov', 'kalla', 'prov'));
  update zeus_ideer set status = 'godkand', project_id = v_projekt where id = p_ide;
  perform set_config('zeus.ide_fn', '', true);
  return jsonb_build_object('ide_id', p_ide, 'project_id', v_projekt);
end $mandat506$;
revoke all on function public.zeus_prov_mandat_506(uuid, text, numeric, numeric, numeric, text[], text)
  from public, anon, authenticated, service_role;

-- 488:s anrop med känd kostnad, samma urval som zeus_extern_kostnad_488. Samma läsrätt som zeus_pilot_kostnader.
create function public.zeus_extern_kostnader_506()
returns table(post_id uuid, tid timestamptz, belopp_sek numeric, workspace_id uuid, project_id uuid)
language sql stable security definer set search_path = public, pg_temp as $extern506$
  select r.id, r.created_at, r.cost_sek, p.workspace_id, p.id
    from zeus_extern_anrop_488 r
    join zeus_extern_budget_488 g on g.id = r.grant_id
    join board_projects p on p.id = g.project_id
   where r.cost_sek is not null and (is_admin() or zeus_request_role() in ('service_role', ''))
$extern506$;
revoke all on function public.zeus_extern_kostnader_506() from public, anon;
grant execute on function public.zeus_extern_kostnader_506() to authenticated, service_role;

do $vy506$
begin
  execute 'create or replace view public.zeus_kostnadsposter with (security_invoker = true) as '
    || rtrim(pg_get_viewdef('public.zeus_kostnadsposter'::regclass), ';')
    || ' union all select ''ai''::text, x.post_id, x.tid, x.belopp_sek, x.workspace_id, x.project_id, true
           from public.zeus_extern_kostnader_506() x';
end $vy506$;

do $patch506$
declare
  r record;
  ny text;
  i int;
begin
  for r in select * from (values
      ('zeus_utredning_svep()', 'd7298efd14a28bcf05c920fc91d3e922', 'c6df7285d98129f9f6da011922b05cbd',
       array[1, 1, 1, 1, 1],
       array[$a506$  perform zeus_leveranssvep_475();
  perform zeus_utredning_agarfraga_svep_269();
$a506$,
        $a506$    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'verifierad: grön CI, ej C-listad, squash av samma sha (261, utan modellanrop)'
     where id = r.id;
    perform zeus_utredning_logga('utredning', null, 'stangd:' || r.id, 'oppen', 'stangd',
      'Mergeärendet stängdes utan modellanrop: GitHubs rapport visar grön CI, squash och ingen fil i C-listan (261).',
      jsonb_build_object('arende', r.id));
    v_stangda := v_stangda + 1;
$a506$,
        $a506$    if r.t_status = 'completed' then
      v := zeus_utredning_tolka(r.result);
      perform zeus_utredning_avsluta(r.id, 'klar', v ->> 'atgard', v ->> 'orsak', v ->> 'sammanfattning');
    elsif coalesce(r.error, '') ~* 'gemensamt månadstak' then
      -- Det gemensamma månadstaket stoppade utredningen: budget över taket är ägarens, direkt (inga fler försök).
      perform zeus_utredning_avsluta(r.id, 'klar', 'agaren', 'budget', 'Det gemensamma månadstaket stoppade utredningen: ' || r.error);
    else
      perform zeus_utredning_avsluta(r.id, 'misslyckad', null, null, coalesce(r.error, 'uppdraget ' || r.t_status));
    end if;
    v_avslutade := v_avslutade + 1;
$a506$,
        $a506$    if not coalesce((zeus_utredning_slapp(r.id, coalesce((select x.slapp_begard_hur from zeus_utredning_hall x where x.id = r.id), 'ärendet är löst'),
                       (select a.utfall from zeus_arende a join zeus_utredning_hall h on h.arende_id = a.id where h.id = r.id)) ->> 'kvar')::boolean, false) then
      v_slappta := v_slappta + 1;
    end if;
$a506$,
        $a506$  for r in select id from zeus_arende where kalla = 'arende_sammanfattning' and status in ('oppen', 'pagar')
                                         and signatur <> 'sammanfattning:' || v_dag loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(), utfall = 'Ersatt av en nyare dag (261).'
     where id = r.id;
  end loop;
  if not exists (select 1 from zeus_arende where kalla = 'arende_sammanfattning' and signatur = 'sammanfattning:' || v_dag) then
    select count(*), string_agg('- ' || left(a.rubrik, 120) || ' (' || a.klass || ', ' || a.kalla || ', ' || a.status
                                || case when a.ansvarig = 'agaren' then ', behöver ägaren' else '' end
                                || coalesce(': ' || left(a.utfall, 160), '') || ')', E'\n' order by a.skapad_at)
      into v_antal, v_text
      from zeus_arende a
     where a.status in ('oppen', 'pagar') and a.klass <> 'info' and a.skapad_at < now() - make_interval(hours => v_timmar);
    if v_antal > 0 then
      v_sammanf := zeus_arende_oppna(jsonb_build_object(
        'klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:' || v_dag, 'ansvarig', 'zeus',
        'rubrik', left('Ärenden som står öppna: ' || v_antal || ' (' || v_dag || ')', 200),
        'beskrivning', left('Sammanfattning (261) av öppna tekniska ärenden äldre än ' || v_timmar || ' timmar. Zeus utreder dem '
                            || 'själv; de som behöver ägaren är märkta. Ingen fråga per ärende.' || E'\n' || coalesce(v_text, ''), 4000),
        'nasta_atgard', 'Information till ägaren; inget att svara på.'));
    end if;
  end if;
$a506$],
       array[$b506$  -- 506: ett fel i ett steg eller för en rad rullar bara tillbaka det steget eller den raden, som 340 gjorde för nya
  -- utredningar. Felet loggas högst en gång per rad och dygn och prövas igen i nästa svep.
  begin
    perform zeus_leveranssvep_475();
  exception when others then
    v_felade := v_felade + 1;
    perform zeus_utredning_fel_506('svep_leverans', null, sqlstate, sqlerrm);
  end;
  begin
    perform zeus_utredning_agarfraga_svep_269();
  exception when others then
    v_felade := v_felade + 1;
    perform zeus_utredning_fel_506('svep_agarfraga', null, sqlstate, sqlerrm);
  end;
$b506$,
        $b506$    begin  -- 506
      update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
             utfall = 'verifierad: grön CI, ej C-listad, squash av samma sha (261, utan modellanrop)'
       where id = r.id;
      perform zeus_utredning_logga('utredning', null, 'stangd:' || r.id, 'oppen', 'stangd',
        'Mergeärendet stängdes utan modellanrop: GitHubs rapport visar grön CI, squash och ingen fil i C-listan (261).',
        jsonb_build_object('arende', r.id));
      v_stangda := v_stangda + 1;
    exception when others then
      v_felade := v_felade + 1;
      perform zeus_utredning_fel_506('svep_merge', r.id, sqlstate, sqlerrm);
    end;
$b506$,
        $b506$    begin  -- 506
      if r.t_status = 'completed' then
        v := zeus_utredning_tolka(r.result);
        perform zeus_utredning_avsluta(r.id, 'klar', v ->> 'atgard', v ->> 'orsak', v ->> 'sammanfattning');
      elsif coalesce(r.error, '') ~* 'gemensamt månadstak' then
        -- Det gemensamma månadstaket stoppade utredningen: budget över taket är ägarens, direkt (inga fler försök).
        perform zeus_utredning_avsluta(r.id, 'klar', 'agaren', 'budget', 'Det gemensamma månadstaket stoppade utredningen: ' || r.error);
      else
        perform zeus_utredning_avsluta(r.id, 'misslyckad', null, null, coalesce(r.error, 'uppdraget ' || r.t_status));
      end if;
      v_avslutade := v_avslutade + 1;
    exception when others then
      v_felade := v_felade + 1;
      perform zeus_utredning_fel_506('svep_avsluta', r.id, sqlstate, sqlerrm);
    end;
$b506$,
        $b506$    begin  -- 506
      if not coalesce((zeus_utredning_slapp(r.id, coalesce((select x.slapp_begard_hur from zeus_utredning_hall x where x.id = r.id), 'ärendet är löst'),
                         (select a.utfall from zeus_arende a join zeus_utredning_hall h on h.arende_id = a.id where h.id = r.id)) ->> 'kvar')::boolean, false) then
        v_slappta := v_slappta + 1;
      end if;
    exception when others then
      v_felade := v_felade + 1;
      perform zeus_utredning_fel_506('svep_slapp', r.id, sqlstate, sqlerrm);
    end;
$b506$,
        $b506$  begin  -- 506
    for r in select id from zeus_arende where kalla = 'arende_sammanfattning' and status in ('oppen', 'pagar')
                                           and signatur <> 'sammanfattning:' || v_dag loop
      update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(), utfall = 'Ersatt av en nyare dag (261).'
       where id = r.id;
    end loop;
    if not exists (select 1 from zeus_arende where kalla = 'arende_sammanfattning' and signatur = 'sammanfattning:' || v_dag) then
      select count(*), string_agg('- ' || left(a.rubrik, 120) || ' (' || a.klass || ', ' || a.kalla || ', ' || a.status
                                  || case when a.ansvarig = 'agaren' then ', behöver ägaren' else '' end
                                  || coalesce(': ' || left(a.utfall, 160), '') || ')', E'\n' order by a.skapad_at)
        into v_antal, v_text
        from zeus_arende a
       where a.status in ('oppen', 'pagar') and a.klass <> 'info' and a.skapad_at < now() - make_interval(hours => v_timmar);
      if v_antal > 0 then
        v_sammanf := zeus_arende_oppna(jsonb_build_object(
          'klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:' || v_dag, 'ansvarig', 'zeus',
          'rubrik', left('Ärenden som står öppna: ' || v_antal || ' (' || v_dag || ')', 200),
          'beskrivning', left('Sammanfattning (261) av öppna tekniska ärenden äldre än ' || v_timmar || ' timmar. Zeus utreder dem '
                              || 'själv; de som behöver ägaren är märkta. Ingen fråga per ärende.' || E'\n' || coalesce(v_text, ''), 4000),
          'nasta_atgard', 'Information till ägaren; inget att svara på.'));
      end if;
    end if;
  exception when others then
    v_felade := v_felade + 1;
    v_sammanf := null;
    perform zeus_utredning_fel_506('svep_sammanfattning', null, sqlstate, sqlerrm);
  end;
$b506$]),
      ('zeus_leveranssvep_475(uuid)', '847c52daaa11f4e5215a3b18f9df8829', '137fbb9ac6747f513aae89d8ba842831',
       array[1],
       array[$a506$    steg:=zeus_leveranssteg_475(a);
    if steg='stang' then
      perform zeus_arende_uppdatera(a.id,'stangd','Info avslutad efter sju dygn (475).');
    elsif steg='kort' then
      -- 343 dämpar sandlådans ägarfrågor. Behåll det öppna ärendet
      -- hos mottagaren utan att kvittera, flytta fristen eller räkna leverans.
      if a.project_id = public.zeus_rokprov_projekt() then
        continue;
      end if;
      -- 497: tid är aldrig en ägarfråga. Nästa mottagare får ärendet med en ny frist.
      perform zeus_teknisk_mottagare_497(a.id, 'ingen kvitterade på 48 timmar');
    end if;
    n:=n+1;
$a506$],
       array[$b506$    begin  -- 506: ett ärende som felar stoppar inte de andra
      steg:=zeus_leveranssteg_475(a);
      if steg='stang' then
        perform zeus_arende_uppdatera(a.id,'stangd','Info avslutad efter sju dygn (475).');
      elsif steg='kort' then
        -- 343 dämpar sandlådans ägarfrågor. Behåll det öppna ärendet
        -- hos mottagaren utan att kvittera, flytta fristen eller räkna leverans.
        if a.project_id = public.zeus_rokprov_projekt() then
          continue;
        end if;
        -- 497: tid är aldrig en ägarfråga. Nästa mottagare får ärendet med en ny frist.
        perform zeus_teknisk_mottagare_497(a.id, 'ingen kvitterade på 48 timmar');
      end if;
      n:=n+1;
    exception when others then
      if p_id is not null then raise; end if;
      perform zeus_utredning_fel_506('svep_leverans', a.id, sqlstate, sqlerrm);
    end;
$b506$]),
      ('zeus_utredning_agarfraga_svep_269()', '45ecd1b4c4ade248f83d5e953da84037', '8853121886584ff82707e0e25e8c2fa8',
       array[1],
       array[$a506$    v_id := zeus_utredning_agarfraga_269(r.id);
    if v_id is not null then n := n+1; end if;
$a506$],
       array[$b506$    begin  -- 506: en rad som inte går att fråga om stoppar inte de andra
      v_id := zeus_utredning_agarfraga_269(r.id);
      if v_id is not null then n := n+1; end if;
    exception when others then
      perform zeus_utredning_fel_506('svep_agarfraga', r.id, sqlstate, sqlerrm);
    end;
$b506$]),
      ('zeus_utredning_avsluta(uuid,text,text,text,text)', '48fb09f0fe66e542af12f586496951d1', '76d6034bc030b7ffb8d8430d6836312c',
       array[1],
       array[$a506$  select * into a from zeus_arende where id = u.arende_id for update;
$a506$],
       array[$b506$  select * into a from zeus_arende where id = u.arende_id for update;
  -- 506: 476 nekar en överlämning vars text har ett @ eller ordet gamble, och den stängs bara med kontrollerbart bevis.
  -- Modellens svar är inget sådant bevis: texten rensas och överlämningen står kvar öppen med utfallet.
  if a.kalla = 'overlamning' then
    v_utfall := left(regexp_replace(replace(v_utfall, '@', ' vid '), 'gamble', '[borttaget]', 'gi'), 1500);
    if v_atgard in ('kor_igen', 'avfarda', 'stang') then
      v_atgard := 'vanta';
    end if;
  end if;
$b506$]),
      ('zeus_byggplan_planera()', '53b6561d56b6155df1ec24c6b43f94dd', '186123cca75d2a95c613fed1d3398fe0',
       array[1, 1, 1],
       array[$a506$  v_projekt uuid;
$a506$,
        $a506$  select p.id into v_projekt
$a506$,
        $a506$   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
  v_id := zeus_nasta_plan_lagg(v_projekt, 'planera');
  return v_id;
$a506$],
       array[$b506$$b506$,
        $b506$  -- 506: ett projekt där inget uppdrag kan läggas (466: förslaget är inte godkänt) står inte i vägen för
  -- nästa projekt.
  for r in select p.id
$b506$,
        $b506$   order by p.created_at
  loop
    -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
    v_id := zeus_nasta_plan_lagg(r.id, 'planera');
    if v_id is not null then
      return v_id;
    end if;
  end loop;
  return null;
$b506$]),
      ('zeus_byggplan_repokvitto_383()', '9f471e39a427202767f14b70cbaa1512', '0838dc84da7edfe5ed65533c704fccc9',
       array[1, 1],
       array[$a506$AS $function$
begin
$a506$,
        $a506$    if not found then
      raise exception 'zeus_spärr: byggplanen saknar$a506$],
       array[$b506$AS $function$
declare
  v_kontext text;
begin
$b506$,
        $b506$    if not found then
      -- 506: samma undantag som 466: bara ett självtests eget projekt, skapat i samma transaktion som rullas tillbaka.
      get diagnostics v_kontext = pg_context;
      if zeus_fixtur_agd_466(new.project_id, v_kontext) and v_kontext not like '%zeus_selftest_natt_506(%' then
        return new;
      end if;
      raise exception 'zeus_spärr: byggplanen saknar$b506$]),
      ('zeus_selftest_mandat_tillagg_334()', '2c5438d28c80df3a2bc2262e8a5ed066', '46be9b22e4ddcff0721bd969d96e0b90',
       array[7, 7, 7],
       array[$a506$mandat, kommentar, kalla)
$a506$,
        $a506$'Prov för 334.', 'import');$a506$,
        $a506$    insert into zeus_projektmandat (project_id$a506$],
       array[$b506$mandat, kommentar, kalla,
                                    intakt_modell, primart_matt, mal, matkontrakt)  -- 506: 466:s krav
$b506$,
        $b506$'Prov för 334.', 'import',
            'abonnemang', 'prov', 'prov', jsonb_build_object('besok','prov','start','prov','anmalan','prov','konto','prov','aktiv','prov','utm','prov','kalla','prov'));$b506$,
        $b506$    update board_projects set projektklass = 'intakt' where id = pid;  -- 506
    insert into zeus_projektmandat (project_id$b506$]),
      ('zeus_selftest_forsaljning()', '1791cf35cfecedc44b2c7502fa016682', 'a105033f1f180e94e159abaad92c6d4f',
       array[1],
       array[$a506$zeus_ide_godkann(ide, v_sha, 50, 0, 100, array['publicera', 'salja', 'annonser'], null, 0)$a506$],
       array[$b506$zeus_prov_mandat_506(ide, v_sha, 50, 0, 100, array['publicera', 'salja', 'annonser'], 'intakt')$b506$]),
      ('zeus_selftest_stripe_rattelser()', 'b5430a3aca5c96ce51d4913ece836a3e', 'f7c63e6ec74097f246292341087dc619',
       array[1],
       array[$a506$zeus_ide_godkann(ide, v_sha, 50, 0, 100, array['publicera', 'salja'], null, 0)$a506$],
       array[$b506$zeus_prov_mandat_506(ide, v_sha, 50, 0, 100, array['publicera', 'salja'], 'intakt')$b506$]),
      ('zeus_selftest_projektbygge()', '11f99eec8718288f4a1fac2475826d8d', '0b82a46081f82b6f20485cd96b199317',
       array[1],
       array[$a506$zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0)$a506$],
       array[$b506$zeus_prov_mandat_506(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], 'prov')$b506$]),
      ('zeus_selftest_incidenter_261()', '5012f9b18f189d5f5232cb76feb36a45', '95b21cfe5dfc4dd69a6dee7223b0f047',
       array[1],
       array[$a506$    update zeus_arende set status = 'stangd', stangd_at = now() where status in ('oppen', 'pagar');
$a506$],
       array[$b506$    -- 506: en överlämning (476) stängs bara med ett bevis; provet anger raden själv.
    update zeus_arende set status = 'stangd', stangd_at = now(),
           bevis_476 = case when kalla = 'overlamning' then 'rad:zeus_arende:' || id else bevis_476 end
     where status in ('oppen', 'pagar');
$b506$]),
      ('zeus_selftest_plan_omforsok_356()', 'f2c5abd5a0c3d29116ab03f15a638c99', '0bd79576dd4c88e8551065f60e48964e',
       array[1],
       array[$a506$                                  where x.kalla = 'byggplan_omforsok') > 0 then$a506$],
       array[$b506$                                  where x.kalla = 'byggplan_omforsok' and x.skapad_at >= now()) > 0 then  -- 506: bara provets egna$b506$]),
      ('zeus_selftest_g0_kedja_400()', 'ea62282d9570761fae318ef3415c74eb', '9f789153f8951fa4f328f488fb8a37b5',
       array[2],
       array[$a506$53b6561d56b6155df1ec24c6b43f94dd$a506$],
       array[$b506$186123cca75d2a95c613fed1d3398fe0$b506$]),
      ('zeus_selftest_planstopp_409()', '03ff9b66d515262d5d9539ea94ec61ad', 'bd384ffead8aa6ccfbe0874ef7c2e010',
       array[1, 1],
       array[$a506$53b6561d56b6155df1ec24c6b43f94dd$a506$,
        $a506$ea62282d9570761fae318ef3415c74eb$a506$],
       array[$b506$186123cca75d2a95c613fed1d3398fe0$b506$,
        $b506$9f789153f8951fa4f328f488fb8a37b5$b506$]),
      ('zeus_selftest_kritisk_omforsok_439()', '49a28882b926f8387cc39383b680be3a', '40859f289a2bca873f8a984aa505169a',
       array[1, 1],
       array[$a506$ea62282d9570761fae318ef3415c74eb$a506$,
        $a506$03ff9b66d515262d5d9539ea94ec61ad$a506$],
       array[$b506$9f789153f8951fa4f328f488fb8a37b5$b506$,
        $b506$bd384ffead8aa6ccfbe0874ef7c2e010$b506$]),
      ('zeus_selftest_flodesprov_planerare_489()', '84de2276a1045be8c8ac86f7cf4a71db', 'd2a7d15935eeb50076c8998a3d5aa26c',
       array[1, 1],
       array[$a506$03ff9b66d515262d5d9539ea94ec61ad$a506$,
        $a506$49a28882b926f8387cc39383b680be3a$a506$],
       array[$b506$bd384ffead8aa6ccfbe0874ef7c2e010$b506$,
        $b506$40859f289a2bca873f8a984aa505169a$b506$]),
      ('zeus_selftest_tekniskt_hos_zeus_497()', '2e4b551cac94340ee8782ec80e7a1827', '872a6b912271cd742d2e4a47274efbec',
       array[1],
       array[$a506$md5(pg_get_functiondef(('public.' || q.fn)::regprocedure)) <> q.efter);$a506$],
       array[$b506$md5(pg_get_functiondef(('public.' || q.fn)::regprocedure)) not in (q.efter,
                               '76d6034bc030b7ffb8d8430d6836312c', '137fbb9ac6747f513aae89d8ba842831', '95b21cfe5dfc4dd69a6dee7223b0f047'));  -- 506: avslutet, 475 och 261$b506$])
  ) v(fn, fore, efter, antal, a, b) loop
    ny := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(ny) <> r.fore then
      raise exception '506: okänd källa för % (%)', r.fn, md5(ny);
    end if;
    for i in 1 .. cardinality(r.a) loop
      if cardinality(string_to_array(ny, r.a[i])) <> r.antal[i] + 1 then
        raise exception '506: fel träffantal i % (byte %)', r.fn, i;
      end if;
      ny := replace(ny, r.a[i], r.b[i]);
    end loop;
    execute ny;
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '506: fick inte den förväntade versionen av %', r.fn;
    end if;
  end loop;
end $patch506$;

create function public.zeus_selftest_natt_506()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov506$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  v_claims constant text := coalesce(current_setting('request.jwt.claims', true), '');
  v_test text[] := array[
    '1. svaret på en utredd överlämning med @ och KÖR_IGEN sparas: texten rensas och överlämningen står öppen',
    '2. en vanlig utredning i samma svep avslutas som förut',
    '3. svepet har ett eget försök per steg och rad, och ett fel loggas en gång per dygn',
    '4. en plan utan läskvitto nekas fortfarande (383)',
    '5. ett projekt där inget uppdrag kan läggas spärrar inte planeringen av nästa projekt',
    '6. 488:s anrop finns bland kostnadsposterna och ingen API-roll kör 506:s interna funktioner'];
  fel text[] := array[null, null, null, null, null, null]::text[];
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  a uuid; a2 uuid; t uuid; t2 uuid; p uuid; p2 uuid; ide uuid; pl uuid; f uuid;
  p5 uuid[]; x zeus_arende; n int; s text; j int;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'produktforslag.aktiv');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');

    -- 1 och 2: en överlämning och ett vanligt ärende, båda med en färdig utredning.
    begin
      insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, skrivare_476, status)
      values ('arbete', 'overlamning', 'selftest:506:o', 'Självtest 506', 'Överlämning i självtest 506.', 'Utred.', 'claude', 'codex', 'pagar')
      returning id into a;
      insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, status)
      values ('arbete', 'selftest', 'selftest:506:v', 'Självtest 506', 'Vanligt ärende i självtest 506.', 'Utred.', 'pagar')
      returning id into a2;
      insert into agent_tasks (goal, workspace_id, status, result)
      values ('Självtest 506: utredning', ws, 'completed', 'Rätta main @ 0123abc. ÅTGÄRD: KÖR_IGEN ORSAK: TEKNISK') returning id into t;
      insert into agent_tasks (goal, workspace_id, status, result)
      values ('Självtest 506: utredning', ws, 'completed', 'Klart @ 0123abc. ÅTGÄRD: STÄNG ORSAK: TEKNISK') returning id into t2;
      insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
      values (a, 1, t, 'openai', 'prov-506', 1), (a2, 1, t2, 'openai', 'prov-506', 1);
      perform zeus_utredning_svep();
      select * into x from zeus_arende where id = a;
      select u.status || '/' || u.atgard into s from zeus_utredning u where u.arende_id = a;
      if s is distinct from 'klar/vanta' or x.status <> 'oppen' or x.utfall not like '%Rätta main  vid  0123abc.%' then
        fel[1] := coalesce(s, 'ingen') || ', ' || x.status || ', ' || coalesce(x.utfall, 'inget utfall');
      end if;
      select z.status || ': ' || coalesce(z.utfall, '') into s from zeus_arende z where z.id = a2;
      if s not like 'stangd: %Klart @ 0123abc.%' then
        fel[2] := s;
      end if;
    exception when others then
      fel[1] := coalesce(fel[1], sqlerrm);
      fel[2] := coalesce(fel[2], sqlerrm);
    end;

    -- 3: sex egna försök i svepet utöver 340:s och ett per ägarfråga och leveransärende, och loggen är dygnsbegränsad. Beteendet vid fel provas i tests/db/natt_506.sql.
    s := pg_get_functiondef('public.zeus_utredning_svep()'::regprocedure);
    f := gen_random_uuid();
    perform zeus_utredning_fel_506('prov_506', f, 'XX000', 'prov');
    perform zeus_utredning_fel_506('prov_506', f, 'XX000', 'prov');
    perform zeus_utredning_fel_506('prov_506', null, 'XX000', 'prov');
    perform zeus_utredning_fel_506('prov_506', null, 'XX000', 'prov');
    select count(*) into n from agent_events e where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'prov_506';
    if n <> 2 or cardinality(string_to_array(s, 'perform zeus_utredning_fel_506(')) <> 7
       or pg_get_functiondef('public.zeus_utredning_agarfraga_svep_269()'::regprocedure) not like '%zeus_utredning_fel_506(''svep_agarfraga'', r.id,%'
       or pg_get_functiondef('public.zeus_leveranssvep_475(uuid)'::regprocedure) not like '%zeus_utredning_fel_506(''svep_leverans'', a.id,%' then
      fel[3] := n || ' loggrader';
    end if;

    -- 4 och 5: tre projekt. I del 5 är det första först i kön, men 466 väntar på ett godkänt förslag för det.
    begin
      perform set_config('request.jwt.claims', agare, true);
      for j in 1 .. 3 loop
        insert into board_projects (name, thesis, status) values ('Självtest 506 ' || j, 'Fixtur 506. Rullas tillbaka.', 'aktiv') returning id into p2;
        perform set_config('zeus.ide_fn', '1', true);
        insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
        values (ws, 'Självtest 506 ' || j, '{"problem": "Prov 506."}', 'import', 'godkand', p2) returning id into ide;
        insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
        values (p2, ide, 100, 0, 0, '{}', 'Prov 506.', 'import');
        perform set_config('zeus.ide_fn', '', true);
        p5[j - 1] := p2;  -- 0 för del 4, 1 och 2 för del 5
      end loop;
      perform set_config('request.jwt.claims', '', true);
      p := p5[0];
      insert into agent_tasks (goal, workspace_id, status) values ('Självtest 506: planering', ws, 'completed') returning id into t;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering, foreslagen_av_task)
      values (p, 1, '[{"nr":1,"titel":"Del","mal":"Prov 506.","klart_nar":["x"],"sokvagar":["a.js"],"uppskattad_sek":5}]', 5,
              repeat('a', 64), 'Självtest 506: en del.', t) returning id into pl;
      begin
        update zeus_byggplaner set status = 'godkand' where id = pl;
        fel[4] := 'planen godkändes utan läskvitto';
      exception when others then
        if sqlerrm not like 'zeus_spärr: byggplanen saknar ett giltigt läskvitto%' then
          fel[4] := sqlerrm;
        end if;
      end;
      update zeus_byggplaner set status = 'avslagen' where id = pl;
      perform set_config('zeus.byggorder_fn', '', true);
    exception when others then
      fel[4] := coalesce(fel[4], sqlerrm);
      fel[5] := sqlerrm;
    end;
    begin
      if fel[5] is null then
        update board_projects set created_at = '1990-01-01' where id = p5[1];
        update board_projects set created_at = '1990-01-02' where id = p5[2];
        perform set_config('zeus.produktforslag_fn', '1', true);
        insert into zeus_produktforslag_fraga (project_id, amne, fraga, svar, svarad_at)
        values (p5[1], 'plan466_1', 'Självtest 506: ett svar finns men inget godkänt förslag.', 'Prov.', now());
        perform set_config('zeus.produktforslag_fn', '', true);
        if zeus_nasta_plan_hinder(p5[1]) is not null or zeus_nasta_plan_hinder(p5[2]) is not null then
          fel[5] := 'fixturen: ' || coalesce(zeus_nasta_plan_hinder(p5[1]), zeus_nasta_plan_hinder(p5[2]));
        else
          t := zeus_byggplan_planera();
          select x5.goal into s from agent_tasks x5 where x5.id = t;
          if s is null or s not like '[TEXTLÄGE] [BYGGPLAN ' || p5[2] || ']%' then
            fel[5] := 'planeringen gav ' || coalesce(left(s, 80), 'inget uppdrag');
          end if;
        end if;
      end if;
    exception when others then
      fel[5] := sqlerrm;
    end;

    -- 6
    if (select coalesce(sum(k.belopp_sek), 0) from zeus_kostnadsposter k join zeus_extern_anrop_488 r on r.id = k.post_id)
         <> (select coalesce(sum(r.cost_sek), 0) from zeus_extern_anrop_488 r) then
      fel[6] := '488:s kostnad saknas bland posterna';
    end if;
    foreach s in array array['anon', 'authenticated', 'service_role'] loop
      if has_function_privilege(s, 'public.zeus_utredning_fel_506(text,uuid,text,text)', 'execute')
         or has_function_privilege(s, 'public.zeus_prov_mandat_506(uuid,text,numeric,numeric,numeric,text[],text)', 'execute')
         or has_function_privilege(s, 'public.zeus_selftest_natt_506()', 'execute')
         or has_function_privilege('anon', 'public.zeus_extern_kostnader_506()', 'execute') then
        fel[6] := s || ' kan köra en intern funktion';
      end if;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for j in 1 .. 6 loop fel[j] := coalesce(fel[j], sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', v_claims, true);
  for j in 1 .. 6 loop
    test := v_test[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $prov506$;
revoke all on function public.zeus_selftest_natt_506() from public, anon, authenticated, service_role;
