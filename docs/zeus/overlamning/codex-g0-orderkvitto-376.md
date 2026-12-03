# G0 och vattensidans mätunderlag

Codex äger [#1237](https://github.com/Carneteg/Project-Zeus/pull/1237) på `codex/g0-orderkvitto-376`. Före stationsrättningen var senast verifierade revision `037cba92c855b4c15f51b1edff48e8894a6ddf32`. [Ordinarie CI, G0-kvitton, källmätningar och fristående granskning](https://github.com/Carneteg/Project-Zeus/pull/1237#issuecomment-7332582099)

Vid fel i den senaste identifierade stationsraden ska sidan visa felet för den badplatsen. Övriga badplatser och det regionala vattenståndet kan fortfarande ha giltiga värden. Den nätlösa regressionen matar in kommunens svarsformat och kontrollerar vad Chromium visar. Kör `python3 -m unittest tests.db.g0_orderkvitto_vatten.test_kallor tests.db.g0_orderkvitto_vatten.test_badplatser` med installerad Chromium.

En ofullständig eller motsägelsefull ny vattenståndsmätning vid Malmö hamn visas vid alla tre badplatserna. En entydig tidigare nivå visas med sin ursprungliga mättid och kvalitetskod. Badtemperaturerna har egna mätserier och dagsutfallet för vattenståndet förblir obekräftat tills den senaste nivån går att avläsa.

Det riktade arbetsflödet i PR:n hämtar därefter två offentliga källor och sparar webbsida, bilder och mättider. Mätvärden kan ha olika ålder. Verifierad produktionsrelease och projektets slutattest återstår.
