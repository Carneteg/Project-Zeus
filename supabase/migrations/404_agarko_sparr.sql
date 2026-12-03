-- 404: spärren mot tekniska frågor i ägarens kö.
-- Ägarkrav (Tobias 2026-12-03, ordagrant): "kör, bygg spärren direkt MEN det är ju otroligt viktigt att zeus klarar av
-- att lösa de tekniska problemen själv." Ansvarsfördelningen 2026-12-01 (AGARBESLUT.md): "zeus skall lösa blockers av
-- teknisk grund själv men affärsbeslut som skall eskaleras till mig"; kvar hos Tobias: pengar, nycklar och konton,
-- nödstopp, budgettak, radering av data, ändrade ägarbeslut och styrfilerna.
--
-- Läget i drift (läst med SELECT 2026-12-03 cirka 18 UTC, inget skrivet): 15 väntande rader i zeus_agarbeslut. 253:s
-- routning (zeus_beslut_regel) släppte igenom sju som tekniska till sin natur: sex projektpuls:avst (avstämning av
-- 0,18-0,31 kr som redan har förbrukats, klassade agaratgard genom kategorin pengar_ut) och två utredning269 (en
-- utredning som inte gav ett godkänt resultat, klassad affar genom kategorin riktning). En rad saknar bunt: planens
-- ja "Godkänn byggplanen" för vattenbygget (6d8f06ac).
--
-- 404 gör, och inget annat. Ingen befintlig funktion ersätts och ingen befintlig rad skrivs vid installationen.
--   1. zeus_agarko_klass: en rad per bunt-prefix (affar, agarundantag eller teknisk) med en motivering i en mening,
--      ansvarig part för ett tekniskt ärende, ett kostnadstak och om prefixets andra del är ett ärende. Prefixet är
--      buntens två första delar om de finns i tabellen (projektpuls:avst), annars den första (cockpit272).
--   2. Triggern zeus_agarbeslut_s_agarko_404 (BEFORE INSERT) och zeus_agarbeslut_s_agarko_upd_404 (BEFORE UPDATE till
--      vantar). Namnet sorterar efter 253:s zeus_agarbeslut_routning, så 253 har redan satt klass och kategori, och en
--      fråga som 253 har gjort till ett ärende (returnerar NULL) når aldrig 404. För en väntande rad med bunt:
--        affar och agarundantag: raden går in som förut.
--        teknisk och okänt prefix: raden går in med status omklassificerad (253:s status för det som inte är en fråga
--        till ägaren; Kommandobryggan och räknarna läser bara vantar), beslutsklass teknisk, och ett ärende i
--        zeus_arende (kalla agarko_sparr, signatur per bunt: en andra likadan rad räknar upp antal) hos prefixets
--        ansvariga part med källradens id, rubrik och bunt. insert ... returning ger fortfarande id. Ett okänt prefix
--        ger också ett ärende hos claude om att prefixet saknar klass.
--      Passerar alltid som förut, så att ett affärsbeslut aldrig försvinner: en rad utan bunt (planens ja och andra
--      producenter som 253 redan klassar), en kategori som är ägarens undantag (nyckel, konto, mandat, nödstopp,
--      budget över mandatet, C-listan och BK-B-kategorierna), en kostnad över prefixets tak (taket är 0 utom för
--      avstämningen av redan förbrukade småbelopp), en utredning vars ärende står hos ägaren, en rad som läggs in
--      inuti ett äldre självtest (anropsstacken har en ram zeus_selftest_*, mönstret från 355; självtesterna rullas
--      alltid tillbaka; också 253:s omslutningar av de äldre självtesterna är sådana ramar).
--   3. Svepet zeus_agarko_svep_404 (pg_cron minut 23 varje timme utom 01 och 02 UTC): ett ärende vars källa är avklarad
--      stängs som löst av Zeus (avstämningen är gjord, eller utredningens ärende är löst eller stängt).
--   4. Vyn zeus_tekniska_arenden_lage (security_invoker) per vecka och part: skapade av spärren, lösta av Zeus själv,
--      lösta av claude respektive codex, öppna äldre än 24 timmar, prefix utan klass och väntande ägarfrågor med ett
--      tekniskt prefix (ska vara 0). zeus_arende har ingen kolumn för vem som löste: Zeus räknas som lösare när
--      ansvarig är zeus eller utfallet börjar "Zeus"; claude och codex efter ansvarig vid stängningen.
-- Vattenbygget (6d8f06ac) är mitt i G0: baslinje, agarens_avsikt och planens ja (utan bunt) passerar oförändrat.
-- Rör inte 403:s funktioner (claude/tekniska-kort-auto, automatisk stängning av inaktuella kort).
-- Kräver 253 (routning och ärenden), 269 (utredningarna) och 401 (projektpulsen) i drift. Kontrollen överst stoppar
-- innan något ändras och prövar md5 för de två funktioner 404 bygger på.
-- Självtest: zeus_selftest_agarko_404(). Prov: tests/db/agarko_404.sh och .sql, tests/test_migration_404.py.
-- Återställning: supabase/rollback/404_agarko_sparr.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll404$
declare
  f text;
