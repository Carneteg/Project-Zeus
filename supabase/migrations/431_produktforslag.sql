-- 431: produktförslagsfasens datamodell, bakom spärr (idékö 45; Tobias 2026-12-08 08:14 "bra då tar vi från skiss till
-- att implementera det i zeus"; plan docs/zeus/PRODUKTFORSLAGSFAS.md, PR #1433).
--
-- Fasen: efter idé och styrelse, före byggplan, föreslår Zeus hur produkten ser ut och fungerar (projektledaren, EM och
-- designern), och ägaren svarar Godkänn, Ändra eller Nej. 431 lägger bara grunden. Ingen väg i kedjan läser den ännu:
-- 433 kopplar in den (förslag före nästa plan i alla projekt, även Vatten, Pant och Elpriskollen; förslagets ja ersätter
-- 408:s plan-ja) och kräver Tobias ja. Kommandobryggans vy läser tabellerna här.
--
-- 431 gör, och inget annat:
--   1. Inställningen produktforslag.aktiv (bool, false). Så länge den är av nekar zeus_produktforslag_skapa_431 ett nytt
--      förslag och zeus_produktforslag_fraga_431 en ny fråga, så inget förslag eller ingen fråga kan uppstå.
--   2. zeus_produktforslag: ett förslag per version och projekt. Vad (10–600 tecken), för vem (3–300), 1–5 funktioner,
--      0–5 saker som inte ingår, 1–5 mätbara krav ({text, matt}: när produkten är klar och om den lönar sig), 0–5 ytor
--      ({yta, mockup}), teamets rader (pm, em, designer; högst en var), kostnad i kr och tid i dagar. Status forslag,
--      andring (ägaren bad om ändring), godkand, avslagen, ersatt. Högst ett förslag i forslag och ett godkänt per projekt.
--      En ny version ersätter ett öppet förslag eller en ändringsbegäran; ett godkänt förslag står kvar tills en ny version
--      godkänns. andringar är skillnaden mot förra versionen (lagt_till, borttaget, andrat), räknad av databasen.
--   3. zeus_produktforslag_fraga: Zeus fråga till ägaren när något är oklart eller går emot ägarens ord (inget tak i
--      fasen, Tobias 08:07). Ett besvarat ämne per projekt frågas aldrig igen: en ny fråga om samma ämne ger det sparade
--      svaret. Ett svar på en fråga med avsiktsnyckel sparas också som ägarens avsikt (265, zeus_avsikt_spara).
--   4. zeus_agarnotis: notiser i projektet till ägaren (förslag klart, fråga, uppgift klar). 431 skriver förslag och
--      fråga; 433 skriver uppgift klar.
--   5. Ägarens tre vägar (bara ägarens session, zeus_agarens_session): zeus_produktforslag_svara (godkann, andra, nej),
--      zeus_produktforslag_fraga_svara och zeus_agarnotis_last. Svaren sparas på förslaget och frågan (beslut i projektet)
--      och loggas i agent_events. Godkänn kräver att förslagets frågor är besvarade.
--   6. RLS: tabellerna läses bara av ägaren (is_admin), som 265. Ingen API-roll skriver; bara funktionerna här skriver,
--      och inget raderas (vakt).
--   7. zeus_selftest_produktforslag_431(): sju prov, rullas tillbaka.
-- Rör inte byggkedjan, planerna, ägarkorten, budget eller mandat. Inga cron-jobb. Inget befintligt ersätts.
-- Advisors: tre nya security definer-funktioner som authenticated får köra (ägarens vägar) ger 169 -> 172 varningar.
-- Kräver: board_projects, agent_events, zeus_installningar (038), zeus_agarens_session (237/253/408), is_admin,
-- zeus_projekt_avsikt och zeus_avsikt_spara (265).
-- Självtest: select * from zeus_selftest_produktforslag_431();
-- Återställning: supabase/rollback/431_produktforslag.sql. Prov: tests/test_migration_431.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll431$
begin
  if to_regclass('public.zeus_produktforslag') is not null
     or to_regprocedure('public.zeus_selftest_produktforslag_431()') is not null then
    raise exception '431: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_produktforslag_fraga') is not null or to_regclass('public.zeus_agarnotis') is not null then
    raise exception '431: en tabell med samma namn finns redan. Ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_agarens_session()') is null or to_regprocedure('public.is_admin()') is null
     or to_regprocedure('public.zeus_avsikt_spara(uuid,text,text,text,text,text,uuid,uuid)') is null
     or to_regprocedure('public.zeus_installning(text)') is null
     or to_regclass('public.zeus_installningar') is null or to_regclass('public.board_projects') is null
     or to_regclass('public.agent_events') is null then
    raise exception '431 kräver zeus_agarens_session, is_admin, zeus_avsikt_spara (265), zeus_installning (038), board_projects och agent_events. Ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_installningar where nyckel = 'produktforslag.aktiv') then
    raise exception '431: inställningen produktforslag.aktiv finns redan. Ingenting ändrat.';
  end if;
end $kontroll431$;

