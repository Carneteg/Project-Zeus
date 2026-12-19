-- 485: K1 (466) stoppar alla produktförslag. Rättning som reserv åt Codex (Tobias 2026-12-19 "rätta k1").
--
-- Fel 1, källkravet. 466:s trigger zeus_forslagskrav_466 kräver att varje rad i alternativ och antaganden har en
-- https-källa och ett datum. Förslagsuppdraget (pm, klass skriva) har ingen webbsökning, så modellen har inga källor.
-- Den utelämnar då listorna, verifieringen underkänner svaret och uppdraget blir failed. Så föll Elpriskollen Pro
-- två gånger 2026-12-18 (uppdragen 4116bfdf och c4c945b5). Inget nytt förslag har skrivits sedan 466 driftsattes.
-- 485 godtar en rad vars kalla är ordet overifierad: ett antagande som är märkt som overifierat i stället för en
-- påhittad adress. En rad med https-källa kräver som förut ett datum som inte ligger i framtiden. Allt annat nekas som
-- förut (tom text, annan kalla, http, påhittat ord). Listorna måste fortfarande finnas och vara icke-tomma, varje
-- alternativ har skillnad och farskhet minst 10 tecken.
-- Rollpaketet (zeus_produktforslag_rollpaket_433) säger nu hur raderna ska se ut, med ett exempel i JSON-blocket:
-- kalla är en https-adress ur underlaget, annars overifierad, och adressen får aldrig hittas på.
--
-- Fel 2, namnkontrollen. Godkänn kräver ett kvitterat namnprov (zeus_namnkvitto_466). Namnkön har aldrig startat:
-- rollerna zeus_namn_las_466 och zeus_namn_spara_466 finns inte i drift och ZEUS_PRV_SOK_API är tom. Inget förslag
-- kan alltså godkännas. 485 kräver namnprovet bara när namnkontrollen är aktiv, det vill säga när båda rollerna finns
-- (zeus_namnkontroll_aktiv_485). Annars går godkännandet igenom och händelsen namnkontroll_ej_aktiv_485 loggas med
-- förslaget. När ägaren skapar rollerna gäller kravet igen utan ny migration.
--
-- Ändrar två funktioner genom exakta textbyten (varje byte måste träffa exakt en gång, annars stoppar installationen).
-- Originalkällorna sparas i zeus_kalla_485 och återställs av supabase/rollback/485_k1_overifierad.sql, som måste köras
-- före 466:s återställning. Nytt: zeus_forslagsrad_ok_485(jsonb), zeus_namnkontroll_aktiv_485() och
-- zeus_selftest_k1_overifierad_485() (security definer, ingen API-roll), tabellen zeus_kalla_485 (RLS, ingen policy).
-- Inga rader ändras vid installationen. Prov: zeus_selftest_k1_overifierad_485 (12 delar) och tests/db/k1_485.sh.

do $sparr485$
begin
  if to_regprocedure('public.zeus_forslagskrav_466()') is null
     or to_regprocedure('public.zeus_produktforslag_rollpaket_433()') is null then
    raise exception '485 kräver 466 (zeus_forslagskrav_466) och 433 (zeus_produktforslag_rollpaket_433)';
  end if;
  if to_regclass('public.zeus_kalla_485') is not null then
    raise exception '485 är redan installerad';
  end if;
end $sparr485$;

create table public.zeus_kalla_485(fn text primary key, fore text not null, efter text not null);
alter table public.zeus_kalla_485 enable row level security;
revoke all on public.zeus_kalla_485 from public, anon, authenticated, service_role;

