-- 341: hälsa utan modell. En deterministisk vakt (zeus_halsa), ett svep varje timme som gör varje rött fynd till ett
-- ärende hos Claude, och en allmän städning av väntande ägarfrågor vars orsak är borta. Inga modellanrop.
--
-- Underlag: mätningen i drift 2026-11-20 (bara SELECT, 30 dygn) och planens steg 1 ("Utredning 20 november"):
--   - låsningen moln_begaran_fel i zeus_moln_svep: 152 gånger (114 på sex timmar 16/11), inget ärende;
--   - utredning_261_fel (RÅD-spärren): 139 gånger, inget ärende; task_to_felko: 203, ett ärende;
--   - inget märker när ett schemalagt jobb slutar gå (zeus-sjalvtester har inte lyckats sedan 18/11);
--   - 62 öppna ärenden hos claude utan läsare; 17 ja i beslutskön utan verkställd effekt;
--   - väntande ägarfrågor står kvar fast orsaken är borta (cockpit272 för #888, #889 och #901, som är mergade).
--
-- 1. zeus_halsa_fynd(p_nu): ett rött fynd per regel och signatur (regel, signatur, läge, antal, sedan, detalj,
--    förslag, bevis), och en grön rad för en regel utan fynd. Vyn zeus_halsa ger en rad per regel (läge ok eller
--    rott). Reglerna (gränserna är inställningar i zeus_installningar):
--      natt    det senaste nattpasset (zeus_natt.pass) är rött, kör efter sin deadline, eller inget pass på
--              halsa.natt_timmar (48);
--      fel     en felhändelse i agent_events (event_type med fel, _fel, error, failed, failure, misslyck, deadlock,
--              eller task_to_felko) fler än halsa.fel_antal (10) gånger på halsa.fel_timmar (6), per event_type;
--      hjarta  ett aktivt jobb i cron.job vars senaste lyckade körning (cron.job_run_details) är äldre än två
--              schemaintervall (minst fem minuter, så att ett minutjobb som hoppar över en minut inte larmar), eller som aldrig har lyckats. Scheman tolkas av zeus_halsa_cron_minuter; ett schema
--              som inte kan tolkas är rött (aldrig falskt grönt), liksom ett cron som inte går att läsa;
--      bygg    en godkänd plan i ett aktivt projekt där en del inte är godkänd och inget har hänt på
--              halsa.bygg_timmar (24): ingen order lagd eller ändrad, inget uppdrag eller molnkörning;
--      familj  färre än halsa.familj_min (2) leverantörsfamiljer med färskt kvitto (zeus_modell_ranking, 279:
--              eligible, kvittot högst 24 timmar) för en klass som har använts de senaste 7 dygnen, i arbetsytorna
--              projekt och zeus;
--      ja      ett ja i zeus_agarbeslut (status ja) som inte är verkställt efter halsa.ja_timmar (24), per producent;
--      arende  ett öppet ärende hos claude, codex eller cursor äldre än halsa.arende_timmar (12), per ansvarig.
--    En regel som inte går att köra blir ett rött fynd med signaturen halsa:<regel>:kunde_inte_koras.
-- 2. zeus_halsa_kor(p_nu), pg_cron zeus-halsa-svep (minut 53 varje timme). Mönstret från beteendevakten (262/309):
--    ett ärende per regel och signatur (kalla halsa, klass arbete, ansvarig claude, signaturen
--    halsa:<regel>:<nyckel>), med vad, sedan när och förslaget. Klass arbete hos claude med flit: 261:s
--    utredningssvep tar bara incidenter och arbete hos zeus, och zeus_utredning_starta avböjer arbete som inte ligger
--    hos zeus, så hälsan startar aldrig en betald modellutredning (granskningen B2 på ee63d9d8). Claude läser dem
--    (planens steg 2). Ett öppet ärende uppdateras (antal + 1). Ett öppet
--    ärende vars signatur inte längre är röd stängs (lost) när regeln kunde köras. Högst halsa.max_nya_per_svep (10)
--    nya ärenden per svep; resten tas nästa svep. Inga ägarfrågor: det som kräver Tobias står som förslag i
--    ärendet. Nödstoppet stoppar svepet. Varje svep loggas i zeus_halsa_logg.
-- 3. Städningen: zeus_fraga_stada prövar varje väntande ägarfråga (status vantar, utan svar) mot producenternas
--    "giltig så länge"-villkor i zeus_fraga_giltighet (en funktion (uuid) -> text per producent; null betyder att
--    frågan gäller). Den första som ger en orsak gör frågan inaktuell med resultatet "Inaktuell (341, producent):
--    orsak". En ny producent läggs till med en rad och en funktion. Från början:
--      cockpit272    Cockpits fråga om skyddad merge, när Cockpits senaste verifierade läsning (zeus_arende
--                    cockpit_arbetslage pr:<nr>, kallor_ok) visar att PR:en är mergad, eller stängd utan merge.
--                    Missen i #888, #889 och #901: frågan binder den head som var aktuell när den ställdes. PR:en
--                    fick sedan nya heads, och 272/316/320 gör en äldre heads fråga inaktuell bara på vägen där en ny
--                    fråga ställs (öppen PR, grön CI, giltig granskning). Vid merge avslutas bara frågan för den
--                    mergade headen (q.bunt = v_bunt), och för #901 inte alls, eftersom CI på merge-commiten är röd.
--                    341 läser bara det som scripts/cockpit_atgarder.py redan har verifierat och lagt i databasen;
--                    inget nytt anrop till GitHub.
--      stoppvakt     "Projektet har inget nästa steg" när projektet rör sig (ett uppdrag väntar eller körs, en del
--                    byggs, en order eller plan har lagts efter frågan, en molnkörning är begärd), eller inte längre
--                    är aktivt. 339:s zeus_stopp_nasta_steg_inaktuell_339 gör samma fråga inaktuell när 339 tar ett
--                    stopp; 341 rör inte 339 och den som kommer först avslutar frågan.
--      nyckel_utredning  261/269:s nyckelfråga (kategori nyckel) när utredningens modellval (279) har minst en
--                    kandidat i arbetsytan zeus (samma urval, läst utan sidoeffekter: eligible, anropbar, färskt
--                    skriva-kvitto). Ärendet bakom frågan går då tillbaka till zeus med en loggrad (efter-funktionen).
--      utredning269  en utredningsfråga (bunt utredning269:<ärende>) när ärendet är avslutat eller borta, eller
--                    när varken 269:s fall (a) (ärendet hos ägaren) eller fall (b) (minst utredning.max_forsok
--                    misslyckade utredningar) gäller längre. 309 gör samma sak för beteendevaktens ärenden.
--
-- Rör inga befintliga funktioner: inte zeus_beteendevakt_kor (262/309), zeus_utredning_starta, zeus_stoppvakt,
-- zeus_byggorder_nasta, zeus_moln_nasta_bygge, zeus_projektens_lage, zeus_utredning_mal, zeus_utredning_svep eller
-- 339:s zeus_stopp_*. Allt är nya namn. Migrationen ändrar inga rader utom de nya inställningarna och registret.
-- Rättigheter: ingen API-roll kan köra något utom zeus_halsa_kor och zeus_fraga_stada (service_role) och läsa vyn
-- zeus_halsa (service_role). Självtest zeus_selftest_halsa_341, rullas tillbaka. Prov tests/db/halsa_341.sh.
-- Kräver 253, 262, 272, 279 och 322. Återställning: supabase/rollback/341_halsa_utan_modell.sql.

-- ================================================================ kontroll överst, innan något skapas
do $ordning341$
begin
  if to_regprocedure('zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('zeus_arende_uppdatera(uuid,text,text,text,text)') is null then
    raise exception '341 kräver 253 (zeus_arende_oppna och zeus_arende_uppdatera). Ingenting ändrat.';
  end if;
  if to_regprocedure('zeus_beteende_tal(text,integer)') is null then
    raise exception '341 kräver 262 (zeus_beteende_tal). Ingenting ändrat.';
  end if;
  if to_regprocedure('zeus_modell_ranking(text,text,boolean)') is null then
    raise exception '341 kräver 279 (zeus_modell_ranking). Ingenting ändrat.';
  end if;
  if to_regclass('zeus_natt.pass') is null or to_regclass('zeus_natt.result') is null then
    raise exception '341 kräver 322 (zeus_natt.pass och zeus_natt.result). Ingenting ändrat.';
  end if;
  if to_regclass('zeus_agarbeslut') is null or to_regclass('zeus_byggorder') is null
     or to_regclass('zeus_moln_korningar') is null or to_regprocedure('zeus_projekt_pausar(uuid)') is null then
    raise exception '341 kräver beslutskön, byggordrarna, molnkörningarna och zeus_projekt_pausar. Ingenting ändrat.';
  end if;
end $ordning341$;

-- ================================================================ inställningarna
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('halsa.fel_antal', '10', '10', 'heltal', 1, 10000, null, 'händelser',
   'Hälsan (341): en felhändelse i agent_events fler än så här många gånger på halsa.fel_timmar är rött.'),
  ('halsa.fel_timmar', '6', '6', 'heltal', 1, 72, null, 'timmar',
   'Hälsan (341): fönstret för upprepade felhändelser.'),
  ('halsa.bygg_timmar', '24', '24', 'heltal', 1, 336, null, 'timmar',
   'Hälsan (341): en godkänd plan där en del inte rört sig på så här många timmar är rött.'),
  ('halsa.familj_min', '2', '2', 'heltal', 1, 6, null, 'familjer',
   'Hälsan (341): så här många leverantörsfamiljer med färskt kvitto krävs per klass som används.'),
  ('halsa.ja_timmar', '24', '24', 'heltal', 1, 336, null, 'timmar',
   'Hälsan (341): ett ja i beslutskön som inte är verkställt efter så här många timmar är rött.'),
  ('halsa.arende_timmar', '12', '12', 'heltal', 1, 336, null, 'timmar',
   'Hälsan (341): ett öppet ärende hos claude, codex eller cursor äldre än så här är rött.'),
  ('halsa.natt_timmar', '48', '48', 'heltal', 24, 336, null, 'timmar',
   'Hälsan (341): inget nattpass på så här många timmar är rött.'),
  ('halsa.max_nya_per_svep', '10', '10', 'heltal', 0, 50, null, 'ärenden',
   'Hälsan (341): högst så här många nya ärenden per svep (0 stänger av nya ärenden; befintliga uppdateras och stängs).'),
  ('halsa.max_stadade_per_svep', '50', '50', 'heltal', 0, 500, null, 'frågor',
   'Hälsan (341): högst så här många väntande ägarfrågor görs inaktuella per svep.')
on conflict (nyckel) do nothing;

-- ================================================================ tabellerna
create table if not exists zeus_halsa_logg (
  id bigint generated always as identity primary key,
  kord_at timestamptz not null default now(),
  resultat jsonb not null
);
alter table zeus_halsa_logg enable row level security;
revoke all on zeus_halsa_logg from public, anon, authenticated, service_role;

-- Registret för "giltig så länge": en rad per producent av ägarfrågor. funktion(uuid) returnerar null när frågan
-- fortfarande gäller (eller inte är producentens), annars orsaken till att den är inaktuell. efter(uuid), om den finns,
-- körs när frågan har blivit inaktuell (till exempel för att ge ärendet bakom frågan tillbaka till Zeus).
create table if not exists zeus_fraga_giltighet (
  producent text primary key check (producent ~ '^[a-z0-9_]{2,60}$'),
  ordning int not null default 100,
  funktion regprocedure not null,
  efter regprocedure,
  beskrivning text not null check (length(beskrivning) between 3 and 1000),
  aktiv boolean not null default true,
  skapad_at timestamptz not null default now()
);
alter table zeus_fraga_giltighet enable row level security;
revoke all on zeus_fraga_giltighet from public, anon, authenticated, service_role;

-- Funktionen ska ta exakt en uuid och returnera text.
create or replace function zeus_fraga_giltighet_kontroll_341()
returns trigger language plpgsql set search_path = public as $$
begin
  if not exists (select 1 from pg_proc p where p.oid = new.funktion::oid
                  and p.prorettype = 'text'::regtype and p.pronargs = 1 and p.proargtypes[0] = 'uuid'::regtype
                  and p.prokind = 'f' and not p.proretset) then
    raise exception 'zeus_spärr: giltighetsfunktionen % ska ta en uuid och returnera text (341)', new.funktion;
  end if;
  if new.efter is not null and not exists (select 1 from pg_proc p where p.oid = new.efter::oid
                  and p.prorettype = 'text'::regtype and p.pronargs = 1 and p.proargtypes[0] = 'uuid'::regtype
                  and p.prokind = 'f' and not p.proretset) then
    raise exception 'zeus_spärr: efterfunktionen % ska ta en uuid och returnera text (341)', new.efter;
  end if;
  return new;
end $$;
revoke all on function zeus_fraga_giltighet_kontroll_341() from public, anon, authenticated, service_role;
drop trigger if exists zeus_fraga_giltighet_kontroll on zeus_fraga_giltighet;
create trigger zeus_fraga_giltighet_kontroll before insert or update on zeus_fraga_giltighet
  for each row execute function zeus_fraga_giltighet_kontroll_341();

-- ================================================================ hjälpfunktioner
create or replace function zeus_halsa_regelnamn()
returns text[] language sql immutable set search_path = public as $$
  select array['natt', 'fel', 'hjarta', 'bygg', 'familj', 'ja', 'arende']
$$;
revoke all on function zeus_halsa_regelnamn() from public, anon, authenticated, service_role;

create or replace function zeus_halsa_rubrik(p_regel text)
returns text language sql immutable set search_path = public as $$
  select case p_regel
    when 'natt' then 'Nattpasset är rött'
    when 'fel' then 'Upprepade fel'
    when 'hjarta' then 'Ett schemalagt jobb har slutat gå'
    when 'bygg' then 'En byggorder står still'
    when 'familj' then 'För få modellfamiljer'
    when 'ja' then 'Ett ja utan verkställd effekt'
    when 'arende' then 'Ärenden som ingen läser'
    else p_regel end
$$;
revoke all on function zeus_halsa_rubrik(text) from public, anon, authenticated, service_role;

-- En felhändelse: fel, _fel, error, failed, failure som eget ord, misslyck, deadlock, eller felkön (task_to_felko).
-- felko_kor_igen och felko_avfarda är åtgärder, inte fel.
create or replace function zeus_halsa_ar_fel(p_typ text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_typ ~* '(^|_)(fel|error|failed|failure)($|_)' or p_typ ~* 'misslyck' or p_typ ~* 'deadlock'
                  or p_typ = 'task_to_felko', false)
$$;
revoke all on function zeus_halsa_ar_fel(text) from public, anon, authenticated, service_role;

-- Ett cron-schemas intervall i minuter, eller null när schemat inte tolkas (då är hjärtslaget rött). Tolkas:
-- "* * * * *", "*/N * * * *", "M * * * *", "M1,M2,... * * * *" (största avståndet runt timmen), "M */N * * *",
-- "M H * * *" (dygn) och "M H * * D" (vecka), med * för dag i månaden och månad.
create or replace function zeus_halsa_cron_minuter(p_schema text)
returns int language plpgsql immutable set search_path = public as $$
declare
  f text[] := regexp_split_to_array(btrim(coalesce(p_schema, '')), '\s+');
  m int[];
  g int := 0;
  i int;
begin
  if cardinality(f) <> 5 or f[3] <> '*' or f[4] <> '*' then
    return null;
  end if;
  if f[2] = '*' and f[5] = '*' then
    if f[1] = '*' then return 1; end if;
    if f[1] ~ '^\*/[0-9]{1,2}$' and substr(f[1], 3)::int between 1 and 59 then return substr(f[1], 3)::int; end if;
    if f[1] ~ '^[0-9]{1,2}(,[0-9]{1,2})*$' then
      m := array(select distinct x::int from unnest(string_to_array(f[1], ',')) x order by 1);
      if m[cardinality(m)] > 59 then return null; end if;
      for i in 1 .. cardinality(m) loop
        g := greatest(g, case when i < cardinality(m) then m[i + 1] - m[i] else m[1] + 60 - m[i] end);
      end loop;
      return g;
    end if;
    return null;
  end if;
  if f[1] !~ '^[0-9]{1,2}$' or f[1]::int > 59 then
    return null;
  end if;
  if f[5] = '*' and f[2] ~ '^\*/[0-9]{1,2}$' and substr(f[2], 3)::int between 1 and 23 then
    return substr(f[2], 3)::int * 60;
  end if;
  if f[2] ~ '^[0-9]{1,2}$' and f[2]::int <= 23 then
    if f[5] = '*' then return 1440; end if;
    if f[5] ~ '^[0-7]$' then return 10080; end if;
  end if;
  return null;
end $$;
revoke all on function zeus_halsa_cron_minuter(text) from public, anon, authenticated, service_role;

-- Jobben och deras senaste lyckade körning. Självtestet ger egna jobb i zeus.halsa_prov_cron (jsonb-lista med
-- jobname, schedule, active, senast_ok, senast, senast_status), som 262:s zeus.beteende_prov_cron. Värdet gäller bara
-- när anropet inte kommer via API:t (zeus_request_role() = ''), så att en API-anropare inte kan förfalska cron-läget. Går cron inte att
-- läsa kastar funktionen, och regeln blir röd (kunde inte köras).
create or replace function zeus_halsa_cron_jobb(p_nu timestamptz)
returns table (jobname text, schedule text, active boolean, senast_ok timestamptz, senast timestamptz, senast_status text)
language plpgsql stable security definer set search_path = public as $$
declare
  v_prov text := coalesce(current_setting('zeus.halsa_prov_cron', true), '');
begin
  -- Provvärdet gäller bara utanför API:t (självtestet kör som postgres utan JWT); via PostgREST läses alltid cron.
  if v_prov <> '' and zeus_request_role() = '' then
    return query
      select x ->> 'jobname', x ->> 'schedule', coalesce((x ->> 'active')::boolean, true), (x ->> 'senast_ok')::timestamptz,
             (x ->> 'senast')::timestamptz, x ->> 'senast_status'
        from jsonb_array_elements(v_prov::jsonb) x;
    return;
  end if;
  if to_regclass('cron.job') is null or to_regclass('cron.job_run_details') is null then
    raise exception 'cron.job eller cron.job_run_details går inte att läsa';
  end if;
  return query execute $q$
    select j.jobname::text, j.schedule::text, j.active,
           (select max(coalesce(d.end_time, d.start_time)) from cron.job_run_details d
             where d.jobid = j.jobid and d.status = 'succeeded' and d.start_time <= $1),
           s.start_time, s.status::text
      from cron.job j
      left join lateral (select d.start_time, d.status from cron.job_run_details d
                          where d.jobid = j.jobid and d.start_time <= $1
                          order by d.start_time desc limit 1) s on true $q$ using p_nu;
end $$;
revoke all on function zeus_halsa_cron_jobb(timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ reglerna (bara röda fynd)
create or replace function zeus_halsa_regel_natt(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  with p as (select x.* from zeus_natt.pass x where x.started_at <= p_nu order by x.started_at desc, x.id limit 1),
  rod as (select r.funktion, r.status, r.ok, r.totalt from zeus_natt.result r join p on p.id = r.pass_id
           where r.status not in ('passed', 'not_scheduled') order by r.ordinal)
  select 'halsa:natt:senaste', greatest((select count(*) from rod), 1), coalesce(p.started_at, p_nu),
         case when p.id is null then 'Inget nattpass har startat de senaste ' || h.t || ' timmarna (zeus_natt.pass).'
              when p.started_at < p_nu - make_interval(hours => h.t) then 'Senaste nattpasset startade '
                   || to_char(p.started_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC, mer än ' || h.t || ' timmar sedan.'
              when p.status = 'running' then 'Nattpasset från ' || to_char(p.started_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI')
                   || ' UTC kör fortfarande efter sin deadline ' || to_char(p.deadline at time zone 'UTC', 'HH24:MI') || ' UTC.'
              else 'Nattpasset ' || to_char(p.started_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC slutade ' || p.status
                   || ': ' || (select count(*) from rod) || ' röda sviter ('
                   || coalesce((select string_agg(r.funktion || ' ' || r.status || ' ' || r.ok || '/' || r.totalt, ', ')
                                  from (select * from rod limit 10) r), 'inga') || ').' end,
         'Kör de röda sviterna i en kastbar kopia av kedjan, rätta orsaken på rätt ställe (en ny migration om det är '
           || 'driftens kod) och läs nästa nattpass. Ett nödvändigt drift-ja från Tobias skrivs som förslag här, ingen fråga.',
         jsonb_build_object('pass', p.id, 'status', p.status, 'startad', p.started_at, 'deadline', p.deadline,
                            'roda', coalesce((select jsonb_agg(to_jsonb(r)) from (select * from rod limit 20) r), '[]'::jsonb))
    from (select greatest(zeus_beteende_tal('halsa.natt_timmar', 48), 24) as t) h
    left join p on true
   where p.id is null or p.started_at < p_nu - make_interval(hours => h.t)
      or p.status in ('failed', 'watchdog', 'catalog_changed', 'interrupted')
      or (p.status = 'running' and p.deadline < p_nu)
      or p.status not in ('running', 'passed', 'paused', 'maintenance_passed', 'failed', 'watchdog', 'catalog_changed', 'interrupted')
$$;
revoke all on function zeus_halsa_regel_natt(timestamptz) from public, anon, authenticated, service_role;

create or replace function zeus_halsa_regel_fel(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  select left('halsa:fel:' || e.event_type, 200), count(*), min(e.created_at),
         left(count(*) || ' händelser ' || e.event_type || ' på ' || g.h || ' timmar (gränsen är fler än ' || g.n || '), från '
           || to_char(min(e.created_at) at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' till '
           || to_char(max(e.created_at) at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC. Senaste: '
           || left(coalesce((array_agg(e.data::text order by e.created_at desc, e.id desc))[1], '{}'), 400), 2000),
         case when bool_or(coalesce(e.data::text, '') ~* 'deadlock' or e.event_type ~* 'deadlock')
              then 'Låsningen (deadlock): läs de senaste händelserna, hitta de två transaktionerna och lås raderna i samma '
                   || 'ordning (eller gör om transaktionen vid 40P01). Regeln blir grön när antalet på '
                   || g.h || ' timmar är högst ' || g.n || '.'
              else 'Läs de senaste händelserna (agent_events, event_type ' || e.event_type || ') och rätta orsaken där '
                   || 'felet uppstår. Regeln blir grön när antalet på ' || g.h || ' timmar är högst ' || g.n || '.' end,
         jsonb_build_object('event_type', e.event_type, 'antal', count(*), 'timmar', g.h, 'grans', g.n,
                            'forsta', min(e.created_at), 'senast', max(e.created_at),
                            'ids', to_jsonb((array_agg(e.id order by e.created_at desc, e.id desc))[1:10]))
    from (select greatest(zeus_beteende_tal('halsa.fel_timmar', 6), 1) as h,
                 greatest(zeus_beteende_tal('halsa.fel_antal', 10), 1) as n) g
    join agent_events e on e.created_at > p_nu - make_interval(hours => g.h) and e.created_at <= p_nu
   where zeus_halsa_ar_fel(e.event_type)
   group by e.event_type, g.h, g.n
  having count(*) > g.n
$$;
revoke all on function zeus_halsa_regel_fel(timestamptz) from public, anon, authenticated, service_role;

create or replace function zeus_halsa_regel_hjarta(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  select left('halsa:hjarta:' || j.jobname, 200), 1::bigint, j.senast_ok,
         left(case when zeus_halsa_cron_minuter(j.schedule) is null
                then 'Jobbet ' || j.jobname || ' har schemat "' || j.schedule || '", som hälsan inte tolkar; hjärtslaget '
                     || 'kan inte prövas och räknas som rött.'
              when j.senast_ok is null
                then 'Jobbet ' || j.jobname || ' (schema ' || j.schedule || ') har ingen lyckad körning i cron.job_run_details.'
              else 'Jobbet ' || j.jobname || ' (schema ' || j.schedule || ', intervall ' || zeus_halsa_cron_minuter(j.schedule)
                   || ' minuter) lyckades senast ' || to_char(j.senast_ok at time zone 'UTC', 'YYYY-MM-DD HH24:MI')
                   || ' UTC; gränsen är två intervall (minst fem minuter).' end
              || coalesce(' Senaste körningen: ' || to_char(j.senast at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC, '
                          || j.senast_status || '.', ''), 2000),
         case when zeus_halsa_cron_minuter(j.schedule) is null
              then 'Lär zeus_halsa_cron_minuter schemat (en ny migration med prov), eller byt till ett schema som tolkas.'
              else 'Läs cron.job_run_details för jobbet (return_message för den senaste körningen) och rätta felet; '
                   || 'stå jobbet stilla utan körningar, pröva pg_cron och jobbets kommando.' end,
         jsonb_build_object('jobb', j.jobname, 'schema', j.schedule, 'minuter', zeus_halsa_cron_minuter(j.schedule),
                            'senast_ok', j.senast_ok, 'senast', j.senast, 'senast_status', j.senast_status)
    from zeus_halsa_cron_jobb(p_nu) j
   where j.active
     -- Svepet självt (L1): prövas som andra jobb, utom första gången (ingen lyckad körning men en start nyss).
     and not (j.jobname = 'zeus-halsa-svep' and j.senast_ok is null and j.senast >= p_nu - interval '2 hours')
     and (zeus_halsa_cron_minuter(j.schedule) is null or j.senast_ok is null
          or j.senast_ok < p_nu - make_interval(mins => greatest(2 * zeus_halsa_cron_minuter(j.schedule), 5)))
$$;
revoke all on function zeus_halsa_regel_hjarta(timestamptz) from public, anon, authenticated, service_role;

-- En godkänd plan i ett aktivt projekt (inte pausat) där minst en del saknar en godkänd order, och inget har hänt på
-- halsa.bygg_timmar: planens beslut, en order lagd eller ändrad, ett uppdrag för en order som tagits, körts eller
-- avslutats, eller en molnkörning för en order.
create or replace function zeus_halsa_regel_bygg(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  with g as (select greatest(zeus_beteende_tal('halsa.bygg_timmar', 24), 1) as h),
  plan as (
    select b.id, b.project_id, b.version, bp.name, b.beslutad_at, b.created_at,
           greatest(jsonb_array_length(case when jsonb_typeof(b.delar) = 'array' then b.delar else '[]'::jsonb end), 1) as delar
      from zeus_byggplaner b join board_projects bp on bp.id = b.project_id
     where b.status = 'godkand' and bp.status = 'aktiv' and not zeus_projekt_pausar(b.project_id)),
  senaste as (
    select distinct on (o.plan_id, o.del_nr) o.plan_id, o.del_nr, o.id, o.status
      from zeus_byggorder o join plan on plan.id = o.plan_id
     order by o.plan_id, o.del_nr, o.created_at desc, o.forsok desc),
  framsteg as (
    select plan.id, greatest(coalesce(plan.beslutad_at, plan.created_at), plan.created_at,
             (select max(greatest(o.created_at, o.uppdaterad_at)) from zeus_byggorder o where o.plan_id = plan.id),
             (select max(greatest(t.created_at, coalesce(t.claimed_at, t.created_at), coalesce(t.started_at, t.created_at),
                                  coalesce(t.completed_at, t.created_at)))
                from zeus_byggorder o join agent_tasks t on t.id = o.task_id where o.plan_id = plan.id),
             (select max(greatest(k.begard_at, coalesce(k.startad_at, k.begard_at), coalesce(k.klar_at, k.begard_at)))
                from zeus_byggorder o join zeus_moln_korningar k on k.byggorder_id = o.id where o.plan_id = plan.id)) as senast
      from plan)
  select 'halsa:bygg:' || plan.id, (plan.delar - (select count(*) from senaste s where s.plan_id = plan.id and s.status = 'godkand'))::bigint,
         f.senast,
         left('Projektet ' || plan.name || ', plan v' || plan.version || ': '
              || (select count(*) from senaste s where s.plan_id = plan.id and s.status = 'godkand') || ' av ' || plan.delar
              || ' delar godkända, och inget har hänt sedan ' || to_char(f.senast at time zone 'UTC', 'YYYY-MM-DD HH24:MI')
              || ' UTC. Delarnas senaste order: '
              || coalesce((select string_agg('del ' || s.del_nr || ' ' || s.status, ', ' order by s.del_nr)
                             from senaste s where s.plan_id = plan.id), 'ingen order') || '.', 2000),
         'Pröva varför delen inte går vidare: en stoppad eller underkänd order behöver ett nytt försök med en annan '
           || 'modellfamilj eller ett ärende med orsaken (339:s väg), en planerad order behöver molnsvepet, och en del utan '
           || 'order behöver zeus_byggorder_nasta. Kräver det Tobias (pengar, mandat, riktning) skrivs det som förslag här.',
         jsonb_build_object('plan', plan.id, 'projekt', plan.project_id, 'version', plan.version, 'delar', plan.delar,
                            'senast', f.senast, 'timmar', g.h,
                            'ordrar', coalesce((select jsonb_agg(jsonb_build_object('del', s.del_nr, 'order', s.id, 'status', s.status)
                                                                 order by s.del_nr) from senaste s where s.plan_id = plan.id), '[]'::jsonb))
    from plan cross join g join framsteg f on f.id = plan.id
   where f.senast < p_nu - make_interval(hours => g.h)
     and (select count(*) from senaste s where s.plan_id = plan.id and s.status = 'godkand') < plan.delar
$$;
revoke all on function zeus_halsa_regel_bygg(timestamptz) from public, anon, authenticated, service_role;

-- Arbetsytorna projekt och zeus; klasser med trafik i Växeln de senaste 7 dygnen. Familj = leverantör (som 251/339).
create or replace function zeus_halsa_regel_familj(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  with g as (select greatest(zeus_beteende_tal('halsa.familj_min', 2), 1) as n),
  anv as (select distinct w.id as ws_id, w.slug, v.klass
            from zeus_workspaces w join zeus_vaxel_log v on v.workspace_id = w.id
           where w.slug in ('projekt', 'zeus') and v.created_at > p_nu - interval '7 days' and v.created_at <= p_nu
             and v.klass is not null),
  rank as (select a.ws_id, a.slug, a.klass, r.*
             from anv a cross join lateral zeus_modell_ranking(a.slug, a.klass, true) r),
  fam as (select a.ws_id, a.slug, a.klass,
                 coalesce((select array_agg(distinct r.provider order by r.provider) from rank r
                            where r.ws_id = a.ws_id and r.klass = a.klass and r.eligible), '{}'::text[]) as familjer
            from anv a)
  select left('halsa:familj:' || f.slug || '/' || f.klass, 200), cardinality(f.familjer)::bigint,
         (select max(v.created_at) + interval '24 hours' from zeus_vaxel_log v
           where v.workspace_id = f.ws_id and v.klass = f.klass and v.status = 'klar' and v.tokens_out > 0
             and v.created_at <= p_nu and v.provider <> all (f.familjer)),
         left('Arbetsytan ' || f.slug || ', klassen ' || f.klass || ': ' || cardinality(f.familjer) || ' familj'
              || case when cardinality(f.familjer) = 1 then '' else 'er' end || ' med färskt kvitto ('
              || coalesce(nullif(array_to_string(f.familjer, ', '), ''), 'ingen') || '); minst ' || g.n || ' krävs. Uteslutna: '
              || coalesce((select string_agg(x.provider || '/' || x.model || ' ' || x.reason, ', ')
                             from (select r.provider, r.model, r.reason from rank r
                                    where r.ws_id = f.ws_id and r.klass = f.klass and not r.eligible
                                    order by r.ordning, r.provider, r.model limit 10) x), 'inga') || '.', 2000),
         'Ge en andra leverantörsfamilj ett färskt kvitto i klassen: rätta orsaken som zeus_modell_ranking anger '
           || '(fresh_role_receipt_missing: ett kontrollprov via startvägen, 287/335; connection_unavailable: anslutningens '
           || 'kort, 273; tools_incompatible eller adapter_missing: routningen eller adaptern i en migration). '
           || 'En nyckel, ett konto eller pengar som bara Tobias kan ge skrivs som förslag här, ingen fråga.',
         jsonb_build_object('arbetsyta', f.slug, 'klass', f.klass, 'familjer', to_jsonb(f.familjer), 'krav', g.n,
                            'uteslutna', coalesce((select jsonb_agg(jsonb_build_object('leverantor', r.provider, 'modell', r.model,
                                                                                       'orsak', r.reason) order by r.ordning, r.provider, r.model)
                                                     from rank r where r.ws_id = f.ws_id and r.klass = f.klass and not r.eligible), '[]'::jsonb))
    from fam f cross join g
   where cardinality(f.familjer) < g.n
$$;
revoke all on function zeus_halsa_regel_familj(timestamptz) from public, anon, authenticated, service_role;

create or replace function zeus_halsa_regel_ja(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  select left('halsa:ja:' || coalesce(b.fragat_av, 'okand'), 200), count(*), min(coalesce(b.besvarad_at, b.skapad_at)),
         left(count(*) || ' ja från Tobias (frågat av ' || coalesce(b.fragat_av, 'okänd') || ') har inte verkställts efter '
              || g.h || ' timmar, det äldsta sedan ' || to_char(min(coalesce(b.besvarad_at, b.skapad_at)) at time zone 'UTC', 'YYYY-MM-DD HH24:MI')
              || ' UTC: ' || string_agg(left(b.rubrik, 80), '; ' order by coalesce(b.besvarad_at, b.skapad_at)), 2000),
         'Verkställ varje ja eller avsluta det med orsak (status verkstalld, misslyckad eller inaktuell, med resultat): '
           || 'producenten (' || coalesce(b.fragat_av, 'okänd') || ') saknar en väg från ja till effekt. Bygg vägen eller '
           || 'skriv vad som hindrar; Tobias behöver inte svara igen.',
         jsonb_build_object('fragat_av', b.fragat_av, 'antal', count(*), 'timmar', g.h,
                            'fragor', to_jsonb((array_agg(b.id order by coalesce(b.besvarad_at, b.skapad_at)))[1:30]))
    from (select greatest(zeus_beteende_tal('halsa.ja_timmar', 24), 1) as h) g
    join zeus_agarbeslut b on b.status = 'ja' and coalesce(b.besvarad_at, b.skapad_at) < p_nu - make_interval(hours => g.h)
   group by b.fragat_av, g.h
$$;
revoke all on function zeus_halsa_regel_ja(timestamptz) from public, anon, authenticated, service_role;

-- Hälsans egna ärenden räknas inte (de ligger hos claude med flit, och skulle annars larma om sig själva).
create or replace function zeus_halsa_regel_arende(p_nu timestamptz)
returns table (signatur text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language sql stable security definer set search_path = public as $$
  select 'halsa:arende:' || a.ansvarig, count(*), min(a.skapad_at),
         left(count(*) || ' öppna ärenden hos ' || a.ansvarig || ' är äldre än ' || g.h || ' timmar (det äldsta sedan '
              || to_char(min(a.skapad_at) at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC, median '
              || round((percentile_cont(0.5) within group (order by extract(epoch from p_nu - a.skapad_at)) / 3600)::numeric, 1)
              || ' timmar). Äldst: ' || string_agg(left(a.rubrik, 60), '; ' order by a.skapad_at), 2000),
         'Ge ' || a.ansvarig || ' en läsare: en schemalagd session som tar de äldsta ärendena först (planens steg 2), '
           || 'eller stäng ärenden vars orsak är borta. Kostnaden per körning kräver Tobias ja och skrivs som förslag här.',
         jsonb_build_object('ansvarig', a.ansvarig, 'antal', count(*), 'timmar', g.h,
                            'aldsta', to_jsonb((array_agg(a.id order by a.skapad_at))[1:20]))
    from (select greatest(zeus_beteende_tal('halsa.arende_timmar', 12), 1) as h) g
    join zeus_arende a on a.status = 'oppen' and a.ansvarig in ('claude', 'codex', 'cursor') and a.kalla <> 'halsa'
                      and a.skapad_at < p_nu - make_interval(hours => g.h)
   group by a.ansvarig, g.h
$$;
revoke all on function zeus_halsa_regel_arende(timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ fynden och vyn
create or replace function zeus_halsa_fynd(p_nu timestamptz default now())
returns table (regel text, signatur text, lage text, antal bigint, sedan timestamptz, detalj text, forslag text, bevis jsonb)
language plpgsql stable security definer set search_path = public as $$
declare
  k text;
  v jsonb;
  x jsonb;
begin
  foreach k in array zeus_halsa_regelnamn() loop
    begin
      v := case k
        when 'natt' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_natt(p_nu) r)
        when 'fel' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_fel(p_nu) r)
        when 'hjarta' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_hjarta(p_nu) r)
        when 'bygg' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_bygg(p_nu) r)
        when 'familj' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_familj(p_nu) r)
        when 'ja' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_ja(p_nu) r)
        when 'arende' then (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from zeus_halsa_regel_arende(p_nu) r)
      end;
    exception when others then
      v := jsonb_build_array(jsonb_build_object(
        'signatur', 'halsa:' || k || ':kunde_inte_koras', 'antal', 1, 'sedan', p_nu,
        'detalj', left('Regeln ' || k || ' kunde inte köras: ' || sqlerrm, 2000),
        'forslag', 'Rätta regeln eller det den läser; tills dess vet hälsan inget om ' || k || ' och räknar den som röd.',
        'bevis', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300), 'kunde_inte_koras', true)));
    end;
    if jsonb_array_length(v) = 0 then
      regel := k; signatur := 'halsa:' || k; lage := 'ok'; antal := 0; sedan := null;
      detalj := zeus_halsa_rubrik(k) || ': inget fynd.'; forslag := null; bevis := '{}'::jsonb;
      return next;
    end if;
    for x in select y from jsonb_array_elements(v) y loop
      regel := k; signatur := x ->> 'signatur'; lage := 'rott'; antal := (x ->> 'antal')::bigint;
      sedan := (x ->> 'sedan')::timestamptz; detalj := x ->> 'detalj'; forslag := x ->> 'forslag';
      bevis := coalesce(x -> 'bevis', '{}'::jsonb);
      return next;
    end loop;
  end loop;
end $$;
revoke all on function zeus_halsa_fynd(timestamptz) from public, anon, authenticated, service_role;

-- En rad per regel: läge ok eller rott, antal (summan av fyndens antal), fynd (antal signaturer), sedan (det äldsta),
-- detalj och förslag (det första fyndets). För Kommandobryggan och veckorapporten; bara service_role läser.
create or replace view zeus_halsa as
select f.regel, zeus_halsa_rubrik(f.regel) as rubrik,
       case when bool_or(f.lage = 'rott') then 'rott' else 'ok' end as lage,
       coalesce(sum(f.antal) filter (where f.lage = 'rott'), 0)::bigint as antal,
       count(*) filter (where f.lage = 'rott') as fynd,
       min(f.sedan) filter (where f.lage = 'rott') as sedan,
       left(string_agg(f.detalj, ' | ' order by f.signatur), 4000) as detalj,
       (array_agg(f.forslag order by f.signatur) filter (where f.forslag is not null))[1] as forslag,
       array_position(zeus_halsa_regelnamn(), f.regel) as ordning
  from zeus_halsa_fynd(now()) f
 group by f.regel;
revoke all on zeus_halsa from public, anon, authenticated, service_role;
grant select on zeus_halsa to service_role;

-- ================================================================ städningen: giltig så länge
create or replace function zeus_fraga_giltig_cockpit272_341(p_fraga uuid)
returns text language sql stable security definer set search_path = public as $$
  select case
    when m.signatur is not null then left('PR #' || q.pr_nummer || ' är mergad (merge-commit ' || coalesce(m.underlag ->> 'merge_sha', 'okänd')
         || ', Cockpits verifierade läsning ' || coalesce(m.underlag ->> 'kontrollerad_at', '?') || '). Frågan om skyddad merge för head '
         || coalesce(split_part(q.bunt, ':', 3), '?') || ' gäller inte längre.', 1000)
    when s.underlag ->> 'kallor_ok' = 'true' and s.underlag ->> 'pr_lage' = 'stangd' then left('PR #' || q.pr_nummer
         || ' är stängd utan merge (Cockpits verifierade läsning ' || coalesce(s.underlag ->> 'kontrollerad_at', '?')
         || '). Frågan om skyddad merge gäller inte längre.', 1000)
  end
    from zeus_agarbeslut q
    left join lateral (select a.signatur, a.underlag from zeus_arende a
                        where a.kalla = 'cockpit_arbetslage' and a.signatur = 'pr:' || q.pr_nummer
                          and a.underlag ->> 'kallor_ok' = 'true' and a.underlag ->> 'pr_lage' = 'mergad'
                          and coalesce(a.underlag ->> 'merge_sha', '') ~ '^[0-9a-f]{40}$'
                        order by a.uppdaterad_at desc limit 1) m on true
    left join lateral (select a.underlag from zeus_arende a
                        where a.kalla = 'cockpit_arbetslage' and a.signatur = 'pr:' || q.pr_nummer
                        order by a.uppdaterad_at desc, a.skapad_at desc limit 1) s on true
   where q.id = p_fraga and q.bunt like 'cockpit272:%' and q.fragat_av = 'cockpit_atgard' and q.typ = 'ovrigt'
     and q.pr_nummer is not null
$$;
revoke all on function zeus_fraga_giltig_cockpit272_341(uuid) from public, anon, authenticated, service_role;

-- Stoppvaktens "Projektet har inget nästa steg" (208/210/270): frågan ställs när projektet är aktivt men inget
-- uppdrag körs och ingen del eller körning är planerad. Den gäller inte längre när något av det har ändrats.
create or replace function zeus_fraga_giltig_nasta_steg_341(p_fraga uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  q zeus_agarbeslut;
  p board_projects;
  v text;
begin
  select * into q from zeus_agarbeslut where id = p_fraga;
  if q.id is null or q.fragat_av is distinct from 'stoppvakt' or q.rubrik not like 'Projektet har inget nästa steg:%'
     or q.project_id is null then
    return null;
  end if;
  select * into p from board_projects where id = q.project_id;
  if p.id is null then
    return 'Projektet finns inte längre.';
  end if;
  if p.status <> 'aktiv' then
    return 'Projektet är inte aktivt (status ' || p.status || ').';
  end if;
  if zeus_projekt_pausar(p.id) then
    return 'Projektet pausar.';
  end if;
  select 'Ett uppdrag i projektet ' || case t.status when 'pending' then 'väntar' when 'waiting_approval' then 'väntar på godkännande'
           else 'körs' end || ' (' || t.id || ').' into v
    from agent_tasks t
   where t.status in ('pending', 'claimed', 'running', 'waiting_approval')
     and (t.projekt_id = p.id or t.board_project_id = p.id or t.goal like '[TEXTLÄGE] [%' || p.id::text || ']%')
   order by t.created_at limit 1;
  if v is not null then return v; end if;
  select 'Delen rör sig: del ' || o.del_nr || ' har en order som ' || case o.status when 'planerad' then 'är planerad'
           when 'byggs' then 'byggs' else 'granskas' end || ' (' || o.id || ').' into v
    from zeus_byggorder o where o.project_id = p.id and o.status in ('planerad', 'byggs', 'granskas')
   order by o.created_at limit 1;
  if v is not null then return v; end if;
  select 'En ny order för del ' || o.del_nr || ' har lagts efter frågan (' || o.id || ', ' || o.status || ').' into v
    from zeus_byggorder o where o.project_id = p.id and o.created_at > q.skapad_at order by o.created_at limit 1;
  if v is not null then return v; end if;
  select 'En plan (v' || b.version || ', ' || b.status || ') har lagts eller beslutats efter frågan.' into v
    from zeus_byggplaner b where b.project_id = p.id and (b.created_at > q.skapad_at or b.beslutad_at > q.skapad_at)
   order by b.created_at desc limit 1;
  if v is not null then return v; end if;
  select 'En molnkörning för projektet är ' || k.status || ' (' || k.id || ').' into v
    from zeus_moln_korningar k left join zeus_byggorder o on o.id = k.byggorder_id left join agent_tasks t on t.id = k.task_id
   where k.status in ('begard', 'startad') and (o.project_id = p.id or t.projekt_id = p.id)
   order by k.begard_at limit 1;
  return v;
end $$;
revoke all on function zeus_fraga_giltig_nasta_steg_341(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_fraga_giltig_utredning269_341(p_fraga uuid)
returns text language sql stable security definer set search_path = public as $$
  select case
    when a.id is null then 'Ärendet ' || substr(q.bunt, 14) || ' finns inte längre.'
    when a.status in ('lost', 'stangd') then left('Ärendet är avslutat (' || a.status || coalesce(': ' || a.utfall, '') || ').', 1000)
    -- 269 frågar när ärendet ligger hos ägaren (a) eller har minst utredning.max_forsok misslyckade utredningar (b).
    when a.ansvarig <> 'agaren'
         and not (m.v_max > 0 and (select count(*) from zeus_utredning u where u.arende_id = a.id and u.status = 'misslyckad') >= m.v_max)
      then 'Ärendet ligger inte längre hos ägaren (ansvarig ' || a.ansvarig || ') och har färre än ' || m.v_max
           || ' misslyckade utredningar.'
  end
    from zeus_agarbeslut q
    cross join (select least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3) as v_max) m
    left join zeus_arende a on q.bunt ~ '^utredning269:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                           and a.id = substr(q.bunt, 14)::uuid
   where q.id = p_fraga and q.bunt like 'utredning269:%'
     and q.bunt ~ '^utredning269:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
$$;
revoke all on function zeus_fraga_giltig_utredning269_341(uuid) from public, anon, authenticated, service_role;

-- 261/269:s nyckelfråga ("Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus.
-- Lägg till en nyckel.", kategori nyckel, bunt utredning269:<ärende>). Orsaken är att zeus_utredning_valj_modell (279)
-- gav null. Frågan gäller inte längre när samma urval, läst utan sidoeffekter, ger minst en kandidat:
-- zeus_modell_ranking('zeus', klass, true) eligible i skriva, granska, sammanfatta eller klassa, zeus_utredning_anropbar
-- och ett färskt skriva-kvitto (24 timmar, efter nyckelns epok) i arbetsytan zeus. (De modeller som ärendet redan har
-- prövat utesluts inte här; finns bara en sådan modell frågar 261/269 igen efter nästa försök.)
create or replace function zeus_fraga_giltig_nyckel_341(p_fraga uuid)
returns text language sql stable security definer set search_path = public as $$
  select left('En modell går att anropa för utredningen i arbetsytan zeus ('
              || string_agg(distinct x.provider || '/' || x.model, ', ') || ', färskt skriva-kvitto); ingen nyckel behöver läggas till.', 1000)
    from zeus_agarbeslut q
    cross join lateral (
      select r.provider, r.model
        from unnest(array['skriva', 'granska', 'sammanfatta', 'klassa']) k
        cross join lateral zeus_modell_ranking('zeus', k, true) r
        join lateral (select v.id from zeus_vaxel_log v join zeus_workspaces w on w.id = v.workspace_id
                       where w.slug = 'zeus' and v.provider = r.provider and v.model = r.model and v.klass = 'skriva'
                         and v.status = 'klar' and v.tokens_out > 0 and v.kostnad_sek >= 0
                         and v.kostnad_sek::text not in ('NaN', 'Infinity', '-Infinity')
                         and v.created_at > now() - interval '24 hours' and v.created_at <= now()
                         and v.created_at >= (select sk.nyckel_satt_den from zeus_secrets sk where sk.workspace_id = w.id
                                                and sk.kind = r.provider and sk.aktiv order by sk.nyckel_satt_den desc, sk.id limit 1)
                       limit 1) proof on true
       where r.eligible and zeus_utredning_anropbar(r.provider, r.model)) x
   where q.id = p_fraga and q.kategori = 'nyckel'
     and q.bunt ~ '^utredning269:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  having count(*) > 0
$$;
revoke all on function zeus_fraga_giltig_nyckel_341(uuid) from public, anon, authenticated, service_role;

-- När nyckelfrågan är inaktuell får ärendet bakom den tillbaka till Zeus (ansvarig zeus, som 261/269 förutsätter), så
-- att utredningen tar det igen; annars blir det liggande hos ägaren utan fråga. En loggrad (halsa_arende_tillbaka).
create or replace function zeus_fraga_efter_nyckel_341(p_fraga uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  q zeus_agarbeslut;
  a zeus_arende;
begin
  select * into q from zeus_agarbeslut where id = p_fraga;
  if q.id is null or coalesce(q.bunt, '') !~ '^utredning269:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return null;
  end if;
  select * into a from zeus_arende where id = substr(q.bunt, 14)::uuid;
  if a.id is null or a.status <> 'oppen' or a.ansvarig <> 'agaren' then
    return null;
  end if;
  perform zeus_arende_uppdatera(a.id, 'oppen', null,
    'Utreds igen (341): en modell går att anropa i arbetsytan zeus, och nyckelfrågan ' || q.id || ' är inaktuell.', 'zeus');
  insert into agent_events (event_type, data)
  values ('halsa_arende_tillbaka', jsonb_build_object('arende', a.id, 'fraga', q.id, 'fran', 'agaren', 'till', 'zeus',
                                                     'producent', 'nyckel_utredning'));
  return 'Ärendet ' || a.id || ' gick tillbaka till zeus.';
end $$;
revoke all on function zeus_fraga_efter_nyckel_341(uuid) from public, anon, authenticated, service_role;

insert into zeus_fraga_giltighet (producent, ordning, funktion, beskrivning) values
  ('cockpit272', 10, 'zeus_fraga_giltig_cockpit272_341(uuid)',
   'Cockpits fråga om skyddad merge gäller tills Cockpits verifierade läsning visar att PR:en är mergad eller stängd (341).'),
  ('stoppvakt_nasta_steg', 20, 'zeus_fraga_giltig_nasta_steg_341(uuid)',
   'Stoppvaktens "Projektet har inget nästa steg" gäller tills projektet rör sig eller inte längre är aktivt (341).'),
  ('utredning269', 30, 'zeus_fraga_giltig_utredning269_341(uuid)',
   'En utredningsfråga gäller så länge ärendet är öppet och ligger hos ägaren (341).')
on conflict (producent) do nothing;
insert into zeus_fraga_giltighet (producent, ordning, funktion, efter, beskrivning) values
  ('nyckel_utredning', 25, 'zeus_fraga_giltig_nyckel_341(uuid)', 'zeus_fraga_efter_nyckel_341(uuid)',
   'En utredningsfråga om att lägga till en nyckel gäller tills utredningens modellval (279) har en kandidat i arbetsytan zeus; ärendet går då tillbaka till zeus (341).')
on conflict (producent) do nothing;

-- Prövar varje väntande fråga utan svar mot registret, äldst först. En producent som felar loggas (halsa_fel) och
-- räknas som "gäller"; de andra prövas ändå.
create or replace function zeus_fraga_stada(p_max int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_max int := least(greatest(coalesce(p_max, zeus_beteende_tal('halsa.max_stadade_per_svep', 50)), 0), 500);
  q record;
  g record;
  v text;
  e text;
  n int := 0;
  ut jsonb := '[]'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus städar beslutskön';
  end if;
  -- En fråga som en annan transaktion har låst hoppas över och prövas vid nästa svep, så att svepet aldrig väntar på
  -- ett ägarsvar. no key update krockar inte med främmande nycklar som pekar på frågan.
  for q in select b.id from zeus_agarbeslut b where b.status = 'vantar' and b.svar is null
            order by b.skapad_at, b.id for no key update of b skip locked loop
    exit when n >= v_max;
    v := null;
    for g in select x.producent, x.funktion, x.efter from zeus_fraga_giltighet x where x.aktiv order by x.ordning, x.producent loop
      begin
        execute 'select ' || g.funktion::regproc::text || '($1)' into v using q.id;
      exception when others then
        v := null;
        insert into agent_events (event_type, data)
        values ('halsa_fel', jsonb_build_object('del', 'stadning', 'producent', g.producent, 'fraga', q.id,
                                                'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
      if v is not null then
        update zeus_agarbeslut
           set status = 'inaktuell', verkstalld_at = now(),
               resultat = left('Inaktuell (341, ' || g.producent || '): ' || v, 2000)
         where id = q.id and status = 'vantar' and svar is null;
        if found then
          n := n + 1;
          e := null;
          if g.efter is not null then
            begin
              execute 'select ' || g.efter::regproc::text || '($1)' into e using q.id;
            exception when others then
              insert into agent_events (event_type, data)
              values ('halsa_fel', jsonb_build_object('del', 'efter', 'producent', g.producent, 'fraga', q.id,
                                                      'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
            end;
          end if;
          ut := ut || jsonb_build_object('fraga', q.id, 'producent', g.producent, 'orsak', left(v, 300), 'efter', e);
        end if;
        exit;
      end if;
    end loop;
  end loop;
  return jsonb_build_object('stadade', n, 'fragor', ut);
end $$;
revoke all on function zeus_fraga_stada(int) from public, anon, authenticated;
grant execute on function zeus_fraga_stada(int) to service_role;

-- ================================================================ svepet
create or replace function zeus_halsa_kor(p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_max int := least(greatest(zeus_beteende_tal('halsa.max_nya_per_svep', 10), 0), 50);
  f record;
  a record;
  v_id uuid;
  v_ny boolean;
  v_roda text[] := '{}';
  v_felande text[] := '{}';
  nya int := 0;
  uppd int := 0;
  stangda int := 0;
  vantar int := 0;
  v_stad jsonb := '{}'::jsonb;
  ut jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus kör hälsan';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('nodstopp', true);
  end if;
  for f in select x.*, array_position(zeus_halsa_regelnamn(), x.regel) as o
             from zeus_halsa_fynd(p_nu) x where x.lage = 'rott' order by o, x.sedan nulls first, x.signatur loop
    v_roda := v_roda || f.signatur;
    if f.bevis ? 'kunde_inte_koras' then
      v_felande := v_felande || f.regel;
    end if;
    v_ny := not exists (select 1 from zeus_arende x where x.kalla = 'halsa' and x.signatur = f.signatur
                                                     and x.status in ('oppen', 'pagar'));
    if v_ny and nya >= v_max then
      vantar := vantar + 1;
      continue;
    end if;
    begin
      v_id := zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'halsa', 'signatur', f.signatur, 'ansvarig', 'claude',
        'rubrik', left('Hälsan: ' || zeus_halsa_rubrik(f.regel) || ': ' || regexp_replace(f.signatur, '^halsa:[a-z]+:?', ''), 200),
        'beskrivning', left('Vad: ' || coalesce(f.detalj, f.regel) || chr(10)
                            || 'Sedan: ' || coalesce(to_char(f.sedan at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC', 'okänt') || chr(10)
                            || 'Förslag: ' || coalesce(f.forslag, '-') || chr(10)
                            || 'Regeln: ' || f.regel || ' (zeus_halsa, 341). Ärendet stängs när regeln är grön.', 4000),
        'nasta_atgard', left(coalesce(f.forslag, 'Utred varför regeln är röd och rätta orsaken.'), 1000),
        'underlag', jsonb_build_object('regel', f.regel, 'signatur', f.signatur, 'antal', f.antal, 'sedan', f.sedan,
                                       'bevis', f.bevis, 'vakt', 341)));
      if v_ny then
        nya := nya + 1;
      else
        uppd := uppd + 1;
      end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('halsa_fel', jsonb_build_object('del', 'arende', 'signatur', f.signatur, 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  -- Gröna regler stänger sina öppna ärenden; en regel som inte kunde köras stänger inget.
  for a in select x.id, x.underlag ->> 'regel' as regel from zeus_arende x
            where x.kalla = 'halsa' and x.status = 'oppen' and not (x.signatur = any (v_roda))
            order by x.skapad_at loop
    if coalesce(a.regel, '') = any (v_felande) or a.regel is null then
      continue;
    end if;
    begin
      perform zeus_arende_uppdatera(a.id, 'lost', 'Hälsan (341): regeln ' || a.regel || ' är grön igen.');
      stangda := stangda + 1;
    exception when others then
      insert into agent_events (event_type, data)
      values ('halsa_fel', jsonb_build_object('del', 'stang', 'arende', a.id, 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  begin
    v_stad := zeus_fraga_stada(null);
  exception when others then
    insert into agent_events (event_type, data)
    values ('halsa_fel', jsonb_build_object('del', 'stadning', 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  ut := jsonb_build_object('roda', to_jsonb(v_roda), 'nya', nya, 'uppdaterade', uppd, 'stangda', stangda,
                           'vantar_pa_tak', vantar, 'felande_regler', to_jsonb(v_felande),
                           'stadade', coalesce((v_stad ->> 'stadade')::int, 0), 'fragor', coalesce(v_stad -> 'fragor', '[]'::jsonb));
  insert into zeus_halsa_logg (kord_at, resultat) values (p_nu, ut);
  return ut;
end $$;
revoke all on function zeus_halsa_kor(timestamptz) from public, anon, authenticated;
grant execute on function zeus_halsa_kor(timestamptz) to service_role;

-- Varje timme, minut 53 (inget annat jobb går då).
do $cron341$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-halsa-svep', '53 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_halsa_kor()$c$);
  end if;
end $cron341$;

-- ================================================================ självtestet
-- Varje del körs i en deltransaktion som alltid rullas tillbaka. Fixturerna har egna namn (selftest_halsa, PR
-- 999341), och tiden flyttas med p_nu i stället för att data backas, så att provet går också mot driftens data.
create or replace function zeus_selftest_halsa_341()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. rättigheter: ingen API-roll kör hälsan eller självtestet, svepet och städningen bara service_role, vyn bara service_role, registret har fyra producenter',
    '2. cron-scheman: de som används i drift tolkas rätt, okända ger null',
    '3. fel: 152 deadlock-händelser på sex timmar är rött med antal 152, 10 är grönt och 11 rött, och utan nya händelser är regeln grön sju timmar senare',
    '4. hjärtslag: ett jobb inom två intervall (minst fem minuter) är grönt; äldre, aldrig lyckat, okänt schema och oläsbart cron är rött; inaktivt jobb räknas inte, svepet självt prövas med två timmar utom vid första körningen',
    '5. bygg: en godkänd plan med en stoppad del är grön samma timme och röd efter 25 timmar; en godkänd del gör planen grön; ett pausat projekt räknas inte',
    '6. familj: färre familjer med färskt kvitto än kravet är rött, lika många grönt, och utan andra nycklar än anthropic är klassen röd',
    '7. ja: ett ja som inte verkställts är grönt i 24 timmar och sedan rött; ett verkställt ja räknas inte',
    '8. ärenden: ett öppet ärende hos cursor räknas efter 12 timmar, inte före; hälsans egna och stängda räknas inte',
    '9. natt: ett godkänt pass är grönt, ett rött pass rött, ett pass efter deadline och inget pass på 48 timmar rött',
    '10. svepet: ett ärende per signatur (arbete, claude, kalla halsa, vad, sedan och förslag; utredningen startar inget), samma ärende igen, stängs när regeln blir grön, en regel som inte kan köras stänger inget, inga ägarfrågor',
    '11. svepet: taket på nya ärenden och nödstoppet',
    '12. städning cockpit272: en mergad PR:s fråga för en äldre head blir inaktuell, en öppen PR:s och en med oläst underlag (stängd eller mergad) står kvar, ett ja rörs inte',
    '13. städning nästa steg: frågan står kvar när projektet står still och blir inaktuell när ett uppdrag väntar eller projektet pausas',
    '14. städning utredning269: frågan står kvar när ärendet är öppet hos ägaren eller har max_forsok misslyckade utredningar (269 fall b), och blir inaktuell när ärendet är löst eller ligger hos Claude eller zeus under gränsen; en nyckelfråga står kvar utan anropbar modell (också med bara en nyckel) och blir inaktuell med en, och ärendet går tillbaka till zeus',
    '15. registret: en giltighetsfunktion med fel signatur nekas, en producent som felar loggas och stoppar inte de andra'];
  fel text[] := array_fill(null::text, array[15]);
  i int;
  n int;
  n2 int;
  r jsonb;
  r2 jsonb;
  pid uuid;
  plan uuid;
  o1 uuid;
  q uuid;
  q2 uuid;
  q3 uuid;
  a uuid;
  t0 timestamptz := now();
  v text;
  rad record;
  k text;
  rulla text := 'självtest 341: rullas tillbaka';
begin
  -- 1
  begin
    if has_function_privilege('anon', 'zeus_halsa_kor(timestamptz)', 'execute')
       or has_function_privilege('authenticated', 'zeus_halsa_kor(timestamptz)', 'execute')
       or not has_function_privilege('service_role', 'zeus_halsa_kor(timestamptz)', 'execute') then
      fel[1] := 'zeus_halsa_kor har fel rättigheter';
    elsif has_function_privilege('authenticated', 'zeus_fraga_stada(integer)', 'execute')
       or not has_function_privilege('service_role', 'zeus_fraga_stada(integer)', 'execute') then
      fel[1] := 'zeus_fraga_stada har fel rättigheter';
    elsif exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                    and (p.proname like 'zeus\_halsa\_%' or p.proname like 'zeus\_fraga\_giltig%' or p.proname = 'zeus_selftest_halsa_341')
                    and p.proname <> 'zeus_halsa_kor'
                    and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                         or has_function_privilege('service_role', p.oid, 'execute'))) then
      fel[1] := 'en intern hälsofunktion kan köras av en API-roll';
    elsif has_table_privilege('authenticated', 'zeus_halsa', 'select') or has_table_privilege('anon', 'zeus_halsa', 'select')
       or not has_table_privilege('service_role', 'zeus_halsa', 'select')
       or has_table_privilege('service_role', 'zeus_halsa_logg', 'select')
       or has_table_privilege('service_role', 'zeus_fraga_giltighet', 'select') then
      fel[1] := 'vyn eller tabellerna har fel rättigheter';
    elsif (select array_agg(producent order by ordning) from zeus_fraga_giltighet where aktiv)
          is distinct from array['cockpit272', 'stoppvakt_nasta_steg', 'nyckel_utredning', 'utredning269'] then
      fel[1] := 'registret: ' || coalesce((select string_agg(producent, ',' order by ordning) from zeus_fraga_giltighet), 'tomt');
    elsif (select count(*) from zeus_halsa_regelnamn() u) <> 1 or cardinality(zeus_halsa_regelnamn()) <> 7 then
      fel[1] := 'reglerna är inte sju';
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2
  begin
    for rad in select * from (values ('* * * * *', 1), ('*/10 * * * *', 10), ('*/15 * * * *', 15), ('47 * * * *', 60),
                                   ('7,17,27,37,47,57 * * * *', 10), ('0,50 * * * *', 50), ('20 3 * * *', 1440),
                                   ('15 12 * * 3', 10080), ('0 17 * * 0', 10080), ('5 */6 * * *', 360),
                                   ('0 0 1 * *', null), ('@hourly', null), ('0 9-17 * * *', null), ('* 3 * * *', null),
                                   ('61 * * * *', null), ('', null), ('0 3 * * 1-5', null)) s(sch, min) loop
      if zeus_halsa_cron_minuter(rad.sch) is distinct from rad.min then
        fel[2] := coalesce(fel[2] || '; ', '') || '"' || rad.sch || '" gav ' || coalesce(zeus_halsa_cron_minuter(rad.sch)::text, 'null');
      end if;
    end loop;
  exception when others then fel[2] := sqlerrm;
  end;

  -- 3
  begin
    insert into agent_events (event_type, data)
    select 'selftest_halsa_moln_begaran_fel', jsonb_build_object('fel', 'deadlock detected', 'nr', g)
      from generate_series(1, 152) g;
    select count(*), max(f.antal) into n, n2 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:fel:selftest_halsa_moln_begaran_fel';
    if n <> 1 or n2 <> 152 then
      fel[3] := '152 händelser gav ' || n || ' fynd med antal ' || coalesce(n2, 0);
    elsif position('deadlock' in (select f.forslag from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:fel:selftest_halsa_moln_begaran_fel')) = 0 then
      fel[3] := 'förslaget nämner inte låsningen';
    elsif exists (select 1 from zeus_halsa_fynd(t0 + interval '7 hours') f where f.signatur like 'halsa:fel:selftest_halsa%') then
      fel[3] := 'regeln var röd sju timmar efter de sista händelserna';
    end if;
    insert into agent_events (event_type, data) select 'selftest_halsa_tio_misslyckades', '{}'::jsonb from generate_series(1, 10);
    insert into agent_events (event_type, data) select 'selftest_halsa_elva_error', '{}'::jsonb from generate_series(1, 11);
    insert into agent_events (event_type, data) select 'selftest_halsa_felko_kor_igen', '{}'::jsonb from generate_series(1, 30);
    if fel[3] is null and exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:fel:selftest_halsa_tio_misslyckades') then
      fel[3] := '10 händelser var rött (gränsen är fler än 10)';
    elsif fel[3] is null and not exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:fel:selftest_halsa_elva_error') then
      fel[3] := '11 händelser var grönt';
    elsif fel[3] is null and exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:fel:selftest_halsa_felko_kor_igen') then
      fel[3] := 'felko_kor_igen räknades som ett fel';
    elsif fel[3] is null and (not zeus_halsa_ar_fel('task_to_felko') or not zeus_halsa_ar_fel('utredning_261_fel')
                              or not zeus_halsa_ar_fel('moln_deadlock') or zeus_halsa_ar_fel('felko_avfarda')
                              or zeus_halsa_ar_fel('modellval') or not zeus_halsa_ar_fel('agent_verification_failed')) then
      fel[3] := 'zeus_halsa_ar_fel klassar fel';
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[3] := sqlerrm; end if;
  end;

  -- 4
  begin
    perform set_config('zeus.halsa_prov_cron', jsonb_build_array(
      jsonb_build_object('jobname', 'prov-gron', 'schedule', '*/10 * * * *', 'senast_ok', t0 - interval '19 minutes'),
      jsonb_build_object('jobname', 'prov-gammal', 'schedule', '*/10 * * * *', 'senast_ok', t0 - interval '21 minutes',
                         'senast', t0 - interval '1 minute', 'senast_status', 'failed'),
      jsonb_build_object('jobname', 'prov-dygn', 'schedule', '20 3 * * *', 'senast_ok', t0 - interval '47 hours'),
      jsonb_build_object('jobname', 'prov-aldrig', 'schedule', '47 * * * *'),
      jsonb_build_object('jobname', 'prov-okand', 'schedule', '0 0 1 * *', 'senast_ok', t0),
      jsonb_build_object('jobname', 'prov-minut', 'schedule', '* * * * *', 'senast_ok', t0 - interval '4 minutes'),
      jsonb_build_object('jobname', 'prov-minut-gammal', 'schedule', '* * * * *', 'senast_ok', t0 - interval '6 minutes'),
      jsonb_build_object('jobname', 'prov-inaktiv', 'schedule', '* * * * *', 'active', false, 'senast_ok', t0 - interval '9 days'),
      jsonb_build_object('jobname', 'zeus-halsa-svep', 'schedule', '53 * * * *', 'senast_ok', t0 - interval '9 days'))::text, true);
    v := (select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t0) f where f.regel = 'hjarta' and f.lage = 'rott');
    if v is distinct from 'halsa:hjarta:prov-aldrig,halsa:hjarta:prov-gammal,halsa:hjarta:prov-minut-gammal,halsa:hjarta:prov-okand,halsa:hjarta:zeus-halsa-svep' then
      fel[4] := 'röda: ' || coalesce(v, 'inga');
    elsif position('failed' in (select f.detalj from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:hjarta:prov-gammal')) = 0 then
      fel[4] := 'detaljen saknar senaste körningens status';
    end if;
    perform set_config('zeus.halsa_prov_cron', jsonb_build_array(
      jsonb_build_object('jobname', 'prov-gron', 'schedule', '*/10 * * * *', 'senast_ok', t0 - interval '1 minute'),
      jsonb_build_object('jobname', 'zeus-halsa-svep', 'schedule', '53 * * * *', 'senast', t0, 'senast_status', 'running'))::text, true);
    if fel[4] is null and exists (select 1 from zeus_halsa_fynd(t0) f where f.regel = 'hjarta' and f.lage = 'rott') then
      fel[4] := 'ett friskt jobb, eller svepets första körning, gav rött';
    end if;
    perform set_config('zeus.halsa_prov_cron', 'inte json', true);
    if fel[4] is null and not exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:hjarta:kunde_inte_koras') then
      fel[4] := 'ett oläsbart cron gav inte rött';
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[4] := sqlerrm; end if;
  end;
  perform set_config('zeus.halsa_prov_cron', '', true);

  -- 5, 13: ett projekt med en godkänd plan och en stoppad del
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 341', 'Fixtur för självtest 341. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 341.')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (pid, 1, '[{"nr":1,"titel":"Del ett","mal":"Prov för 341, del ett.","klart_nar":["a"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]'::jsonb,
            10, repeat('d', 64), 'godkand', 'Prov för 341.', t0)
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall)
    values (plan, pid, 1, 'Del ett', 'Prov för 341 del ett.', array['a'], array['ett/a'], 10, 'stoppad', 'Prov för 341.')
    returning id into o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    -- Fixturens modellval kan ha frågat; de frågorna hör till uppställningen.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 341: fixturens modellval.'
     where project_id = pid and status = 'vantar';
    begin
      if exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:bygg:' || plan) then
        fel[5] := 'planen var röd samma timme som den beslutades';
      elsif not exists (select 1 from zeus_halsa_fynd(t0 + interval '25 hours') f where f.signatur = 'halsa:bygg:' || plan and f.antal = 1
                          and f.detalj like '%del 1 stoppad%') then
        fel[5] := 'planen var inte röd efter 25 timmar: ' || coalesce((select string_agg(f.signatur, ',') from zeus_halsa_fynd(t0 + interval '25 hours') f where f.regel = 'bygg'), 'inga');
      else
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'godkand' where id = o1;
        perform set_config('zeus.byggorder_fn', '', true);
        if exists (select 1 from zeus_halsa_fynd(t0 + interval '25 hours') f where f.signatur = 'halsa:bygg:' || plan) then
          fel[5] := 'en plan med alla delar godkända var röd';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;
    begin
      update board_projects set status = 'pausad' where id = pid;
      if fel[5] is null and exists (select 1 from zeus_halsa_fynd(t0 + interval '25 hours') f where f.signatur = 'halsa:bygg:' || plan) then
        fel[5] := 'ett pausat projekt räknades';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;
    -- 13
    begin
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, project_id, kategori)
      values ('ovrigt', 'Projektet har inget nästa steg: Självtest 341', 'Prov för 341: projektet står still.', 'Zeus föreslår nästa del.',
              'Projektet pausas.', 'stoppvakt', 'vantar', pid, 'aterupptagning')
      returning id into q;
      r := zeus_fraga_stada(500);
      if (select status from zeus_agarbeslut where id = q) <> 'vantar' then
        fel[13] := 'frågan blev inaktuell fast projektet står still: ' || coalesce((select resultat from zeus_agarbeslut where id = q), '');
      else
        insert into agent_tasks (goal, status, board_project_id, workspace_id)
        values ('Självtest 341: ett uppdrag i projektet.', 'pending', pid, (select id from zeus_workspaces where slug = 'zeus'));
        r := zeus_fraga_stada(500);
        if (select status from zeus_agarbeslut where id = q) <> 'inaktuell'
           or (select resultat from zeus_agarbeslut where id = q) not like 'Inaktuell (341, stoppvakt_nasta_steg): Ett uppdrag i projektet väntar%' then
          fel[13] := 'ett väntande uppdrag gjorde inte frågan inaktuell: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q), '');
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[13] := coalesce(fel[13], sqlerrm); end if;
    end;
    begin
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, project_id, kategori)
      values ('ovrigt', 'Projektet har inget nästa steg: Självtest 341', 'Prov för 341: projektet står still.', 'Zeus föreslår nästa del.',
              'Projektet pausas.', 'stoppvakt', 'vantar', pid, 'aterupptagning')
      returning id into q;
      update board_projects set status = 'pausad' where id = pid;
      r := zeus_fraga_stada(500);
      if fel[13] is null and (select resultat from zeus_agarbeslut where id = q) is distinct from
           'Inaktuell (341, stoppvakt_nasta_steg): Projektet är inte aktivt (status pausad).' then
        fel[13] := 'ett pausat projekts fråga: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q), '');
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[13] := coalesce(fel[13], sqlerrm); end if;
    end;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); fel[13] := coalesce(fel[13], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  -- 6
  begin
    perform set_config('request.jwt.claims', '', true);
    perform zeus_testhjalp_projekt_nycklar();
    perform zeus_testhjalp_modellbevis_279('projekt');
    perform set_config('zeus.modellbudget_prov', '', true);
    n := (select count(distinct r.provider) from zeus_modell_ranking('projekt', 'koda-liten', true) r where r.eligible);
    if n < 1 then
      fel[6] := 'ingen familj i projekt/koda-liten efter kvittona';
    else
      update zeus_installningar set varde = to_jsonb(n) where nyckel = 'halsa.familj_min';
      if exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:familj:projekt/koda-liten') then
        fel[6] := n || ' familjer var rött med kravet ' || n;
      end if;
      if n < 6 then
        update zeus_installningar set varde = to_jsonb(n + 1) where nyckel = 'halsa.familj_min';
        if fel[6] is null and not exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:familj:projekt/koda-liten' and f.antal = n) then
          fel[6] := n || ' familjer var grönt med kravet ' || (n + 1);
        end if;
      end if;
      update zeus_installningar set varde = '2' where nyckel = 'halsa.familj_min';
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set status = 'fel_nyckel'
       where workspace_id = (select id from zeus_workspaces where slug = 'projekt') and kind <> 'anthropic' and aktiv;
      perform set_config('zeus.secret_fn', '', true);
      if fel[6] is null and not exists (select 1 from zeus_halsa_fynd(t0) f where f.signatur = 'halsa:familj:projekt/koda-liten'
                                          and f.antal <= 1 and f.detalj like '%key_unavailable%') then
        fel[6] := 'utan andra nycklar än anthropic var projekt/koda-liten inte rött';
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[6] := coalesce(fel[6], sqlerrm); end if;
  end;
  perform set_config('zeus.secret_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);

  -- 7
  begin
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, svar, svar_av, besvarad_at, kategori)
    values ('ovrigt', 'Självtest 341: ett ja', 'Prov för 341: ett ja.', 'Något ska hända.', 'Inget händer.', 'selftest_halsa',
            'ja', 'ja', 'agaren', t0, 'riktning'),
           ('ovrigt', 'Självtest 341: ett verkställt ja', 'Prov för 341: ett verkställt ja.', 'Något ska hända.', 'Inget händer.',
            'selftest_halsa_klar', 'verkstalld', 'ja', 'agaren', t0, 'riktning');
    if exists (select 1 from zeus_halsa_fynd(t0 + interval '23 hours') f where f.signatur like 'halsa:ja:selftest_halsa%') then
      fel[7] := 'ett ja var rött efter 23 timmar';
    elsif (select string_agg(f.signatur || '=' || f.antal, ',') from zeus_halsa_fynd(t0 + interval '25 hours') f
            where f.signatur like 'halsa:ja:selftest_halsa%') is distinct from 'halsa:ja:selftest_halsa=1' then
      fel[7] := 'efter 25 timmar: ' || coalesce((select string_agg(f.signatur || '=' || f.antal, ',') from zeus_halsa_fynd(t0 + interval '25 hours') f
                                                   where f.signatur like 'halsa:ja:selftest_halsa%'), 'inget');
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
  end;

  -- 8
  begin
    n := coalesce((select f.antal from zeus_halsa_fynd(t0 + interval '13 hours') f where f.signatur = 'halsa:arende:cursor'), 0);
    perform zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_halsa', 'signatur', 'prov341:cursor',
      'rubrik', 'Självtest 341: hos cursor', 'ansvarig', 'cursor'));
    a := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest_halsa', 'signatur', 'prov341:cursor:stangd',
      'rubrik', 'Självtest 341: stängt hos cursor', 'ansvarig', 'cursor'));
    perform zeus_arende_uppdatera(a, 'lost', 'Självtest 341.');
    perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'halsa', 'signatur', 'halsa:prov341:egen',
      'rubrik', 'Självtest 341: hälsans eget', 'ansvarig', 'cursor'));
    n2 := coalesce((select f.antal from zeus_halsa_fynd(t0 + interval '13 hours') f where f.signatur = 'halsa:arende:cursor'), 0);
    if n2 <> n + 1 then
      fel[8] := 'efter 13 timmar räknades ' || (n2 - n) || ' nya ärenden hos cursor (väntade 1)';
    elsif coalesce((select f.antal from zeus_halsa_fynd(t0 + interval '11 hours') f where f.signatur = 'halsa:arende:cursor'), 0)
          <> coalesce((select count(*) from zeus_arende x where x.status = 'oppen' and x.ansvarig = 'cursor' and x.kalla <> 'halsa'
                         and x.skapad_at < t0 - interval '1 hour'), 0) then
      fel[8] := 'ett ärende yngre än 12 timmar räknades';
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
  end;

  -- 9: pass i framtiden, så att driftens pass inte stör
  begin
    insert into zeus_natt.pass (started_at, deadline, finished_at, status, targets, cloud_before, profile, context_before)
    values (t0 + interval '100 hours', t0 + interval '100.5 hours', t0 + interval '100.2 hours', 'passed', '[]', '{}', 'ordinary', '{}');
    if exists (select 1 from zeus_halsa_fynd(t0 + interval '101 hours') f where f.regel = 'natt' and f.lage = 'rott') then
      fel[9] := 'ett godkänt pass var rött';
    elsif not exists (select 1 from zeus_halsa_fynd(t0 + interval '149 hours') f where f.signatur = 'halsa:natt:senaste') then
      fel[9] := 'inget pass på 49 timmar var grönt';
    end if;
    insert into zeus_natt.pass (started_at, deadline, status, targets, cloud_before, profile, context_before)
    values (t0 + interval '110 hours', t0 + interval '110.5 hours', 'running', '[]', '{}', 'ordinary', '{}');
    if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t0 + interval '110.25 hours') f where f.signatur = 'halsa:natt:senaste') then
      fel[9] := 'ett pass som kör före sin deadline var rött';
    elsif fel[9] is null and not exists (select 1 from zeus_halsa_fynd(t0 + interval '111 hours') f where f.signatur = 'halsa:natt:senaste'
                                           and f.detalj like '%efter sin deadline%') then
      fel[9] := 'ett pass efter sin deadline var grönt';
    end if;
    insert into zeus_natt.pass (started_at, deadline, finished_at, status, targets, cloud_before, profile, context_before)
    values (t0 + interval '120 hours', t0 + interval '120.5 hours', t0 + interval '120.2 hours', 'failed', '[]', '{}', 'ordinary', '{}');
    if fel[9] is null and not exists (select 1 from zeus_halsa_fynd(t0 + interval '121 hours') f where f.signatur = 'halsa:natt:senaste'
                                        and f.detalj like '%slutade failed%') then
      fel[9] := 'ett rött pass var grönt';
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[9] := coalesce(fel[9], sqlerrm); end if;
  end;

  -- 10
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '50' where nyckel = 'halsa.max_nya_per_svep';
    perform set_config('zeus.halsa_prov_cron', '[]', true);
    n := (select count(*) from zeus_agarbeslut);
    insert into agent_events (event_type, data)
    select 'selftest_halsa_moln_begaran_fel', jsonb_build_object('fel', 'deadlock detected', 'nr', g) from generate_series(1, 152) g;
    r := zeus_halsa_kor(t0);
    if (select count(*) from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:fel:selftest_halsa_moln_begaran_fel') <> 1 then
      fel[10] := 'svepet gav ' || (select count(*) from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:fel:selftest_halsa_moln_begaran_fel')
                 || ' ärenden för 152 händelser: ' || r::text;
    else
      select x.id into a from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:fel:selftest_halsa_moln_begaran_fel';
      if not exists (select 1 from zeus_arende x where x.id = a and x.klass = 'arbete' and x.ansvarig = 'claude' and x.status = 'oppen'
                       and x.beskrivning like 'Vad: 152 händelser%' and x.beskrivning like '%Sedan: %' and x.beskrivning like '%Förslag: %'
                       and x.nasta_atgard like '%deadlock%' and x.underlag ->> 'regel' = 'fel') then
        fel[10] := 'ärendet har fel form: ' || (select to_jsonb(x) - 'underlag' from zeus_arende x where x.id = a)::text;
      end if;
      -- Granskningen B2: 261:s utredning tar inte hälsans ärenden (arbete hos claude), så ingen modell körs.
      if fel[10] is null and (zeus_utredning_starta(a, 'svep') is not null
                              or exists (select 1 from zeus_utredning u where u.arende_id = a)
                              or (select x.ansvarig || x.status || x.klass from zeus_arende x where x.id = a) <> 'claudeoppenarbete') then
        fel[10] := 'utredningen startade eller ändrade hälsans ärende';
      end if;
      r2 := zeus_halsa_kor(t0);
      if fel[10] is null and ((select count(*) from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:fel:selftest_halsa_moln_begaran_fel') <> 1
                              or (select x.antal from zeus_arende x where x.id = a) <> 2) then
        fel[10] := 'ett andra svep öppnade ett nytt ärende eller räknade inte upp det gamla';
      end if;
      -- En regel som inte kan köras stänger inget: hjärtslaget röd av oläsbart cron, felregeln grön sju timmar senare.
      perform set_config('zeus.halsa_prov_cron', 'inte json', true);
      perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'halsa', 'signatur', 'halsa:hjarta:prov341',
        'rubrik', 'Självtest 341: hjärtslag', 'ansvarig', 'claude', 'underlag', jsonb_build_object('regel', 'hjarta')));
      r2 := zeus_halsa_kor(t0 + interval '7 hours');
      if fel[10] is null and (select x.status from zeus_arende x where x.id = a) <> 'lost' then
        fel[10] := 'ärendet stängdes inte när händelserna upphört: ' || r2::text;
      elsif fel[10] is null and (select x.status from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:hjarta:prov341') <> 'oppen' then
        fel[10] := 'ett ärende för en regel som inte kunde köras stängdes';
      elsif fel[10] is null and (select count(*) from zeus_agarbeslut) <> n then
        fel[10] := 'svepet lade en ägarfråga';
      elsif fel[10] is null and not exists (select 1 from zeus_halsa_logg l where l.kord_at = t0 + interval '7 hours') then
        fel[10] := 'svepet loggades inte';
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[10] := coalesce(fel[10], sqlerrm); end if;
  end;
  perform set_config('zeus.halsa_prov_cron', '', true);

  -- 11
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '0' where nyckel = 'halsa.max_nya_per_svep';
    perform set_config('zeus.halsa_prov_cron', '[]', true);
    insert into agent_events (event_type, data) select 'selftest_halsa_tak_fel', '{}'::jsonb from generate_series(1, 20);
    r := zeus_halsa_kor(t0);
    if exists (select 1 from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:fel:selftest_halsa_tak_fel')
       or coalesce((r ->> 'vantar_pa_tak')::int, 0) < 1 or (r ->> 'nya')::int <> 0 then
      fel[11] := 'taket 0 gav nya ärenden: ' || r::text;
    else
      update zeus_installningar set varde = '1' where nyckel = 'halsa.max_nya_per_svep';
      r := zeus_halsa_kor(t0);
      if (r ->> 'nya')::int <> 1 then
        fel[11] := 'taket 1 gav ' || (r ->> 'nya') || ' nya ärenden';
      else
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        r := zeus_halsa_kor(t0);
        if r is distinct from '{"nodstopp": true}'::jsonb then
          fel[11] := 'nödstoppet stoppade inte svepet: ' || r::text;
        end if;
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[11] := coalesce(fel[11], sqlerrm); end if;
  end;
  perform set_config('zeus.halsa_prov_cron', '', true);

  -- 12: som #888 i drift: frågan binder en äldre head, Cockpits läsning visar mergad (ärendet löst)
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
    values ('ovrigt', 'Skyddad merge: #999341 självtest', 'Exakt kodversion: ' || repeat('a', 40), 'Ditt ja sparas.', 'Ingen merge.',
            'cockpit_atgard', 'vantar', 'cockpit272:999341:' || repeat('a', 40), 999341, 'mandat'),
           ('ovrigt', 'Skyddad merge: #999342 självtest', 'Exakt kodversion: ' || repeat('c', 40), 'Ditt ja sparas.', 'Ingen merge.',
            'cockpit_atgard', 'vantar', 'cockpit272:999342:' || repeat('c', 40), 999342, 'mandat'),
           ('ovrigt', 'Skyddad merge: #999343 självtest', 'Exakt kodversion: ' || repeat('e', 40), 'Ditt ja sparas.', 'Ingen merge.',
            'cockpit_atgard', 'vantar', 'cockpit272:999343:' || repeat('e', 40), 999343, 'mandat'),
           ('ovrigt', 'Skyddad merge: #999345 självtest', 'Exakt kodversion: ' || repeat('d', 40), 'Ditt ja sparas.', 'Ingen merge.',
            'cockpit_atgard', 'vantar', 'cockpit272:999345:' || repeat('d', 40), 999345, 'mandat');
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, svar, svar_av, besvarad_at, bunt, pr_nummer, kategori)
    values ('ovrigt', 'Skyddad merge: #999344 självtest', 'Exakt kodversion: ' || repeat('f', 40), 'Ditt ja sparas.', 'Ingen merge.',
            'cockpit_atgard', 'ja', 'ja', 'agaren', now(), 'cockpit272:999344:' || repeat('f', 40), 999344, 'mandat');
    a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:999341',
      'rubrik', 'Merge #999341: självtest', 'pr_nummer', 999341, 'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
      'merge_sha', repeat('b', 40), 'head_sha', repeat('9', 40), 'merge_ci', 'rod', 'kontrollerad_at', now())));
    perform zeus_arende_uppdatera(a, 'lost', 'Merge verifierad (självtest 341).');
    perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:999342',
      'rubrik', 'Merge #999342: självtest', 'pr_nummer', 999342, 'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'oppen',
      'kontrollerad_at', now())));
    perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:999343',
      'rubrik', 'Merge #999343: självtest', 'pr_nummer', 999343, 'underlag', jsonb_build_object('kallor_ok', false, 'pr_lage', 'stangd',
      'kontrollerad_at', now())));
    perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:999344',
      'rubrik', 'Merge #999344: självtest', 'pr_nummer', 999344, 'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'mergad',
      'merge_sha', repeat('b', 40), 'kontrollerad_at', now())));
    -- Mergad men oläst (kallor_ok false): en mergelänk som inte kunde verifieras räcker inte.
    perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:999345',
      'rubrik', 'Merge #999345: självtest', 'pr_nummer', 999345, 'underlag', jsonb_build_object('kallor_ok', false, 'pr_lage', 'mergad',
      'merge_sha', repeat('b', 40), 'kontrollerad_at', now())));
    r := zeus_fraga_stada(500);
    v := (select string_agg(b.pr_nummer || '=' || b.status, ',' order by b.pr_nummer) from zeus_agarbeslut b where b.pr_nummer between 999341 and 999345);
    if v is distinct from '999341=inaktuell,999342=vantar,999343=vantar,999344=ja,999345=vantar' then
      fel[12] := 'efter städningen: ' || coalesce(v, 'inga');
    elsif (select resultat from zeus_agarbeslut where pr_nummer = 999341) not like 'Inaktuell (341, cockpit272): PR #999341 är mergad (merge-commit bbbb%head aaaa%'
       or (select verkstalld_at from zeus_agarbeslut where pr_nummer = 999341) is null
       or (select svar from zeus_agarbeslut where pr_nummer = 999341) is not null then
      fel[12] := 'resultatet: ' || coalesce((select resultat from zeus_agarbeslut where pr_nummer = 999341), '');
    else
      -- Stängd utan merge, med verifierad läsning.
      perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:999343',
        'rubrik', 'Merge #999343: självtest', 'pr_nummer', 999343, 'underlag', jsonb_build_object('kallor_ok', true, 'pr_lage', 'stangd',
        'kontrollerad_at', now())));
      update zeus_arende set uppdaterad_at = now() + interval '1 second' where kalla = 'cockpit_arbetslage' and signatur = 'pr:999343';
      r := zeus_fraga_stada(500);
      if (select resultat from zeus_agarbeslut where pr_nummer = 999343) not like 'Inaktuell (341, cockpit272): PR #999343 är stängd utan merge%' then
        fel[12] := 'en stängd PR:s fråga: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where pr_nummer = 999343), '');
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[12] := coalesce(fel[12], sqlerrm); end if;
  end;

  -- 14
  begin
    perform set_config('request.jwt.claims', '', true);
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:utredning',
      'rubrik', 'Självtest 341: utredning', 'ansvarig', 'agaren'));
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Utredning behöver ditt beslut: självtest 341', 'Ärende ' || a || '. Prov för 341.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'utredning269:' || a, 'riktning')
    returning id into q;
    r := zeus_fraga_stada(500);
    if (select status from zeus_agarbeslut where id = q) <> 'vantar' then
      fel[14] := 'frågan blev inaktuell fast ärendet är öppet hos ägaren';
    else
      perform zeus_arende_uppdatera(a, 'oppen', null, null, 'claude');
      r := zeus_fraga_stada(500);
      if (select resultat from zeus_agarbeslut where id = q) not like
           'Inaktuell (341, utredning269): Ärendet ligger inte längre hos ägaren (ansvarig claude) och har färre än % misslyckade utredningar.' then
        fel[14] := 'ett ärende hos Claude: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q), '');
      end if;
    end if;
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:utredning2',
      'rubrik', 'Självtest 341: utredning två', 'ansvarig', 'agaren'));
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Utredning behöver ditt beslut: självtest 341 två', 'Ärende ' || a || '. Prov för 341.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'utredning269:' || a, 'riktning')
    returning id into q2;
    perform zeus_arende_uppdatera(a, 'lost', 'Löst i självtest 341.');
    r := zeus_fraga_stada(500);
    if fel[14] is null and (select resultat from zeus_agarbeslut where id = q2) not like 'Inaktuell (341, utredning269): Ärendet är avslutat (lost: Löst i självtest 341.)%' then
      fel[14] := 'ett löst ärende: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q2), '');
    end if;
    -- Fall (b) i 269 (granskningen B1): ärendet ligger hos zeus men har utredning.max_forsok misslyckade utredningar.
    update zeus_installningar set varde = '2' where nyckel = 'utredning.max_forsok';
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:utredning_b',
      'rubrik', 'Självtest 341: två misslyckade', 'ansvarig', 'zeus'));
    insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, avslutad_at, utfall)
    values (a, 1, 'misslyckad', 'anthropic', 'prov-341', 1, now(), 'Självtest 341.');
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Utredning behöver ditt beslut: självtest 341 (b)', 'Ärende ' || a || '. Prov för 341.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'utredning269:' || a, 'riktning')
    returning id into q2;
    r := zeus_fraga_stada(500);
    if fel[14] is null and (select status from zeus_agarbeslut where id = q2) <> 'inaktuell' then
      fel[14] := 'en fråga för ett ärende hos zeus med en misslyckad utredning (under gränsen 2) stod kvar';
    end if;
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:utredning_b2',
      'rubrik', 'Självtest 341: två misslyckade, fall b', 'ansvarig', 'zeus'));
    insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, avslutad_at, utfall)
    values (a, 1, 'misslyckad', 'anthropic', 'prov-341', 1, now(), 'Självtest 341.'),
           (a, 2, 'misslyckad', 'anthropic', 'prov-341', 1, now(), 'Självtest 341.');
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Utredning behöver ditt beslut: självtest 341 (b2)', 'Ärende ' || a || '. Prov för 341.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'utredning269:' || a, 'riktning')
    returning id into q2;
    r := zeus_fraga_stada(500);
    if fel[14] is null and (select status from zeus_agarbeslut where id = q2) <> 'vantar' then
      fel[14] := 'fall (b): frågan för ett ärende med två misslyckade utredningar blev inaktuell: '
                 || coalesce((select resultat from zeus_agarbeslut where id = q2), '');
    end if;
    -- Nyckelfrågan (granskningen M1, M2): ärendet hos ägaren, kategori nyckel. Utan en anropbar modell med färskt
    -- skriva-kvitto i zeus står frågan kvar; med en blir den inaktuell och ärendet går tillbaka till zeus.
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:nyckel',
      'rubrik', 'Självtest 341: nyckel', 'ansvarig', 'agaren',
      'nasta_atgard', 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.'));
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Utredning behöver ditt beslut: självtest 341 nyckel', 'Ärende ' || a || '. Prov för 341.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'utredning269:' || a, 'nyckel')
    returning id into q3;
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set status = 'fel_nyckel'
     where workspace_id = (select id from zeus_workspaces where slug = 'zeus') and aktiv and status not in ('fel_nyckel', 'saldo_slut');
    perform set_config('zeus.secret_fn', '', true);
    r := zeus_fraga_stada(500);
    if fel[14] is null and (select status from zeus_agarbeslut where id = q3) <> 'vantar' then
      fel[14] := 'en nyckelfråga blev inaktuell utan någon anropbar modell: ' || coalesce((select resultat from zeus_agarbeslut where id = q3), '');
    end if;
    -- En fungerande nyckel utan kvitto räcker inte (orsaken är modellvalet, inte nyckeln).
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
           tillatna_leverantorer = array(select distinct y from unnest(tillatna_leverantorer || array['anthropic', 'openai']) y)
     where slug = 'zeus';
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), w.id, kk.kind, 'selftest 341', gen_random_uuid(), 'xxxx', 'fungerar'
      from zeus_workspaces w cross join unnest(array['anthropic', 'openai']) kk(kind) where w.slug = 'zeus';
    perform set_config('zeus.secret_fn', '', true);
    r := zeus_fraga_stada(500);
    if fel[14] is null and (select status from zeus_agarbeslut where id = q3) <> 'vantar' then
      fel[14] := 'en nyckelfråga blev inaktuell med bara en nyckel utan kvitto';
    end if;
    perform zeus_testhjalp_modellbevis_279('zeus');
    r := zeus_fraga_stada(500);
    if fel[14] is null and (select resultat from zeus_agarbeslut where id = q3) not like 'Inaktuell (341, nyckel_utredning): En modell går att anropa för utredningen i arbetsytan zeus (%' then
      fel[14] := 'en nyckelfråga med en anropbar modell: ' || coalesce((select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q3), '')
                 || ' kandidater ' || (select count(*) from zeus_modell_ranking('zeus', 'skriva', true) x where x.eligible);
    elsif fel[14] is null and ((select ansvarig from zeus_arende where id = a) <> 'zeus'
                               or (select nasta_atgard from zeus_arende where id = a) not like 'Utreds igen (341)%'
                               or not exists (select 1 from agent_events where event_type = 'halsa_arende_tillbaka' and data ->> 'arende' = a::text)) then
      fel[14] := 'ärendet bakom nyckelfrågan gick inte tillbaka till zeus med en loggrad';
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[14] := coalesce(fel[14], sqlerrm); end if;
  end;

  -- 15
  begin
    begin
      insert into zeus_fraga_giltighet (producent, funktion, beskrivning) values ('prov_fel', 'zeus_halsa_rubrik(text)', 'Prov för 341.');
      fel[15] := 'en funktion (text) -> text godtogs';
    exception when others then
      if sqlerrm not like '%ska ta en uuid och returnera text%' then fel[15] := sqlerrm; end if;
    end;
    create function pg_temp.selftest_halsa_kastar(p uuid) returns text language plpgsql as $f$
    begin raise exception 'självtest 341: producenten felar'; end $f$;
    insert into zeus_fraga_giltighet (producent, ordning, funktion, beskrivning)
    -- to_regprocedure slås upp vid körning: en literal '...'::regprocedure blir ett fast oid i den sparade planen och
    -- pekar vid nästa anrop i samma session på en återrullad funktion (torrkörningen 2026-11-20 anropar självtestet två
    -- gånger i samma transaktion: 15/15 och sedan 14/15).
    values ('prov_kastar', 1, to_regprocedure('pg_temp.selftest_halsa_kastar(uuid)'), 'Prov för 341.');
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest_halsa', 'signatur', 'prov341:kastar',
      'rubrik', 'Självtest 341: kastar', 'ansvarig', 'claude'));
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, kategori)
    values ('ovrigt', 'Utredning behöver ditt beslut: självtest 341 kastar', 'Ärende ' || a || '. Prov för 341.', 'Ditt beslut sparas.',
            'Inget händer.', 'zeus', 'vantar', 'utredning269:' || a, 'nyckel')
    returning id into q3;
    n := (select count(*) from agent_events where event_type = 'halsa_fel');
    r := zeus_fraga_stada(500);
    if fel[15] is null and (select status from zeus_agarbeslut where id = q3) <> 'inaktuell' then
      fel[15] := 'en producent som felar stoppade de andra';
    elsif fel[15] is null and (select count(*) from agent_events where event_type = 'halsa_fel'
                                 and data ->> 'producent' = 'prov_kastar' and data ->> 'fraga' = q3::text) <> 1 then
      fel[15] := 'felet loggades inte';
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[15] := coalesce(fel[15], sqlerrm); end if;
  end;

  for i in 1 .. 15 loop
    test := namn[i]; ok := fel[i] is null; detalj := coalesce(fel[i], 'ok');
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_halsa_341() from public, anon, authenticated, service_role;

-- ================================================================ efterkontroll: självtestet ska vara grönt
do $efter341$
declare
  st record;
begin
  select count(*) as alla, count(*) filter (where ok) as gron,
         string_agg(case when not ok then test || ': ' || detalj end, ' | ') as roda
    into st from zeus_selftest_halsa_341();
  if st.alla <> 15 or st.gron <> 15 then
    raise exception '341: självtestet är % av %: %', st.gron, st.alla, st.roda;
  end if;
end $efter341$;
