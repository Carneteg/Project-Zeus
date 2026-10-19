# Publiceringscontroller — steg M2, 2026-10-19

Status: kod för granskning. Bygger på validatorn i #61 och RPC-kontraktet i #60. Inte inkopplad i runtime eller workflow.

## Gränssnitt

`cloud.publish_flow.publish(repo, bundle, manifest, test_result, trusted, worker_id=..., rpc=..., remote=...)`

- `trusted` måste vara en ny betrodd databasläsning för task/run/attempt/sha-värden/typ samt projektlookup och eventuell explicit allowed_paths-policy. Hämta den aldrig ur manifest eller testresultat.
- `rpc(name, args)` är betrodd adapter till hamta/kontrollera/avsluta. Den ska kontrollera HTTP/RPC-fel och returnera JSON-objekt, inte felobjekt från en HTTP-klient.
- `remote.head(typ, ref)` ger exakt fullständig commit-sha eller None för bekräftat saknad ref. Transportfel ska kasta, aldrig tolkas som None.
- `remote.push(typ, snapshot, commit, ref)` importerar bara den frysta paketkopian till en separat Git-objektdatabas, kör ingen kod och pushar exakt commit till exakt previewref utan force. Den väljer ett fast granskat målrepo per typ och returnerar pushed, rejected eller unknown. Rå gitutdata/nycklar får aldrig returneras.
- **Transportadaptrarna ingår inte i denna leverans.** Inga tokens, klienter, workflowändringar eller verkliga nätanrop läggs till.

## Ordning

1. Kontrollera betrodd identitets form och härled previewref.
2. Hämta databasens byggläge. Jämför paketets/basens/committens sha-värden. Vid ett redan påbörjat bygge: avstämning, aldrig blind push.
3. Skapa en storleksbegränsad privat ögonblicksbild av bundlen, avvisa symlänk/specialfil i Linux, verifiera sha256 och kör #61:s validator på kopian.
4. Kontrollera att previewgrenen inte redan innehåller en annan commit.
5. Databasens sista kontrollera-grind med samma testresultat och previewref. Ingen push utan exakt positivt svar och rätt commit/ref.
6. Push genom betrodd adapter. Kontrollera alltid remote-ref innan publiceringskvittot skrivs.
7. Vid okänt nätutfall: stäm av; gör högst ett nytt försök i samma anrop efter en ny databasgrind. Vid fortsatt ovisshet behåll beständigt avstämningsläge.
8. Registrera publicerad först för verifierad remote-commit. Det är ett pushkvitto, **inte completed eller verifierad preview**.

En förlorad kvitto-ACK hanteras genom hamta + remote-kontroll + databasens idempotenta avslut. Avslag i sista grinden skrivs inte över med ett eget felavslut. Exceptions från externa adaptrar ersätts med fasta meddelanden utan deras potentiellt känsliga innehåll.

## Återstår före skarp användning

- Oberoende granskning, full CI, införlivade #60/#61 och synkat kontrakt.
- Betrodda HTTP-/Git-adaptrar med timeout, minimal åtkomst och inga sparade credentials.
- Identitet/typ/projektlookup från DB, granskad Zeus-policy, och artefakter bundna till rätt workflow/run/attempt.
- Previewkontrakt och beständig uppföljning (M3), workflow och isoleringsprov (M4), kontrollerat helhetsprov (M5).
- Controller antar en ensam betrodd publisher för ett run/attempt. Workflowlås och publiceringsägare måste verkställas i integrationen; parallella publisherprocesser får inte bara förlita sig på GitHub-refens namn.
- SPLIT_BUILD_READY förblir av; inga drift- eller budgetändringar.

## Prov

20 nya controllertester använder riktiga lokala Git-bundles och fake-RPC/remote. De prövar ordning, fel sha, röda tester, nekad grind, fel ref, okänt pushutfall, återkallat mandat mellan försök, idempotens, förlorad kvitto-ACK, artefaktbyte efter validering och att completed aldrig skrivs. Tillsammans med #61:s 20 validatorprov ger de 40/40 lokalt. Det är inte ett prov av riktiga nätadaptrar eller hela repots testsvit.


## Rättat efter granskning 2026-10-19

En återstart med pushar och bekräftat saknad ref får validera paketet på nytt och göra högst en push efter förnyad DB-grind. Oklar eller återkallad grind med två bekräftat saknade ref-läsningar avslutas misslyckad, så det aktiva indexet inte låser nästa bygge för gott. Ett okänt lässvar är fortfarande pending. Betrodd RPC-adapter ska klassificera SQL-spärrar som DatabaseDenied; controller höjer då ett fast PublicationRejected i stället för att köra om ett permanent stopp. 23 controllerprov + 20 validatorprov är gröna lokalt. Previewklienten för 135 levereras separat.
