# Beslutskön (183)

Tobias 2026-10-30: "här vill jag kunna ta beslut i zeus". Frågor till ägaren ställs i Zeus, inte bara i chatten
eller som en länk till GitHub.

## Ställa en fråga (Claude, agenter)

```sql
select zeus_agarbeslut_skapa(
  'merge_pr',                                   -- merge_pr, drift_migration eller ovrigt
  'Merga beslutskön (#351)',                    -- rubrik, 3–200 tecken
  'Vad det är och varför, på vanlig svenska.',  -- förklaring, 10–4 000 tecken
  'Vad som händer vid ja.',
  'Vad som händer vid nej.',
  351,                                          -- PR-nummer (krävs för merge_pr)
  null,                                         -- migration '183' (krävs för drift_migration)
  null,                                         -- kostnad i kronor om det kostar något
  'claude');
```

Bara exekveraren och SQL (Claude) kan ställa frågor. En PR eller migration har högst en öppen fråga åt gången.

## Svaret

Tobias svarar Ja eller Nej med en valfri kommentar i Kommandobryggan, överst i Vad väntar på dig
(`zeus_agarbeslut_svara`, bara ägaren, en gång).

- **merge_pr:** ett ja startar `.github/workflows/zeus-agarbeslut.yml` direkt (pg_net och Vault-token
  `zeus_github_dispatch`, samma som molnstarten 172), igen när CI-workflowet Kontrakt blir klart, och på
  schema var 15:e minut som reserv.
  `scripts/agarbeslut_verkstall.py` squash-mergar med exakt head när alla check runs är gröna och PR:en är clean.
  En gren som ligger efter main uppdateras av Claude (en push med workflowets token startar inte CI).
  Konflikt eller 72 timmar utan grön CI ger `misslyckad`.
- **drift_migration och ovrigt:** Claude läser frågor med svaret ja, verkställer enligt driftflödet och skriver
  resultatet med `zeus_agarbeslut_verkstall(id, 'verkstalld' | 'misslyckad', text)`.

Ett nej verkställs aldrig. En väntande fråga vars PR mergas eller stängs på annat sätt blir `inaktuell`.
