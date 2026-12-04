# PG16-fall efter en riktig Worker- och Växelkörning

Utgå från en kastbar PG16-kopia av integrationskörningens databas, med vattenuppdragets verkliga journal och repoläskvitto. `--task` är uppdrags-ID från integrationens result.json. Varje fall rullas tillbaka. Skriptet skriver varken modelljournal, rankning, byggorder eller revisionshändelser. Under fallens körning registrerar de ordinarie databasfunktionerna sina egna utfall.

```bash
bash tests/db/vatten_aterhamtning_1334/pgfall/kor.sh --task "$VATTENTASK" --lage baslinje
bash tests/db/vatten_aterhamtning_1334/pgfall/kor.sh --fall utan_mandat
bash tests/db/vatten_aterhamtning_1334/pgfall/kor.sh --fall annan_cell --task "$VATTENTASK" --annan-task "$ANNAN_TASK" --lage kandidat
```

Anslut med vanliga PG-miljövariabler eller `--dsn`. Baslinjeläget kontrollerar det tidigare 356-beteendet. Kandidatläget ställer ägarkravet på Zeus och kräver projektbundet modellval eller förklarat vänteläge. Kvot/policy-fallet läser fem faktiskt avräknade svar plus ett kvotavslag och sex policyavslag i samma verkliga 409. Den ordinarie timplaneringen och utredningsfunktionen prövas mot projektets incident.

Verifierarkrasch och faktiskt ogiltigt plansvar är två separata lokala delprov på samma orörda modelljournal. Första delprovet varierar workerns slutfel i transaktionen. Andra delprovet ger ordinarie plantrigger ett färdigt svar utan JSON-block och kräver en av triggern skapad avslagsorsak. De två fallen är inte nya modellanrop. Budgetfallet börjar med ett nytt lokalt projekt utan mandat. Det ska ge noll byggbudget och inget uppdrag eller order.

Fallet med annan cell kräver ett andra BYGGPLAN-uppdrag som i samma arbetsyta redan fått en verklig, nyare ranking från Växeln med ett annat modellval. Ange `--annan-task` för att inkludera det i hela sviten. Om detta underlag saknas går det enbart att köra de fyra första fallen. [Ägarbeslutet](https://github.com/Carneteg/Project-Zeus/issues/1334)
