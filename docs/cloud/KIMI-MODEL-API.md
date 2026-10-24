# Kimi-modell-API via Zeus Växel

## Syfte

Zeus kan använda Moonshots Kimi-modell genom den befintliga, budgetstyrda Edge
Functionen `vaxel`. Detta är **inte** den hostade produkten Kimi Claw.

## Säkerhets- och kostnadsgrindar

- Endast arbetsytor som redan tillåter `moonshot` får routa dit.
- Växeln kräver en aktiv Vault-hemlighet av typen `moonshot`.
- Bearer-token får endast skickas till den fasta adressen
  `https://api.moonshot.ai/v1/chat/completions`; en databasinställning får
  inte styra om den till en annan host.
- Ingen prompt får innehålla något som liknar en hemlighet.
- Kostnaden reserveras i `zeus_vaxel_log` innan anropet. Saknat pris,
  saknad budget, avstängd leverantör eller saknad/nekad nyckel stoppar eller
  hoppar över Moonshot enligt samma fail-closed-regler som övriga modeller.
- Moonshot är inte tillåten för `mingle`. Personuppgifter och opublicerat
  material får inte skickas utan uttryckligt arbetsytemandat.

## Driftgrind

Källkod och CI bevisar bara att växeln kan välja och anropa Moonshot. Aktiv drift
kräver därefter, i denna ordning:

1. merge av exakt granskad PR-head;
2. deployment av `vaxel` från mergad main;
3. läsande verifiering att arbetsytan har aktiv Moonshot-nyckel, tillåten
   leverantör, aktiv modell/pris och tillräcklig budget;
4. ett litet budgetreserverat prov med publicerbart, icke-känsligt innehåll;
5. kontroll av terminal `zeus_vaxel_log`-rad med provider, modell, tokens,
   faktisk kostnad och trace-id.

Inget preview-HTTP-svar eller grön CI får kallas aktiv Kimi-drift.