begin
  if to_regclass('public.zeus_agarko_klass') is not null
     or to_regprocedure('public.zeus_agarko_sparr_404()') is not null then
    raise exception '404: redan installerad';
  end if;
  foreach f in array array['public.zeus_arende_oppna(jsonb)', 'public.zeus_agarbeslut_routning()',
      'public.zeus_installning(text)', 'public.is_admin()', 'public.zeus_utredning_agarfraga_269(uuid)',
      'public.zeus_projektpuls_401()'] loop
    if to_regprocedure(f) is null then
      raise exception '404: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  -- 404 bygger på 253:s routning (den kör före och sätter klass och kategori) och på ärendets dedupning per källa och
  -- signatur. Har någon av dem ändrats stoppar installationen.
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_agarbeslut_routning()'::regprocedure)
       <> '5420bd72df9e139a8c6d9820d4ca0c5d' then
    raise exception '404: zeus_agarbeslut_routning har ändrats sedan 253; ingenting ändrat';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_arende_oppna(jsonb)'::regprocedure)
       <> '76969530552bfdca8846fd3af2d2e343' then
    raise exception '404: zeus_arende_oppna har ändrats sedan 253; ingenting ändrat';
  end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'public.zeus_agarbeslut'::regclass
                   and tgname = 'zeus_agarbeslut_routning' and not tgisinternal) then
    raise exception '404: 253:s routning saknas på zeus_agarbeslut; ingenting ändrat';
  end if;
  if exists (select 1 from pg_trigger where tgrelid = 'public.zeus_agarbeslut'::regclass and not tgisinternal
               and tgname like 'zeus\_agarbeslut\_s\_%') then
    raise exception '404: en annan trigger på zeus_agarbeslut har namnet zeus_agarbeslut_s_*; ingenting ändrat';
  end if;
  if position('''omklassificerad''' in (select pg_get_constraintdef(oid) from pg_constraint
        where conname = 'zeus_agarbeslut_status_check' and conrelid = 'public.zeus_agarbeslut'::regclass)) = 0 then
    raise exception '404: statusen omklassificerad saknas i zeus_agarbeslut; ingenting ändrat';
  end if;
  foreach f in array array['zeus_agarbeslut.bunt', 'zeus_agarbeslut.kategori', 'zeus_agarbeslut.beslutsklass',
      'zeus_agarbeslut.omklassificerad_at', 'zeus_agarbeslut.omklassificerad_skal', 'zeus_agarbeslut.kostnad_sek',
      'zeus_agarbeslut.project_id', 'zeus_vaxel_log.status'] loop
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = split_part(f, '.', 1)
                      and column_name = split_part(f, '.', 2)) then
      raise exception '404: kräver kolumnen %; ingenting ändrat', f;
    end if;
  end loop;
end
$kontroll404$;

