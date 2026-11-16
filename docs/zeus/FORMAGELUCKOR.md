# Förmågeluckor — Zeus berättar vad den behöver, och återupptar när det är ordnat

**Godkänd av Tobias 2026-11-14** (Kimi-sessionen, planläge). Plan, inte pågående uppdrag. Bygger på
beslutsköns ägarfrågor och svars-triggers (237/270-mönstret). Codex eller Claude bygger, den andre
granskar; Kimi koordinerar. Hör till projektresan (PROJEKTRESA.md), kan byggas fristående.

# Plan: Zeus berättar vad den behöver — förmågeluckor som ägarbeslut med återupptagande

## Kontext

Tobias beställning 2026-11-14: när Zeus **inte kan** göra något — t.ex. göra reklamfilmer eller lägga ut saker på TikTok/Facebook/Instagram — ska Zeus **informera honom om exakt vilka tillgångar och accesser som behövs**, så att han kan åtgärda det, och **sedan återuppta arbetet** automatiskt när det är åtgärdat.

Problemet i dag: ett uppdrag som kräver en förmåga Zeus saknar stannar tyst eller landar i felkön som ett tekniskt fel. Tobias ser aldrig "jag behöver ett TikTok-konto" — han ser "uppdraget misslyckades".

Befintlig maskin att bygga på:
- `zeus_agarbeslut` (typ `ovrigt`, kategori, bunt, alternativ, rekommendation, konsekvens) — samma frågemekanism som 270:s baslinjehinder.
- Svars-trigger som återupptar arbetet automatiskt (237:s `zeus_import_hinder_svar`, 270:s `zeus_baslinjehinder_svar_270`).
- Annonsplattformar finns som begrepp sedan 083 (`plattform in google/meta/linkedin/tiktok/annan`).

## Rekommenderad approach — tre delar

### Del A — Förmågeregistret (vad Zeus kan och saknar)
Ny tabell `zeus_formagor`: nyckel (t.ex. `tiktok`, `meta_fb_instagram`, `video_reklamfilm`, `google_ads`, `app_store`), vad den ger, status (`finns` / `saknas` / `behover_agare`), exakt vad som behövs för att aktivera den ("skapa konto X, ge Zeus API-nyckel Y") och senast prövad. Ingenting markeras `finns` utan bevis (fungerande anrop/nyckel, eller ägarens bekräftelse + Zeus eget prov). Allt börjar som `saknas` tills bevisat.

### Del B — Upptäckten: luckan blir en ägarfråga, aldrig ett tyst stopp
När ett uppdrag eller ett journey-steg kräver en förmåga som saknas:
- Uppdraget markeras **väntar på tillgång** (inte felkö, inte "misslyckades").
- Ett ägarbeslut skapas: rubrik "Zeus behöver: <förmåga> — för <projekt/steg>", förklaring (vad som ska göras, varför, exakt vilken åtgärd som behövs), rekommendation, konsekvens av tystnad, och alternativen **"Jag har ordnat det" / "Skippa detta steg" / "Pausa spåret"**.
- Samma lucka frågar aldrig två gånger (bunt-nyckel per förmåga+projekt; inaktuell om läget ändras).

### Del C — Återupptagandet
Svarar Tobias "Jag har ordnat det":
1. Zeus **prövar** förmågan om det går (t.ex. nyckelkontrollens mönster: ett kostnadsfritt läsanrop) — lyckas det: status `finns`; annars står luckan kvar med vad som fortfarande fattas.
2. Det väntande uppdraget återupptas automatiskt (samma trigger-mönster som 237/270).
3. Svarar han "Skippa": steget markeras överhoppat och resan går vidare utan det. "Pausa": spåret vilar.

### Del D (liten) — Synligheten
I projektets vy (projektresan, del 3) och på Hem: "Förmågor Zeus saknar" med vad som behövs per post. Ingen ny sida — en rad per lucka som länkar till beslutet.

## Grindar

- En ny förmåga blir aldrig `finns` av att någon bara säger det — Zeus prövar den först när det går; annars står den som `behover_agare` tills första bevisade användning.
- Att ordna en access är **ägarens handling** (konton, nycklar, pengar = BK-C); Zeus frågar, agerar aldrig utåt själv.
- Codex eller Claude bygger, den andre granskar; migration + självtest + rollback; drift först efter Tobias DRIFT_JA. Numret blir nästa lediga när bygget beställs (driftgrinden nekar nummer under det högsta på main; i dag 322).

## Verifiering

- CI-fixtur: ett uppdrag som kräver `tiktok` stannar som "väntar på tillgång" + rätt fråga skapas; svar "Jag har ordnat det" → prov nekas (finns ej) → luckan står; svar efter bevis → uppdraget återupptas.
- Negativt prov: samma lucka skapar aldrig en andra fråga medan den första väntar.

## Antaganden

- Videogenerering ("reklamfilmer") är en förmåga som kan kräva både konto och betaltjänst — den listas i registret med vad som behövs; Zeus köper inget, den föreslår.
- Frågan gäller både befintliga projekt och nya (registret är globalt; luckan kopplas till projektet som stötte på den).
