-- 454: Elpriskollens godkända produktförslag v1 blir "Ändra" med ägarens egen text, så att Zeus skriver ett förslag för
-- Elpriskollen Pro. En engångsrättning av ett svar; ingen funktion, tabell eller regel ändras.
--
-- Läget (läst med SELECT i drift 2026-12-13 16:15 UTC): förslag 735e4991-f757-47aa-abe0-252e93132aa4 (Elpriskollen,
-- version 1, gratissidan med dagsvy och annonser) besvarades 2026-12-13 15:57:15 UTC med godkann och kommentaren
-- "Gör om förslaget till Elpriskollen Pro: ...". Kommentaren var skriven för Ändra (texten kom från Claude i projektets
-- tråd för just Ändra). Godkännandet lade planeringsuppdraget e5609e47, som gav plan v11 (63177835, 95 kr, gratissidan,
-- status forslag, väntar på ägarens kort). 431 har ingen väg för ägaren att ändra ett godkänt förslag.
-- Ägarens beslut: se driftordningen (vantar/454.json), ordagrant från beslutskortet i projektets tråd.
--
-- 454 gör, och inget annat, i en transaktion:
--   1. Kontrollen överst: raden finns med status godkand, svar godkann, besvarad 2026-12-13 15:57:15 UTC och kommentaren
--      som börjar "Gör om förslaget till Elpriskollen Pro"; projektet har inget annat förslag; ingen byggorder hör till
--      plan v11. Annars stopp utan ändring. Finns raden inte alls (tom testdatabas) gör 454 ingenting.
--   2. Raden får status andring och svar andra (431:s egna värden för Ändra); kommentaren och besvarad_at står kvar.
--      Skrivs med 431:s markör zeus.produktforslag_fn. Inga triggrar reagerar på andring.
--   3. En rad i agent_events (produktforslag_rattat_454) med före- och efterläget.
-- Därefter lägger 433:s svep (cron 41 * * * *, en gång i timmen) ett nytt förslagsuppdrag till pm, med ägarens
-- kommentar i underlaget, när zeus_nasta_plan_hinder släpper. Dygnsspärren (237: högst ett planeringsuppdrag per projekt
-- och dygn) räknar från planeringsuppdraget e5609e47 (2026-12-13 15:57:15 UTC), så tidigast vid svepet 2026-12-14
-- 16:41 UTC. Nej-spärren (7 dagar) gäller inte: ägarens Nej på planens kort c37b3d8e (2026-12-13 16:43:37 UTC) har en
-- kommentar. Plan v11 rörs inte.
-- Återställning: supabase/rollback/454_pro_forslag_andra.sql (status godkand och svar godkann igen; 433:s trigger lägger
-- då ett planeringsuppdrag som vid ett vanligt godkännande). Prov: tests/test_migration_454.py.

do $rattning454$
declare
  f record;
begin
  select * into f from public.zeus_produktforslag where id = '735e4991-f757-47aa-abe0-252e93132aa4';
  if f.id is null then
    raise notice '454: förslaget finns inte här (inte drift); ingenting ändrat.';
    return;
  end if;
  if f.status = 'andring' and f.agarens_svar = 'andra' then
    raise exception 'zeus_spärr: 454: redan rättad; ingenting ändrat.';
  end if;
  if f.status <> 'godkand' or f.agarens_svar is distinct from 'godkann'
     or f.project_id <> '34892b56-244f-4bb0-b2f0-b39827af8644' or f.version <> 1
     or f.besvarad_at is distinct from '2026-12-13 15:57:15.348493+00'::timestamptz
     or coalesce(f.agarens_kommentar, '') not like 'Gör om förslaget till Elpriskollen Pro%' then
    raise exception 'zeus_spärr: 454: förslaget är inte i väntat läge (%, %); ingenting ändrat.', f.status, f.agarens_svar;
  end if;
  if exists (select 1 from public.zeus_produktforslag where project_id = f.project_id and id <> f.id) then
    raise exception 'zeus_spärr: 454: projektet har redan ett annat förslag; ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_byggorder where plan_id = '63177835-0bb0-400e-9668-3ac0921b7865') then
    raise exception 'zeus_spärr: 454: plan v11 har redan byggordrar; ingenting ändrat.';
  end if;
  perform set_config('zeus.produktforslag_fn', '1', true);
  update public.zeus_produktforslag set status = 'andring', agarens_svar = 'andra' where id = f.id;
  perform set_config('zeus.produktforslag_fn', '', true);
  insert into public.agent_events (event_type, data)
  values ('produktforslag_rattat_454', jsonb_build_object('project_id', f.project_id, 'forslag_id', f.id, 'version', f.version,
          'fore', jsonb_build_object('status', f.status, 'svar', f.agarens_svar),
          'efter', jsonb_build_object('status', 'andring', 'svar', 'andra'),
          'orsak', 'ägarens text var skriven för Ändra; ägarens beslut i driftordningen för 454'));
  if (select status from public.zeus_produktforslag where id = f.id) <> 'andring' then
    raise exception 'zeus_spärr: 454: rättningen syns inte efteråt';
  end if;
end $rattning454$;
