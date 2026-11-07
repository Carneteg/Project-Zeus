# Cockpit: samma arbete i båda kartorna och Följ arbetet

Ägarbeslut 2026-11-07: godkänd nodkarta, både agent- och projektvyn, ska spegla
Följ arbetet. Codex utför själv; Claude informeras, utan bygg- eller granskningsberoende.
Claude informerades i #143, kommentar 6704267803. Samordning och slutkvitto förs på PR:en.

## Levererat beteende

- Centrum räknar unika uppdrag. Leverantörsnoder och projektnoder grupperar samma
  uppdrag som korten. Självbygget innehåller enbart explicit kopplad Zeus-cell.
- Pågående uppdrag med en färsk egen arbetshändelse eller ett faktiskt genomfört
  modellanrop ger puls. Ett anrop utan pågående uppdrag, en gammal signal, en
  reserverad modell eller worker-heartbeat ensamma ger ingen arbetspuls.
  Lugnt redo-läge är separat.
- Faktiskt observerad modell visas, inte gissad framtida tilldelning. Fallback
  ändrar uppdragets leverantörsgrupp utan ett dubbelt uppdrag.
- Terminalstatus stoppar aktiviteten. `agent_completed` är bara ett delsteg.
  Inaktuell källa, framtida tid och motstridig projektkoppling ger okänt.
- Uppdragsdetaljen använder körningsvyns färska kostnad, där databasen redan
  sammanför uppdragets modellanrop. Dubbla meddelanden eller molnminuter adderas
  inte. Direkt uppdragskostnad används bara när fullständig anropshistorik
  bekräftar att inga växelanrop finns; annars är kostnaden okänd.
- Runt hörnet visar registrerade köade/planerade steg. Ordning och modell är
  obekräftade tills ett faktiskt genomförande rapporteras.
- Rörelseval sparas lokalt och respekterar minskad rörelse i systemet.
- Aktivitet som rapporteras efter projektstopp döljs inte i arkivet; den visas
  uttryckligen som en motsägelse. Skrivna riktningsutkast bevaras vid åldring.

## Verifiering och gränser

Testkommandon: `node sites-admin/build.mjs --check`, klienttesterna i
`sites-admin/test-*.cjs`, samt `tests/test_cockpit_live.py` i CI:s Chromium.
Den nya projektionssviten körs också via befintlig obligatorisk cockpitkontroll.
Previewprovet använder en isolerad Supabase-fixtur med tre uppdrag; det är inte
ett bevis på verkliga pågående produktionsjobb. Oberoende Codex-granskning och
CI-kvitton ska gälla exakt PR-head och registreras på PR:en före merge.

Fyra sekunders läsintervall är inte en garanterad rapporteringslatens. Källans
egna fördröjning kvarstår. Begränsat urval och oläsbara källor märks uttryckligt.
Ingen migration, budgetändring, mandatändring eller betald modellkörning ingår.
Detta är byggd frontend; produktion verifieras separat med Vercels commit-kvitto.
