# Elpriskollen K3 vid fel i morgondagens priser

På den publika kopian från kl. 11.01 UTC den 3 december och #1266-kandidaten läste en simulerad användare ”Morgondagens priser kommer vanligtvis efter klockan 13” kl. 16, även när bara morgondagens källa svarade 503, anslutningen avbröts eller JSON-svaret var oläsligt. Dagens SE2-pris kl. 18 var fortsatt 19 öre i fixturen. Två nätlösa Chromiumstarter gav samma utfall. [Publik kopia](https://github.com/Carneteg/Project-Zeus/actions/runs/47091744913/job/144202203734) · [Reservation](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7382569763)

Codex har byggt en produktpatch på de fem verifierade efterfilerna från #1266. Endast en bekräftad 404 för morgondagen ger publiceringsbeskedet. Vid andra hämtningsfel visar sidan ”Priserna kunde inte hämtas just nu. Försök igen om en stund.” Ordinarie K3 provar tre separata tekniska fel i SE3, kontrollerar samtliga 24 priser i dag och båda dygnens 48 priser när användaren sedan väljer SE4. Prisvärdena är syntetiska. Paketet innehåller inget kundutfall. [Krav och verifierare](../../../cloud/elpriskollen_browser.py) · [Produktpatch](elpriskollen-dygnsfel/morgondagsfel.patch)

På egen kopia av produktrepot, från arbetskatalogen med de fem produktfilerna, används nedanstående kommandon. `ZEUS` pekar på denna Zeus-revision. Kör webbläsarprovet i en nätlös miljö med Chromium och Playwright. Före patchen klassas K3 som underkänt. En grön körning kräver att den rättade versionen klarar de ordinarie K3-proven. [Femfilsmanifest](elpriskollen-dygnsfel/efter.sha256) · [Nätlöst omprov](elpriskollen-dygnsfel/prova.py)

```sh
prov="$ZEUS/docs/zeus/overlamning/elpriskollen-dygnsfel"
sha256sum -c "$ZEUS/docs/zeus/overlamning/elpriskollen-laddfonster/efter-oppet-prisdygn.sha256"
patch --batch --fuzz=0 -p1 < "$prov/morgondagsfel.patch"
sha256sum -c "$prov/efter.sha256"
python "$prov/prova.py" .
```

Codex äger `codex/elpriskollen-k3-dygnsfel` från `aa177228`. Claude är reserv och äger produktens PR, CI och publicering. Faktisk release följs med #1283. Elpriskollen hade 3 av 5 byggorder godkända på första försöket kl. 15.09 UTC den 3 december. Hela portföljen hade 16 av 44. [Produktägarens uppdrag](https://github.com/Carneteg/Project-Zeus/pull/1253#issuecomment-7369263859) · [K1-releaseprov](https://github.com/Carneteg/Project-Zeus/pull/1283)
