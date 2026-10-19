---
name: api-katalog
description: API-upptäckt för Project Zeus. Använd när ett projekt, en idé eller ett uppdrag behöver data eller en extern tjänst (marknadsresearch, SEO, recensioner, video- eller YouTube-transkript, MCP-servrar) och Zeus inte redan har förmågan. Ger källan API-mega-list som sekundär upptäcktskälla och ordningen behov, högst tre kandidater, officiell dokumentation, kostnadstak, litet prov och integration bara om den slår befintlig förmåga.
---

# API-katalog: hitta en extern tjänst utan att binda upp Zeus

Registrerad på Tobias uttryckliga beslut 2026-10-19 ("installera det med").
Skillen är en källreferens och en arbetsordning. Den aktiverar inget, köper
inget och anropar inget API.

## Källan

| Fält | Värde |
|---|---|
| Namn | API-mega-list |
| Repo | https://github.com/cporter202/API-mega-list |
| Typ | Katalog med länkar till API:er och Apify Actors. Ingen körmotor, inget bibliotek. |
| Syfte i Zeus | Sekundär upptäcktskälla: hitta kandidater när ett behov redan finns. |
| Licens | Ingen licens angiven på GitHub (license: null). Kopiera därför aldrig katalogens text till repot eller till en agents kontext. Länka. |
| Storlek | Huvud-README cirka 3,2 MB. Läs aldrig hela; gå till rätt kategori. |
| Registrerad | 2026-10-19 av Claude. Uppgifterna om storlek, sponsorer och referral kommer från ChatGPT:s GitHub-genomgång samma dag. |

### Relevanta kategorier

Länkade underkataloger. Bara de två första är kontrollerade sökvägar.
För research och video: öppna repots rot-README och följ kategoriindexet.

- **MCP-servrar:** https://github.com/cporter202/API-mega-list/blob/main/mcp-servers-apis-289/README.md
- **SEO:** https://github.com/cporter202/API-mega-list/blob/main/seo-tools-apis-903/README.md
- **Marknadsresearch och recensioner:** kategoriindexet i https://github.com/cporter202/API-mega-list
- **Video och YouTube-transkript:** kategoriindexet i https://github.com/cporter202/API-mega-list
- **Sponsorpolicy:** https://github.com/cporter202/API-mega-list/blob/main/SPONSORED_PARTNERS.md

### Förbehåll

- **Katalogen innehåller betalda placeringar och referral-länkar.** Många
  Apify-listningar under MCP och SEO har parametern `fpr=p2hrc6`, och repot
  har en uttrycklig policy för sponsorplaceringar. En plats i katalogen är
  inget kvalitetsbevis.
- **Ta bort referral-parametrar** innan en länk sparas i Zeus underlag.
- **Inget i katalogen är funktionstestat** av Claude eller ChatGPT.
- **Wrappers för GitHub och Playwright ger överlapp.** Zeus har redan de
  förmågorna, så välj dem inte.

## Ordningen

1. **Behov.** Skriv vilket beslut datan ska stödja, vilken indata som finns
   och vilken utdata som behövs. Kontrollera först om Zeus redan har
   förmågan: växelns leverantörer, Glasser-piloten (117), Composio och Jev.
2. **Kortlista med högst tre kandidater** från rätt kategori. Inga fler.
3. **Kontroll av varje kandidat mot leverantörens egen dokumentation,**
   aldrig katalogens text. Kontrollera:
   - pris per anrop och kostnadstak;
   - datavillkor och licens för utdata;
   - indata, utdata och autentisering;
   - om det finns ett gratis prov eller en kostnadsfri prischeck.
4. **Litet prov** bara inom befintlig budget och befintliga grindar. Det
   innebär inget nytt betalkonto och ingen ny nyckel utan Tobias beslut.
   Nycklar sparas bara i Kommandobryggan och aldrig i chatten.
5. **Integration** bara om kandidaten slår befintlig förmåga. Den görs som
   en egen PR med kontrakt, tak i databasen och självtest, på samma sätt
   som Glasser (117).
6. **Redovisa** kortlistan, kontrollen och beslutet i projektets underlag
   eller i `docs/research/`, med källa, datum och kostnad.

## Aldrig

- Massinstallera, eller lägga hela katalogen i en agents kontext.
- Anropa ett betalt API, skapa konto eller ändra tak och grindar via den här
  skillen. Budget- och mandatgrindarna (073, 081, 114, 117) gäller som förut.
- Ta en sponsrad eller hänvisad listning som rekommendation.
