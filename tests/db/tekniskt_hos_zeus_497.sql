-- 497 i X7:s driftlika bas, utanför självtestramen så att ordinarie routning (253, 404) gäller. Allt rullas tillbaka.
-- Fallen är de verkliga från 2026-12-22 (#1720): sex ärenden som låg fel, kortet för nästa steg i Kommunradar som inte
-- gick att verkställa fyra dagar i rad, och överlämningskortet utan innehåll.
begin;
do $$ begin
  if current_database() !~ '^zeus_selftest' then raise exception '497 kräver testdatabas'; end if;
  if (select count(*) from zeus_selftest_tekniskt_hos_zeus_497() where ok) <> 9 then raise exception '497 självtest'; end if;
end $$;
create temp table kallor497 as select fn, fore, efter from zeus_kalla_497;

-- 1. Installationen flyttar de sex ärendena, och bara dem.
\ir ../../supabase/rollback/497_tekniskt_hos_zeus.sql
do $$ begin
  if exists (select 1 from kallor497 k where pg_get_functiondef(('public.' || k.fn)::regprocedure) <> k.fore)
    then raise exception '497: återställningen gav inte tillbaka källorna'; end if;
  if exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_497$') then raise exception '497: rester'; end if;
end $$;
create temp table fall497(namn text primary key, id uuid, efter text);
do $$
declare r record; v uuid;
begin
  for r in select * from (values
    ('vatten_helhet',  'arbete',   'projektslut_verifiering', 'Ingen leveranskvittens på 48 timmar. Ägarbeslut behövs (475).', 'claude'),
    ('elpris_helhet',  'arbete',   'projektslut_verifiering', 'Ingen leveranskvittens på 48 timmar. Ägarbeslut behövs (475).', 'claude'),
    ('vatten_kvitto',  'arbete',   'projektslut_orderkvitto', 'Ingen leveranskvittens på 48 timmar. Ägarbeslut behövs (475).', 'claude'),
    ('kravprov',       'incident', 'stoppvakt',               'Behöver ägaren (261, riktning): avfärda och be Claude utreda', 'claude'),
    ('styrflagga',     'incident', 'styrflagga',              'Utred händelsen och välj nästa åtgärd inom mandatet.', 'claude'),
    ('molnkvitto',     'incident', 'moln_okvitterad',         'Kontrollera i GitHub Actions om körningen startade och vad den kostade.', 'claude'),
    ('nyckel',         'incident', 'stoppvakt',               'Behöver ägaren (261, nyckel): prov', 'agaren'),
    ('budget',         'incident', 'stoppvakt',               'Behöver ägaren (261, budget): prov', 'agaren'),
    ('konto',          'incident', 'stoppvakt',               'Behöver ägaren (335, konto): prov', 'agaren'),
    ('vantande_fraga', 'incident', 'stoppvakt',               'Behöver ägaren (261, riktning): prov', 'claude'),
    ('juridik',        'arbete',   'juridik',                 'Granska avtalet.', 'agaren')) t(namn, klass, kalla, nasta, efter)
  loop
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
      values (r.klass, r.kalla, 'fall497:' || r.namn, 'Fall ' || r.namn, 'prov', 'agaren', r.nasta) returning id into v;
    insert into fall497 values (r.namn, v, r.efter);
  end loop;
  insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt, rekommendation, risk, alternativ)
    select 'ovrigt', 'Prov ' || namn, 'Prov för 497.', 'Prov.', 'Prov.', 'zeus', 'riktning', 'utredning269:' || id, 'Prov.', 'Prov.', '["Ja","Nej"]'::jsonb
      from fall497 where namn in ('kravprov', 'vantande_fraga');
  update zeus_agarbeslut set status = 'ja' where bunt = 'utredning269:' || (select id from fall497 where namn = 'kravprov');
  -- Codex på #1723: gamla kort som väntar vid installationen (nyckel, tidsgräns och tre rundor).
  perform zeus_utredning_agarfraga_269((select id from fall497 where namn = 'nyckel'));
  v := zeus_overlamna_476('gammalt497', 'claude', 'Följ upp PR utan rörelse', now(), null, null, now() - interval '49 hours');
  insert into fall497 values ('gammal_overlamning', v, 'claude');
  v := zeus_overlamna_476('rundor497', 'claude', 'Beslut behövs efter tre granskningsrundor', now(), null, null, now(), 4);
  insert into fall497 values ('tre_rundor', v, 'agaren');
  -- Frågan om tre rundor på en ändring som sedan blev inlagd: ärendet är avslutat men kortet väntar kvar.
  v := zeus_overlamna_476('pr:990497', 'claude', 'Beslut behövs efter tre granskningsrundor', now(), 'claude/inlagd497', 990497, now(), 4);
  if not zeus_avsluta_476(v, 'pr:990497') or not exists (select 1 from zeus_agarbeslut where bunt = 'overlamning476:' || v and status = 'vantar')
    then raise exception '497 fixturen med en inlagd ändring'; end if;
  if (select count(*) from zeus_agarbeslut b join fall497 f on b.bunt in ('utredning269:' || f.id, 'overlamning476:' || f.id)
       where b.status = 'vantar') <> 4 then raise exception '497 fixturen med gamla kort'; end if;
