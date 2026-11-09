# Kontrollerad leverans under #688

Ägarbeslut i denna Codex-chatt 2026-11-09: ”Merga och driftsätt dessa”,
preciserat till ”alla som är kontrollerade skall mergas och driftsättas”.
Det ersätter testgrensbegränsningen för dessa kontrollerade kandidater.
#652:s historiska revisionsavvikelse hålls öppen och skrivs inte om till ACK.

## Versioner och scope

Main före första merge: e7959217e1fcc3732fd7030efed18c12d72fa41b.
#686 mergad normalt som 67ed0de0a6528aa8a298138f4105052a5e991f12 efter gröna
huvudjobb, riskkontroller och isolerat installations-/rollbackbevis274–276.
Dess ingående #682/#684/#685 införs inte en andra gång.

Denna leveransgren bevarar följande källheads som commitföräldrar:

| PR | Head | Leverans |
| --- | --- | --- |
| #650 | 989c3ca812654020132c3679517dec46958c4db0 | Befintligt266-kvitto, inte ny installation |
| #651 | fabd6d2392eb9dae4fcc75b544140377a8667e5d | Befintlig5000-budget, ingen budgetändring |
| #672 | 1f3b55eb52cef21bf5ad39fa35c1beec9f93fdbb | Skrivfritt läs-/importunderlag, ingen runtimeaktivering |
| #675 | a19975ec421d372783d65212c0edc17ec6fff918 | Modellanslutningar och verifierat återprov273 |
| #677 | eaf71a2519b5fae60df0d09df2200258957beaa9 | Befintligt272-kvitto, inte ny installation |
| #680 | 90ec2e43b959a3d7be425e1d7539867ca92c42be | Rapporter; kvarstående M1/M6 hålls öppna |
| #691 | b2ad05dfabfc71585e74feb3a695cc2151fba24d | Incidentbunden kod/diff och korrekt rapportstatus |

Konflikter: båda worker-startvägarna bevaras, utredningsdata kan inte routa till
fördelningsutfall, migrationsstatus förenar installerade266/272 med väntande273–276.
Byggd HTML genereras om från sammanslagna källor. README:s aktiva budget är5000.
Äldsta journaldagarna26–27oktober flyttas ordagrant till arkiv enligt befintlig
storleksregel; historik och stående regler behålls. CRLF i källfiler bevaras.

## Prov och risk

Kritisk risk för drift-/kvalitetsgrindar: tidigare riktiga Supabase-prov och
rollback för273 i #675 samt274–276 i #686 gäller oförändrade SQL-blobbar.
DRIFT_JA registrerar bara ägarens aktuella instruktion och exakta SQL-SHA256 för273–276.
Ingen historisk266-auktorisering läggs till i efterhand; kvittot beskriver faktisk installation.
Beskrivning,253 och det gamla beslutet om GitHub-väntan är oförändrade från main.
Ny kombinerad CI krävs före merge. Lokala resultat och CI redovisas på PR/#688
med exakt head. Intern separat agentgranskning är inte oberoende provider-ACK.

Full M3/M5, betrodd automatisk kritisk bevismatning och inloggad ägarresa är
fortsatt inte verifierade. Kritisk verkställighet förblir stängd utan sina bevis.
#672:s tidigare säkerhetsfynd är rättade enligt dess regressioner; sekretessfiltret
förblir restriktivt. #691:s CRLF-förslag är valfri robusthet: base64-data med
oväntad form avvisas, inget innehåll läcker och ingen felaktig målframgång skapas.

## Införande och återställning

1. Gröna kontroller på kombinerad head och normal skyddad merge.
2. Worker hämtas från låst main vid nästa ordinarie molnkörning.
3. Ordinarie zeus-drift-godkand kör273,274,275,276 i ordning, med main,
   DRIFT_JA, produktions-torrkörning, md5/självtester/advisors och kvitto.
4. Publicera samma Växel-kod efter273, med bevarad JWT-/auth-konfiguration.
5. Verifiera Vercels faktiska produktion och inloggad ägarresa separat.

Ingen ny modellprovning eller historisk massomkörning ingår. Befintligt5000-tak
är återläst i produktion och ändras inte. Före drift kan kod återställas med
vanlig revert-PR. Databasåterställning måste använda respektive testad framåtriktad
återställning och sin produktionsgrind; historiska kvitton raderas inte.

Miljöbegränsning vid förberedelsen: api.github.com nekas av lokal nätverkspolicy,
vilket hindrar CLI-start av driftworkflow. GitHub-anslutningen kan merga men har
inte workflow-dispatch. Vercel ger404 för känt projekt och tom projektlista i
rätt team; ingen ny webbresurs skapas som ersättning och inget driftkvitto antas.


## Slutgranskning före merge

Qodo fann därefter ett verkligt High i273:s advisorförväntan och ett Medium i
Edge:s tidiga operation-gate-nej. Båda är reproducerade och rättade i samma
leveransgren; [prov och begränsningar](ADVISOR-273-692-2026-11-09.md). Ny exakt-head
CI krävs. Ingen av de tidigare gröna körningarna återanvänds som nytt slutkvitto.

## Genomfört införande

#692 mergad som6b75392c3ba24169fd00b47ef65a2314fd5b6819. DB273–276 och Växeln23 är installerade och återlästa. [Faktiskt driftkvitto](MIGRATION-273-276-DRIFT-2026-11-09.md) ersätter vänteläget ovan; Vercels fulla produktionsverifiering och historiska revisionen återstår.