-- En rad i alternativ eller antaganden: text, och antingen https-källa med datum som inte ligger i framtiden, eller
-- kalla overifierad. Ett ogiltigt datum ger false, inte ett fel.
create function public.zeus_forslagsrad_ok_485(rad jsonb)
returns boolean
language plpgsql stable set search_path = public, pg_temp as $rad485$
begin
  if jsonb_typeof(rad) <> 'object' or coalesce(length(btrim(rad ->> 'text')), 0) < 3 then
    return false;
  end if;
  if rad ->> 'kalla' = 'overifierad' then
    return true;
  end if;
  if coalesce(rad ->> 'kalla', '') !~ '^https://[^ ]+' or coalesce(rad ->> 'datum', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    return false;
  end if;
  begin
    return (rad ->> 'datum')::date <= current_date;
  exception when others then
    return false;
  end;
end $rad485$;
revoke all on function public.zeus_forslagsrad_ok_485(jsonb) from public, anon, authenticated, service_role;

create function public.zeus_namnkontroll_aktiv_485()
returns boolean
language sql stable set search_path = public, pg_temp as $aktiv485$
  select to_regrole('zeus_namn_las_466') is not null and to_regrole('zeus_namn_spara_466') is not null
$aktiv485$;
revoke all on function public.zeus_namnkontroll_aktiv_485() from public, anon, authenticated, service_role;

do $patch485$
declare r record; ursprung text; ny text;
begin
  for r in select fn, array_agg(a order by nr) a, array_agg(b order by nr) b from (values
    (1, 'zeus_forslagskrav_466()',
     $a$    if (rad->>'kalla' ~ '^https://[^ ]+' and rad->>'datum' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        and (rad->>'datum')::date <= current_date and length(btrim(rad->>'text'))>=3) is not true then
      raise exception '466: text, källa och datum krävs';$a$,
     $b$    if zeus_forslagsrad_ok_485(rad) is not true then
      raise exception '466: text, källa och datum krävs (485: eller kalla overifierad)';$b$),
    (2, 'zeus_forslagskrav_466()',
     $a$  if new.status='godkand' and not exists(select from zeus_namnkvitto_466 k join board_projects b$a$,
     $b$  if new.status='godkand' and not zeus_namnkontroll_aktiv_485() then
    insert into agent_events(event_type,data) values('namnkontroll_ej_aktiv_485',
      jsonb_build_object('forslag',new.id,'project_id',new.project_id,'version',new.version));
  end if;
  if new.status='godkand' and zeus_namnkontroll_aktiv_485() and not exists(select from zeus_namnkvitto_466 k join board_projects b$b$),
    (3, 'zeus_produktforslag_rollpaket_433()',
     $a$'Lägg i forslag två icke-tomma listor alternativ och antaganden med text, kalla (https) och datum (ÅÅÅÅ-MM-DD). '$a$,
     $b$'Lägg i forslag två icke-tomma listor alternativ och antaganden. Varje rad har text, kalla och datum (ÅÅÅÅ-MM-DD). '
    || 'kalla är en https-adress som står i underlaget. Finns ingen sådan adress: skriv kalla "overifierad". '
    || 'Hitta aldrig på en adress. '$b$),
    (4, 'zeus_produktforslag_rollpaket_433()',
     $a$'"kostnad_sek": 100, "tid_dagar": 5}, "fragor"$a$,
     $b$'"alternativ": [{"text": "ett annat sätt att lösa behovet", "skillnad": "hur förslaget skiljer sig", '
    || '"kalla": "overifierad", "datum": "ÅÅÅÅ-MM-DD"}], "antaganden": [{"text": "det du antar", '
    || '"kalla": "https-adress ur underlaget eller overifierad", "datum": "ÅÅÅÅ-MM-DD"}], '
    || '"farskhet": "hur gammal datan får vara jämfört med löftet", '
    || '"kostnad_sek": 100, "tid_dagar": 5}, "fragor"$b$)
  ) v(nr, fn, a, b) group by fn loop
    ursprung := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    ny := ursprung;
    for i in 1..cardinality(r.a) loop
      if cardinality(string_to_array(ny, r.a[i])) <> 2 then
        raise exception '485: fel träffantal i % (byte %)', r.fn, i;
      end if;
      ny := replace(ny, r.a[i], r.b[i]);
    end loop;
    execute ny;
    insert into public.zeus_kalla_485 values (r.fn, ursprung, md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)));
  end loop;
end $patch485$;

create function public.zeus_selftest_k1_overifierad_485()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov485$
declare
  krav text := pg_get_functiondef('public.zeus_forslagskrav_466()'::regprocedure);
  paket text := zeus_produktforslag_rollpaket_433();
begin
  return query select '1. Overifierad rad godtas',
    zeus_forslagsrad_ok_485('{"text":"Kunden vill ha mejl","kalla":"overifierad"}'), 'ok';
  return query select '2. Overifierad rad med datum godtas',
    zeus_forslagsrad_ok_485('{"text":"Kunden vill ha mejl","kalla":"overifierad","datum":"2026-12-19"}'), 'ok';
  return query select '3. https-källa med dagens datum godtas',
    zeus_forslagsrad_ok_485(jsonb_build_object('text','Spotpris per timme','kalla','https://example.se/a',
      'datum',to_char(current_date,'YYYY-MM-DD'))), 'ok';
  return query select '4. https-källa utan datum nekas',
    not zeus_forslagsrad_ok_485('{"text":"Spotpris per timme","kalla":"https://example.se/a"}'), 'ok';
  return query select '5. Datum i framtiden nekas',
    not zeus_forslagsrad_ok_485(jsonb_build_object('text','Spotpris per timme','kalla','https://example.se/a',
      'datum',to_char(current_date + 2,'YYYY-MM-DD'))), 'ok';
  return query select '6. Ogiltigt datum nekas utan fel',
    not zeus_forslagsrad_ok_485('{"text":"Spotpris per timme","kalla":"https://example.se/a","datum":"2026-13-45"}'), 'ok';
  return query select '7. Saknad källa, http och annat ord nekas',
    not zeus_forslagsrad_ok_485('{"text":"Spotpris per timme"}')
      and not zeus_forslagsrad_ok_485('{"text":"Spotpris per timme","kalla":"http://example.se","datum":"2026-12-01"}')
      and not zeus_forslagsrad_ok_485('{"text":"Spotpris per timme","kalla":"antagande"}')
      and not zeus_forslagsrad_ok_485('{"text":"Spotpris per timme","kalla":"Overifierad"}'), 'ok';
  return query select '8. Tom text och fel typ nekas',
    not zeus_forslagsrad_ok_485('{"text":"  ","kalla":"overifierad"}')
      and not zeus_forslagsrad_ok_485('"overifierad"'::jsonb), 'ok';
  return query select '9. Triggern använder radkontrollen och namnkontrollens läge',
    krav like '%if zeus_forslagsrad_ok_485(rad) is not true then%'
      and krav like '%and zeus_namnkontroll_aktiv_485() and not exists(select from zeus_namnkvitto_466%'
      and krav like '%''namnkontroll_ej_aktiv_485''%'
      and krav like '%466: förslagets underlag saknas%' and krav like '%466: jämför alternativen%',
    'ok';
  return query select '10. Namnkontrollen är aktiv bara när båda rollerna finns',
    zeus_namnkontroll_aktiv_485() = (to_regrole('zeus_namn_las_466') is not null
                                    and to_regrole('zeus_namn_spara_466') is not null),
    zeus_namnkontroll_aktiv_485()::text;
  return query select '11. Rollpaketet visar overifierad och exemplet, 452:s text är kvar',
    paket like '%skriv kalla "overifierad"%' and paket like '%Hitta aldrig på en adress%'
      and paket like '%"antaganden": [{"text": "det du antar"%' and paket like '%"farskhet": %'
      and paket like 'Rollpaket produktförslag (433, 452), version 2.%'
      and paket like '%"kostnad_sek": 100, "tid_dagar": 5}, "fragor": [{"amne": "gemener_och_understreck"%',
    'ok';
  return query select '12. Funktionerna saknar API-roll',
    not has_function_privilege('authenticated', 'public.zeus_forslagsrad_ok_485(jsonb)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_namnkontroll_aktiv_485()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_selftest_k1_overifierad_485()', 'execute'),
    'ok';
end $prov485$;
revoke all on function public.zeus_selftest_k1_overifierad_485() from public, anon, authenticated, service_role;
