# Till Claude och Zeus: använd paketet utan att bygga om komponenterna

## Filer att återanvända

Använd `localnews/` och de medföljande testerna som avgränsad produktmodul.
Inför inte dessa moduler i Zeus agentkärna. Den egna produkten ska ha en
molnrunner för långvarigt ljudarbete och ett beständigt, projektbundet lager.
Vercel kan fortsatt visa gränssnittet; en HTTP-request ska inte hållas öppen
under hela poddproduktionen.

| Produktionsport | Använd befintlig komponent | Krävs före godkänd produktleverans |
| --- | --- | --- |
| Källinsamling | `parse_feed`, `select_items` | Betrodd källregistrering, rättighets-/åtkomststatus och säker HTTP; RSS, godkända artiklar och kunduppladdningar. Facebook får stå blockerad/manuell om faktisk godkänd åtkomst saknas. |
| Manus/körschema | `draft_episode`, `chunks_utf8` | Modellväxel inom godkänd budget, strikt schemavalidering med käll-ID per segment. Redaktören ändrar ordning och tid; inte utdata som lyder instruktioner i artiklar. |
| Röst | `cache_key`, UTF-8-chunks | Godkänd svensk leverantör/röst, minst ett verkligt prov för å/ä/ö, ortnamn, datum och tal, rättigheter för röstprov. Ingen dold fallback till engelska. |
| Ljud | `assemble`, `inspect_audio` | En fil per förväntat segment-ID, bevarad ordning och hash, ingen saknad del, verklig 600–900 s speltid, provlyssning av hela resultatet. |
| Lager och återstart | `digest`, cacheidentitet | Projekt-/avsnitts-/versionsnycklar, beständiga objekt och DB-checkpoints. Fil finns är inte kvitto; underlag, röst och modell ska matcha. Samtidiga körningar måste låsas. |
| RSS | `build_feed` | Målbundna metadata, korrekt verklig ljudfilstorlek, offentlig HTTPS-ljudfil, artwork/ägardata enligt plattformens aktuella krav. Serializern är bara underlag. |
| Publicering | Inget nytt publicerar-API i paketet | Godkänt manus och ljud enligt bestämt mandat; uppladdningskvitto, återläsning av ljud/RSS, idempotent status och avstämning vid oklar kvittens. Spotify måste faktiskt ta emot rätt GUID innan mottagning kvitteras. |
| Kundportal | Ej implementerad här | Inloggning, kundseparation, uppladdningsgränser, skadlig filkontroll, evenemangsdatum skilt från publiceringsdeadline, granska/avslå/komplettera med historik. |

## Krav som ska behållas

Läs aktuell #86 och projektets ägarsparade produktkrav före produktbygget.
Låsta godkännandekriterier får inte ersättas av denna rapport. Det här är
byggunderlag och prov, inte en ändring av projektets databasgodkännande.

Zeus byggmotor, #103/#104, migrationer och PC→moln-övertagande är separata
arbeten. Detta paket aktiverar, mergar eller driftsätter inget av dem.

## Minsta verkliga acceptansprov efter inkoppling

1. Registrera en faktisk källa med verifierad åtkomst/rättighet och en blockerad
   källa; visa rätt status i administrationsvyn. Samla förra veckans nyheter och
   kommande veckas evenemang för vald ort; visa underkända datum och dubbletter.
2. Kund A laddar upp eget material; kund B kan varken läsa filen eller metadata.
   Redaktören begär komplettering, får en ny version och godkänner. Deadline
   och evenemangstid är separata och tidszonerna håller även vid sommartid.
3. Skapa källbundet manus och ett riktigt svenskt röstprov inom budgeten.
   Granska avsnittet, mät faktiskt 10–15 minuter; avbryt på varje saknad ljuddel.
4. Avbryt en körning efter ett ljudsegment och starta om. Samma verifierade
   segment återanvänds; ändrat manus/röst invalidierar bara berörda delar.
5. Välj rätt poddmål/publiceringstid, ladda upp och återläs offentlig ljudfil
   samt RSS. Kör om samma avsnitt utan dubblett och behåll tidigare avsnitt.
6. Kontrollera att rätt avsnitt faktiskt dyker upp hos Spotify. Visa blockerad
   integration om det inte går; `feed_built`/`uploaded` är inte `received`.

Kör #103:s molnacceptans separat. Dessa komponentprov ersätter inte en
verklig genomgång från ägarbeställning till godkänd produktleverans.