end $$;
\ir ../../supabase/migrations/497_tekniskt_hos_zeus.sql
do $$
declare v text; n int;
begin
  select string_agg(f.namn || '=' || a.ansvarig, ', ') into v from fall497 f join zeus_arende a using (id)
   where a.ansvarig <> f.efter or a.status <> 'oppen';
  if v is not null then raise exception '497 flytt: %', v; end if;
  if (select count(*) from agent_events e join fall497 f on f.id::text = e.data ->> 'arende'
       where e.event_type = 'tekniskt_arende_497' and e.data ->> 'fran' = 'agaren') <> 8 then raise exception '497 flyttlogg'; end if;
  if not exists (select 1 from zeus_agarbeslut b join fall497 f on b.bunt = 'utredning269:' || f.id
                  where f.namn = 'kravprov' and b.status = 'verkstalld' and b.resultat like 'Ärendet flyttades till Claude%')
    then raise exception '497 det givna jaet fick inget resultat'; end if;
  if exists (select 1 from fall497 f join zeus_arende a using (id) where f.efter = 'claude' and (a.nasta_atgard ~ 'Ägarbeslut behövs|Behöver ägaren'))
    then raise exception '497 gammal text kvar'; end if;

  if exists (select 1 from zeus_agarbeslut where status = 'vantar' and (bunt like 'utredning269:%' or bunt like 'overlamning476:%')
              and vid_ja not like 'Zeus lägger %') then raise exception '497 ett gammalt kort väntar kvar'; end if;
  if (select count(*) from zeus_agarbeslut where bunt like 'fore497:%' and status = 'inaktuell') <> 4
    or not exists (select 1 from zeus_agarbeslut b join zeus_arende a on b.bunt = 'fore497:overlamning476:' || a.id where a.signatur = 'pr:990497')
    then raise exception '497 gamla kort'; end if;
  if not exists (select 1 from zeus_agarbeslut b join fall497 f on b.bunt = 'overlamning476:' || f.id where f.namn = 'tre_rundor'
                  and b.status = 'vantar' and b.rubrik like 'Tre granskningar%' and b.forklaring like 'Tre granskningsrundor har gått utan godkännande%')
    then raise exception '497 tre rundor vid installationen'; end if;

  -- En PR med ett gammalt tidskort får ändå frågan om tre rundor.
  update zeus_arende set senast_sedd_at = now() - interval '1 minute' where signatur = 'gammalt497';
  perform zeus_overlamna_476('gammalt497', 'claude', 'Beslut behövs efter tre granskningsrundor', now(), null, null, now(), 4);
  if (select count(*) from zeus_agarbeslut b join fall497 f on b.bunt = 'overlamning476:' || f.id where f.namn = 'gammal_overlamning'
       and b.status = 'vantar' and b.rubrik like 'Tre granskningar%') <> 1 then raise exception '497 rundor efter gammalt tidskort'; end if;

  -- 2. Ägarfrågesvepet går igenom allt utan fel, frågar om nyckel, budget och konto och inget annat, och flyttar inget
  --    ärende fram och tillbaka när det körs om.
  perform zeus_utredning_agarfraga_svep_269();
  perform zeus_utredning_agarfraga_svep_269();
  select string_agg(f.namn, ',' order by f.namn) into v from fall497 f
    where exists (select 1 from zeus_agarbeslut b where b.bunt = 'utredning269:' || f.id and b.status = 'vantar');
  if v is distinct from 'budget,konto,nyckel' then raise exception '497 frågor: %', v; end if;
  if (select ansvarig from zeus_arende a join fall497 f using (id) where f.namn = 'juridik') <> 'agaren'
    then raise exception '497 ett ärende från en okänd källa flyttades'; end if;
  if (select string_agg(ansvarig, ',') from zeus_arende a join fall497 f using (id) where f.namn = 'kravprov') <> 'claude'
    then raise exception '497 ärendet bollades'; end if;
  if exists (select 1 from zeus_agarbeslut b join fall497 f on b.bunt = 'utredning269:' || f.id
              where f.namn in ('budget', 'nyckel', 'konto') and (b.vid_ja not like 'Zeus lägger ärendet hos Claude%' or b.risk is null
                 or b.rekommendation is null or b.rubrik like 'Utredning behöver%' or b.forklaring ~ '[0-9a-f]{8}-[0-9a-f]{4}'))
    then raise exception '497 kortets text'; end if;
