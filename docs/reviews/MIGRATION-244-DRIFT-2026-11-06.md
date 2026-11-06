# Migration 244 i drift (2026-11-06)

Tobias svarade i chatten 2026-11-06: "yes to 244". Filen kommer från main `c713b31` (#571).

## Versionskedja

| Migration | Väg | Supabase-version | Lagrad md5 (markörrad plus fil utan sista radbrytning) |
|---|---|---|---|
| 244 `244_openai_aistudio_byggare` | apply_migration 14:24 UTC, efter torrkörning | `20261106142402` | `b9b14a302f1a724098adec4d06778222` |

Den översta raden var markörraden:

```sql
select set_config('zeus.drift_ja','244 Tobias ja i chatten 2026-11-06 ("yes to 244")',true);
```

## Verifiering i drift

| Kontroll | Utfall |
|---|---|
| `zeus_selftest_openai_aistudio_244` | 7/7 |
| `zeus_selftest_nya_leverantorer_225` | 7/7 |
| `zeus_selftest_utan_sparr_241` | 7/7 |
| `zeus_selftest_modellval_anropbar` | 8/8 |
| `zeus_vaxel_implementerade()` | anthropic, openai, gemini_aistudio, gemini_vertex_eu, moonshot, mistral, deepseek, xiaomi_mimo |
| Priser | gpt-6-luna, gpt-6.1-sol, gpt-6-astra och AI Studio gemini-3.8-flash aktiva |
| DDL-vakten | Inga larm, eftersom körningen gick via apply_migration |

## Advisors

Advisors visar 13/0/137/1, samma som efter 241.

## Växeln

Växeln driftsattes om från main `c713b31` som version 17, med verify_jwt av. Alla fem filerna är byte för byte lika med main. Tobias sa ja till den här omdriftsättningen 2026-11-06.

## Kvar

- Inget anrop till openai eller gemini_aistudio har gått genom växeln än. Det första kommer när en order i koda-liten eller koda-stor når de raderna.
- Nycklarna för OpenAI och AI Studio finns bara i arbetsytan zeus. Polymorphic (arbetsytan projekt) kan inte använda dem förrän de läggs in där.