-- ================================================================ 1. spärren
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('produktforslag.aktiv', 'false', 'false', 'bool', null, null, null, null,
   'Produktförslagsfasen (431, idékö 45, Tobias 2026-12-08): när den är på får Zeus lägga produktförslag och frågor till ägaren före byggplanen. Av: inget nytt förslag och ingen ny fråga. Vilka projekt som kräver ett godkänt förslag före planen avgörs av 433, som kräver Tobias ja.');

create function public.zeus_produktforslag_aktiv_431()
returns boolean
language sql
stable
set search_path = public
as $fn$
  select coalesce(zeus_installning('produktforslag.aktiv') = 'true'::jsonb, false)
$fn$;
revoke all on function public.zeus_produktforslag_aktiv_431() from public, anon, authenticated, service_role;

-- ================================================================ 2–4. tabellerna
create table zeus_produktforslag (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id),
  version int not null check (version >= 1),
  status text not null default 'forslag' check (status in ('forslag', 'andring', 'godkand', 'avslagen', 'ersatt')),
  vad text not null check (length(btrim(vad)) between 10 and 600),
  for_vem text not null check (length(btrim(for_vem)) between 3 and 300),
  funktioner jsonb not null check (jsonb_typeof(funktioner) = 'array' and jsonb_array_length(funktioner) between 1 and 5),
  ingar_inte jsonb not null default '[]' check (jsonb_typeof(ingar_inte) = 'array' and jsonb_array_length(ingar_inte) <= 5),
  krav jsonb not null check (jsonb_typeof(krav) = 'array' and jsonb_array_length(krav) between 1 and 5),
  ytor jsonb not null default '[]' check (jsonb_typeof(ytor) = 'array' and jsonb_array_length(ytor) <= 5),
  team jsonb not null default '[]' check (jsonb_typeof(team) = 'array' and jsonb_array_length(team) <= 3),
  kostnad_sek numeric check (kostnad_sek is null or (kostnad_sek >= 0 and kostnad_sek < 'NaN'::numeric)),
  tid_dagar int check (tid_dagar is null or tid_dagar between 0 and 365),
  andringar jsonb not null default '{}' check (jsonb_typeof(andringar) = 'object'),
  agarens_svar text check (agarens_svar in ('godkann', 'andra', 'nej')),
  agarens_kommentar text check (agarens_kommentar is null or length(btrim(agarens_kommentar)) between 1 and 1000),
  besvarad_at timestamptz,
  skapad_at timestamptz not null default now(),
  ersatt_at timestamptz,
  unique (project_id, version),
  check ((status = 'ersatt') = (ersatt_at is not null)),
  check ((agarens_svar is null) = (besvarad_at is null))
);
create unique index zeus_produktforslag_ett_oppet on zeus_produktforslag (project_id) where status = 'forslag';
create unique index zeus_produktforslag_ett_godkant on zeus_produktforslag (project_id) where status = 'godkand';
comment on table zeus_produktforslag is
  'Produktförslag per projekt och version (431): vad, för vem, högst 5 funktioner och 5 mätbara krav, ytor, teamets rader och ägarens svar. Skrivs bara av 431:s funktioner.';

create table zeus_produktforslag_fraga (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id),
  forslag_id uuid references zeus_produktforslag(id),
  amne text not null check (amne ~ '^[a-z0-9_]{3,60}$'),
  fraga text not null check (length(btrim(fraga)) between 10 and 600),
  varfor text check (varfor is null or length(btrim(varfor)) between 3 and 600),
  avsikt_nyckel text,
  svar text check (svar is null or length(btrim(svar)) between 1 and 1000),
  svarad_at timestamptz,
  skapad_at timestamptz not null default now(),
  check ((svar is null) = (svarad_at is null))
);
create unique index zeus_produktforslag_fraga_ett_amne on zeus_produktforslag_fraga (project_id, amne);
comment on table zeus_produktforslag_fraga is
  'Zeus frågor till ägaren i produktförslagsfasen (431). Ett ämne per projekt: ett besvarat ämne frågas aldrig igen.';

create table zeus_agarnotis (
  id uuid primary key default gen_random_uuid(),
  project_id uuid references board_projects(id),
  typ text not null check (typ in ('forslag_klart', 'fraga', 'uppgift_klar')),
  text text not null check (length(btrim(text)) between 3 and 300),
  ref_id uuid,
  skapad_at timestamptz not null default now(),
  last_at timestamptz
);
create index zeus_agarnotis_olasta on zeus_agarnotis (skapad_at desc) where last_at is null;
comment on table zeus_agarnotis is
  'Notiser i projektet till ägaren (431): förslag klart, fråga, uppgift klar. Ägaren markerar dem lästa.';