-- ================================================================ 1. klasstabellen
create table public.zeus_agarko_klass (
  bunt_prefix text primary key check (bunt_prefix ~ '^[a-z0-9_-]{2,40}(:[a-z0-9_-]{2,40})?$'),
  klass text not null check (klass in ('affar', 'agarundantag', 'teknisk')),
  motivering text not null check (length(motivering) between 10 and 500),
  -- Part som får ärendet när prefixet är tekniskt.
  ansvarig text not null default 'claude' check (ansvarig in ('zeus', 'claude', 'codex')),
  -- En teknisk fråga med en kostnad över taket går till ägaren som förut (253: en kostnad är ett affärsbeslut).
  kostnad_tak_sek numeric not null default 0 check (kostnad_tak_sek >= 0 and kostnad_tak_sek <= 10),
  -- Buntens andra del är ett zeus_arende; står det ärendet hos ägaren går frågan till ägaren.
  agarens_arende boolean not null default false,
  nasta_atgard text check (nasta_atgard is null or length(nasta_atgard) between 10 and 1000),
  check (klass = 'teknisk' or (kostnad_tak_sek = 0 and not agarens_arende))
);
alter table public.zeus_agarko_klass enable row level security;
create policy zeus_agarko_klass_agaren_laser on public.zeus_agarko_klass for select to authenticated
  using (public.is_admin());
revoke all on public.zeus_agarko_klass from public, anon, authenticated, service_role;
grant select on public.zeus_agarko_klass to service_role;

