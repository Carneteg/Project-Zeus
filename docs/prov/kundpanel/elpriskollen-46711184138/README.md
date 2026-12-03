# Elpriskollens syntetiska kundprov den 1 december 2026

Fem skriptade profiler genomförde sju uppgifter två gånger i Chromium på en sparad kopia av den publika sidan med fasta prisdata. Den ursprungliga sammanställningen gav samma utfall för alla uppgifter. För morgondagsuppgiften saknas ett sparat 404-svar för det valda området, så bilden belägger den visade texten men lämnar hanteringen av 404 öppen. Prisvisningen efter snabba byten mellan elområden ingick inte. Kundnöjdhet, betalningsvilja och affärseffekt är okända. [Omprovets korrigering](https://github.com/Carneteg/Project-Zeus/pull/1250)

## Uppgifter och observationer

| Profil | Uppgift | Berörda krav | Observation | Underlag |
| --- | --- | --- | --- | --- |
| Första timavtalet | Läs priset i eget elområde | K1, K5 | Timlistan visade 19,0 öre/kWh i SE2 klockan 18. Enheten syntes. Bredd 360 px. | [Bild](first/forsta_timavtalet-area.png) |
| Skiftarbetaren | Hitta tre billiga timmar | K2 | I dagens synliga sammanfattning anges intervallet 17.00–20.00. | [Bild](first/skiftarbetaren-area.png) |
| Regelbunden prisläsare | Öppna sidan igen | K1 | Återbesöket visade SE2 och 24 läsbara timmar. | [Bild](first/regelbunden_prislasare-reload.png) |
| Regelbunden prisläsare | Hitta tre billiga timmar | K2 | I dagens synliga sammanfattning anges intervallet 17.00–20.00. | [Bild](first/regelbunden_prislasare-reload.png) |
| Morgondagsplaneraren | Läs besked om morgondagens priser | K1, K3 | Morgondagens priser kommer vanligtvis efter klockan 13. | [Bild](first/morgondagsplaneraren-area.png) |
| Flyttat mellan elområden | Läs priset i eget elområde | K1, K5 | Timlistan visade 19,0 öre/kWh i SE2 klockan 18. Enheten syntes. Bredd 1280 px. | [Bild](first/flyttat_mellan_elomraden-reload.png) |
| Flyttat mellan elområden | Öppna sidan igen | K1 | Återbesöket visade SE2 och 24 läsbara timmar. | [Bild](first/flyttat_mellan_elomraden-reload.png) |

K1–K3 och K5 anger vilka krav uppgifterna berör. En observation kan täcka en del av ett krav. [Provfall och kravkopplingar](https://github.com/Carneteg/Project-Zeus/blob/0e4054b68eae6fba15ad22709dae61a7b688d9f5/cloud/elpriskollen_panel_cases.json)

## Källor och tider

Den publika sidan hämtades den 1 december 2026 klockan 18.08 UTC. Första provet slutade 18.09.24 UTC och omprovet 18.09.32 UTC. Källans innehåll har SHA-256 `12ec3739b0cf222093c87561bcc4128afb2e6a0825195fdefaf47e6747e00a2c`. Vilken produktionscommit som serverade sidan är okänt. [HTTP-manifest](http-manifest.json)

Provets originalrapport, båda Chromium-protokollen och deras bilder är arkiverade här från Actions-körning 46711184138. [Originalrapport](customer-panel.json) · [Första körningen](first/report.json) · [Omprovet](repeat/report.json) · [GitHub Actions](https://github.com/Carneteg/Project-Zeus/actions/runs/46711184138/job/142870945666)
