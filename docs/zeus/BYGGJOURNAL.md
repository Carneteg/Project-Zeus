# Byggjournal

## Del 1: Docs: så går en självbyggd del till

**Vad som byggdes:** En kort ägarguide på svenska i punktform om vad ägaren gör vid varje självbyggd PR: läser diffen, väntar på grön CI, svarar ja eller nej i beslutskön, och att ett nej ger en rättning.

**Filer:** `docs/plan/SJALVBYGGE-AGARE.md` (ny) och `docs/zeus/BYGGJOURNAL.md` (ny).

**Beslut och varför:** Innehållet bygger på `docs/plan/SJALVBYGGE.md` och `docs/BESLUTSKO.md`, så guiden stämmer med det som redan beslutats. Ingen kod eller annan fil är ändrad.

**Hur det provas:** Läs filen. Den ska ha rubriken `# Så går en självbyggd del till för ägaren` och vara på svenska. Inga andra filer än guiden och journalen ska ändras. Repots CI körs av PR:en.

**Nästa del behöver veta:** Guiden hänvisar till `docs/plan/SJALVBYGGE.md` och `docs/BESLUTSKO.md`. Ändras flödet där bör guiden uppdateras.

## Del 2: Test av självbyggets arbetsflöde

**Vad som byggdes:** Ett unittest som läser `.github/workflows/zeus-sjalvbygge.yml` som text och kontrollerar fyra saker: att `on` bara har `workflow_dispatch`, att `permissions` bara är `contents: read`, att steget med proven (`cloud.test_sjalvbygge`) ligger före första steget som använder `secrets`, och att jobbet bara körs på `refs/heads/main`.

**Filer:** `tests/test_sjalvbygge_arbetsflode.py` (ny) och `docs/zeus/BYGGJOURNAL.md` (detta avsnitt). Arbetsflödet är inte ändrat.

**Beslut och varför:** Texten tolkas med enkel radparsning utan YAML-bibliotek, eftersom repot inte har något installerat för Python-proven. Kommentarer hoppas över. Provet kräver också att inga secrets står utanför stegen och att jobbet inte sätter egna `permissions`, så att kontrollerna inte går att kringgå på jobbnivå.

**Hur det provas:** `python3 -m unittest discover -s tests` (alla 732 prov går igenom) eller `python3 -m unittest tests.test_sjalvbygge_arbetsflode -v` (5 prov).

**Nästa del behöver veta:** Provet beror på arbetsflödets nuvarande form: ett jobb som heter `sjalvbygge`, ett `if` på jobbnivå och provsteget med `cloud.test_sjalvbygge`. Byter arbetsflödet form måste provet följa med.
