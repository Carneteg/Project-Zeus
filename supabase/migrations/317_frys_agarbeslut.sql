-- 317: ägarens beslut fryses när svaret är satt (Tobias: "Ja, frys i 316"; frysningen kom inte med i 316 och byggs
-- som 317, efter 316). Frågans text och grund fryses också (Tobias: "Ja, frys även de fälten", efter Geminis och
-- Codex granskning av #828).
--
-- 253 fryser ägarens svar: svar och svar_av ändras aldrig efter svaret (triggern zeus_agarbeslut_svar_spara). Frågan
-- som svaret gäller gick däremot att ändra efteråt. En sats som bytte bunt (där 272, 277 och 316 binder ja:et till
-- PR:ens head), pr_nummer, typ eller fragat_av, eller flyttade skapad_at eller besvarad_at, kunde flytta ett ja till
-- en annan PR, head eller tid. 277:s och 316:s mergevakt läser just de fälten när den godtar ägarens Cockpit-ja.
-- Detsamma gällde frågans text (kategori, rubrik, forklaring, rekommendation, risk, alternativ, vid_ja och vid_nej)
-- och grund (detaljer, där 265 lägger hela frågan och den citerade grunden; kostnad_sek; lank till PR:en; byggplan_id,
-- den plan som ett ja godkänner), alltså det ägaren läste och svarade på. Ingen funktion, trigger eller inget jobb i drift ändrar något av fälten på
-- en besvarad fråga utanför självtesterna (avläst 2026-11-15 med select ur pg_proc, pg_trigger och cron.job; de två
-- triggrar som sätter kategori och forklaring körs bara vid insert), men inget hindrade det.
--
-- 1. zeus_agarbeslut_frys_317() (ny triggerfunktion, plpgsql, inte security definer, search_path public, ingen
--    API-roll) och constraint-triggern zeus_agarbeslut_frys_317 på zeus_agarbeslut: after update, deferrable
--    initially deferred, for each row, when (old.svar is not null). Varje uppdatering av en fråga som redan har
--    ägarens svar prövas vid commit: då får id, typ, bunt, pr_nummer, migration, fragat_av, svar, svar_av,
--    skapad_at, besvarad_at, forfaller_at, kategori, rubrik, forklaring, rekommendation, risk, alternativ, vid_ja,
--    vid_nej, detaljer, kostnad_sek, lank, byggplan_id och project_id inte ha ändrats (inte heller till eller från
--    null), och verkstalld_at och omklassificerad_at sätts en gång (från null) och ändras sedan inte. Undantaget är
--    project_id -> null när projektet inte längre finns: främmande nyckeln (set null när projektet tas bort) nollar
--    frågans project_id, och den borttagningen ska inte stoppas (Codex P1 på #828). Det provas med en riktig
--    borttagning i tests/db/frys_commit_317.sql och tests/db/frys_agarbeslut_317.sql (självtestet tar inte bort något). Annars avbryts transaktionen med
--    'zeus_spärr: <fält> ändras inte efter ägarens svar (317, fråga <id>)', och ingenting av den sparas.
--    Status går bara framåt efter svaret (Codex P1 på #828: ett nej kunde annars bli status ja och verkställas av
--    scripts/agarbeslut_verkstall.py, som väljer frågor på status). Tillåtna övergångar, och inga andra:
--      ja  (svar ja)  -> verkstalld, misslyckad, inaktuell, omklassificerad
--      nej (svar nej) -> verkstalld, misslyckad, inaktuell
--      verkstalld, misslyckad, inaktuell, omklassificerad: avslutade, ändras inte.
--    Ingen övergång går till vantar, ja eller nej, och status ja eller nej ska alltid vara ägarens svar. Tabellen är
--    härledd ur varje funktion i drift som skriver status (avläst 2026-11-15 med select ur pg_proc):
--    zeus_agarbeslut_verkstall (183; bara från ja), 253:s omklassificering (vantar eller ja), 272/277/316:s Cockpit
--    (vantar eller ja -> verkstalld eller inaktuell), zeus_steg_verkstall (ja), och svarstriggrarna som avslutar
--    frågan direkt efter svaret (ja eller nej -> verkstalld, misslyckad eller inaktuell: byggplan, stoppvakt,
--    baslinje, importhinder, importbygge, tidsbeslut, avsikt, baslinjehinder 270). Övriga skriver bara på vantar
--    eller på frågor utan ägarens svar (286). I drift har ingen besvarad fråga ett läge utanför tabellen
--    (ja/ja 3, nej/nej 6, verkstalld ja 12 och nej 4, misslyckad ja 8, inaktuell ja 1, omklassificerad ja 55).
--    Felet är 'zeus_spärr: status går inte från <a> till <b> efter ägarens svar <svar> (317, fråga <id>)' eller
--    'zeus_spärr: status <s> stämmer inte med ägarens svar <svar> (317, fråga <id>)'.
--    Allt annat får ändras som förut: resultat, kommentar, prioritet, beslutsklass, regel_id och
--    omklassificerad_skal (253:s omklassificering). Själva svaret
--    (vantar -> ja eller nej, då besvarad_at sätts) prövas inte, eftersom old.svar då är null. En fråga utan ägarens
--    svar (vantar, eller status ja utan svar som Zeus beslut inom mandat, 286, vars återgång nollar besvarad_at)
--    fryses inte.
--    Prövningen är uppskjuten till commit, också för status: varje uppdatering prövas för sig med sina egna gamla
--    och nya värden, så nej -> ja -> verkstalld i en transaktion faller på nej -> ja. Ingen annan transaktion ser
--    ett okommitterat ja (verkställaren läser beslutskön över REST), och pg_net skickar först efter commit, så
--    inget kan verkställas på ett ja som aldrig committas. Samma prövning för alla fält håller frysningen enkel och
--    lämnar befintliga självtester som rullas tillbaka orörda.
--    En transaktion som ändrar ett fryst fält kan aldrig committas, men de
--    befintliga självtesterna som åldrar ett besvarat beslut för att pröva tid (bland andra 214, 230, 250, 253, 272,
--    277 och 316) rullas alltid tillbaka och påverkas inte. Ingen av dem behöver skrivas om; 277 och dess prov
--    (tests/db/cockpit_mergebevis_277.sql) ändras inte.
-- 2. Självtest zeus_selftest_frys_agarbeslut_317 (21 delar, security definer, bara postgres), rullas tillbaka. Det
--    prövar med set constraints immediate, som commit gör. Mutationsprov: tests/db/frys_agarbeslut_317.sql.
--
-- 317 kräver 183, 192, 203, 253, 272, 277 och 316. De installerade källorna kontrolleras överst (md5 av prosrc),
-- innan något skapas: 253:s svarstrigger, och 316:s mergevakt och Cockpit-rapport (körs efter 316). Finns 317:s
-- triggerfunktion, självtest eller trigger redan ska de vara exakt 317:s. Annars stannar migrationen här, innan
-- något har ändrats (också med psql -f utan -1). Inga rader ändras och inga rättigheter ges.
-- Återställning: supabase/rollback/317_frys_agarbeslut.sql.

-- ================================================================ kontroll överst, innan något skapas
do $kontroll317$
declare
  v text;
begin
  if to_regclass('zeus_agarbeslut') is null
     or (select count(*) from pg_attribute where attrelid = to_regclass('zeus_agarbeslut') and not attisdropped
          and attname in ('id', 'typ', 'bunt', 'pr_nummer', 'migration', 'fragat_av', 'svar', 'svar_av', 'skapad_at',
                          'besvarad_at', 'forfaller_at', 'verkstalld_at', 'omklassificerad_at', 'kategori', 'rubrik',
                          'forklaring', 'rekommendation', 'risk', 'alternativ', 'vid_ja', 'vid_nej', 'detaljer',
                          'kostnad_sek', 'lank', 'byggplan_id', 'project_id')) <> 26
     or to_regclass('board_projects') is null
     or to_regprocedure('zeus_agarbeslut_svar_spara()') is null
     or to_regprocedure('zeus_agarbeslut_svara(uuid,text,text)') is null
     or to_regprocedure('zeus_agarbeslut_verkstall(uuid,text,text)') is null
     or to_regprocedure('zeus_agarbeslut_skapa_v2(jsonb)') is null
     or to_regprocedure('zeus_agarbeslut_markera(uuid,uuid,timestamp with time zone,text)') is null
     or to_regprocedure('zeus_cockpit_rapportera_272(jsonb)') is null
     or to_regprocedure('zeus_cockpit_merge_ja_277(integer,text,jsonb)') is null
     or to_regprocedure('zeus_cockpit_agarja_316(integer,text,jsonb)') is null
     or to_regprocedure('zeus_merge_vakt()') is null then
    raise exception '317 kräver 183, 192, 203, 253, 272, 277 och 316 (zeus_agarbeslut med svar, zeus_cockpit_agarja_316). Ingenting ändrat.';
  end if;
  -- 253:s svarstrigger är den kända och på: den sätter svar och svar_av, som frysningen utgår från.
  if (select md5(prosrc) from pg_proc where oid = 'zeus_agarbeslut_svar_spara()'::regprocedure)
       is distinct from '4a54a209e3af2d74113d332362fa8448'
     or not exists (select 1 from pg_trigger t where t.tgrelid = to_regclass('zeus_agarbeslut')
                     and t.tgname = 'zeus_agarbeslut_svar_spara' and t.tgenabled = 'O'
                     and t.tgfoid = 'zeus_agarbeslut_svar_spara()'::regprocedure) then
    raise exception '317: 253:s svarstrigger zeus_agarbeslut_svar_spara är ändrad eller avstängd. Ingenting ändrat.';
  end if;
  -- Körs efter 316: mergevakten och Cockpits rapport är 316:s.
  if (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure)
       is distinct from 'f766d5de6f6984acbdcd848ae7e52f29'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure)
       is distinct from 'ec16b816d863d0c880bd8ee116a9e63c' then
    raise exception '317 körs efter 316: zeus_merge_vakt eller zeus_cockpit_rapportera_272 är inte 316:s. Ingenting ändrat.';
  end if;
  -- 317:s egna objekt: finns de ska de vara exakt 317:s.
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_agarbeslut_frys_317()');
  if to_regprocedure('zeus_agarbeslut_frys_317()') is not null and v is distinct from '01dc8c40d848d38dac8c77b80e4ad54d' then
    raise exception '317: zeus_agarbeslut_frys_317 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_frys_agarbeslut_317()');
  if to_regprocedure('zeus_selftest_frys_agarbeslut_317()') is not null and v is distinct from '06cc58d0044e870d31a979f7edcf10cf' then
    raise exception '317: zeus_selftest_frys_agarbeslut_317 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  if exists (select 1 from pg_trigger where tgrelid = to_regclass('zeus_agarbeslut') and tgname = 'zeus_agarbeslut_frys_317')
     and not exists (select 1 from pg_trigger t
                      where t.tgrelid = to_regclass('zeus_agarbeslut') and t.tgname = 'zeus_agarbeslut_frys_317'
                        and t.tgenabled = 'O' and t.tgfoid = to_regprocedure('zeus_agarbeslut_frys_317()')
                        and t.tgconstraint <> 0 and t.tgdeferrable and t.tginitdeferred and t.tgtype = 17
                        and pg_get_triggerdef(t.oid) = 'CREATE CONSTRAINT TRIGGER zeus_agarbeslut_frys_317 AFTER UPDATE ON public.zeus_agarbeslut DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN ((old.svar IS NOT NULL)) EXECUTE FUNCTION zeus_agarbeslut_frys_317()') then
    raise exception '317: triggern zeus_agarbeslut_frys_317 finns men har en annan definition. Ingenting ändrat.';
  end if;
