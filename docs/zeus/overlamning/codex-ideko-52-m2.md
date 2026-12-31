# codex-ideko-52-m2

- Mål: strukturera och återbruka säkra generella tekniska lärdomar med privata, spårbara belägg. M3 kopplar in konsumenter senare.
- Ägare / reserv: Codex / Claude (ingen parallell byggare).
- Gren och bas: codex/ideko-52-m2-510 från 380ad21051a223de56ee1e476c03d6bbfb83fb29. Utkast #1769; första kodkandidat 1a632192, fristående granskning på be5aa0a3; rättningens exakta head anges i PR.
- Gjort: 456 i drift via #1767. 510 ger en tom intern beläggsbank, sluten klassning, fasta råd först efter två oberoende projekt, återkallelse och API-spärr; ingen integration, kostnad eller drift.
- Rättat efter granskning: 343:s verkliga röktest kan ha testfall=false, så fast sandlåde-ID, aktuell röktestpekare och historisk nattlogg spärras. Negativa prov tillagda. Nytt P1 på 4906aa17: alla projektklass=test och done_test-uppdrag spärras även vid omläsning, 466 krävs. Historisk 456-bas utan 466 nekas atomiskt; sen 456-bas med 466 provas.
- 2026-12-25 tog Codex in main 00d5a590 efter kvitto 8058646436 på 927a9b66. X7 behåller 507, 508, 511 och 502 samt 510 efter 466. G0 flyttar 510 till klonen efter 456 och 466. Nytt negativt prov täcker båda felplaceringarna.
- Advisors i Supabase och repots bas var 47/0/180/1. Statisk beräkning ger 48/0/180/1 för 510. SQL och återställning är oförändrade.
- Prov lokalt före push: båda CI-felen reproducerade och rättade. 209 prov i kontrakt, reservationer, Advisors, G0-ordning och 510, varav ett hoppades över, inga fel. Exakt head och fortsatta provresultat redovisas i #1769.
- Nästa steg: fristående granskning på exakt head. Samordna main i #1769 innan full kedja. Håll som utkast utan klar-for-merge tills granskad. Inget eget merge- eller driftbeslut. M3 och #1746 väntar.
- Hinder: full CI och driftkvitto återstår. Inga betalda resurser beställda.
- Senast uppdaterad: 2026-12-25 av Codex.
- Andel byggorder godkända på första försöket: ej nyavläst.
