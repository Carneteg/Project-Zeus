# G0 och vattensidans mätunderlag

Codex äger [#1237](https://github.com/Carneteg/Project-Zeus/pull/1237) på `codex/g0-orderkvitto-376`. Före stationsrättningen var senast verifierade revision `037cba92c855b4c15f51b1edff48e8894a6ddf32`. [Ordinarie CI, G0-kvitton, källmätningar och fristående granskning](https://github.com/Carneteg/Project-Zeus/pull/1237#issuecomment-7332582099)

Vid fel i den senaste identifierade stationsraden ska sidan visa felet för den badplatsen. Övriga badplatser och det regionala vattenståndet kan fortfarande ha giltiga värden. Den nätlösa regressionen matar in kommunens svarsformat och kontrollerar vad Chromium visar. Kör `python3 -m unittest tests.db.g0_orderkvitto_vatten.test_kallor tests.db.g0_orderkvitto_vatten.test_badplatser` med installerad Chromium.

En ofullständig eller motsägelsefull ny vattenståndsmätning vid Malmö hamn visas vid alla tre badplatserna. En entydig tidigare nivå visas med sin ursprungliga mättid och kvalitetskod. Badtemperaturerna har egna mätserier och dagsutfallet för vattenståndet förblir obekräftat tills den senaste nivån går att avläsa.

Omprovet på basen `40a90bb1` återgav två fel. En nytillkommen rad från en känd givare utan stationsadress räknades som om den tidigare mätningen fortfarande var bekräftad. Två olika badtemperaturer inom samma sekund förlorade sin inbördes ordning. Rättningen bevarar en tidigare verifierad temperatur vid saknad adress och håller andra givares mätningar läsbara. Källprovet kontrollerar även avvikande adress, ogiltig UTC-offset och mättider med högre precision än provet kan återge. Chromium jämför mättiden med källkontrollens tid till mikrosekunden och visar en tidszonslös uppgift separat.

De offentliga källorna gav den 3 december aktuella temperaturer vid Ribersborg och Sibbarp samt ett regionalt vattenstånd vid Malmö hamn. Scaniabadets senaste verifierade temperatur var från den 15 september. [GitHub Actions källuttag och nätlösa webbläsarprov](https://github.com/Carneteg/Project-Zeus/actions/runs/47044821848/job/144041873460)

Det riktade arbetsflödet i PR:n hämtar därefter två offentliga källor och sparar webbsida, bilder och mättider. Mätvärden kan ha olika ålder. Verifierad produktionsrelease och projektets slutattest återstår.
