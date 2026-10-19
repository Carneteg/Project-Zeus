-- 119: mutationstest steg 1 i byggvägen (Tobias 2026-10-18, "bygg steg 1").
--
-- Efter gröna tester ändrar workern byggets egen kod på några ställen
-- (mutation.py, utan modell) och kör samma tester igen; varje mutant ska få
-- testerna att gå sönder. Resultatet går med i kvittot (p_tester.mutationer)
-- och till granskaren.
--   1. bygg.mutationer (0-5, standard 3): antal mutanter per bygge. 0 stänger av.
--   2. bygg.mutation_krav (varna eller blockera, standard varna): varna bara
--      rapporterar; blockera gör att en överlevande mutant underkänner granskningen.
--   3. Verifierade steg (101) får steget mutationer, så att samma commit inte
--      muteras två gånger efter en omstart.
--   4. Utfallen (103) får steget mutationer och kategorin mutanter_overlevde.
--
-- Spärrarna i 3 och 4 byts mot bredare listor med samma värden plus de nya;
-- befintliga rader uppfyller dem redan. Ingen data tas bort eller skrivs över.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygg.mutationer', '3', '3', 'heltal', 0, 5, null, 'st',
   'Antal mutanter per bygge efter gröna tester (119). Varje mutant ska få testerna att gå sönder. 0 stänger av mutationstestet.'),
  ('bygg.mutation_krav', '"varna"', '"varna"', 'text', null, null, '^(varna|blockera)$', null,
   'Vad en överlevande mutant betyder (119): varna rapporterar bara, blockera gör att granskningen inte kan godkänna bygget.')
on conflict (nyckel) do nothing;

alter table zeus_stegkontroller drop constraint if exists zeus_stegkontroller_steg_check;
alter table zeus_stegkontroller add constraint zeus_stegkontroller_steg_check
  check (steg in ('agent', 'tester', 'visuell', 'mutationer'));

alter table zeus_utfall drop constraint if exists zeus_utfall_steg_check;
alter table zeus_utfall add constraint zeus_utfall_steg_check
  check (steg in ('uppdrag', 'agent', 'tester', 'granskning', 'rokprov', 'visuell',
                  'publicering', 'efterkontroll', 'leverans', 'aterstallning', 'mutationer'));

alter table zeus_utfall drop constraint if exists zeus_utfall_kategori_check;
alter table zeus_utfall add constraint zeus_utfall_kategori_check
  check (kategori in ('tester_roda', 'nya_hoppningar', 'granskning_underkand', 'rokprov', 'visuell',
                      'publicering', 'efterkontroll', 'budget', 'modell', 'natverk', 'mandat',
                      'godkannande', 'avbrott', 'tidsgrans', 'annat', 'mutanter_overlevde'));

-- Kör: select * from zeus_selftest_mutationstest();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_mutationstest()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
begin
  -- 1. Inställningarna finns med sina gränser.
  msg := null;
  if (select standard #>> '{}' from zeus_installningar where nyckel = 'bygg.mutationer') is distinct from '3'
     or (select max from zeus_installningar where nyckel = 'bygg.mutationer') is distinct from 5 then
    msg := 'bygg.mutationer saknas eller har fel gränser';
  elsif (select standard #>> '{}' from zeus_installningar where nyckel = 'bygg.mutation_krav') is distinct from 'varna'
     or 'blockera' !~ (select monster from zeus_installningar where nyckel = 'bygg.mutation_krav')
     or 'godkann' ~ (select monster from zeus_installningar where nyckel = 'bygg.mutation_krav') then
    msg := 'bygg.mutation_krav saknas eller har fel mönster';
  end if;
  test := 'bygg.mutationer (0-5, standard 3) och bygg.mutation_krav (varna eller blockera)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Spärrarna tar emot de nya värdena och nekar fortfarande okända.
  msg := null;
  if pg_get_constraintdef((select oid from pg_constraint where conname = 'zeus_stegkontroller_steg_check')) !~ 'mutationer' then
    msg := 'verifierade steg saknar mutationer';
  elsif pg_get_constraintdef((select oid from pg_constraint where conname = 'zeus_utfall_steg_check')) !~ 'mutationer' then
    msg := 'utfallens steg saknar mutationer';
  elsif pg_get_constraintdef((select oid from pg_constraint where conname = 'zeus_utfall_kategori_check')) !~ 'mutanter_overlevde' then
    msg := 'utfallens kategorier saknar mutanter_overlevde';
  elsif pg_get_constraintdef((select oid from pg_constraint where conname = 'zeus_utfall_kategori_check')) !~ 'tester_roda'
     or pg_get_constraintdef((select oid from pg_constraint where conname = 'zeus_utfall_steg_check')) !~ 'aterstallning' then
    msg := 'en äldre kategori eller ett äldre steg föll bort';
  end if;
  test := 'verifierade steg och utfall tar emot mutationer; de äldre värdena finns kvar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_mutationstest() from public, anon, authenticated;
