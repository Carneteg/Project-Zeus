# Baslinjens visade aktivitet efter överlämning

Den 2 december kl. 19.09 svensk tid returnerade ägarläsningen för vattenprojektet stationen baslinje, läget `zeus_arbetar` och texten ”Zeus läser repot och lämnar en baslinje”. Tre analyser hade redan fallerat. Ärende 32a61604 låg hos Claude. [Samordning](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7354080571)

Kör `scripts/prov/baslinje_lageskontroll.sql` med befintlig behörig läsåtkomst. Varje rad knyter ägarvyn till ett öppet rättningsärende från 386. `larm_visar_aktiv_baslinje` betyder att ägarvyn visar arbete för samma omgång där ett avslutat uppdrag överlämnats, giltig överlämningshändelse finns och uppgifter om en aktiv analys eller en senare sparad rapport saknas. Läsfel innebär okänt. Noll rader betyder att kontrollen inte hittade några öppna projektbundna ärenden från 386. En order behöver separat utförarbevis. Kontrollen är skrivfri och beställer inga omtag.

Det riktade provet använder en tom lokal PostgreSQL-databas. Kör från repots rot med en lokal provserver.

```bash
createdb zeus_baslinje_lagesprov
psql -X -v ON_ERROR_STOP=1 -d zeus_baslinje_lagesprov \
  -v kontroll="$(cat scripts/prov/baslinje_lageskontroll.sql)" \
  -f tests/db/baslinje_lageskontroll.sql
```

Fixturerna använder samma projekt-, omgångs-, uppdrags- och ärendekopplingar som läsningen i drift. Provet rullar tillbaka sin transaktion. Ändringar i hur ägarvyn beräknar läget och i hur workern återhämtar sig har egna skrivägare.
