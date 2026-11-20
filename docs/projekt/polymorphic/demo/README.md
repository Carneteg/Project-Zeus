# Polymorphic Demo Lab

Browserharness för att prova Polymorphic P2–P12 på sample-data.

## Starta

Publicering och lokalt bygge körs från **föräldrakatalogen** (så `src/` ingår):

```bash
cd docs/projekt/polymorphic
npm install
npm run dev
```

Öppna `http://127.0.0.1:5173`. (`demo/npm run dev` delegerar hit.)

## Vad du kan testa

| Panel | Master / AT | Modul |
|---|---|---|
| Persona | AT-22/23 | `lab-host` (ingen Admin-eskalering) |
| Intent → Proposal | AT-03 / AT-02 | `IntentGateway` + `IntentGatekeeper` |
| Seed import | AT-25/26 | `SeedImporter` |
| Lens + DataPolicy | AT-16/22/30 | `LensQueryService` + authz |
| Patch preview/commit | AT-08/09 | `PatchControlPlane` |
| Migration Guard | AT-12/14/15 | `MigrationGuard` |
| X-Ray + Scrubber + Restore | AT-27/28/29 | client X-Ray / scrubber / restore |
| State Machine | AT-20 | `applyStateTransition` |
| P13 Fault harness | ST-08 (lokalt) | `runFaultSuite` |

Ingen moln-LLM, inga hemligheter, ingen Supabase. Vite aliasar Node `crypto` till `shims/crypto-browser.ts`.