insert into public.zeus_agarko_klass (bunt_prefix, klass, motivering, ansvarig, kostnad_tak_sek, agarens_arende, nasta_atgard) values
  -- affärsbeslut
  ('agarens_avsikt', 'affar', 'Ägarens avsikt med projektet (265, G0) är projektets mål och riktning.', 'claude', 0, false, null),
  ('baslinje', 'affar', 'Baslinjens Proceed eller Adjust (237) gör gapet till projektets målprofil, ett riktningsbeslut.', 'claude', 0, false, null),
  ('baslinjehinder270', 'affar', 'Osäker: hindret för baslinjen (270, 337) kan kräva ägarens underlag om efterfrågan, så det stannar hos ägaren.', 'claude', 0, false, null),
  ('budget400', 'affar', 'Planbudgeten (400) är en budgetfråga för projektet.', 'claude', 0, false, null),
  ('planera', 'affar', 'Milstolparna i planeringen (203) är projektets riktning (253:s regel 42).', 'claude', 0, false, null),
  ('tidsestimat', 'affar', 'Tid över gränsen för automatiskt godkännande (224) ligger över mandatet (253:s regel 55).', 'claude', 0, false, null),
  ('stopp339', 'affar', 'Osäker: frågan om en stoppad del (339) gäller om planen ska fortsätta utan delen, en ändrad omfattning.', 'claude', 0, false, null),
  ('skyddsregel', 'affar', 'En träff i skyddsreglerna (F36) frågar ägaren första gången (BK-B, 253:s regel 18).', 'claude', 0, false, null),
  ('import_merge_forsta', 'affar', 'Den första PR:en i ett importerat repo (240) når andra människor första gången (BK-B).', 'claude', 0, false, null),
  ('actions_kostnad', 'affar', 'Kostnaden för GitHub Actions är en tjänst med kostnad.', 'claude', 0, false, null),
  ('polymorphic-baslinje-aterstallning', 'affar', 'Att återställa ett projekts baslinje är ett riktningsbeslut.', 'claude', 0, false, null),
  ('projektpuls', 'affar', 'Osäker: reserv för projektpulsens frågor (401) som inte har en egen rad; hellre kvar hos ägaren.', 'claude', 0, false, null),
  ('projektpuls:tjanster', 'affar', 'Tjänster med kostnad per månad och konton för ett projekt (401) är ägarens beslut.', 'claude', 0, false, null),
  ('selftest343', 'affar', 'Fixtur i 343:s självtest som rullas tillbaka; passerar som förut.', 'claude', 0, false, null),
  ('selftest344', 'affar', 'Fixtur i 344:s självtest som rullas tillbaka; passerar som förut.', 'claude', 0, false, null),
  ('prov_366', 'affar', 'Fixtur i 366:s självtest som rullas tillbaka; passerar som förut.', 'claude', 0, false, null),
  -- ägarens undantag
  ('cockpit272', 'agarundantag', 'Osäker: skyddad merge av en C-listad PR (272); bunten skiljer inte styrfiler från tekniska rättningar.', 'claude', 0, false, null),
  ('gapsteg', 'agarundantag', 'Ett gapsteg som är ägarens (237): juridik, konton, live-data eller andra människor.', 'claude', 0, false, null),
  ('projekt_las_hinder', 'agarundantag', 'Importhindret (237): installera appen eller välja repo kräver ägarens konto.', 'claude', 0, false, null),
  ('import_merge', 'agarundantag', 'Osäker: PR i ett importerat repo (240) som ägaren mergar själv i sitt konto.', 'claude', 0, false, null),
  ('projektpuls:nyckelval', 'agarundantag', 'Vilken nyckel som gäller för ett projekts tjänst (401) är nycklar och konton.', 'claude', 0, false, null),
  ('takt_larm', 'agarundantag', 'Taktlarmet (252) gäller förbrukningen mot budgettaket.', 'claude', 0, false, null),
  ('merge695', 'agarundantag', 'Historisk enstaka fråga om ägarens merge (Codex, före 253).', 'claude', 0, false, null),
  ('merge698', 'agarundantag', 'Historisk enstaka fråga om ägarens merge (Codex, före 253).', 'claude', 0, false, null),
  ('merge701', 'agarundantag', 'Historisk enstaka fråga om ägarens merge (Codex, före 253).', 'claude', 0, false, null),
  ('qa703', 'agarundantag', 'Historisk enstaka fråga till ägaren om ett kvalitetsprov (Codex, före 253).', 'claude', 0, false, null),
  -- tekniskt
  ('utredning269', 'teknisk', 'En utredning av ett tekniskt stopp som inte gav ett godkänt resultat (269) rättas av claude, inte av ägaren.', 'claude', 0, true,
   'Läs ärendet i bunten och utredningarnas försök, rätta orsaken eller kör om; ärenden med nyckel eller budget går till ägaren som förut.'),
  ('projektpuls:avst', 'teknisk', 'Avstämningen av ett redan förbrukat småbelopp utan säkert kvitto (401) är bokföring, inget nytt pengabeslut.', 'claude', 10, false,
   'Stäm av anropet i bunten med zeus_avstamning_agare_401(anrop) (hela reservationen, den övre gränsen) eller med leverantörens exakta belopp.'),
  ('merge_vakt', 'teknisk', 'Mergelarmet är en teknisk händelse i efterhand (253:s regel 3).', 'claude', 0, false, null),
  ('ddl_vakt', 'teknisk', 'DDL-larmet är en teknisk händelse i efterhand (253:s regel 4).', 'claude', 0, false, null),
  ('forbedomning', 'teknisk', 'Förbedömningens stopp (samma fel, trappan, delning, routning) är tekniskt; budget och nyckel skyddas av kategorin.', 'claude', 0, false,
   'Utred felet, byt modell eller dela delen inom budgeten och kör ordern igen.'),
  ('korningstak', 'teknisk', 'Att köra en del igen inom orderns budget efter taket per körning är tekniskt; en kostnad går till ägaren.', 'claude', 0, false,
   'Kör delen igen inom orderns budget eller dela den; taket ändras inte.');

-- Klassen för en bunt: de två första delarna om de har en rad, annars den första. Null för en bunt utan rad.
create function public.zeus_agarko_prefix_404(p_bunt text)
returns text language sql stable set search_path = public, pg_temp as $$
  select coalesce(
    (select k.bunt_prefix from zeus_agarko_klass k
      where split_part(p_bunt, ':', 2) <> '' and k.bunt_prefix = split_part(p_bunt, ':', 1) || ':' || split_part(p_bunt, ':', 2)),
    (select k.bunt_prefix from zeus_agarko_klass k where k.bunt_prefix = split_part(p_bunt, ':', 1)))
$$;