end $kontroll317$;

-- ================================================================ 1. frysningen
create or replace function zeus_agarbeslut_frys_317()
returns trigger language plpgsql set search_path = public as $$
declare
  f text;
begin
  -- 317 (Tobias: "Ja, frys i 316"; "Ja, frys även de fälten"): när ägarens svar är satt ligger frågans identitet,
  -- tider, text och grund (det ägaren svarade på) fast. Status går bara
  -- framåt (tabellen nedan); resultat, kommentar och övriga fält får fortsätta ändras. verkstalld_at och omklassificerad_at sätts en gång och ändras sedan inte. Prövas vid commit
  -- (uppskjuten constraint trigger) för varje uppdatering av en besvarad fråga.
  if old.svar is null then
    return null;
  end if;
  f := case
    when new.id is distinct from old.id then 'id'
    when new.typ is distinct from old.typ then 'typ'
    when new.bunt is distinct from old.bunt then 'bunt'
    when new.pr_nummer is distinct from old.pr_nummer then 'pr_nummer'
    when new.migration is distinct from old.migration then 'migration'
    when new.fragat_av is distinct from old.fragat_av then 'fragat_av'
    when new.svar is distinct from old.svar then 'svar'
    when new.svar_av is distinct from old.svar_av then 'svar_av'
    when new.skapad_at is distinct from old.skapad_at then 'skapad_at'
    when new.besvarad_at is distinct from old.besvarad_at then 'besvarad_at'
    when new.forfaller_at is distinct from old.forfaller_at then 'forfaller_at'
    when new.kategori is distinct from old.kategori then 'kategori'
    when new.rubrik is distinct from old.rubrik then 'rubrik'
    when new.forklaring is distinct from old.forklaring then 'forklaring'
    when new.rekommendation is distinct from old.rekommendation then 'rekommendation'
    when new.risk is distinct from old.risk then 'risk'
    when new.alternativ is distinct from old.alternativ then 'alternativ'
    when new.vid_ja is distinct from old.vid_ja then 'vid_ja'
    when new.vid_nej is distinct from old.vid_nej then 'vid_nej'
    when new.detaljer is distinct from old.detaljer then 'detaljer'
    when new.kostnad_sek is distinct from old.kostnad_sek then 'kostnad_sek'
    when new.lank is distinct from old.lank then 'lank'
    when new.byggplan_id is distinct from old.byggplan_id then 'byggplan_id'
    when old.verkstalld_at is not null and new.verkstalld_at is distinct from old.verkstalld_at then 'verkstalld_at'
    when old.omklassificerad_at is not null and new.omklassificerad_at is distinct from old.omklassificerad_at
      then 'omklassificerad_at'
  end;
  -- Projektet (Codex P1 på #828): fryst, utom när främmande nyckeln (set null när projektet tas bort) nollar det
  -- för att projektet har tagits bort. Prövas för sig, så att board_projects bara läses när project_id faktiskt ändrats.
  if f is null and new.project_id is distinct from old.project_id then
    if new.project_id is not null or exists (select 1 from board_projects where id = old.project_id) then
      f := 'project_id';
    end if;
  end if;
  if f is not null then
    raise exception 'zeus_spärr: % ändras inte efter ägarens svar (317, fråga %)', f, old.id;
  end if;
  -- Status (Codex P1 på #828): efter ägarens svar går status bara framåt, enligt tabellen nedan, och aldrig
  -- tillbaka till vantar, ja eller nej. Ett ja (svar ja) avslutas som verkstalld, misslyckad, inaktuell eller
  -- omklassificerad; ett nej (svar nej) som verkstalld (avslaget verkställt), misslyckad eller inaktuell. De
  -- avslutade statusarna ändras inte. Annars kunde ett nej bli status ja och verkställas.
  if new.status is distinct from old.status
     and not (old.status = 'ja' and old.svar = 'ja'
                and new.status in ('verkstalld', 'misslyckad', 'inaktuell', 'omklassificerad')
              or old.status = 'nej' and old.svar = 'nej'
                and new.status in ('verkstalld', 'misslyckad', 'inaktuell')) then
    raise exception 'zeus_spärr: status går inte från % till % efter ägarens svar % (317, fråga %)',
      old.status, new.status, old.svar, old.id;
  end if;
  -- Status ja eller nej stämmer alltid med ägarens svar.
  if new.status in ('ja', 'nej') and new.status is distinct from new.svar then
    raise exception 'zeus_spärr: status % stämmer inte med ägarens svar % (317, fråga %)', new.status, new.svar, old.id;
  end if;
  return null;
end $$;
revoke all on function zeus_agarbeslut_frys_317() from public, anon, authenticated, service_role;

do $trigger317$
begin
  -- Kontrollen överst har prövat att en befintlig trigger är exakt 317:s.
  if not exists (select 1 from pg_trigger where tgrelid = 'zeus_agarbeslut'::regclass and tgname = 'zeus_agarbeslut_frys_317') then
    execute 'create constraint trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut deferrable initially deferred for each row when (old.svar is not null) execute function zeus_agarbeslut_frys_317()';
  else
    raise notice '317: triggern zeus_agarbeslut_frys_317 finns redan med 317:s definition. Ingen ändring.';
  end if;
end $trigger317$;

-- ================================================================ 2. självtest
create or replace function zeus_selftest_frys_agarbeslut_317()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  zeus text := '{"role":"service_role"}';
  namn text[] := array[
    '1. frysningen är installerad: 317:s constraint trigger (after update, uppskjuten till commit, när svaret finns) och 253:s svarstrigger på',
    '2. före svaret går allt att ändra: bunt, pr_nummer, fragat_av, typ, tiderna, förfallotiden (zeus_agarbeslut_markera) och frågans text',
    '3. ägarens svar (zeus_agarbeslut_svara i ägarens session) går igenom och sätter svar, svar_av och besvarad_at',
    '4. efter svaret ändras inte typ eller id',
    '5. efter svaret ändras inte bunt',
    '6. efter svaret ändras inte pr_nummer eller migration',
    '7. efter svaret ändras inte fragat_av',
    '8. efter svaret ändras inte skapad_at, besvarad_at eller forfaller_at (inte heller till eller från null)',
    '9. verkstalld_at och omklassificerad_at sätts en gång och ändras sedan inte',
    '10. övergångarna efter svaret går igenom: ja -> verkstalld (zeus_agarbeslut_verkstall), resultat, kommentar och omklassificerad_at (sätts en gång)',
    '11. 316:s övergång: en ny head gör Cockpits besvarade fråga inaktuell, svaret och tiderna står kvar',
    '12. en sats som ändrar ett tillåtet och ett fryst fält stoppas helt (status och resultat står kvar)',
    '13. ett nej fryses på samma sätt',
    '14. status ja utan ägarens svar fryses inte (Zeus beslut inom mandat; 286:s återgång nollar besvarad_at)',
    '15. rättigheter: triggerfunktionen nås inte av API-rollerna och är inte security definer, självtestet bara av postgres',
    '16. prövningen är uppskjuten: en ändring av ett fryst fält stoppas senast vid commit (set constraints immediate), också när satsen själv gick igenom',
    '17. efter svaret ändras inte frågans text och grund: kategori, rubrik, forklaring, rekommendation, risk, alternativ, vid_ja, vid_nej, detaljer, kostnad_sek, lank, byggplan_id och project_id (inte heller till eller från null)',
    '18. project_id: ett besvarat ja flyttas inte till ett annat projekt och inte till null så länge projektet finns',
    '19. status går framåt efter svaret: ja -> misslyckad, inaktuell eller omklassificerad och nej -> verkstalld, misslyckad eller inaktuell går igenom, och en avslutad fråga får nytt resultat',
    '20. status går aldrig tillbaka efter svaret: nej -> ja, vantar eller omklassificerad, ja -> nej eller vantar, och verkstalld, inaktuell, misslyckad eller omklassificerad -> ja eller en annan status stoppas',
    '21. status och ägarens svar hänger ihop: en fråga med status ja och svar nej (eller nej och svar ja) avslutas inte och ändras inte'];
  fel text[] := array_fill(null::text, array[21]);
  -- 19-21 (Codex P1 på #828): ägarens svar, status före och status efter, och vilken del fallet hör till.
  ssvar text[] := array['ja', 'ja', 'ja', 'nej', 'nej', 'nej', 'ja', 'nej',
                        'nej', 'nej', 'nej', 'ja', 'ja', 'ja', 'ja', 'ja', 'ja', 'ja', 'nej', 'nej', 'nej',
                        'nej', 'ja', 'nej', 'ja'];
  sfore text[] := array['ja', 'ja', 'ja', 'nej', 'nej', 'nej', 'verkstalld', 'inaktuell',
                        'nej', 'nej', 'nej', 'ja', 'ja', 'verkstalld', 'inaktuell', 'misslyckad', 'omklassificerad',
                        'verkstalld', 'verkstalld', 'verkstalld', 'inaktuell',
                        'ja', 'nej', 'ja', 'nej'];
  sefter text[] := array['misslyckad', 'inaktuell', 'omklassificerad', 'verkstalld', 'misslyckad', 'inaktuell',
                         'verkstalld', 'inaktuell',
                         'ja', 'vantar', 'omklassificerad', 'nej', 'vantar', 'ja', 'ja', 'ja', 'ja', 'misslyckad',
                         'ja', 'inaktuell', 'nej',
                         'verkstalld', 'verkstalld', 'ja', 'nej'];
  sdel int[] := array[19, 19, 19, 19, 19, 19, 19, 19,
                      20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20,
                      21, 21, 21, 21];
  ftext text[] := array['kategori', 'rubrik', 'forklaring', 'rekommendation', 'rekommendation', 'risk', 'risk',
                        'alternativ', 'alternativ', 'vid_ja', 'vid_nej', 'kategori', 'detaljer', 'detaljer',
                        'kostnad_sek', 'kostnad_sek', 'lank', 'lank', 'byggplan_id', 'project_id'];
  plan uuid;
  p2 uuid;
  p3 uuid;
  i int;
  nr int := 990317000;
  q uuid;
  q2 uuid;
  qo uuid;
  b zeus_agarbeslut;
  e zeus_agarbeslut;
  p jsonb;
  r jsonb;
  head text := repeat('7', 40);
  head2 text := repeat('8', 40);
  v text;
  v15 text;
begin
  begin
    -- 1: installationen.
    fel[1] := case
      when not exists (select 1 from pg_trigger t
                        where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_frys_317'
                          and t.tgfoid = 'zeus_agarbeslut_frys_317()'::regprocedure and t.tgenabled = 'O'
                          and t.tgtype = 17 and t.tgconstraint <> 0 and t.tgdeferrable and t.tginitdeferred
                          and pg_get_triggerdef(t.oid) = 'CREATE CONSTRAINT TRIGGER zeus_agarbeslut_frys_317 AFTER UPDATE ON public.zeus_agarbeslut DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN ((old.svar IS NOT NULL)) EXECUTE FUNCTION zeus_agarbeslut_frys_317()')
        then 'triggern zeus_agarbeslut_frys_317 saknas, är avstängd eller har en annan definition'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_agarbeslut_frys_317()'::regprocedure)
           is distinct from '01dc8c40d848d38dac8c77b80e4ad54d' then 'triggerfunktionen är inte 317:s'
      when not exists (select 1 from pg_trigger t
                        where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_svar_spara'
                          and t.tgenabled = 'O' and t.tgfoid = 'zeus_agarbeslut_svar_spara()'::regprocedure)
        then '253:s svarstrigger saknas eller är avstängd'
      else 'ok' end;
    -- Resten av provet prövar vid varje sats, som vid commit (del 16 prövar uppskjutningen).
    set constraints zeus_agarbeslut_frys_317 immediate;

    -- 2: före svaret är frågan fri.
    perform set_config('request.jwt.claims', zeus, true);
    q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
      'pr_nummer', nr + 1, 'bunt', 'cockpit272:' || (nr + 1) || ':' || head, 'rubrik', 'Självtest 317: frysning',
      'forklaring', 'Syntetisk fråga i självtest 317, rullas tillbaka.', 'rekommendation', 'Endast ett syntetiskt prov.',
      'risk', 'Ingen extern effekt; provet rullas tillbaka.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Inget händer; provet rullas tillbaka.', 'vid_nej', 'Inget händer; provet rullas tillbaka.'));
    if q is null then
      raise exception 'provfrågan hamnade inte i kön';
    end if;
    begin
      update zeus_agarbeslut set bunt = 'cockpit272:' || nr || ':' || head, pr_nummer = nr, fragat_av = 'codex',
             typ = 'merge_pr', skapad_at = now() - interval '3 minutes', besvarad_at = now() - interval '2 minutes'
       where id = q;
      update zeus_agarbeslut set fragat_av = 'cockpit_atgard', typ = 'ovrigt', besvarad_at = null where id = q;
      perform zeus_agarbeslut_markera(q, null, now() + interval '1 day', null);
      update zeus_agarbeslut set kategori = null, rubrik = 'Självtest 317: frysning före svaret',
             forklaring = 'Syntetisk fråga i självtest 317, ändrad före svaret.', rekommendation = 'Ändrad före svaret.',
             risk = 'Ändrad före svaret.', alternativ = jsonb_build_array('Ja', 'Nej', 'Vänta'),
             vid_ja = 'Ändrad före svaret.', vid_nej = 'Ändrad före svaret, nej.',
             detaljer = 'Självtest 317: hela frågan och den citerade grunden, före svaret.', kostnad_sek = 10,
             lank = 'https://github.com/Carneteg/Project-Zeus/pull/' || nr where id = q;
      select * into b from zeus_agarbeslut where id = q;
      fel[2] := case when b.bunt = 'cockpit272:' || nr || ':' || head and b.pr_nummer = nr and b.typ = 'ovrigt'
                          and b.fragat_av = 'cockpit_atgard' and b.besvarad_at is null and b.forfaller_at is not null
                          and b.skapad_at = now() - interval '3 minutes'
                          and b.kategori is null and b.rubrik = 'Självtest 317: frysning före svaret'
                          and b.forklaring = 'Syntetisk fråga i självtest 317, ändrad före svaret.'
                          and b.rekommendation = 'Ändrad före svaret.' and b.risk = 'Ändrad före svaret.'
                          and b.alternativ = jsonb_build_array('Ja', 'Nej', 'Vänta') and b.vid_ja = 'Ändrad före svaret.'
                          and b.vid_nej = 'Ändrad före svaret, nej.'
                          and b.detaljer = 'Självtest 317: hela frågan och den citerade grunden, före svaret.'
                          and b.kostnad_sek = 10 and b.lank = 'https://github.com/Carneteg/Project-Zeus/pull/' || nr
                          and b.byggplan_id is null
                     then 'ok' else 'ändringarna före svaret blev inte som väntat' end;
    exception when others then
      fel[2] := 'en ändring före svaret stoppades: ' || sqlerrm;
    end;

    -- 3: ägarens svar.
    begin
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q, 'ja', 'Självtest 317');
      perform set_config('request.jwt.claims', zeus, true);
      select * into b from zeus_agarbeslut where id = q;
      fel[3] := case when b.status = 'ja' and b.svar = 'ja' and b.svar_av = 'tobias.carneteg@gmail.com'
                          and b.besvarad_at = now() and b.kommentar = 'Självtest 317'
                     then 'ok' else 'svaret sparades inte som väntat' end;
    exception when others then
      fel[3] := 'ägarens svar stoppades: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', zeus, true);

    -- 4-9: varje fryst fält, en sats i taget i en deltransaktion.
    for i in 1 .. 14 loop
      begin
        case i
          when 1 then update zeus_agarbeslut set typ = 'merge_pr' where id = q;
          when 2 then update zeus_agarbeslut set bunt = 'cockpit272:' || nr || ':' || head2 where id = q;
          when 3 then update zeus_agarbeslut set bunt = null where id = q;
          when 4 then update zeus_agarbeslut set pr_nummer = nr + 2 where id = q;
          when 5 then update zeus_agarbeslut set migration = '317' where id = q;
          when 6 then update zeus_agarbeslut set fragat_av = 'codex' where id = q;
          when 7 then update zeus_agarbeslut set skapad_at = skapad_at - interval '1 minute' where id = q;
          when 8 then update zeus_agarbeslut set besvarad_at = besvarad_at - interval '1 minute' where id = q;
          when 9 then update zeus_agarbeslut set besvarad_at = null where id = q;
          when 10 then update zeus_agarbeslut set forfaller_at = null where id = q;
          when 11 then update zeus_agarbeslut set forfaller_at = forfaller_at + interval '1 day' where id = q;
          when 12 then update zeus_agarbeslut set id = gen_random_uuid() where id = q;
          when 13 then update zeus_agarbeslut set skapad_at = skapad_at + interval '1 second', status = 'ja' where id = q;
          else update zeus_agarbeslut set besvarad_at = besvarad_at + interval '1 second' where id = q;
        end case;
        v := 'gick igenom';
        raise exception 'zeus_selftest_317_steg';
      exception when others then
        if sqlerrm = 'zeus_selftest_317_steg' then
          null;
        elsif sqlerrm like 'zeus_spärr: % ändras inte efter ägarens svar (317, fråga %)' then
          v := 'stoppad';
        else
          v := 'föll av annat skäl: ' || sqlerrm;
        end if;
      end;
      if v <> 'stoppad' then
        fel[case when i in (1, 12) then 4 when i in (2, 3) then 5 when i in (4, 5) then 6 when i = 6 then 7 else 8 end] :=
          coalesce(fel[case when i in (1, 12) then 4 when i in (2, 3) then 5 when i in (4, 5) then 6 when i = 6 then 7 else 8 end]
                   || '; ', '') || 'ändring ' || i || ': ' || v;
      end if;
    end loop;
    select * into e from zeus_agarbeslut where id = q;
    if e is distinct from b then
      fel[8] := coalesce(fel[8] || '; ', '') || 'frågan ändrades trots att satserna stoppades';
    end if;

    -- 17: frågans text och grund (Tobias: "Ja, frys även de fälten"; Codex P1 på #828 om detaljer), ett fält i taget
    -- och med fältets namn i felet. kategori och byggplan_id är null efter del 2 och prövas från null; rekommendation,
    -- risk, alternativ, detaljer, kostnad_sek och lank prövas också till null. Planen läggs direkt, som 185:s egna
    -- funktioner gör (planvakten släpper bara med flaggan); den behövs för främmande nyckeln på byggplan_id. Projektet
    -- läggs som SQL utan inloggning (059: bara ägaren eller SQL startar ett projekt).
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('Självtest 317 plan', 'Prov för frysningen av byggplan_id.', 'aktiv')
      returning id into p2;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
    values (p2, 1, '[]'::jsonb, 10, repeat('a', 64), 'Självtest 317: planen som ett ja godkänner.')
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', zeus, true);
    for i in 1 .. 20 loop
      begin
        case i
          when 1 then update zeus_agarbeslut set kategori = 'kostnad' where id = q;
          when 2 then update zeus_agarbeslut set rubrik = rubrik || ' (ändrad)' where id = q;
          when 3 then update zeus_agarbeslut set forklaring = forklaring || ' Ändrad efter svaret.' where id = q;
          when 4 then update zeus_agarbeslut set rekommendation = 'Ändrad efter svaret.' where id = q;
          when 5 then update zeus_agarbeslut set rekommendation = null where id = q;
          when 6 then update zeus_agarbeslut set risk = 'Ändrad efter svaret.' where id = q;
          when 7 then update zeus_agarbeslut set risk = null where id = q;
          when 8 then update zeus_agarbeslut set alternativ = jsonb_build_array('Ja', 'Nej') where id = q;
          when 9 then update zeus_agarbeslut set alternativ = null where id = q;
          when 10 then update zeus_agarbeslut set vid_ja = 'Ändrad efter svaret.' where id = q;
          when 11 then update zeus_agarbeslut set vid_nej = 'Ändrad efter svaret.' where id = q;
          when 12 then update zeus_agarbeslut set resultat = 'Självtest 317: text', kategori = 'mandat' where id = q;
          when 13 then update zeus_agarbeslut set detaljer = detaljer || ' Ändrad efter svaret.' where id = q;
          when 14 then update zeus_agarbeslut set detaljer = null where id = q;
          when 15 then update zeus_agarbeslut set kostnad_sek = kostnad_sek + 1 where id = q;
          when 16 then update zeus_agarbeslut set kostnad_sek = null where id = q;
          when 17 then update zeus_agarbeslut set lank = 'https://github.com/Carneteg/Project-Zeus/pull/' || (nr + 9) where id = q;
          when 18 then update zeus_agarbeslut set lank = null where id = q;
          when 19 then update zeus_agarbeslut set byggplan_id = plan where id = q;
          else update zeus_agarbeslut set project_id = p2 where id = q;
        end case;
        v := 'gick igenom';
        raise exception 'zeus_selftest_317_steg';
      exception when others then
        if sqlerrm = 'zeus_selftest_317_steg' then
          null;
        elsif sqlerrm like 'zeus_spärr: ' || ftext[i] || ' ändras inte efter ägarens svar (317, fråga %)' then
          v := 'stoppad';
        else
          v := 'föll av annat skäl: ' || sqlerrm;
        end if;
      end;
      if v <> 'stoppad' then
        fel[17] := coalesce(fel[17] || '; ', '') || 'ändring ' || i || ' (' || ftext[i] || '): ' || v;
      end if;
    end loop;
    select * into e from zeus_agarbeslut where id = q;
    if e is distinct from b then
      fel[17] := coalesce(fel[17] || '; ', '') || 'frågans text ändrades trots att satserna stoppades';
    end if;

    -- 18: projektet (Codex P1 på #828). Ett besvarat ja med ett projekt flyttas inte till ett annat projekt och inte
    -- till null så länge projektet finns. Att ett projekt fortfarande kan tas bort (främmande nyckeln nollar då
    -- frågans project_id) provas med en riktig borttagning i tests/db, inte här.
    begin
      perform set_config('request.jwt.claims', '', true);
      insert into board_projects (name, thesis, status) values ('Självtest 317 projekt', 'Prov för frysningen av project_id.', 'aktiv')
        returning id into p3;
      perform set_config('request.jwt.claims', zeus, true);
      q2 := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr + 7, 'bunt', 'cockpit272:' || (nr + 7) || ':' || head, 'rubrik', 'Självtest 317: projekt',
        'project_id', p3, 'forklaring', 'Syntetisk fråga i självtest 317, rullas tillbaka.',
        'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
        'alternativ', jsonb_build_array('Ja', 'Nej'), 'vid_ja', 'Inget händer; provet rullas tillbaka.',
        'vid_nej', 'Inget händer; provet rullas tillbaka.'));
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q2, 'ja', null);
      perform set_config('request.jwt.claims', zeus, true);
      for i in 1 .. 2 loop
        begin
          if i = 1 then
            update zeus_agarbeslut set project_id = p2 where id = q2;
          else
            update zeus_agarbeslut set project_id = null where id = q2;
          end if;
          v := 'gick igenom';
          raise exception 'zeus_selftest_317_steg';
        exception when others then
          if sqlerrm = 'zeus_selftest_317_steg' then
            null;
          elsif sqlerrm like 'zeus_spärr: project_id ändras inte efter ägarens svar (317, fråga %)' then
            v := 'stoppad';
          else
            v := 'föll av annat skäl: ' || sqlerrm;
          end if;
        end;
        if v <> 'stoppad' then
          fel[18] := coalesce(fel[18] || '; ', '')
                     || case i when 1 then 'byte till ett annat projekt' else 'null med projektet kvar' end || ': ' || v;
        end if;
      end loop;
      select * into e from zeus_agarbeslut where id = q2;
      if e.project_id is distinct from p3 or e.svar is distinct from 'ja' then
        fel[18] := coalesce(fel[18] || '; ', '') || 'frågan fick project_id ' || coalesce(e.project_id::text, 'null')
                   || ', svar ' || coalesce(e.svar, 'inget');
      end if;
    exception when others then
      fel[18] := coalesce(fel[18] || '; ', '') || 'provet föll: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', zeus, true);

    -- 12: ett tillåtet och ett fryst fält i samma sats.
    begin
      select * into b from zeus_agarbeslut where id = q;
      begin
        update zeus_agarbeslut set status = 'inaktuell', resultat = 'Självtest 317: ska inte sparas',
               bunt = 'cockpit272:' || nr || ':' || head2 where id = q;
        v := 'gick igenom';
      exception when others then
        v := case when sqlerrm like 'zeus_spärr: bunt ändras inte efter ägarens svar (317, fråga %)' then 'stoppad'
                  else 'föll av annat skäl: ' || sqlerrm end;
      end;
      select * into e from zeus_agarbeslut where id = q;
      fel[12] := case when v <> 'stoppad' then 'satsen ' || v
                      when e is distinct from b then 'en del av satsen sparades'
                      else 'ok' end;
    end;

    -- 10 och 9: övergångar efter svaret, och tiderna som sätts en gång.
    begin
      update zeus_agarbeslut set kommentar = 'Självtest 317: ändrad kommentar', resultat = 'Självtest 317: mellanresultat',
             prioritet = 'hog' where id = q;
      perform zeus_agarbeslut_verkstall(q, 'verkstalld', 'Självtest 317: verkställd');
      select * into e from zeus_agarbeslut where id = q;
      if e.status <> 'verkstalld' or e.verkstalld_at is null or e.resultat <> 'Självtest 317: verkställd'
         or e.svar <> 'ja' or e.besvarad_at <> b.besvarad_at or e.bunt <> b.bunt then
        fel[10] := 'ja -> verkstalld blev inte som väntat';
      end if;
      update zeus_agarbeslut set verkstalld_at = coalesce(verkstalld_at, now()) where id = q;
      -- omklassificerad_at sätts en gång, när ett ja omklassificeras som i 253 (en egen fråga; en verkställd fråga
      -- byter inte status). Övriga övergångar prövas i 19.
      qo := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr + 8, 'bunt', 'cockpit272:' || (nr + 8) || ':' || head, 'rubrik', 'Självtest 317: omklassificerad',
        'forklaring', 'Syntetisk fråga i självtest 317, rullas tillbaka.', 'rekommendation', 'Endast ett syntetiskt prov.',
        'risk', 'Ingen extern effekt; provet rullas tillbaka.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
        'vid_ja', 'Inget händer; provet rullas tillbaka.', 'vid_nej', 'Inget händer; provet rullas tillbaka.'));
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(qo, 'ja', null);
      perform set_config('request.jwt.claims', zeus, true);
      update zeus_agarbeslut set status = 'omklassificerad', omklassificerad_at = now(), beslutsklass = 'teknisk',
             omklassificerad_skal = 'Självtest 317: omklassificerad' where id = qo;
      select * into e from zeus_agarbeslut where id = qo;
      if e.status <> 'omklassificerad' or e.omklassificerad_at is null or e.svar <> 'ja' then
        fel[10] := coalesce(fel[10] || '; ', '') || 'ja -> omklassificerad blev inte som väntat';
      end if;
    exception when others then
      fel[10] := coalesce(fel[10] || '; ', '') || 'en övergång efter svaret stoppades: ' || sqlerrm;
    end;
    fel[10] := coalesce(fel[10], 'ok');
    for i in 1 .. 4 loop
      begin
        case i
          when 1 then update zeus_agarbeslut set verkstalld_at = verkstalld_at + interval '1 second' where id = q;
          when 2 then update zeus_agarbeslut set verkstalld_at = null where id = q;
          when 3 then update zeus_agarbeslut set omklassificerad_at = omklassificerad_at - interval '1 second' where id = qo;
          else update zeus_agarbeslut set status = 'misslyckad', omklassificerad_at = null, omklassificerad_skal = null where id = qo;
        end case;
        v := 'gick igenom';
        raise exception 'zeus_selftest_317_steg';
      exception when others then
        if sqlerrm = 'zeus_selftest_317_steg' then
          null;
        elsif sqlerrm like 'zeus_spärr: % ändras inte efter ägarens svar (317, fråga %)' then
          v := 'stoppad';
        else
          v := 'föll av annat skäl: ' || sqlerrm;
        end if;
      end;
      if v <> 'stoppad' then
        fel[9] := coalesce(fel[9] || '; ', '') || 'ändring ' || i || ': ' || v;
      end if;
    end loop;
    if fel[10] <> 'ok' and fel[9] is null then
      fel[9] := 'prövades inte: ' || fel[10];
    end if;

    -- 11: 316:s övergång i Cockpits rapport (272): ny head, den besvarade frågan blir inaktuell.
    begin
      p := jsonb_build_object('version', 1, 'pr', nr + 5, 'head_sha', head, 'rubrik', 'Självtest 317 Cockpit',
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || (nr + 5),
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', true,
        'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand',
        'kvalitet', jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
          'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
            'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', false, 'rollback', false),
          'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false));
      r := zeus_cockpit_rapportera_272(p);
      q2 := (r ->> 'beslut_id')::uuid;
      if q2 is null then
        raise exception 'Cockpit skapade ingen fråga: %', r;
      end if;
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q2, 'ja', null);
      perform set_config('request.jwt.claims', zeus, true);
      select * into b from zeus_agarbeslut where id = q2;
      r := zeus_cockpit_rapportera_272(p || jsonb_build_object('head_sha', head2,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head2 || '/checks',
        'kvalitet', (p -> 'kvalitet') || jsonb_build_object('head_sha', head2)));
      select * into e from zeus_agarbeslut where id = q2;
      fel[11] := case
        when e.status is distinct from 'inaktuell' then 'den gamla frågan blev ' || coalesce(e.status, 'ingen')
        when e.svar is distinct from 'ja' or e.svar_av is distinct from b.svar_av or e.bunt is distinct from b.bunt
          or e.pr_nummer is distinct from b.pr_nummer or e.skapad_at is distinct from b.skapad_at
          or e.besvarad_at is distinct from b.besvarad_at then 'svaret eller tiderna ändrades'
        when (r ->> 'beslut_id')::uuid is not distinct from q2 or (r ->> 'beslut_id') is null then 'den nya headen fick ingen egen fråga'
        else 'ok' end;
    exception when others then
      fel[11] := 'övergången stoppades: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', zeus, true);

    -- 13: ett nej.
    begin
      q2 := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr + 3, 'bunt', 'cockpit272:' || (nr + 3) || ':' || head, 'rubrik', 'Självtest 317: nej',
        'forklaring', 'Syntetisk fråga i självtest 317, rullas tillbaka.', 'rekommendation', 'Endast ett syntetiskt prov.',
        'risk', 'Ingen extern effekt; provet rullas tillbaka.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
        'vid_ja', 'Inget händer; provet rullas tillbaka.', 'vid_nej', 'Inget händer; provet rullas tillbaka.'));
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q2, 'nej', null);
      perform set_config('request.jwt.claims', zeus, true);
      begin
        update zeus_agarbeslut set pr_nummer = nr + 4 where id = q2;
        v := 'gick igenom';
      exception when others then
        v := case when sqlerrm like 'zeus_spärr: pr_nummer ändras inte efter ägarens svar (317, fråga %)' then 'stoppad'
                  else 'föll av annat skäl: ' || sqlerrm end;
      end;
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = 'Självtest 317: nej verkställt'
       where id = q2;
      fel[13] := case when v <> 'stoppad' then 'ändringen av ett nej ' || v
                      when (select status from zeus_agarbeslut where id = q2) <> 'verkstalld' then 'nej -> verkstalld gick inte'
                      else 'ok' end;
    exception when others then
      fel[13] := 'provet med ett nej föll: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', zeus, true);

    -- 14: status ja utan ägarens svar.
    begin
      q2 := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr + 6, 'bunt', 'cockpit272:' || (nr + 6) || ':' || head, 'rubrik', 'Självtest 317: utan svar',
        'forklaring', 'Syntetisk fråga i självtest 317, rullas tillbaka.', 'rekommendation', 'Endast ett syntetiskt prov.',
        'risk', 'Ingen extern effekt; provet rullas tillbaka.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
        'vid_ja', 'Inget händer; provet rullas tillbaka.', 'vid_nej', 'Inget händer; provet rullas tillbaka.'));
      update zeus_agarbeslut set status = 'ja', besvarad_at = now(), kommentar = 'Zeus beslutade inom mandat' where id = q2;
      update zeus_agarbeslut set status = 'vantar', besvarad_at = null, kommentar = null where id = q2 and svar is null;
      update zeus_agarbeslut set bunt = 'cockpit272:' || (nr + 6) || ':' || head2 where id = q2;
      fel[14] := case when (select svar is null and status = 'vantar' and besvarad_at is null
                                   and bunt = 'cockpit272:' || (nr + 6) || ':' || head2
                              from zeus_agarbeslut where id = q2) then 'ok' else 'frågan blev inte som väntat' end;
    exception when others then
      fel[14] := 'en fråga utan ägarens svar frystes: ' || sqlerrm;
    end;

    -- 19-21: status efter svaret (Codex P1 på #828). Varje fall får en egen fråga i en deltransaktion som rullas
    -- tillbaka. 19 och 20: ägaren svarar i sin session och frågan förs med en tillåten övergång till läget före. 21:
    -- status sätts utan ägarens svar och svaret sparas sedan som historik före 253 (zeus.svar_backfill), så att
    -- status och svar inte stämmer; ingen sådan fråga finns i drift.
    for i in 1 .. cardinality(sdel) loop
      v := null;
      begin
        perform set_config('request.jwt.claims', zeus, true);
        q2 := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
          'pr_nummer', nr + 100 + i, 'bunt', 'cockpit272:' || (nr + 100 + i) || ':' || head, 'rubrik', 'Självtest 317: status ' || i,
          'forklaring', 'Syntetisk fråga i självtest 317, rullas tillbaka.', 'rekommendation', 'Endast ett syntetiskt prov.',
          'risk', 'Ingen extern effekt; provet rullas tillbaka.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
          'vid_ja', 'Inget händer; provet rullas tillbaka.', 'vid_nej', 'Inget händer; provet rullas tillbaka.'));
        if sdel[i] = 21 then
          update zeus_agarbeslut set status = sfore[i], besvarad_at = now() where id = q2;
          perform set_config('zeus.svar_backfill', '1', true);
          update zeus_agarbeslut set svar = ssvar[i], svar_av = 'historik före 253' where id = q2;
          perform set_config('zeus.svar_backfill', '', true);
        else
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_agarbeslut_svara(q2, ssvar[i], null);
          perform set_config('request.jwt.claims', zeus, true);
          if sfore[i] <> ssvar[i] then
            update zeus_agarbeslut set status = sfore[i], resultat = 'Självtest 317: före',
                   verkstalld_at = case when sfore[i] <> 'omklassificerad' then now() end,
                   omklassificerad_at = case when sfore[i] = 'omklassificerad' then now() end,
                   omklassificerad_skal = case when sfore[i] = 'omklassificerad' then 'Självtest 317: före' end
             where id = q2;
          end if;
        end if;
        select * into b from zeus_agarbeslut where id = q2;
        if b.status is distinct from sfore[i] or b.svar is distinct from ssvar[i] then
          raise exception 'läget före blev status % svar %', b.status, b.svar;
        end if;
        v := 'förberett';
        begin
          -- omklassificerad kräver omklassificerad_at och omklassificerad_skal (253:s check), och bara den statusen har dem.
          update zeus_agarbeslut set status = sefter[i], resultat = 'Självtest 317: status ' || i,
                 omklassificerad_at = case when sefter[i] = 'omklassificerad' then coalesce(omklassificerad_at, now()) end,
                 omklassificerad_skal = case when sefter[i] = 'omklassificerad' then coalesce(omklassificerad_skal, 'Självtest 317') end
           where id = q2;
          v := 'gick igenom';
        exception when others then
          v := case
            when sqlerrm like 'zeus_spärr: status går inte från % till % efter ägarens svar % (317, fråga %)' then 'stoppad'
            when sqlerrm like 'zeus_spärr: status % stämmer inte med ägarens svar % (317, fråga %)' then 'stoppad'
            -- En omklassificerad fråga lämnar statusen bara genom att nolla omklassificerad_at, som är fryst.
            when sfore[i] = 'omklassificerad'
                 and sqlerrm like 'zeus_spärr: omklassificerad_at ändras inte efter ägarens svar (317, fråga %)' then 'stoppad'
            else 'föll av annat skäl: ' || sqlerrm end;
        end;
        select * into e from zeus_agarbeslut where id = q2;
        if v = 'gick igenom' and e.status is distinct from sefter[i] then
          v := 'blev ' || coalesce(e.status, 'ingen');
        elsif v = 'stoppad' and e is distinct from b then
          v := 'stoppad men ändrad';
        end if;
        raise exception 'zeus_selftest_317_steg';
      exception when others then
        if sqlerrm <> 'zeus_selftest_317_steg' then
          v := coalesce(v, 'förberedelsen') || ' föll: ' || sqlerrm;
        end if;
      end;
      perform set_config('zeus.svar_backfill', '', true);
      if v is distinct from (case when sdel[i] = 19 then 'gick igenom' else 'stoppad' end) then
        fel[sdel[i]] := coalesce(fel[sdel[i]] || '; ', '') || ssvar[i] || ': ' || sfore[i] || ' -> ' || sefter[i] || ': '
                        || coalesce(v, 'okänt');
      end if;
    end loop;
    perform set_config('request.jwt.claims', zeus, true);
    for i in 19 .. 21 loop fel[i] := coalesce(fel[i], 'ok'); end loop;

    -- 16: uppskjutningen. I standardläget går satsen igenom och stoppas vid commit; set constraints immediate prövar
    -- de väntande händelserna direkt, som commit gör.
    v := null;
    begin
      set constraints zeus_agarbeslut_frys_317 deferred;
      begin
        update zeus_agarbeslut set bunt = 'cockpit272:' || nr || ':' || head2 where id = q;
        v := 'satsen gick igenom';
        set constraints zeus_agarbeslut_frys_317 immediate;
        v := 'gick igenom vid commit';
        raise exception 'zeus_selftest_317_steg';
      exception when others then
        if sqlerrm = 'zeus_selftest_317_steg' then
          null;
        elsif v = 'satsen gick igenom' and sqlerrm like 'zeus_spärr: bunt ändras inte efter ägarens svar (317, fråga %)' then
          v := 'stoppad vid commit';
        else
          v := coalesce(v, 'satsen') || ' / ' || sqlerrm;
        end if;
      end;
      v := coalesce(v, 'satsen stoppades direkt');
      fel[16] := case when v = 'stoppad vid commit' then 'ok' else v end;
    exception when others then
      fel[16] := 'provet föll: ' || sqlerrm;
    end;
    set constraints zeus_agarbeslut_frys_317 immediate;
    v := null;

    for i in 4 .. 9 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    fel[17] := coalesce(fel[17], 'ok');
    fel[18] := coalesce(fel[18], 'ok');
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 21 loop
        if i <> 15 and (fel[i] is null or fel[i] = 'ok') then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;
  -- Tillbaka till standardläget (uppskjutet till commit) för anroparens transaktion.
  begin
    set constraints zeus_agarbeslut_frys_317 deferred;
  exception when others then
    null;
  end;
  perform set_config('request.jwt.claims', '', true);

  -- 15: rättigheter.
  select case
    when has_function_privilege('anon', 'zeus_agarbeslut_frys_317()', 'execute')
      or has_function_privilege('authenticated', 'zeus_agarbeslut_frys_317()', 'execute')
      or has_function_privilege('service_role', 'zeus_agarbeslut_frys_317()', 'execute') then 'en API-roll kan köra triggerfunktionen'
    when p0.prosecdef or p0.proconfig is distinct from array['search_path=public']
      then 'triggerfunktionen är security definer eller saknar search_path'
    when has_function_privilege('anon', 'zeus_selftest_frys_agarbeslut_317()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_frys_agarbeslut_317()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_frys_agarbeslut_317()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x
               where x.oid = 'zeus_selftest_frys_agarbeslut_317()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end
    into v15
    from pg_proc p0 where p0.oid = 'zeus_agarbeslut_frys_317()'::regprocedure;
  fel[15] := coalesce(v15, 'triggerfunktionen saknas');

  for i in 1 .. 21 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_frys_agarbeslut_317() from public, anon, authenticated, service_role;