-- Bara 431:s funktioner skriver (markören zeus.produktforslag_fn), och inget raderas.
create function public.zeus_produktforslag_vakt_431()
returns trigger
language plpgsql
set search_path = public
as $fn$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: produktförslag, frågor och notiser raderas inte (431)' using errcode = 'check_violation';
  end if;
  if coalesce(current_setting('zeus.produktforslag_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av 431:s funktioner', tg_table_name using errcode = 'check_violation';
  end if;
  return new;
end $fn$;
revoke all on function public.zeus_produktforslag_vakt_431() from public, anon, authenticated, service_role;

do $rls431$
declare t text;
begin
  foreach t in array array['zeus_produktforslag', 'zeus_produktforslag_fraga', 'zeus_agarnotis'] loop
    execute format('create trigger %I before insert or update or delete on %I for each row execute function public.zeus_produktforslag_vakt_431()',
                   t || '_vakt_431', t);
    execute format('alter table %I enable row level security', t);
    execute format('create policy %I on %I for select to authenticated using (public.is_admin())', t || '_agaren_laser', t);
    execute format('revoke all on %I from public, anon, authenticated, service_role', t);
    execute format('grant select on %I to authenticated', t);
  end loop;
end $rls431$;

-- ================================================================ skillnaden mellan två versioner
-- Listor jämförs per element (krav och ytor per text/yta), enkla fält som ändrat. Ingen tidigare version ger {}.
create function public.zeus_produktforslag_skillnad_431(p_fore zeus_produktforslag, p_ny zeus_produktforslag)
returns jsonb
language plpgsql
immutable
set search_path = public
as $fn$
declare
  falt text;
  a jsonb;
  b jsonb;
  tillagt jsonb := '[]';
  borta jsonb := '[]';
  andrat jsonb := '[]';
begin
  if p_fore.id is null then
    return '{}'::jsonb;
  end if;
  foreach falt in array array['funktioner', 'ingar_inte', 'krav', 'ytor', 'team'] loop
    a := (select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object'
                                         then coalesce(e ->> 'text', e ->> 'yta', e ->> 'roll', e::text) else e #>> '{}' end), '[]')
            from jsonb_array_elements(to_jsonb(p_fore) -> falt) e);
    b := (select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object'
                                         then coalesce(e ->> 'text', e ->> 'yta', e ->> 'roll', e::text) else e #>> '{}' end), '[]')
            from jsonb_array_elements(to_jsonb(p_ny) -> falt) e);
    tillagt := tillagt || (select coalesce(jsonb_agg(jsonb_build_object('falt', falt, 'text', x)), '[]')
                             from jsonb_array_elements_text(b) x where not a ? x);
    borta := borta || (select coalesce(jsonb_agg(jsonb_build_object('falt', falt, 'text', x)), '[]')
                         from jsonb_array_elements_text(a) x where not b ? x);
    if (to_jsonb(p_fore) -> falt) is distinct from (to_jsonb(p_ny) -> falt) and a = b then
      andrat := andrat || to_jsonb(falt);
    end if;
  end loop;
  foreach falt in array array['vad', 'for_vem', 'kostnad_sek', 'tid_dagar'] loop
    if (to_jsonb(p_fore) -> falt) is distinct from (to_jsonb(p_ny) -> falt) then
      andrat := andrat || to_jsonb(falt);
    end if;
  end loop;
  return jsonb_build_object('fran_version', p_fore.version, 'lagt_till', tillagt, 'borttaget', borta, 'andrat', andrat);
end $fn$;
revoke all on function public.zeus_produktforslag_skillnad_431(zeus_produktforslag, zeus_produktforslag) from public, anon, authenticated, service_role;

-- ================================================================ Zeus lägger ett förslag (ingen API-roll; 433 anropar)
-- p jsonb: {vad, for_vem, funktioner[], ingar_inte[], krav[{text, matt}], ytor[{yta, mockup}], team[{roll, rad}],
-- kostnad_sek, tid_dagar}. Returnerar förslagets id.
create function public.zeus_produktforslag_skapa_431(p_projekt uuid, p jsonb)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  fore zeus_produktforslag;
  ny zeus_produktforslag;
  e jsonb;
begin
  if not zeus_produktforslag_aktiv_431() then
    raise exception 'zeus_spärr: produktförslagsfasen är av (produktforslag.aktiv, 431)';
  end if;
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'zeus_spärr: förslaget är ett objekt (431)';
  end if;
  if not exists (select 1 from board_projects where id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  for e in select x from jsonb_array_elements(coalesce(p -> 'funktioner', '[]') || coalesce(p -> 'ingar_inte', '[]')) x loop
    if jsonb_typeof(e) <> 'string' or length(btrim(e #>> '{}')) not between 3 and 200 then
      raise exception 'zeus_spärr: en funktion eller något som inte ingår är en text på 3–200 tecken (431)';
    end if;
  end loop;
  for e in select x from jsonb_array_elements(coalesce(p -> 'krav', '[]')) x loop
    if jsonb_typeof(e) <> 'object' or length(btrim(coalesce(e ->> 'text', ''))) not between 3 and 200
       or length(btrim(coalesce(e ->> 'matt', ''))) not between 3 and 200 then
      raise exception 'zeus_spärr: ett krav har text och hur det mäts (3–200 tecken var) (431)';
    end if;
  end loop;
  for e in select x from jsonb_array_elements(coalesce(p -> 'ytor', '[]')) x loop
    if jsonb_typeof(e) <> 'object' or length(btrim(coalesce(e ->> 'yta', ''))) not between 2 and 80
       or (e ? 'mockup' and (coalesce(e ->> 'mockup', '') !~ '^https://\S{4,}$' or length(e ->> 'mockup') > 400)) then
      raise exception 'zeus_spärr: en yta har namn (2–80 tecken) och eventuellt en https-länk till mockupen (431)';
    end if;
  end loop;
  for e in select x from jsonb_array_elements(coalesce(p -> 'team', '[]')) x loop
    if jsonb_typeof(e) <> 'object' or coalesce(e ->> 'roll', '') not in ('pm', 'em', 'designer')
       or length(btrim(coalesce(e ->> 'rad', ''))) not between 3 and 300 then
      raise exception 'zeus_spärr: teamets rad är {roll: pm, em eller designer, rad: 3–300 tecken} (431)';
    end if;
  end loop;
  if (select count(distinct x ->> 'roll') <> count(*) from jsonb_array_elements(coalesce(p -> 'team', '[]')) x) then
    raise exception 'zeus_spärr: högst en rad per roll (431)';
  end if;

  perform pg_advisory_xact_lock(4310, hashtext(p_projekt::text));
  -- Skillnaden räknas mot den senaste versionen som inte fick nej: ett avslaget förslag är ingen bas.
  select * into fore from zeus_produktforslag
   where project_id = p_projekt and status <> 'avslagen' order by version desc limit 1;
  perform set_config('zeus.produktforslag_fn', '1', true);
  update zeus_produktforslag set status = 'ersatt', ersatt_at = now()
   where project_id = p_projekt and status in ('forslag', 'andring');
  insert into zeus_produktforslag (project_id, version, vad, for_vem, funktioner, ingar_inte, krav, ytor, team,
                                   kostnad_sek, tid_dagar)
  values (p_projekt,
          coalesce((select max(version) from zeus_produktforslag where project_id = p_projekt), 0) + 1,
          btrim(coalesce(p ->> 'vad', '')), btrim(coalesce(p ->> 'for_vem', '')),
          coalesce(p -> 'funktioner', '[]'), coalesce(p -> 'ingar_inte', '[]'), coalesce(p -> 'krav', '[]'),
          coalesce(p -> 'ytor', '[]'), coalesce(p -> 'team', '[]'),
          (p ->> 'kostnad_sek')::numeric, (p ->> 'tid_dagar')::int)
  returning * into ny;
  update zeus_produktforslag set andringar = zeus_produktforslag_skillnad_431(fore, ny) where id = ny.id;
  insert into zeus_agarnotis (project_id, typ, text, ref_id)
  values (p_projekt, 'forslag_klart',
          'Produktförslag version ' || ny.version || ' väntar på ditt svar: ' || left(ny.vad, 200), ny.id);
  perform set_config('zeus.produktforslag_fn', '', true);
  insert into agent_events (event_type, data)
  values ('produktforslag_lagt_431', jsonb_build_object('project_id', p_projekt, 'forslag_id', ny.id, 'version', ny.version));
  return ny.id;
end $fn$;
revoke all on function public.zeus_produktforslag_skapa_431(uuid, jsonb) from public, anon, authenticated, service_role;

-- ================================================================ Zeus frågar (ingen API-roll; 433 anropar)
-- Ett ämne som redan är besvarat i projektet frågas inte igen: då returneras den besvarade frågans id.
create function public.zeus_produktforslag_fraga_431(p_projekt uuid, p_forslag uuid, p_amne text, p_fraga text,
                                                     p_varfor text default null, p_avsikt_nyckel text default null)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  f zeus_produktforslag_fraga;
begin
  if not zeus_produktforslag_aktiv_431() then
    raise exception 'zeus_spärr: produktförslagsfasen är av (produktforslag.aktiv, 431)';
  end if;
  if not exists (select 1 from board_projects where id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if p_forslag is not null and not exists (select 1 from zeus_produktforslag where id = p_forslag and project_id = p_projekt) then
    raise exception 'zeus_spärr: förslaget hör inte till projektet (431)';
  end if;
  if p_avsikt_nyckel is not null and p_avsikt_nyckel not in (select nyckel from zeus_avsikt_nycklar()) then
    raise exception 'zeus_spärr: okänd avsiktsnyckel % (265)', p_avsikt_nyckel;
  end if;
  perform pg_advisory_xact_lock(4311, hashtext(p_projekt::text || ':' || coalesce(p_amne, '')));
  select * into f from zeus_produktforslag_fraga where project_id = p_projekt and amne = p_amne;
  if f.id is not null then
    return f.id;  -- redan frågat (besvarat eller öppet): ingen ny fråga
  end if;
  perform set_config('zeus.produktforslag_fn', '1', true);
  insert into zeus_produktforslag_fraga (project_id, forslag_id, amne, fraga, varfor, avsikt_nyckel)
  values (p_projekt, p_forslag, p_amne, btrim(coalesce(p_fraga, '')), nullif(btrim(coalesce(p_varfor, '')), ''), p_avsikt_nyckel)
  returning * into f;
  insert into zeus_agarnotis (project_id, typ, text, ref_id)
  values (p_projekt, 'fraga', 'Zeus har en fråga: ' || left(f.fraga, 260), f.id);
  perform set_config('zeus.produktforslag_fn', '', true);
  return f.id;
end $fn$;
revoke all on function public.zeus_produktforslag_fraga_431(uuid, uuid, text, text, text, text) from public, anon, authenticated, service_role;

-- ================================================================ ägarens svar (kärnan; prövas i självtestet)
create function public.zeus_produktforslag_svara_431(p_forslag uuid, p_svar text, p_kommentar text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  f zeus_produktforslag;
  v_status text;
begin
  select * into f from zeus_produktforslag where id = p_forslag for update;
  if f.id is null then
    raise exception 'zeus_spärr: förslaget finns inte (431)';
  end if;
  if f.status <> 'forslag' then
    raise exception 'zeus_spärr: förslaget är redan besvarat eller ersatt (%, 431)', f.status;
  end if;
  if p_svar is null or p_svar not in ('godkann', 'andra', 'nej') then
    raise exception 'zeus_spärr: svaret är godkann, andra eller nej (431)';
  end if;
  if p_svar = 'andra' and length(btrim(coalesce(p_kommentar, ''))) not between 3 and 1000 then
    raise exception 'zeus_spärr: skriv vad som ska ändras (3–1 000 tecken) (431)';
  end if;
  -- Alla projektets obesvarade frågor räknas, också en som ställdes på en tidigare version eller utan förslag
  -- (ett ämne frågas bara en gång per projekt, så frågan pekar på versionen där den ställdes).
  if p_svar = 'godkann' and exists (select 1 from zeus_produktforslag_fraga q
                                     where q.project_id = f.project_id and q.svar is null) then
    raise exception 'zeus_spärr: svara på projektets frågor innan du godkänner (431)';
  end if;
  v_status := case p_svar when 'godkann' then 'godkand' when 'andra' then 'andring' else 'avslagen' end;
  perform set_config('zeus.produktforslag_fn', '1', true);
  if p_svar = 'godkann' then
    update zeus_produktforslag set status = 'ersatt', ersatt_at = now()
     where project_id = f.project_id and status = 'godkand';
  end if;
  update zeus_produktforslag
     set status = v_status, agarens_svar = p_svar, besvarad_at = now(),
         agarens_kommentar = nullif(btrim(coalesce(p_kommentar, '')), '')
   where id = f.id;
  update zeus_agarnotis set last_at = now() where ref_id = f.id and last_at is null;
  perform set_config('zeus.produktforslag_fn', '', true);
  insert into agent_events (event_type, data)
  values ('produktforslag_besvarat_431', jsonb_build_object('project_id', f.project_id, 'forslag_id', f.id,
                                                            'version', f.version, 'svar', p_svar));
  return jsonb_build_object('forslag_id', f.id, 'version', f.version, 'status', v_status);
end $fn$;
revoke all on function public.zeus_produktforslag_svara_431(uuid, text, text) from public, anon, authenticated, service_role;

create function public.zeus_produktforslag_fraga_svara_431(p_fraga uuid, p_svar text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  q zeus_produktforslag_fraga;
  v_svar text := btrim(coalesce(p_svar, ''));
  v_avsikt uuid;
begin
  select * into q from zeus_produktforslag_fraga where id = p_fraga for update;
  if q.id is null then
    raise exception 'zeus_spärr: frågan finns inte (431)';
  end if;
  if q.svar is not null then
    raise exception 'zeus_spärr: frågan är redan besvarad (431)';
  end if;
  if length(v_svar) not between 1 and 1000 then
    raise exception 'zeus_spärr: svaret är 1–1 000 tecken (431)';
  end if;
  perform set_config('zeus.produktforslag_fn', '1', true);
  update zeus_produktforslag_fraga set svar = v_svar, svarad_at = now() where id = q.id;
  update zeus_agarnotis set last_at = now() where ref_id = q.id and last_at is null;
  perform set_config('zeus.produktforslag_fn', '', true);
  -- Ett svar på en fråga med avsiktsnyckel är ägarens ord och blir avsikt (265). 265 nekar ett värde med "förslag";
  -- då står svaret bara på frågan.
  if q.avsikt_nyckel is not null and v_svar !~* '\mförslag' then
    v_avsikt := zeus_avsikt_spara(q.project_id, q.avsikt_nyckel, v_svar, 'agaren',
                                  'Tobias i produktförslaget ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')
                                  || ': ' || left(v_svar, 900));
  end if;
  insert into agent_events (event_type, data)
  values ('produktforslag_fraga_besvarad_431', jsonb_build_object('project_id', q.project_id, 'fraga_id', q.id,
                                                                  'amne', q.amne, 'avsikt_id', v_avsikt));
  return jsonb_build_object('fraga_id', q.id, 'amne', q.amne, 'avsikt_id', v_avsikt);
end $fn$;
revoke all on function public.zeus_produktforslag_fraga_svara_431(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ 5. ägarens vägar (Kommandobryggan)
create function public.zeus_produktforslag_svara(p_forslag uuid, p_svar text, p_kommentar text default null)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren svarar på ett produktförslag (431)';
  end if;
  return zeus_produktforslag_svara_431(p_forslag, p_svar, p_kommentar);
end $fn$;
revoke all on function public.zeus_produktforslag_svara(uuid, text, text) from public, anon, service_role;
grant execute on function public.zeus_produktforslag_svara(uuid, text, text) to authenticated;

create function public.zeus_produktforslag_fraga_svara(p_fraga uuid, p_svar text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren svarar på Zeus fråga (431)';
  end if;
  return zeus_produktforslag_fraga_svara_431(p_fraga, p_svar);
end $fn$;
revoke all on function public.zeus_produktforslag_fraga_svara(uuid, text) from public, anon, service_role;
grant execute on function public.zeus_produktforslag_fraga_svara(uuid, text) to authenticated;

create function public.zeus_agarnotis_last(p_notis uuid default null)
returns int
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  n int;
begin
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren markerar sina notiser (431)';
  end if;
  perform set_config('zeus.produktforslag_fn', '1', true);
  update zeus_agarnotis set last_at = now() where last_at is null and (p_notis is null or id = p_notis);
  get diagnostics n = row_count;
  perform set_config('zeus.produktforslag_fn', '', true);
  return n;
end $fn$;
revoke all on function public.zeus_agarnotis_last(uuid) from public, anon, service_role;
grant execute on function public.zeus_agarnotis_last(uuid) to authenticated;

-- ================================================================ 7. självtestet (rullas tillbaka; ingen API-roll kör det)
create function public.zeus_selftest_produktforslag_431()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  namn text[] := array[
    '1. rättigheter: tabellerna läses bara av ägaren, ingen API-roll skriver; bara ägarens tre vägar körs av authenticated',
    '2. spärren: produktforslag.aktiv finns och är av; av nekar nytt förslag och ny fråga',
    '3. förslaget: giltigt förslag sparas med notis; fler än 5 krav, ett krav utan mått, två rader per roll och fel mockup-länk nekas',
    '4. versioner: en ny version ersätter det öppna förslaget och visar skillnaden (lagt till, borttaget, ändrat)',
    '5. svaren: ändra kräver text, godkänn kräver att projektets frågor är besvarade (även från förra versionen), ett besvarat förslag besvaras inte igen, ett nytt godkänt ersätter det gamla',
    '6. frågorna: samma ämne frågas inte igen; svaret sparas och blir avsikt när frågan har avsiktsnyckel',
    '7. vakten och ägarens session: direkt skrivning och radering nekas; ägarens vägar nekar utan ägarens session'];
  fel text[] := array_fill(null::text, array[7]);
  rulla constant text := 'zeus_selftest_431_del';
  pid uuid;
  f1 uuid;
  f2 uuid;
  q1 uuid;
  q2 uuid;
  r jsonb;
  v text;
  giltig constant jsonb := '{"vad": "En sida med badplatsernas vatten i dag", "for_vem": "Badgäster i kommunen",
     "funktioner": ["Visa senaste prov", "Visa vattenstånd"], "ingar_inte": ["App"],
     "krav": [{"text": "Sidan visar tre platser", "matt": "Räkna platserna på sidan"}],
     "ytor": [{"yta": "hemsida", "mockup": "https://claude.ai/artifact/x"}],
     "team": [{"roll": "pm", "rad": "Två dagar, 40 kr"}, {"roll": "em", "rad": "Låg risk"}],
     "kostnad_sek": 40, "tid_dagar": 2}';
  n int;
begin
  -- 1
  begin
    if exists (select 1 from unnest(array['zeus_produktforslag', 'zeus_produktforslag_fraga', 'zeus_agarnotis']) t
                where not (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass)
                   or has_table_privilege('anon', 'public.' || t, 'select')
                   or has_table_privilege('authenticated', 'public.' || t, 'insert')
                   or has_table_privilege('authenticated', 'public.' || t, 'update')
                   or has_table_privilege('authenticated', 'public.' || t, 'delete')
                   or has_table_privilege('service_role', 'public.' || t, 'insert')
                   or not has_table_privilege('authenticated', 'public.' || t, 'select')) then
      fel[1] := 'en tabell saknar RLS eller har fel rättigheter';
    end if;
    if exists (select 1 from unnest(array['public.zeus_produktforslag_skapa_431(uuid,jsonb)',
                                          'public.zeus_produktforslag_fraga_431(uuid,uuid,text,text,text,text)',
                                          'public.zeus_produktforslag_svara_431(uuid,text,text)',
                                          'public.zeus_produktforslag_fraga_svara_431(uuid,text)',
                                          'public.zeus_produktforslag_aktiv_431()']) f
                where has_function_privilege('authenticated', f::regprocedure, 'execute')
                   or has_function_privilege('anon', f::regprocedure, 'execute')
                   or has_function_privilege('service_role', f::regprocedure, 'execute')) then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en intern funktion kan köras av en API-roll';
    end if;
    if exists (select 1 from unnest(array['public.zeus_produktforslag_svara(uuid,text,text)',
                                          'public.zeus_produktforslag_fraga_svara(uuid,text)',
                                          'public.zeus_agarnotis_last(uuid)']) f
                where not has_function_privilege('authenticated', f::regprocedure, 'execute')
                   or has_function_privilege('anon', f::regprocedure, 'execute')) then
      fel[1] := coalesce(fel[1] || '; ', '') || 'ägarens vägar har fel rättigheter';
    end if;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2
  begin
    if not exists (select 1 from zeus_installningar where nyckel = 'produktforslag.aktiv' and typ = 'bool'
                     and standard = 'false'::jsonb) then
      fel[2] := 'inställningen saknas eller har fel standard';
    end if;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 431', 'Fixtur för självtest 431. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 431.',
            'selftest-431-' || left(md5(random()::text), 6)) returning id into pid;
    update zeus_installningar set varde = 'false' where nyckel = 'produktforslag.aktiv';
    begin
      perform zeus_produktforslag_skapa_431(pid, giltig);
      fel[2] := coalesce(fel[2] || '; ', '') || 'ett förslag godtogs med spärren av';
    exception when others then
      if sqlerrm not like '%produktförslagsfasen är av%' then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform zeus_produktforslag_fraga_431(pid, null, 'intakt', 'Hur ska sidan tjäna pengar?');
      fel[2] := coalesce(fel[2] || '; ', '') || 'en fråga godtogs med spärren av';
    exception when others then
      if sqlerrm not like '%produktförslagsfasen är av%' then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm; end if;
    end;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
  end;

  -- 3 och 4
  begin
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 431', 'Fixtur för självtest 431. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 431.',
            'selftest-431-' || left(md5(random()::text), 6)) returning id into pid;
    update zeus_installningar set varde = 'true' where nyckel = 'produktforslag.aktiv';
    f1 := zeus_produktforslag_skapa_431(pid, giltig);
    if not exists (select 1 from zeus_produktforslag where id = f1 and version = 1 and status = 'forslag' and andringar = '{}')
       or not exists (select 1 from zeus_agarnotis where ref_id = f1 and typ = 'forslag_klart' and last_at is null) then
      fel[3] := 'förslaget eller notisen saknas';
    end if;
    foreach v in array array[
      jsonb_set(giltig, '{krav}', (select jsonb_agg(jsonb_build_object('text', 'Krav ' || i, 'matt', 'Mäts ' || i)) from generate_series(1, 6) i))::text,
      jsonb_set(giltig, '{krav}', '[{"text": "Lönsam"}]')::text,
      jsonb_set(giltig, '{team}', '[{"roll": "pm", "rad": "Rad ett"}, {"roll": "pm", "rad": "Rad två"}]')::text,
      jsonb_set(giltig, '{ytor}', '[{"yta": "hemsida", "mockup": "javascript:alert(1)"}]')::text,
      jsonb_set(giltig, '{funktioner}', '[]')::text] loop
      begin
        perform zeus_produktforslag_skapa_431(pid, v::jsonb);
        fel[3] := coalesce(fel[3] || '; ', '') || 'godtogs: ' || left(v, 80);
      exception when others then null;
      end;
    end loop;
    f2 := zeus_produktforslag_skapa_431(pid, jsonb_set(jsonb_set(giltig, '{funktioner}', '["Visa senaste prov", "Visa karta"]'),
                                                       '{vad}', '"En sida med badplatsernas vatten och karta"'));
    select andringar::text into v from zeus_produktforslag where id = f2;
    if not exists (select 1 from zeus_produktforslag where id = f1 and status = 'ersatt')
       or not exists (select 1 from zeus_produktforslag where id = f2 and version = 2 and status = 'forslag')
       or v not like '%"lagt_till": [{"falt": "funktioner", "text": "Visa karta"}]%'
       or v not like '%"borttaget": [{"falt": "funktioner", "text": "Visa vattenstånd"}]%'
       or v not like '%"andrat": ["vad"]%' then
      fel[4] := 'versionen eller skillnaden: ' || coalesce(v, 'null');
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); fel[4] := coalesce(fel[4], sqlerrm); end if;
  end;

  -- 5 och 6
  begin
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 431', 'Fixtur för självtest 431. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 431.',
            'selftest-431-' || left(md5(random()::text), 6)) returning id into pid;
    update zeus_installningar set varde = 'true' where nyckel = 'produktforslag.aktiv';
    f1 := zeus_produktforslag_skapa_431(pid, giltig);
    q1 := zeus_produktforslag_fraga_431(pid, f1, 'intaktsmodell', 'Ska sidan bara ha besökare nu eller tjäna pengar?',
                                        'Kravet på lönsamhet går inte att mäta utan intäkt', 'intaktsmodell');
    q2 := zeus_produktforslag_fraga_431(pid, f1, 'intaktsmodell', 'Samma fråga en gång till, med andra ord?');
    if q2 is distinct from q1 or (select count(*) from zeus_produktforslag_fraga where project_id = pid) <> 1
       or not exists (select 1 from zeus_agarnotis where ref_id = q1 and typ = 'fraga') then
      fel[6] := 'samma ämne gav en ny fråga eller ingen notis';
    end if;
    begin
      perform zeus_produktforslag_svara_431(f1, 'andra', '');
      fel[5] := 'ändra utan text godtogs';
    exception when others then null;
    end;
    begin
      perform zeus_produktforslag_svara_431(f1, 'godkann', null);
      fel[5] := coalesce(fel[5] || '; ', '') || 'godkänn med en obesvarad fråga godtogs';
    exception when others then null;
    end;
    -- En fråga på v1 hindrar godkänn av v2 (ägaren bad om ändring, Zeus lade v2 utan att frågan besvarats).
    perform zeus_produktforslag_svara_431(f1, 'andra', 'Lägg till en karta');
    f2 := zeus_produktforslag_skapa_431(pid, jsonb_set(giltig, '{tid_dagar}', '4'));
    begin
      perform zeus_produktforslag_svara_431(f2, 'godkann', null);
      fel[5] := coalesce(fel[5] || '; ', '') || 'godkänn av ny version med en obesvarad fråga från förra versionen godtogs';
    exception when others then
      if sqlerrm not like '%svara på projektets frågor%' then fel[5] := coalesce(fel[5] || '; ', '') || sqlerrm; end if;
    end;
    f1 := f2;
    r := zeus_produktforslag_fraga_svara_431(q1, 'Bara besökare nu, annonser senare');
    if r ->> 'avsikt_id' is null
       or not exists (select 1 from zeus_projekt_avsikt where project_id = pid and nyckel = 'intaktsmodell'
                        and status = 'gallande' and varde = 'Bara besökare nu, annonser senare' and kalla = 'agaren')
       or not exists (select 1 from zeus_agarnotis where ref_id = q1 and last_at is not null) then
      fel[6] := coalesce(fel[6] || '; ', '') || 'svaret blev inte avsikt eller notisen inte läst: ' || r::text;
    end if;
    q2 := zeus_produktforslag_fraga_431(pid, f1, 'intaktsmodell', 'Ska sidan bara ha besökare nu eller tjäna pengar?');
    if q2 is distinct from q1 or (select count(*) from zeus_produktforslag_fraga where project_id = pid) <> 1 then
      fel[6] := coalesce(fel[6] || '; ', '') || 'ett besvarat ämne frågades igen';
    end if;
    begin
      perform zeus_produktforslag_fraga_svara_431(q1, 'Ett annat svar');
      fel[6] := coalesce(fel[6] || '; ', '') || 'en besvarad fråga besvarades igen';
    exception when others then null;
    end;
    r := zeus_produktforslag_svara_431(f1, 'godkann', null);
    if r ->> 'status' <> 'godkand' then fel[5] := coalesce(fel[5] || '; ', '') || 'godkänn: ' || r::text; end if;
    begin
      perform zeus_produktforslag_svara_431(f1, 'nej', null);
      fel[5] := coalesce(fel[5] || '; ', '') || 'ett godkänt förslag besvarades igen';
    exception when others then null;
    end;
    f2 := zeus_produktforslag_skapa_431(pid, jsonb_set(giltig, '{tid_dagar}', '3'));
    if not exists (select 1 from zeus_produktforslag where id = f1 and status = 'godkand') then
      fel[5] := coalesce(fel[5] || '; ', '') || 'det godkända förslaget ersattes av ett obesvarat';
    end if;
    perform zeus_produktforslag_svara_431(f2, 'godkann', null);
    if not exists (select 1 from zeus_produktforslag where id = f1 and status = 'ersatt')
       or not exists (select 1 from zeus_produktforslag where id = f2 and status = 'godkand' and agarens_svar = 'godkann') then
      fel[5] := coalesce(fel[5] || '; ', '') || 'ett nytt godkänt ersatte inte det gamla';
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); fel[6] := coalesce(fel[6], sqlerrm); end if;
  end;

  -- 7
  begin
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 431', 'Fixtur för självtest 431. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 431.',
            'selftest-431-' || left(md5(random()::text), 6)) returning id into pid;
    update zeus_installningar set varde = 'true' where nyckel = 'produktforslag.aktiv';
    f1 := zeus_produktforslag_skapa_431(pid, giltig);
    perform set_config('zeus.produktforslag_fn', '', true);
    begin
      update zeus_produktforslag set status = 'godkand' where id = f1;
      fel[7] := 'direkt ändring godtogs';
    exception when check_violation then null;
    end;
    begin
      perform set_config('zeus.produktforslag_fn', '1', true);
      delete from zeus_agarnotis where ref_id = f1;
      fel[7] := coalesce(fel[7] || '; ', '') || 'radering godtogs';
    exception when check_violation then null;
    end;
    perform set_config('zeus.produktforslag_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    begin
      perform zeus_produktforslag_svara(f1, 'godkann');
      fel[7] := coalesce(fel[7] || '; ', '') || 'svar utan ägarens session godtogs';
    exception when others then
      if sqlerrm not like '%bara ägaren%' then fel[7] := coalesce(fel[7] || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform zeus_produktforslag_fraga_svara(gen_random_uuid(), 'Svar');
      fel[7] := coalesce(fel[7] || '; ', '') || 'frågesvar utan ägarens session godtogs';
    exception when others then
      if sqlerrm not like '%bara ägaren%' then fel[7] := coalesce(fel[7] || '; ', '') || sqlerrm; end if;
    end;
    begin
      n := zeus_agarnotis_last(null);
      fel[7] := coalesce(fel[7] || '; ', '') || 'notis läst utan ägarens session';
    exception when others then
      if sqlerrm not like '%bara ägaren%' then fel[7] := coalesce(fel[7] || '; ', '') || sqlerrm; end if;
    end;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
  end;
  perform set_config('zeus.produktforslag_fn', '', true);

  for n in 1 .. 7 loop
    test := namn[n];
    ok := fel[n] is null;
    detalj := coalesce(fel[n], 'ok');
    return next;
  end loop;
end $fn$;
revoke all on function public.zeus_selftest_produktforslag_431() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter431$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_produktforslag_431() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '431: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
  if (select varde from public.zeus_installningar where nyckel = 'produktforslag.aktiv') is distinct from 'false'::jsonb then
    raise exception '431: spärren är inte av efter självtestet.';
  end if;
end $efter431$;
