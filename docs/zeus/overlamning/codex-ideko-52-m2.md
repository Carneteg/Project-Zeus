# codex-ideko-52-m2

- Mål: strukturera och återbruka säkra generella tekniska lärdomar med privata, spårbara belägg. M3 kopplar in konsumenter senare.
- Ägare / reserv: Codex / Claude (ingen parallell byggare).
- Gren och bas: codex/ideko-52-m2-510 från 380ad21051a223de56ee1e476c03d6bbfb83fb29. Utkast #1769; första kodkandidat 1a632192, fristående granskning på be5aa0a3; rättningens exakta head anges i PR.
- Gjort: 456 i drift via #1767. 510 ger en tom intern beläggsbank, sluten klassning, fasta råd först efter två oberoende projekt, återkallelse och API-spärr; ingen integration, kostnad eller drift.
- Rättat efter granskning: 343:s verkliga röktest kan ha testfall=false, så fast sandlåde-ID, aktuell röktestpekare och historisk nattlogg spärras. Negativa prov tillagda. Nytt P1 på 4906aa17: alla projektklass=test och done_test-uppdrag spärras även vid omläsning, 466 krävs. Historisk 456-bas utan 466 nekas atomiskt; sen 456-bas med 466 provas.
- Prov: tre statiska kontraktprov, skal- och Python-syntax gröna lokalt. PG16-beteende-, rollback- och externa API-prov ännu inte körda här; full CI på exakt head krävs.
- Nästa steg: fristående granskning och rättning vid fynd; låt #1761 och #1731 avsluta sin provkedja innan 510:s tur. Håll PR som utkast utan klar-for-merge tills granskad. Granskaren mergar, Claude ansvarar för versionsbundet driftflöde.
- Hinder: lokal PG16 saknas. Ingen betald provgren eller drift-ja beställd. Ingen ny del startas före M2:s kvitto.
- Senast uppdaterad: 2026-12-24 av Codex.
- Andel byggorder godkända på första försöket: ej nyavläst; inget påstående om aktuellt tal.
