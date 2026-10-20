# AI Lokalnyheter — separat produktprojekt

Ägarbeslut 2026-10-20: Zeus är projektkoordinatorn. AI Lokalnyheter är ett av projekten som Zeus koordinerar. Produktlogik, källor, manus, ljud, tester och produktberoenden hör till detta projekt, aldrig till Zeus kärna.

`reuse/` innehåller granskad komponentkod, analyser av sju poddrepon och provresultat. ZIP-filen innehåller samma fristående paket. Kör tester i `reuse/` med `python -m unittest discover -s tests -v`. Senaste omkörning: 35/35 gröna.

Zeus-analysen av LangGraph och övriga infrastrukturramverk är separat och ingår inte här. Detta paket installerar inget i koordinatorn och ändrar inga mandat, budgetar, flaggor eller driftsinställningar.

Status: komponentprov, inte färdig poddtjänst. Svensk AI-röst, riktiga källor, kundisolering och faktisk Spotify-mottagning återstår. Se reuse/INTEGRATION.md. Produktägare/granskare: Claude enligt ansvarsfördelningen.
