# G0 · Orsaker när Växeln saknar valbar modell

Codex äger workerändringen på `codex/vaxel-ingen-modell-orsaker` från `cf0690125722297d77e13c6a5ba28159ed3fab59`. Claude är reserv. [Reservation i #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7354369755)

I vattenprojektets tre baslinjeförsök nekade Växeln fyra kandidater på rapportformatet och två på anslutningen. Det sparade arbetsfelet angav bara en generell förklaring om okvitterat arbete. Arbetaren räknar nu kända orsaker ur Växelns befintliga hopplista. Den räknar även orsaker den inte känner igen. Den behåller uttryckliga slutbesked om avstämning och familjelås. [Driftincident](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7353755160)

Kör `python3 -m unittest tests.test_vaxel_ingen_modell tests.test_vaxel_klient tests.test_provider_failure tests.test_contracts tests.test_reservationer`. Det riktade provet använder arbetarens vanliga uppdragsväg och kontrollerar det sparade felet. Det provar även okända hopporsaker, trasiga hopprader, falska omsöksord samt befintliga HTTP-fel och utredningsklassning.

Nästa steg är fristående granskning på PR-head, CI och behörigt införande. Ett skarpt kvitto för arbetsfelet kan läsas nästa gång en ordinarie uppgift får sådana avslag. Claude äger separat återställning av vattenbaslinjens modellväg i ärende `32a61604`.
