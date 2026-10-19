# BO-ZEUS-03: Begränsat molnprov

**Status:** KOD KLAR. Se [INDEX](INDEX.md).

## Mål

Bevisa att ett enda säkert analysuppdrag kan köras utan den lokala datorn.

## Omfattning

1. Förkontroll, ensam exekverare, enbart via växeln, kostnadstak 10 kr, tidsgräns och checkpoint.
2. PC-köragenten stängs före provet enligt planen.
3. Ett verkligt underlag, en manuell molnkörning, kostnadsbokföring och ett test av nödstoppet.
4. PC-köragenten återställs om exitkriterierna inte nås.

## Beroenden

BO-ZEUS-00, och en robust grund från BO-ZEUS-02. Omförsöket vid tomma svar (#36) bör vara mergat före provet.

Detta direktiv är inget godkännande att merga, slå på eller köra.

## Data- och API-kontrakt

Inga nya kontrakt. Provet använder befintliga delar:
- `agent_workers`;
- `claim_next_task_ws`;
- lås 042;
- `zeus_cloud_files` (047);
- växelns logg;
- förmågan `ide_underlag` (#32, i drift).

## Säkerhetsgrindar

- `EXECUTION_APPROVED` blir True bara genom #35 efter Tobias ja.
- Workflowen körs bara manuellt (`workflow_dispatch`) på main, genom miljön `zeus-cloud`.
- Förkontrollen nekar leverantörsnycklar i runnern.
- `tobias-pc-1` får `enabled=false` före provet. Det är en UPDATE med WHERE på en rad, med ångra-SQL i planen, och kräver Tobias ja.
- Taket är 10 kr per uppdrag i växeln.

## Tester

- `cloud/` har 41 tester.
- #35 byter spärrtestet mot tester av manuell körning.
- Förkontrollen körs i CI (`zeus-cloud-preflight.yml`).

## Exitkriterier

- Uppdraget tas exakt en gång.
- Resultat, kostnad och händelser går att spåra.
- Ingen leverantörsnyckel finns i runnern.
- Nödstoppet fungerar, och ingen parallell exekverare uppstår.
- Uttrycket "molnet fungerar" används först efter verifieringen.

## Rollback

1. Sätt tillbaka `tobias-pc-1` med `enabled=true` (ångra-SQL finns i testplanen).
2. Starta PC-köragenten.
3. Revertera #35 så att `EXECUTION_APPROVED = False` gäller igen.

## Ägaråtgärder

Varje steg är ett separat ja:
1. Merga #34 (testplanen).
2. Merga #35.
3. Godkänna att `tobias-pc-1` stängs av.
4. Starta `workflow_dispatch`.
5. Bedöma resultatet.

## Demonstrationsscenario

DOCX-underlaget `b4d1a53f…` får "Analysera igen". Molnet tar uppdraget, skapar idékortet eller rapporterar ett ärligt fel, kostnaden syns i växelns logg och nödstoppet prövas. Detta följer `docs/cloud/TESTKORNING-2026-10-19.md` i #34.

## Leveranskvitto

Workflowkörningens id och logg utan hemligheter, uppdragets id och status, växelrader med summa ≤ 10 kr, idékortets metadata och resultatet av nödstoppsprovet. Allt dokumenteras i OVERLAMNING.

## Nuläge (2026-10-19)

- **Kod klar:**
  - #35, med grön CI;
  - #34, testplanen, som är öppen och **inte mergad**.
- **I drift:** inget.
- **Blockerare:** Tobias beslut om #34 och #35, och om avstängningen av PC:n.
- **Nästa ägarbeslut:** merga #34 och #35, i den ordningen.
