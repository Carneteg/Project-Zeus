# Mergevakten: ersatta avbrott och mergens egna jobb (K4)

**Problem.** Mergevakten räknade varje avbruten Kontrakt-körning på samma head som röd CI, och varje jobb som mergen
själv startar som väntande CI. Nästan varje merge gav därför ärendet "Merge utan leveranskvitto".

**Ändring** i `scripts/merge_vakt.py` (`undantagna`). Två sorters check runs räknas inte i CI-läget:

1. *ersatt*: en hel Kontrakt-svit som ersattes av en nyare körning på samma PR eller väntade på etiketten
   klar-for-merge, när den senaste sviten på samma head hade alla fyra obligatoriska prov gröna före mergen. Orsaken
   läses ur jobbens annotationer, eftersom GitHub skriver `cancelled` också vid tidsgräns. Ett verkligt fel, en
   tidsgräns, ett manuellt avbrott, ett okänt jobb eller en oläsbar annotation behåller hela sviten, och läget blir rött.
2. *efter merge*: `rapportera`, `registrera` och `vakt` som startade efter mergen.

Rapporten får `ci_ra` (läget före undantagen) och `ci_undantag` (körningarnas id). Behörigheter, C-listan, kritisk risk
och kravet på ägarens beslut är oförändrade. Ingen migration.

**Återspelat mot GitHub (bara läsning) 2026-12-26:** #1705 och 15 av 17 andra merger som lästes som röda (#1630, #1638, #1640, #1643, #1647, #1650, #1662, #1676, #1677, #1678, #1714, #1752, #1778, #1797, #1798) blev
gröna. #1780 (fem jobb föll på riktigt) och #1790 (ett annat workflow avbröts) förblir röda.

**Gräns.** Vakten saknar rätten `actions: read` och läser därför inte körningens workflow eller PR. Ett avbrott binds
till PR:en genom annotationens `kontrakt-pr-<nummer>`. En svit som bara väntade på etiketten, och den senare gröna
sviten, binds bara till samma head och jobbnamnen. Har två PR:er samma head kan den gröna sviten vara den andras. Går de
mot olika bas har den provat ett annat sammanslaget träd, och före ändringen hade den egna väntande sviten gett rött.
PR:er mot main har samma bas. C-listan skyddar namnen på de obligatoriska proven men inte
`vakt`, `rapportera` och `registrera`; ett sådant jobb undantas bara om det startade efter mergen.
Merger som rör C-listan eller har kritisk risk ger fortfarande ärende när ja saknas i beslutskön.

**Återställning:** revert av PR:en. Den nya koden bedömer inte sin egen merge.
