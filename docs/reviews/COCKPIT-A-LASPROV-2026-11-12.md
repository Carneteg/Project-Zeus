# Cockpit A: läsprov och korrigerad auditdiagnos

2026-11-12, Codex intern utredning. Ägaruppdrag:
[#143/6810860046](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6810860046).
Main vid läsningen: `9c2ea383547ea32c8b3d9c639b75ac77bb27bc70`.
Klientkandidat: `2bb9771f39313bae16c5ac3eaa17d7c58565ff00`.

## Vad som är byggt

Kandidaten filtrerar importerade projekt före idéernas radvalidering och
paginering. Ett trasigt vanligt idékort nekas fortfarande. Roadmap läser
plan, audit och arbetsläge var för sig: en felande källa döljer inte en läsbar
källa och blir inte en tom, frisk lista. Strikta kontrakt och projektnivåer
består. Detta är byggt och provat i klienten, inte infört i produktion.

På just `2bb9771`: 85 klienttestfiler och 144 Python-tester passerade, liksom
Chromium mot byggd sida med isolerad Supabase-fixtur. Browserprovet prövar
importformen, det trasiga vanliga kortet samt nekad audit respektive nekad
plan. Inga produktionsanrop gjordes från det provet. Bygget är reproducerbart.
Källisoleringens regression föll före rättningen. Ingen oberoende
slutgranskning eller PR-kod-CI påstås; Vercels förhandsvisning är separat.

## Rättelse av den tidigare grundorsaken

[Pass49-kvittot](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6811800152)
har korrigerats. Slutsatsen att auditens läsväg hade en belagd
behörighetskonflikt var felaktigt grundad på enbart heltabells-SELECT.
PostgreSQL kan ge SELECT på enskilda kolumner. Detta skyddsmönster finns
redan i migration 034 och uppmärksammas uttryckligen i 120.

Färsk katalogläsning den 12 november visar:

- `zeus_audit` och `zeus_secrets_oversikt` använder `security_invoker=true`.
- `authenticated` saknar heltabells-SELECT på `zeus_secrets`, men har SELECT
  på alla de metadatakolumner som översiktsvyn läser. Den skyddade kolumnen
  `vault_secret_id` är nekad och ingår inte i översiktsvyn.
- Rekursiv kontroll av vyberoenden hittar inga refererade kolumner utan
  SELECT. Alla nio publika funktioner som vyerna beror på får köras av rollen.
  RLS-policyernas refererade `is_admin()` får också köras.
- `authenticated` och `authenticator` har `statement_timeout=8s`.
  Det är konfiguration, inte bevis för att det aktuella felet är en timeout.
- 47/47 native-lästa auditrader följer det befintliga JSON-kontraktet,
  inklusive formatkontroll. Native-läsningen bevisar inte ägarens HTTP-väg.

Inga nyckelvärden lästes. Inga grants, RLS-regler, funktioner, vyer eller
sessionsidentiteter ändrades. Ingen ny metadataläsfunktion eller migration
behövs på grundval av den återtagna slutsatsen.

Kolumnrättigheten kan reproduceras med enbart katalogläsning:

```sql
select a.attname,
       has_table_privilege('authenticated', c.oid, 'SELECT') as table_select,
       has_column_privilege('authenticated', c.oid, a.attname, 'SELECT') as column_select
from pg_class c
join pg_attribute a on a.attrelid = c.oid
where c.oid = 'public.zeus_secrets'::regclass
  and a.attnum > 0 and not a.attisdropped
order by a.attnum;
```

## Kvar innan audit kan kallas lagad

Codex äger fortsatt A. Nästa diagnossteg är ett verkligt läskvitto från
ägarens befintliga inloggade flöde för `zeus_audit?select=*&limit=200`:
tid, HTTP-status, svarstid och eventuell felkod/meddelande. JWT, cookies,
API-nycklar och hemliga värden ska inte tas med i kvittot. Ingen sådan
ägarinloggad browser-/logganslutning har verifierats i detta pass.

Om svaret är 200 jämförs just den nyttolasten med klientens kontrakt.
Ett nekad-svar utreds mot det namngivna objektet; en faktisk timeout utreds
som prestandafel. Katalogrättigheter, native-läsning och ett fungerande
fixturprov ersätter inte detta kvitto. Grundorsaken är tills dess **okänd**.

Tre ordinarie PR:er fyller taket: #556, #740 och #745. Botkvittot #748 är
separat. Ingen ny PR öppnas över taket. A:s gren och tidigare felisolering
bevaras. B/C väntar efter A; Claudes D/E och andra skrivägares filer ändras
inte. Detta protokoll ger inga nya merge-, drift- eller behörighetsrättigheter.

## Underlag i den befintliga molnmiljön

- `pass50-source-evidence.json`: SHA256
  `85232986aa4bc75e0b7662cb1b23644f687476a85d081fee9b4af7cf20f84fed`.
- `pass50-audit-native-rows.json`: SHA256
  `08146c65f7d8eb0ae4588ef87a237c0b136877f758f0b0245bfa6a19803a9427`.

Filerna finns under `/workspace/zeus-audit283-evidence/`. Källpaketet innehåller
de faktiska katalogresultaten och den rekursiva läsfrågan. Testloggar från
`pass49-*` gäller den ovan angivna klientkandidaten och återanvänds inte som
nya CI-/granskningskvitton. Chatt-, CI- och anslutningskostnad är okänd.