end $$;

-- 3. Kommunradar 18–21/12: ett projekt utan godkänt produktförslag. Ett ja kan inte verkställas, så ingen fråga.
do $$
declare p uuid; v uuid; w uuid;
begin
  select id into p from board_projects where id <> zeus_rokprov_projekt() order by created_at limit 1;
  if p is null then raise exception '497 inget projekt i basen'; end if;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';  -- ett säkert hinder i provet
  insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation)
    values ('ovrigt', 'Projektet har inget nästa steg: Prov', 'Rekommendation: Ja.', 'Zeus lägger ett planeringsuppdrag.', 'Inget görs nu.',
            'stoppvakt', p, 'Ja – låt Zeus föreslå nästa del') returning id into v;
  if not exists (select 1 from zeus_agarbeslut where id = v and status = 'omklassificerad' and omklassificerad_skal like '%nödstoppet%')
     or not exists (select 1 from zeus_arende where kalla = 'agarkort_ofullstandigt' and project_id = p and ansvarig = 'claude')
    then raise exception '497 nästa steg'; end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  -- 4. Ett ja som misslyckas blir ett tekniskt ärende, och samma fråga ställs inte igen förrän det är löst.
  insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, project_id, rekommendation, risk)
    values ('ovrigt', 'Prov 497 samma fråga', 'Något har hänt.', 'Zeus gör något.', 'Inget.', 'zeus', 'riktning', p, 'Ja – gör det.', 'Ingen') returning id into v;
  if (select status from zeus_agarbeslut where id = v) <> 'vantar' then raise exception '497 ett fullständigt kort stoppades'; end if;
  perform set_config('zeus.svar_backfill', '1', true);
  update zeus_agarbeslut set status = 'ja', svar = 'ja' where id = v;
  perform set_config('zeus.svar_backfill', '', true);
  update zeus_agarbeslut set status = 'misslyckad', resultat = 'Uppdraget lades inte.' where id = v;
  if not exists (select 1 from zeus_arende where kalla = 'svar_ej_verkstallt' and project_id = p and ansvarig = 'claude' and beskrivning like '%Uppdraget lades inte.%')
    then raise exception '497 misslyckat ja'; end if;
  insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, project_id, rekommendation, risk)
    values ('ovrigt', 'Prov 497 samma fråga', 'Något har hänt.', 'Zeus gör något.', 'Inget.', 'zeus', 'riktning', p, 'Ja – gör det.', 'Ingen') returning id into w;
  if (select status from zeus_agarbeslut where id = w) <> 'omklassificerad' then raise exception '497 samma fråga ställdes igen'; end if;
  -- Överlämningskortet 18/12: bara ett ärendenummer som förklaring.
  insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, rekommendation, risk)
    values ('ovrigt', 'Överlämning behöver ditt beslut', 'Ärende ' || p, 'Zeus gör något.', 'Inget.', 'zeus', 'riktning', 'Ja – gör det.', 'Ingen') returning id into w;
  if (select status from zeus_agarbeslut where id = w) <> 'omklassificerad' then raise exception '497 tomt kort'; end if;
  update zeus_arende set status = 'lost', stangd_at = now() where kalla = 'svar_ej_verkstallt' and project_id = p;
  insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, project_id, rekommendation, risk)
    values ('ovrigt', 'Prov 497 samma fråga', 'Något har hänt.', 'Zeus gör något.', 'Inget.', 'zeus', 'riktning', p, 'Ja – gör det.', 'Ingen') returning id into w;
  if (select status from zeus_agarbeslut where id = w) <> 'vantar' then raise exception '497 frågan kom inte tillbaka'; end if;
