# Projektflikar: rättning av R1/R2 — 2026-10-20

Tobias beställde ”rätta”. Claude levererade a29e15fcca5d68d23c41e555789491751c7d8b9b i #111, med R2 och de första R1-fallen rättade. Codex övertog därefter en avgränsad komplettering i kommentar6295280742.

## Resultat

| Fall | Korrekt beteende |
|---|---|
| Första läsningen ger response.error | Visar att projektet inte kunde hämtas. |
| Lyckad tom läsning följd av response.error | Visar läsfel; påstår inte fortsatt att projektet saknas. |
| Lyckad läsning av annat projekt följd av fel | Det valda projektets läge visas som okänt. |
| Cache finns när läsningen misslyckas | Senaste data står kvar med synlig inaktuell-varning; återhämtning tar bort den. |
| Aktivt, pausat eller avslutat | Statuschipet följer projektets faktiska status i båda detaljvarianterna. |
| Loaderkvittens saknas | Räknas inte som lyckad första läsning. |

Claudes statusrättning bevaras. Codex ändrar två villkor i22: felgrenen beror på pfFel även efter tidigare lyckad läsning, och bara return true kvitterar lyckad läsning. Byggversionen är projektflikar-3.

## Verifiering

Sex normala Node/vm-regressioner kör verkliga07/22, med offlineattrappad databas/DOM. På a29e15f reproducerades tre assertionfel utan test-errors; efter rättningen6/6gröna. Testfilen krävs från test-projektforlopp.cjs och följer därför befintligt obligatoriskt klientjobb. Browserresan kompletteras med tom→fel→tom och avslutad status.

Oberoende faktiskt anropad läsgranskare godkänner källfil22 och testfilen på nedanstående SHA256 utan blockerare. Han körde6/6, befintligt projektförloppsprov och build--check. Han återinförde separat de gamla villkoren i minnet: två respektive en assertion fångar regressionerna.

| Fil | SHA256 |
|---|---|
| sites-admin/src/js/22-projektflikar.js | 54981d5278b00798a1d128426355b1a03b5f4b352a6f72515a9be7e3cbc51158 |
| sites-admin/test-projektflikar.cjs | ac41a3e3f88df388715e008c9cf664bc548814d1251a7bf5d01384f37334059e |

Sidan är byggd och build--check aktuell. Browserprovet är källgranskat men inte lokalt kört eftersom Playwright/Chromium saknas här; CI ska verifiera det på sluthead. Ingen komplett lokal repo/DBsvit påstås. Ett faktiskt avvisat Promise i äldre loadPortfolio är en separat uppföljning; detta kvitto gäller response.error och de dokumenterade statusfallen.

## Integration och handoff

Utgår från main502dfbe425195edda14f3b23b263f4a46394dab2 och bevarar hela levererade111-historiken som andra Git-förälder. Main:s aktiverings- och117-molnstarträttning,02/19/infra-kontrakt samt all cloud/SQL/workflowkod bevaras. Gemensamma dokument får bara tillägg och111:s tidigare överlämning bevaras. Äldre122-diagnostik gäller den historiska33a574f-koden; den är inte ett krav att felen ska finnas kvar.

Claude ska områdesgranska denna smala komplettering på exakt ny head. Fyra gröna obligatoriska kontroller på sluthead och aktuell main krävs före merge. Ingen driftkvittens, ny pipeline, produktionsSQL, budget-/kvot-/mandat-/flaggändring eller affärsprojektstart görs av denna rättning.
