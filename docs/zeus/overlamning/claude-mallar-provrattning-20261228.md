# claude-mallar-provrattning-20261228

- **Uppdrag:** Tobias 2026-12-28: ja till mallar och provrättning. Kravlistan och falska mergelarm ingår inte.
- **Byggt:** `cloud/grund.py` med `projektmallar/grund-databas/`, och omskrivning av felaktiga kravprov i `cloud/kravprov.py`. Beskrivning i `docs/zeus/KRAVPROV.md` och i filernas inledning.
- **Ingen migration och ingen ny inställning.** Koden gäller från merge, eftersom molnbygget kör main.
- **Återställning:** revert av PR:en. Projekt som redan har fått grunden behåller filerna och fungerar utan Zeus.
- **Läge:** mergad 2026-12-28 (#1843, 09039616). Efteråt rättades att en lång dom räknades som provtid, så att nästa klar kunde gå oprövat till slutkontrollen.
- **Kvar:** mätning på nästa produkt med databas.
- **Begränsning:** Zeus skapar ingen databas. Den kopplas av ägaren; utan den svarar funktionerna 503 och sidan ligger uppe.