-- Sant bara när anropsstacken har en ram för ett annat självtest än 404:s (mönstret från 355): de äldre självtesterna
-- prövar sina producenter med frågor som väntar och rullas alltid tillbaka.
create function public.zeus_agarko_i_sjalvtest_404(p_kontext text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select exists (
    select 1 from regexp_matches(coalesce(p_kontext, ''),
                                 '(?:^|\n)(?:PL/pgSQL function (?:public\.)?([a-z0-9_]+)\(|SQL function "([a-z0-9_]+)")', 'g') m
     where coalesce(m[1], m[2]) ~ '^zeus_(fore[0-9]+_)?selftest_' and coalesce(m[1], m[2]) <> 'zeus_selftest_agarko_404')
$$;

-- ================================================================ 2. spärren
-- Undantagen som alltid går till ägaren, vad prefixet än säger: ägarens undantag och BK-B (kategorin, som 253 eller
-- producenten har satt), en kostnad över prefixets tak (taket är 0 för ett okänt prefix) och en utredning vars ärende
-- står hos ägaren. Används av spärren och av vyn.
create function public.zeus_agarko_undantag_404(p_bunt text, p_kategori text, p_kostnad_sek numeric)
returns boolean language sql stable set search_path = public, pg_temp as $$
  select coalesce(p_kategori in ('nyckel', 'inloggning', 'konto', 'mandat', 'destruktiv_sql', 'nodstopp', 'skyddsandring',
                                 'c_lista', 'budget_over_mandat', 'takt_larm', 'nyckel_konto_mandat', 'importhinder',
                                 'projektstart', 'merge_agarens_ja', 'drift_agarens_ja', 'publicering', 'utskick',
                                 'pengar_in', 'annons', 'avtal', 'personuppgifter', 'kontakt', 'juridik', 'gapsteg',
                                 'import_forsta_merge'), false)
      or coalesce(p_kostnad_sek, 0) > coalesce((select k.kostnad_tak_sek from zeus_agarko_klass k
                                                 where k.bunt_prefix = zeus_agarko_prefix_404(p_bunt)), 0)
      or exists (select 1 from zeus_agarko_klass k join zeus_arende a on a.id::text = split_part(p_bunt, ':', 2)
                  where k.bunt_prefix = zeus_agarko_prefix_404(p_bunt) and k.agarens_arende and a.ansvarig = 'agaren')
$$;

create function public.zeus_agarko_sparr_404()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_prefix text;
  k zeus_agarko_klass;
  v_kontext text;
  v_okand boolean;
  v_forsta text;
  v_id uuid;
begin
  if new.status is distinct from 'vantar' or new.bunt is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'vantar' then
    return new;
  end if;
  get diagnostics v_kontext = pg_context;
  if zeus_agarko_i_sjalvtest_404(v_kontext) then
    return new;
  end if;
  v_prefix := zeus_agarko_prefix_404(new.bunt);
  if v_prefix is not null then
    select * into k from zeus_agarko_klass where bunt_prefix = v_prefix;
    if k.klass in ('affar', 'agarundantag') then
      return new;
    end if;
  end if;
  v_okand := v_prefix is null;
  if zeus_agarko_undantag_404(new.bunt, new.kategori, new.kostnad_sek) then
    return new;
  end if;

  v_forsta := split_part(new.bunt, ':', 1);
  new.status := 'omklassificerad';
  new.beslutsklass := 'teknisk';
  new.omklassificerad_at := now();
  new.omklassificerad_skal := left(case when v_okand
      then 'Teknisk enligt spärren 404: prefixet ' || v_forsta || ' saknar klass, så frågan blev ett ärende och ingen ägarfråga.'
      else 'Teknisk enligt spärren 404 (' || v_prefix || '): frågan blev ett ärende hos ' || k.ansvarig || ', ingen ägarfråga.'
    end, 500);
  v_id := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'agarko_sparr', 'signatur', left('agarko404:' || new.bunt, 200),
    'rubrik', left(new.rubrik, 200),
    'beskrivning', left(new.forklaring, 4000),
    'ansvarig', coalesce(k.ansvarig, 'claude'),
    'nasta_atgard', coalesce(k.nasta_atgard,
      'Lös frågan utan ägaren: ' || left(coalesce(new.rekommendation, new.vid_ja), 900)),
    'project_id', new.project_id, 'pr_nummer', new.pr_nummer, 'migration', new.migration,
    'underlag', jsonb_build_object('agarbeslut_id', new.id, 'bunt', new.bunt, 'prefix', coalesce(v_prefix, v_forsta),
                                   'klass', coalesce(k.klass, 'okand'), 'fragat_av', new.fragat_av,
                                   'kategori', new.kategori, 'kostnad_sek', new.kostnad_sek, 'kalla', 'spärren 404')));
  if v_okand then
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'agarko_sparr', 'signatur', left('agarko404:saknar_klass:' || v_forsta, 200),
      'rubrik', left('Bunt-prefixet ' || v_forsta || ' saknar klass i ägarens kö', 200),
      'beskrivning', left('En fråga till ägaren med bunten ' || new.bunt || ' (' || new.fragat_av || ') har ett prefix '
                          || 'som inte står i zeus_agarko_klass. Spärren behandlade den som teknisk (ärende '
                          || v_id || ').', 4000),
      'ansvarig', 'claude',
      'nasta_atgard', 'Klassa prefixet i zeus_agarko_klass genom en migration och i tests/test_migration_404.py.',
      'underlag', jsonb_build_object('prefix', v_forsta, 'agarbeslut_id', new.id, 'arende', v_id)));
  end if;
  return new;
