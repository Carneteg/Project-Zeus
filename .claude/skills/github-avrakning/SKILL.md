---
name: github-avrakning
description: Rätta eller granska slutavräkning av GitHub Actions-körningar, prisunderlag och kvarhållna budgetreservationer.
---

# GitHub-avräkning

1. Skilj operativt utfall, reserverat belopp och verifierad slutkostnad.
   Runtime-finally, timeout-svep och HTTP200 är inga slutkostnadsbevis.
2. Läs en avslutad körning och alla dess jobb med fullständig paginering.
   Kontrollera repo, workflow, ref, försök, status, runnerklass och tider.
   Läs körningen igen efter jobben. Kör aldrig källkörningens kod eller artefakter.
3. Kräv ett entydigt SEK-pris med källa och giltighet för varje jobbs hela
   intervall. Inställningens reservationskurs är inte ett prisbevis.
   Prisbrist, API-fel eller ofullständig lista betyder okänt, aldrig noll.
4. Avrunda varje jobb separat; även fel och avbrott kostar. Endast bekräftat
   överhopp utan runner ger noll utan minutpris. Bevara exakt kvitto och pris.
5. Ta globala budgetlåset före körningsrader. Identisk replay ska vara
   idempotent och ändrat slutkvitto stoppas. Ett sent utfall får inte ersätta
   en verifierad slutkostnad. Behåll obokförda reservationer över månadsskifte.
6. Prova samma tidiga runtime-avslut rött före och grönt efter rättningen,
   saknat/utgånget pris, delvis lista, parallella jobb, sena utfall och två
   samtidiga avräkningar. Bevara gamla prov och deras riskfall.
7. Prova återställning före trafik och att återgång efter trafik inte kan
   släppa obokförda reservationer. Gör aldrig historisk ombokföring implicit.
8. Redovisa intern verifiering, faktiskt API-läsprov, native SQL/PostgREST,
   CI och drift separat. C-listans ägar-/driftgrindar består. Denna färdighet
   ger ingen produktionsfullmakt eller rätt att ändra pris eller budget.
