# DB-läskvitto — byggarens verifiering 2026-11-08

Tobias direktuppdrag: genomför ägar-/maskinvägen för DB-återläsning. Bas:
`577ebd7fa81d36999de9866eb32f7f77af3f2dc3`, gren `codex/scoped-drift-readback`.
Detta är byggarens egen kontroll, **inte oberoende ACK**. Inget är mergat eller
aktiverat i produktion. Lösning och aktiveringsordning:
[`DRIFT-LASKVITTO`](../specs/DRIFT-LASKVITTO.md).

## Säkerhet och beteende

- Befintliga ägarkontroller, driftstatus och tabell-RLS är oförändrade. Ny RPC är
  STABLE med fast search_path och tillåter endast verklig PostgREST-ägarsession
  eller serverroll. Direkta SQL-claims är ingen autentisering.
- Maskinen får kortlivad GitHub OIDC, bundet till exakt projekt, repo-ID, ägar-ID,
  main, workflow, manuell eventtyp och separat miljö. Servernyckeln stannar i
  Edge-processen, där den fortfarande är en bred backendbehörighet.
- Bara ett uppdrags-ID, fast RPC och stängt svarsschema. Inga skrivkommandon,
  prompts, resultat, fria fel, nycklar eller andra arbetsytor lämnas ut.
- Saknad/osäker bokföring blir okänd; aktiv reservation blir inte slutlig kostnad.
  Ett faktiskt reservationsförlopp provades till bokförd kostnad 0,0896 kr i den
  syntetiska testdatabasen, utan modell- eller betalningsanrop.
- Två utredningsförsök med olika leverantör ger samma relaterade tasklista och
  avräkning från båda uppdrags-ID:na. En främmande workspace-task kopplad till samma
  syntetiska ärende utesluts, liksom ärendets privata beskrivning.
- Kroppsläsning 5 s, DB-HTTP 15 s, ägarens UI 20 s. Inga blinda återförsök.
  Logout, redigerat ID, omritning, timeout och sen respons kan inte återställa ett
  gammalt kvitto eller ge en ny giltig nedladdning.

## Utförda kontroller

| Kontroll | Utfall |
|---|---|
| Deno, hela functions-katalogen | 169 godkända, 0 fel; 35 gäller nya läsmäklaren |
| Typkontroll, alla 13 Edge-ingångar | Godkänd |
| Python `tests/` | 944 körda, 0 fel, 9 miljöberoende överhoppningar |
| Python `cloud/` | 899 godkända, 0 fel |
| Alla 54 klientkommandon i CI | Godkända, inklusive 10 nya kvittoprov |
| Byggparitet båda adminsidorna | `build.mjs --check` godkänd |
| Full Postgres 16.15-regression | 248 migrationer, 157 sviter, 1 252/1 252; mutations-/integrationsprov godkända |
| Nattstartaren med verkligt rollbyte | 158 sviter, 1 253/1 253 inklusive runnerprovet |
| Samtidighetsprov 099 och 146 | Godkända: mandatets lås och det gemensamma budgettaket med två sessioner |

Deno fick använda en lokal import-map till oförändrad officiell denoland/std-kod
eftersom JSR blockeras i körmiljön: commit
`e59406ba8390cc1ba9d93b6955f2c46ce2f5b32b`, assert 1.0.13/internal 1.0.8.
Inga assertions ersattes. Vanlig JSR-import används i repot/CI. Runtimeberoendena
jose 6.2.15 och Ajv 8.17.1 är pinnade och finns i läsmäklarens deno.lock.

Fullregressionen fångade två integrationsfel: självtestets utkolumn hette först
`namn` i stället för nattstartarens `test`, och det nya OIDC-workflowet saknades i
behörighetsinventeringen. Producenten respektive inventeringen rättades; inga
kontroller försvagades. UI fick ett separat timeout-/sen-responsprov.

## Återstående leveransvillkor

Oberoende granskning av exakt slutlig head och gröna obligatoriska GitHub-kontroller,
riktig isolerad Supabase-gren, därefter projektets C-listade merge-/driftbeslut,
rollback-torrkörning och advisors (+1 authenticated-definer). Först därefter
publiceras/aktiveras läsmäklaren och UI, med ett livekvitto för en befintlig syntetisk
task jämfört med ägarens kvitto. `DRIFT_JA.json` har inte ändrats.

Inga nya betalda modellprov, konton eller nycklar har skapats. Kostnad för
Codex-session och ordinarie CI är inte avläst och anges inte som noll.