end $$;

-- Namnet sorterar efter zeus_agarbeslut_routning (253) och före zeus_agarbeslut_svar_spara.
create trigger zeus_agarbeslut_s_agarko_404 before insert on public.zeus_agarbeslut
  for each row execute function public.zeus_agarko_sparr_404();
create trigger zeus_agarbeslut_s_agarko_upd_404 before update of status on public.zeus_agarbeslut
  for each row when (new.status = 'vantar' and old.status is distinct from 'vantar')
  execute function public.zeus_agarko_sparr_404();

-- ================================================================ 3. svepet
-- Stänger spärrens ärenden vars källa är avklarad, som löst av Zeus. Rör inga rader i zeus_agarbeslut.
create function public.zeus_agarko_svep_404()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_n integer;
begin
  update zeus_arende a
     set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
         utfall = left('Zeus svep 404: källan är avklarad ('
                       || case when a.underlag ->> 'prefix' = 'projektpuls:avst' then 'anropet är avstämt'
                               else 'utredningens ärende är avslutat' end || ').', 2000)
   where a.kalla = 'agarko_sparr' and a.status in ('oppen', 'pagar')
     and ((a.underlag ->> 'prefix' = 'projektpuls:avst'
           and not exists (select 1 from zeus_vaxel_log l
                            where l.id::text = substring(a.underlag ->> 'bunt' from 18) and l.status = 'osaker'))
       or (a.underlag ->> 'prefix' = 'utredning269'
           and exists (select 1 from zeus_arende u
                        where u.id::text = split_part(a.underlag ->> 'bunt', ':', 2) and u.status in ('lost', 'stangd'))));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

do $cron404$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-agarko-svep', '23 0,3-23 * * *', $c$select zeus_agarko_svep_404()$c$);
  end if;
end $cron404$;