end $$;

-- 5. Skyddad merge, pengar och drift-ja passerar oförändrade.
do $$
declare r record; v uuid;
begin
  for r in select * from (values
    ('cockpit272:1:' || repeat('a', 40), 'mandat', 'Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.'),
    ('budget400', 'budget_over_mandat', 'Planen byggs inom den nya budgeten.'),
    ('support:prov497', 'juridik', 'Svaret skickas.')) t(bunt, kategori, vid_ja)
  loop
    insert into zeus_agarbeslut(typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt, rekommendation, risk)
      values ('ovrigt', 'Prov 497 ' || r.bunt, 'Något har hänt.', r.vid_ja, 'Inget.', 'zeus', r.kategori, r.bunt, 'Läs och avgör.', 'Ingen') returning id into v;
    if not exists (select 1 from zeus_agarbeslut where id = v and status = 'vantar' and vid_ja = r.vid_ja) then
      raise exception '497 stoppade %', r.bunt; end if;
  end loop;
end $$;

-- 5b. Granskningen av #1723: ägarens egen merge, tre rundor efter ett tidsbyte, budget på ett molnkvitto, en assistent
--     som lägger ett skäl på ägaren, och budgetkortets nej.
do $$
declare d uuid; v uuid; u uuid; x zeus_agarbeslut;
begin
  d := zeus_overlamna_476('pr:990001','claude','Invänta Tobias merge av DRIFT_JA',now()-interval '25 hours','claude/x497',990001,now()-interval '49 hours',1);
  select * into x from zeus_agarbeslut where bunt = 'overlamning476:merge:' || d;
  if x.status is distinct from 'vantar' or x.rubrik not like 'Lägg in en godkänd ändring%' or (select ansvarig from zeus_arende where id = d) <> 'agaren'
    then raise exception '497 ägarens merge'; end if;
  perform zeus_utredning_svep();
  if (select ansvarig from zeus_arende where id = d) <> 'agaren'
    or exists (select 1 from zeus_arende a join zeus_agarbeslut b on b.bunt = 'overlamning476:' || a.id and b.status = 'vantar' where a.ansvarig <> 'agaren')
    then raise exception '497 svepet tog en överlämning som väntar på ägaren'; end if;
  update zeus_agarbeslut set status = 'ja' where id = x.id;
  if not exists (select 1 from zeus_arende where id = d and ansvarig = 'claude' and nasta_atgard like '%kontrollera att den är inlagd%')
    then raise exception '497 svaret på ägarens merge'; end if;
  perform zeus_overlamna_476('pr:990001','claude','Invänta Tobias merge av DRIFT_JA',now(),'claude/x497',990001,now(),1);
  if (select ansvarig from zeus_arende where id = d) <> 'claude' then raise exception '497 besvarad merge gick tillbaka'; end if;

  d := zeus_overlamna_476('pr:990002','claude','Följ upp PR',now()-interval '25 hours','claude/y497',990002,now()-interval '49 hours',1);
  if exists (select 1 from zeus_agarbeslut where bunt = 'overlamning476:' || d) then raise exception '497 tid gav kort'; end if;
  perform zeus_overlamna_476('pr:990002','claude','Beslut behövs efter tre granskningsrundor',now(),'claude/y497',990002,now(),4);
  perform zeus_overlamna_476('pr:990002','claude','Beslut behövs efter tre granskningsrundor',now(),'claude/y497',990002,now(),4);
  if (select count(*) from zeus_agarbeslut where bunt = 'overlamning476:' || d and rubrik like 'Tre granskningar%' and status = 'vantar') <> 1
    or (select ansvarig from zeus_arende where id = d) <> 'agaren' then raise exception '497 tre rundor efter tidsbyte'; end if;

  -- Ändringen blir godkänd medan frågan om en sista runda väntar: den frågan stängs och en ny om merge ställs.
  update zeus_arende set senast_sedd_at = now() - interval '1 minute' where id = d;
  perform zeus_overlamna_476('pr:990002','claude','Invänta Tobias merge av DRIFT_JA',now(),'claude/y497',990002,now(),3);
  if (select status from zeus_agarbeslut where bunt = 'overlamning476:' || d) <> 'inaktuell'
    or (select status from zeus_agarbeslut where bunt = 'overlamning476:merge:' || d) is distinct from 'vantar'
    then raise exception '497 merge efter tre rundor'; end if;
  -- Ärendets rubrik byts medan mergefrågan väntar: svaret gör ändå det kortet sa.
  update zeus_arende set senast_sedd_at = now() - interval '1 minute' where id = d;
  perform zeus_overlamna_476('pr:990002','claude','Följ upp PR utan rörelse',now(),'claude/y497',990002,now(),3);
  update zeus_agarbeslut set status = 'ja' where bunt = 'overlamning476:merge:' || d;
  if (select nasta_atgard from zeus_arende where id = d) not like '%har lagt in ändringen%' then raise exception '497 fel tolkat svar'; end if;
  -- Omvänt: frågan om en sista runda besvaras som just den frågan, även när rubriken har bytts.
  d := zeus_overlamna_476('pr:990003','claude','Beslut behövs efter tre granskningsrundor',now(),'claude/z497',990003,now(),4);
  update zeus_arende set rubrik = 'Invänta Tobias merge av DRIFT_JA' where id = d;
  update zeus_agarbeslut set status = 'ja' where bunt = 'overlamning476:' || d;
  if (select nasta_atgard from zeus_arende where id = d) not like '%sista granskningsrunda%' then raise exception '497 fel tolkat svar 2'; end if;
  -- Rundan lyckas: ägaren får en egen fråga om merge.
  update zeus_arende set senast_sedd_at = now() - interval '1 minute' where id = d;
  perform zeus_overlamna_476('pr:990003','claude','Invänta Tobias merge av DRIFT_JA',now(),'claude/z497',990003,now(),3);
  if (select ansvarig from zeus_arende where id = d) <> 'agaren'
    or (select status from zeus_agarbeslut where bunt = 'overlamning476:merge:' || d) is distinct from 'vantar' then raise exception '497 merge efter sista rundan'; end if;
  -- Ett styrärende kan läggas på ägaren av en assistent, men aldrig utan uttryckligt skäl.
  insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
    values ('incident', 'styrflagga', 'styr497', 'Styrningsflagga', 'governance_escalation', 'agaren', 'Utred') returning id into v;
  if (select ansvarig from zeus_arende where id = v) <> 'claude' then raise exception '497 styrärende'; end if;
  perform zeus_arende_uppdatera(v, 'oppen', null, 'Behöver ägaren: utöka mandatet för tests/krav.', 'agaren');
  perform zeus_utredning_agarfraga_svep_269();
  if (select ansvarig from zeus_arende where id = v) <> 'agaren' or not exists (select 1 from zeus_agarbeslut
      where bunt = 'utredning269:' || v and status = 'vantar' and forklaring like '%utöka mandatet%') then raise exception '497 styrärende till ägaren'; end if;

  insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
    values ('incident', 'moln_okvitterad', 'budget497', 'Molnkörning', 'prov', 'zeus', 'Utred') returning id into v;
  insert into agent_tasks(goal, workspace_id) values ('Prov 497', (select id from zeus_workspaces where slug = 'zeus')) returning id into d;
  insert into zeus_utredning(arende_id, forsok, task_id, leverantor, modell, tak_sek) values (v, 1, d, 'anthropic', 'prov', 1) returning id into u;
  perform zeus_utredning_avsluta(u, 'klar', 'agaren', 'budget', 'Taket är nått.');
  select * into x from zeus_agarbeslut where bunt = 'utredning269:' || v;
  if x.status is distinct from 'vantar' or x.kategori <> 'budget_over_mandat' then raise exception '497 budget försvann'; end if;
  update zeus_agarbeslut set status = 'nej' where id = x.id;
  if not exists (select 1 from zeus_arende where id = v and ansvarig = 'claude' and nasta_atgard like '%Ägaren behåller taket%')
    then raise exception '497 budgetens nej'; end if;

  insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
    values ('incident', 'stoppvakt', 'avtal497', 'Avtal', 'prov', 'claude', 'Utred') returning id into v;
  perform zeus_arende_uppdatera(v, 'oppen', null, 'Behöver ägaren: godkänn avtalet med leverantören.', 'agaren');
  perform zeus_utredning_agarfraga_svep_269();
  if not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || v and status = 'vantar' and forklaring like '%godkänn avtalet%')
    or (select ansvarig from zeus_arende where id = v) <> 'agaren' then raise exception '497 assistentens ägarskäl'; end if;
