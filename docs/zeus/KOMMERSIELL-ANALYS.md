# Från produktförslag till kundbevis

Lokal kandidat. 486 (ersätter 458) utvecklar projektledarens befintliga rollpaket. 487 (ersätter 459) specificerar råvärden i veckorapporten. Inga nya tabeller, arbetare, kanaler eller scheman. Dokumenterade rollpaket är underlag för H7 tills de kopplats till granskade körvägar.

## Hur arbetet går till

1. Projektledaren läser ägarens avsikt och senaste ändring. I produktförslagets befintliga fält skiljer projektledaren mellan kundproblem, dagens alternativ, segment, betalare, källbelägg och hypotes. 415 binder texten till uppdraget med en kontrollsumma. 433 beställer och läser svaret. Formatkontroll bevisar inte analysens kvalitet.
2. Marknadsföraren föreslår ett observerbart kundinitiativ på en godkänd yta och marknadschefen granskar beläggen. Säljaren kontrollerar erbjudandet mot tidigare beslut och säljchefen granskar testläge, villkor och ekonomiskt utfall. Underlagen får inte utöka mandatet.
3. Först efter produktbeslut, budgetkontroll, behörig exekvering och relevanta ägarbeslut får en åtgärd ske. Ett befintligt giltigt beslut återanvänds inom sitt omfång. En kund som själv begär en betald tjänst efter att ha sett priset ger en intressesignal. Verifiera betalningen separat. Skilj ett första köp från lönsam eller återkommande efterfrågan.
4. Rapportera per projekt och fast period. Spara råvärden. Ett matchande besöks-id i samma projekts leveranskvitto styrker prov. En markör utan kvitto är endast en indikation. Övrig trafik har okänt ursprung. Saknas en verifierad nämnare är konverteringsgraden okänd.
5. Håll globala schemakontroller utanför projektets kundmått. Stäm av leverantörens id, leverans, kundens svar och betalning var för sig. Kontrollera återbetalningar, betalningsläge, avtalat pris och oberoende kund i betalningskällan. Tekniska prov och egna köp räknas aldrig som efterfrågan.

## Driftberoenden och prov

- 334 läser grundmandat och tillägg. 133:s driftvy och 143:s projektläge visar grundraden. Använd aldrig dessa visningsfält som behörighetsbeslut.
- 364 filtrerar daglig projektdispatch vid saknad arbetare. 415:s rollsvep gäller QA. Ta inte bort filtret. För nästa interna prov ska projekt-vd kunna beställa ett avgränsat textutkast via 415 i projektets kontext. Före påslag krävs separat kontroll av rollklass, svarsläsare, budget, återförsök och H7 mot aktuell text. Ingen direkt koppling från ett modellsvar till en extern effekt.
- Använd scripts/projekt_besok_underlag.sql i en behörig lässession med projekt-id och två tidsgränser för trafikklassningen. Där omfattar oklassificerade även lösa provmarkörer. För affärsbedömningen behövs dessutom egna belägg för oberoende kund och avstämda betalningar. Rapportprovet i #1585 använder enbart syntetiska data.
- Före drift krävs de vanliga testerna och versionsbundna besluten. Återställ via motsvarande filer under supabase/rollback. Historiska agentuppdrag, besök och kvitton ändras inte.

## Källor och kontrollsummor

Självständigt formulerade svenska arbetsinstruktioner. Båda projekten har MIT-licens. Källornas Git-blobbar kontrollerades vid nedanstående revisioner. Ingen extern kod importeras. Godkänt modellprov och verklig effekt bedöms separat.

| Metod | Revision | Git-blob |
|---|---|---|
| [beachhead-segment](https://github.com/phuryn/pm-skills/blob/9af7bfd0bc47fdad43c2eaa7a43cd13918e7aaef/pm-go-to-market/skills/beachhead-segment/SKILL.md) | 9af7bfd0bc | `f9062151ea756462de19109d5268a65e046c0fcc` |
| [ideal-customer-profile](https://github.com/phuryn/pm-skills/blob/9af7bfd0bc47fdad43c2eaa7a43cd13918e7aaef/pm-go-to-market/skills/ideal-customer-profile/SKILL.md) | 9af7bfd0bc | `b07c067e84307a14b66f37e0a4633172cdb47ed9` |
| [gtm-strategy](https://github.com/phuryn/pm-skills/blob/9af7bfd0bc47fdad43c2eaa7a43cd13918e7aaef/pm-go-to-market/skills/gtm-strategy/SKILL.md) | 9af7bfd0bc | `4cbf41c642b04fc7d8e13f45e65b2159329cf2fb` |
| [product-marketing](https://github.com/coreyhaines31/marketingskills/blob/64d38bd2457a813a7c8db1f2f7d0a0cd87bdecb1/skills/product-marketing/SKILL.md) | 64d38bd245 | `e6321381b7c75aaecad12d445117b977b2878487` |
| [pricing](https://github.com/coreyhaines31/marketingskills/blob/64d38bd2457a813a7c8db1f2f7d0a0cd87bdecb1/skills/pricing/SKILL.md) | 64d38bd245 | `4d3e8cf4919fc174c3347b26234e3a25036d2580` |
| [analytics](https://github.com/coreyhaines31/marketingskills/blob/64d38bd2457a813a7c8db1f2f7d0a0cd87bdecb1/skills/analytics/SKILL.md) | 64d38bd245 | `e569468a606408e3c714fda86d0d4c074be5c906` |

Se även [operativt ansvar](OPERATIVT-MANDAT.md) och [leveransramverket](LEVERANSRAMVERK.md).