-- ================================================================ 4. mätningen
create view public.zeus_tekniska_arenden_lage with (security_invoker = true) as
  with a as (
    select date_trunc('week', x.skapad_at)::date as vecka, x.ansvarig as part, x.skapad_at,
           x.signatur like 'agarko404:saknar\_klass:%' as saknar_klass,
           x.status in ('lost', 'stangd') as stangd,
           x.status in ('lost', 'stangd') and (x.ansvarig = 'zeus' or coalesce(x.utfall, '') like 'Zeus%') as av_zeus
      from zeus_arende x where x.kalla = 'agarko_sparr'),
  s as (
    select a.vecka, a.part,
           count(*) filter (where not a.saknar_klass) as skapade,
           count(*) filter (where not a.saknar_klass and a.av_zeus) as losta_av_zeus,
           count(*) filter (where not a.saknar_klass and a.stangd and not a.av_zeus and a.part = 'claude') as losta_av_claude,
           count(*) filter (where not a.saknar_klass and a.stangd and not a.av_zeus and a.part = 'codex') as losta_av_codex,
           count(*) filter (where not a.saknar_klass and not a.stangd) as oppna,
           count(*) filter (where not a.saknar_klass and not a.stangd and a.skapad_at < now() - interval '24 hours') as oppna_over_24h,
           count(*) filter (where a.saknar_klass) as prefix_utan_klass
      from a group by 1, 2),
  -- Väntande ägarfrågor med ett tekniskt prefix utan undantag (ska vara 0; en sådan lades före 404 eller förbi
  -- spärren).
  q as (
    select date_trunc('week', b.skapad_at)::date as vecka, k.ansvarig as part, count(*) as n
      from zeus_agarbeslut b join zeus_agarko_klass k on k.bunt_prefix = zeus_agarko_prefix_404(b.bunt)
     where b.status = 'vantar' and k.klass = 'teknisk' and not zeus_agarko_undantag_404(b.bunt, b.kategori, b.kostnad_sek)
     group by 1, 2)
  select coalesce(s.vecka, q.vecka) as vecka, coalesce(s.part, q.part) as part,
         coalesce(s.skapade, 0) as skapade, coalesce(s.losta_av_zeus, 0) as losta_av_zeus,
         coalesce(s.losta_av_claude, 0) as losta_av_claude, coalesce(s.losta_av_codex, 0) as losta_av_codex,
         coalesce(s.oppna, 0) as oppna, coalesce(s.oppna_over_24h, 0) as oppna_over_24h,
         coalesce(s.prefix_utan_klass, 0) as prefix_utan_klass, coalesce(q.n, 0) as agarfragor_med_tekniskt_prefix
    from s full join q on q.vecka = s.vecka and q.part = s.part;
revoke all on public.zeus_tekniska_arenden_lage from public, anon, authenticated, service_role;
grant select on public.zeus_tekniska_arenden_lage to service_role;