end $$;

-- 5c. Slutgranskningen av #1723: assistentens fråga och granskarens stopp håller genom svep och pågående utredningar.
do $$
declare d uuid; v uuid; t uuid; u uuid; utfall text;
begin
  d := zeus_overlamna_476('pr:990102','claude','Följ upp PR',now(),'claude/h497',990102,now()-interval '47 hours',1);
  perform zeus_arende_uppdatera(d, 'oppen', null, 'Behöver ägaren: godkänn avtalet med leverantören.', 'agaren');
  perform zeus_vakt_476();
  update zeus_arende set senast_sedd_at = now() - interval '1 minute' where id = d;
  perform zeus_overlamna_476('pr:990102','claude','Följ upp PR igen',now(),'claude/h497',990102,now(),1);
  perform zeus_overlamning_tid_497(d);
  perform zeus_utredning_svep();
  perform zeus_vakt_476();
  perform zeus_leveranssvep_475();
  if not exists (select 1 from zeus_arende where id = d and ansvarig = 'agaren' and nasta_atgard like 'Behöver ägaren: godkänn%')
    or not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || d and status = 'vantar' and forklaring like '%godkänn avtalet%')
    then raise exception '497 överlämningens ägarfråga'; end if;

  -- Tre rundor observeras medan assistentens fråga ligger: båda korten väntar, och svaret på det ena drar inte bort det andra.
  d := zeus_overlamna_476('pr:990103','claude','Följ upp PR',now(),'claude/i497',990103,now()-interval '1 hour',1);
  perform zeus_arende_uppdatera(d, 'oppen', null, 'Behöver ägaren: godkänn avtalet med leverantören.', 'agaren');
  perform zeus_overlamna_476('pr:990103','claude','Beslut behövs efter tre granskningsrundor',now(),'claude/i497',990103,now(),4);
  if (select count(*) from zeus_agarbeslut where bunt in ('utredning269:' || d, 'overlamning476:' || d) and status = 'vantar') <> 2 then raise exception '497 två frågor'; end if;
  update zeus_agarbeslut set status = 'ja' where bunt = 'overlamning476:' || d;
  perform zeus_utredning_svep(); perform zeus_vakt_476(); perform zeus_leveranssvep_475();
  if (select ansvarig from zeus_arende where id = d) <> 'agaren'
    or (select status from zeus_agarbeslut where bunt = 'utredning269:' || d) <> 'vantar'
    or not exists (select 1 from zeus_arende where kalla = 'agarsvar' and ansvarig = 'claude' and pr_nummer = 990103 and nasta_atgard like '%sista granskningsrunda%')
    then raise exception '497 svaret drog bort den andra frågan'; end if;
  update zeus_agarbeslut set status = 'ja' where bunt = 'utredning269:' || d;
  if (select ansvarig from zeus_arende where id = d) <> 'claude' then raise exception '497 sista svaret'; end if;

  foreach utfall in array array['klar', 'misslyckad', 'styr'] loop
    insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, status)
      values ('incident', 'stoppvakt', 'pagar497' || utfall, 'Stopp ' || utfall, 'prov', 'zeus', 'Utreds', 'pagar') returning id into v;
    insert into agent_tasks(goal, workspace_id, error) values ('Prov 497 ' || utfall, (select id from zeus_workspaces where slug = 'zeus'),
      case when utfall = 'klar' then 'insufficient_balance' end) returning id into t;
    insert into zeus_utredning(arende_id, forsok, task_id, leverantor, modell, tak_sek) values (v, 1, t, 'anthropic', 'prov', 1) returning id into u;
    if utfall = 'styr' then
      update zeus_arende set underlag = underlag || '{"felklass":"styrflagga"}' where id = v;
      perform zeus_utredning_avsluta(u, 'klar', 'avfarda', 'teknisk', 'Avfärda.');
      if not exists (select 1 from zeus_arende where id = v and status = 'oppen' and ansvarig = 'claude') then raise exception '497 en modell avfärdade en styrflagga'; end if;
    else
      perform zeus_arende_uppdatera(v, 'pagar', null, 'Behöver ägaren: godkänn avtalet med leverantören.', 'agaren');
      perform zeus_utredning_avsluta(u, utfall, 'vanta', 'teknisk', 'Vänta.');
      if not exists (select 1 from zeus_arende where id = v and ansvarig = 'agaren')
        or not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || v and status = 'vantar' and forklaring like '%godkänn avtalet%')
        then raise exception '497 utredningen tog ägarens fråga (%)', utfall; end if;
    end if;
  end loop;

  -- Saldot slut (402): ärendet följer frågan till ägaren.
  insert into zeus_arende(klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
    values ('incident', 'stoppvakt', 'saldo497', 'Saldo', 'prov', 'zeus', 'Utreds') returning id into v;
  for i in 1..3 loop
    insert into agent_tasks(goal, workspace_id, error) values ('Prov 497 saldo ' || i, (select id from zeus_workspaces where slug = 'zeus'), 'insufficient_balance') returning id into t;
    insert into zeus_utredning(arende_id, forsok, task_id, leverantor, modell, tak_sek, status, avslutad_at) values (v, i, t, 'anthropic', 'prov', 1, 'misslyckad', now());
  end loop;
  perform zeus_utredning_agarfraga_269(v);
  if not exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || v and status = 'vantar' and rubrik like 'Saldot är slut%')
    or (select ansvarig from zeus_arende where id = v) <> 'agaren' then raise exception '497 saldo'; end if;
