# Kontrollera vilken projektversion som visas i produktion

Vid helhetsverifiering behöver specialisten knyta sitt prov till den release som faktiskt ligger bakom projektets produktionsadress. Två läsningar i Vercels API ger detta underlag. Använd de registrerade projektuppgifterna, den förväntade Git-revisionen och en befintlig läsbehörighet för rätt Vercel-team. [Projektledarens verifieringsuppdrag](https://github.com/Carneteg/Project-Zeus/pull/1214)

## Körning

Kör kommandona i en betrodd process som redan har `VERCEL_READ_TOKEN` i miljön. Sätt de fem projektvärdena från verifieringsärendet och det registrerade projektet. Exemplet använder Bash.

```bash
scope=(--team-id "$TEAM_ID" --project-id "$PROJECT_ID" --repo-id "$GITHUB_REPO_ID"
       --git-sha "$RELEASE_SHA" --alias "$PRODUKTIONSVARD")
python3 scripts/projekt_releaseobservation.py before "${scope[@]}" > fore.json
```

Vid utfall `observed` finns den verifierade driftsättningens fasta URL i `observation.deployment_url`. Låt en separat provkörare utan Vercel-token utföra projektets beslutade prov mot den adressen. Spara resultaten med deras test-ID:n. Läs sedan om den registrerade produktionsadressen.

```bash
python3 scripts/projekt_releaseobservation.py after "${scope[@]}" --before-file fore.json
```

| Utfall | Vad det visar |
| --- | --- |
| `observed` | Vercel kopplade aliaset till en produktionsrelease med förväntat team, projekt, GitHub-repo, commit och READY-status. |
| `same_release` | De två avläsningarna styrker samma driftsättning. Projektets testresultat behöver bedömas separat. |
| `inconclusive` | Exempelvis saknad läsbehörighet, annan driftsättning, motsägande metadata eller en ogiltig före-fil. |
| `configuration_error` | Fel anropsparametrar eller saknad lästoken. |

Exitkoderna är 0 vid bekräftad läsning, 1 vid oklart utfall och 2 vid konfigurationsfel. Varje läsning kontrollerar aliaset och driftsättningen för dess ID samt om en stegvis utrullning delar produktionstrafiken. En pågående utrullning gör utfallet oklart. `observed_at` är läsningens UTC-tid. Vercels tidsfält gäller aliasets tilldelning. När Vercel endast ger aliasets skapelsetid kan en kort ompekning som återställts mellan läsningarna undgå upptäckt. Före-filen är lokalt arbetsunderlag. En formell slutattest behöver dessutom binda båda observationerna till en betrodd provkörning. [Vercels alias-API](https://vercel.com/docs/rest-api/aliases/get-an-alias) · [Vercels deployment-API](https://vercel.com/docs/rest-api/deployments/get-a-deployment-by-id-or-url)

Vid driftinspektionen den 1 december 2026 svarade Vercel 404 för både Elpriskollens registrerade alias och projektets ID i det team den befintliga anslutningen kan se. Den produktionsversionen förblev obekräftad. Det tidigare leveranskvittot anger vilken version som var redo vid den tidigare körningen. [Tidigare leveransprov](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300512544)