revoke all on function public.zeus_agarko_prefix_404(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarko_undantag_404(text, text, numeric) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarko_i_sjalvtest_404(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarko_sparr_404() from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarko_svep_404() from public, anon, authenticated, service_role;
grant execute on function public.zeus_agarko_prefix_404(text) to service_role;
grant execute on function public.zeus_agarko_undantag_404(text, text, numeric) to service_role;

-- ================================================================ 5. självtestet
create function public.zeus_selftest_agarko_404()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $test404$
  select 'Klasstabellen', exists (select 1 from pg_class c where c.oid = 'public.zeus_agarko_klass'::regclass
                                     and c.relrowsecurity)
         and exists (select 1 from pg_policies where tablename = 'zeus_agarko_klass' and cmd = 'SELECT')
         and not has_table_privilege('authenticated', 'public.zeus_agarko_klass', 'SELECT')
         and not has_table_privilege('anon', 'public.zeus_agarko_klass', 'SELECT')
         and not has_table_privilege('service_role', 'public.zeus_agarko_klass', 'INSERT'),
         'RLS med ägarens läspolicy, ingen rätt för anon och authenticated, service_role bara läser'
  union all
  select 'Driftens prefix har klass',
         (select count(*) from unnest(array['actions_kostnad', 'agarens_avsikt', 'baslinje', 'baslinjehinder270',
            'cockpit272', 'ddl_vakt', 'forbedomning', 'gapsteg', 'korningstak', 'merge_vakt', 'merge695', 'merge698',
            'merge701', 'polymorphic-baslinje-aterstallning', 'projekt_las_hinder', 'projektpuls', 'qa703',
            'tidsestimat', 'utredning269', 'budget400', 'planera', 'stopp339', 'takt_larm', 'import_merge',
            'import_merge_forsta', 'skyddsregel']) p where zeus_agarko_prefix_404(p || ':x') is null) = 0,
         'Varje prefix som finns i drift eller i en producent har en rad'
  union all
  select 'Klassningen',
         (select k.klass from zeus_agarko_klass k where k.bunt_prefix = zeus_agarko_prefix_404('projektpuls:avst:00000000-0000-0000-0000-000000000000')) = 'teknisk'
         and (select k.klass from zeus_agarko_klass k where k.bunt_prefix = zeus_agarko_prefix_404('projektpuls:tjanster:00000000-0000-0000-0000-000000000000')) = 'affar'
         and (select k.klass from zeus_agarko_klass k where k.bunt_prefix = zeus_agarko_prefix_404('projektpuls:ny:x')) = 'affar'
         and (select k.klass from zeus_agarko_klass k where k.bunt_prefix = zeus_agarko_prefix_404('baslinje')) = 'affar'
         and (select k.klass from zeus_agarko_klass k where k.bunt_prefix = zeus_agarko_prefix_404('agarens_avsikt')) = 'affar'
         and (select k.klass from zeus_agarko_klass k where k.bunt_prefix = zeus_agarko_prefix_404('cockpit272:1:' || repeat('a', 40))) = 'agarundantag'
         and zeus_agarko_prefix_404('okant_prefix:1') is null,
         'Två delar före en, vattenbyggets kort är affärsbeslut, ett okänt prefix har ingen klass'
  union all
  select 'Spärren efter routningen',
         (select array_agg(t.tgname::text order by t.tgname::text collate "C") from pg_trigger t
           where t.tgrelid = 'public.zeus_agarbeslut'::regclass and not t.tgisinternal and t.tgtype & 2 = 2
             and t.tgname in ('zeus_agarbeslut_routning', 'zeus_agarbeslut_s_agarko_404', 'zeus_agarbeslut_svar_spara'))
           = array['zeus_agarbeslut_routning', 'zeus_agarbeslut_s_agarko_404', 'zeus_agarbeslut_svar_spara']
         and exists (select 1 from pg_trigger where tgname = 'zeus_agarbeslut_s_agarko_upd_404' and tgenabled = 'O')
         and exists (select 1 from pg_proc p where p.oid = 'public.zeus_agarbeslut_routning()'::regprocedure
                       and md5(p.prosrc) = '5420bd72df9e139a8c6d9820d4ca0c5d')
         and exists (select 1 from pg_proc p where p.oid = 'public.zeus_arende_oppna(jsonb)'::regprocedure
                       and md5(p.prosrc) = '76969530552bfdca8846fd3af2d2e343'),
         'Triggern körs efter 253:s routning och före svaret, och de två funktionerna den bygger på är oförändrade'
  union all
  select 'Självtestsramen',
         zeus_agarko_i_sjalvtest_404(E'PL/pgSQL function zeus_selftest_x() line 3 at SQL statement')
         and zeus_agarko_i_sjalvtest_404(E'x\nPL/pgSQL function zeus_fore253_selftest_x() line 1')
         and not zeus_agarko_i_sjalvtest_404(E'PL/pgSQL function zeus_selftest_agarko_404() line 3')
         and not zeus_agarko_i_sjalvtest_404(E'SQL statement "select zeus_selftest_x()"')
         and not zeus_agarko_i_sjalvtest_404(null),
         'Bara en ram för ett annat självtest släpper igenom raden'
  union all
  select 'Rättigheter',
         not has_function_privilege('authenticated', 'public.zeus_agarko_sparr_404()', 'execute')
         and not has_function_privilege('authenticated', 'public.zeus_agarko_svep_404()', 'execute')
         and not has_function_privilege('service_role', 'public.zeus_agarko_svep_404()', 'execute')
         and not has_function_privilege('anon', 'public.zeus_agarko_prefix_404(text)', 'execute')
         and not has_function_privilege('authenticated', 'public.zeus_agarko_prefix_404(text)', 'execute')
         and not has_table_privilege('authenticated', 'public.zeus_tekniska_arenden_lage', 'SELECT')
         and not has_table_privilege('anon', 'public.zeus_tekniska_arenden_lage', 'SELECT')
         and exists (select 1 from pg_class c where c.oid = 'public.zeus_tekniska_arenden_lage'::regclass
                       and c.reloptions @> array['security_invoker=true']),
         'Inget nytt kan köras eller läsas av anon eller authenticated; vyn läser med anroparens rätt'
$test404$;
revoke all on function public.zeus_selftest_agarko_404() from public, anon, authenticated;
grant execute on function public.zeus_selftest_agarko_404() to service_role;
do $sjalvtest404$
begin
  if exists (select 1 from public.zeus_selftest_agarko_404() where ok is not true) then
    raise exception '404: självtestet är inte grönt efter installationen: %',
      (select string_agg(test, ', ') from public.zeus_selftest_agarko_404() where ok is not true);
  end if;
end $sjalvtest404$;