end $$;

-- 6. Mutationer: varje regel fälls av självtestet när den tas bort.
do $$
declare r record; src text;
begin
  for r in select * from (values
    ('zeus_teknisk_mottagare_497(uuid,text,text,text)', $a$then 'codex' else 'claude'$a$, $b$then 'claude' else 'claude'$b$, '1.%'),
    ('zeus_utredning_till_projektledare_426(uuid,text,text)', $a$(a.ansvarig = 'agaren' and zeus_agarens_skal_497(a))$a$, $b$a.ansvarig = 'agaren'$b$, '2.%'),
    ('zeus_agarkort_kontroll_497()', $a$new.kategori = 'nyckel'$a$, $b$new.kategori = 'annat'$b$, '3.%'),
    ('zeus_utredning_svar_497()', $a$v_till := zeus_teknisk_mottagare_497($a$, $b$v_till := 'claude'; perform concat($b$, '4.%'),
    ('zeus_agarkort_kontroll_497()', 'följ upp manuellt|', 'annat|', '5.%'),
    ('zeus_leveranssteg_475(zeus_arende)', 'and not zeus_styrarende_497(a)', '', '6.%'),
    ('zeus_overlamna_476(text,text,text,timestamptz,text,integer,timestamptz,integer)', 'zeus_overlamning_tid_497', 'zeus_beslut_476', '7.%')
  ) t(fn, fore, efter, namn) loop
    src := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if position(r.fore in src) = 0 then raise exception '497: mutationen träffar inte %', r.fn; end if;
    execute replace(src, r.fore, r.efter);
    if not exists (select 1 from zeus_selftest_tekniskt_hos_zeus_497() where test like r.namn and not ok) then
      raise exception '497: mutationen i % överlevde', r.fn; end if;
    execute src;
  end loop;
end $$;
rollback;
