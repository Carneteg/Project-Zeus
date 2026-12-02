# Rådets skrivbesked i molnet

- G0 gäller vattenståndsidéns rådsanalys. Den andra experten skrev sin beställda fil. Vid verifieringen eskalerade Växeln den motsägande sökvägsuppgiften i den gemensamma briefen. [Körning 46872033988](https://github.com/Carneteg/Project-Zeus/actions/runs/46872033988)
- Codex bygger på `codex/g0-radets-molnkontext`. Cursor är reserv. Utgångspunkt är `359002b1dc5e08a75e6cb9f22c73772486c173c0`.
- Molnet väljer rådets skrivbesked från den hämtade uppgiftens redan klassade läge. Rådet får uppgiftens filnamn och dess tidigare verktygskontroll. För övriga Zeus-körningar bifogas det tidigare skrivbeskedet. Verktygsbehörigheter, skydd för briefen och kontrollen av arbetsytan är desamma.
- Testet använder den levererade briefen och samma målsökväg som driftkörningen. Det skickar samma mål med och utan rådsidentitet genom `run_once`. Utan godkännande från verktyget nekas filen i båda fallen. Det befintliga checkpointprovet täcker giltig skrivning och avslag för fel mapp.
- Baslinjen ger ett rött rådsfall. Med ändringen passerar alla 79 prov i `python -m unittest cloud.test_runtime` med syntetisk worker och databas. Kostnaden för nya Växelanrop är 0 kr.
- Nästa steg är fristående granskning av PR-versionen och ordinarie CI. Efter införande behöver det verkliga rådet följas i databasen. Inget omtag eller produktionsingrepp ingår i denna ändring.
- Första byggförsöket godkänt i 15 av 43 orderförsök enligt `zeus_byggorder` den 2 december 2026.
