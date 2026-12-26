# Mergevakten: ersatta avbrott och mergens egna jobb (K4)

**Problem.** Mergevakten räknade varje avbruten Kontrakt-körning på samma head som röd CI, och varje jobb som mergen
själv startar som väntande CI. Nästan varje merge gav därför ärendet "Merge utan leveranskvitto".

**Ändring** i `scripts/merge_vakt.py` (`undantagna`). Två sorters check runs räknas inte i CI-läget:

1. *ersatt*: en hel Kontrakt-svit som bara avbröts eller väntade på etiketten klar-for-merge, när den senaste sviten på
   samma head hade alla fyra obligatoriska prov gröna före mergen. Samlingsjobbet för databasen blir rött när kedjan
   aldrig kördes; det godtas bara tillsammans med en avbruten eller överhoppad del. Finns ett enda verkligt fel, en
   tidsgräns eller ett okänt jobb i sviten behålls hela sviten, och läget blir rött.
2. *efter merge*: `rapportera`, `registrera` och `vakt` som startade efter mergen.

Rapporten får `ci_ra` (läget före undantagen) och `ci_undantag` (körningarnas id). Behörigheter, C-listan, kritisk risk
och kravet på ägarens beslut är oförändrade. Ingen migration.

**Återspelat mot GitHub (bara läsning) 2026-12-26:** #1705 och 15 av 17 andra merger med röd CI på grund av avbrott blev
gröna. #1780 (fem jobb föll på riktigt) och #1790 (ett annat workflow avbröts) förblir röda.

**Gräns.** Körningens workflow läses inte, eftersom vakten saknar rätten `actions: read`. Sviten känns igen på
GitHub Actions app-id, head och jobbnamnen. C-listan stoppar redan andra workflows som tar ett sådant namn.
Merger som rör C-listan eller har kritisk risk ger fortfarande ärende när ja saknas i beslutskön.

**Återställning:** revert av PR:en. Den nya koden bedömer inte sin egen merge.
