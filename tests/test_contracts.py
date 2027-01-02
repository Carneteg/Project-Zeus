"""Kontraktstester (spec v4 avsnitt 0.3). Claude Code äger contracts/.

Testerna körs vid varje push i GitHub Actions (.github/workflows/kontrakt.yml)
och prövar båda sidor av gränssnittet mot samma kontrakt:

* contracts/   scheman är giltiga, exemplen beter sig som de heter
               (*.ok.json godkänns, *.fel.*.json underkänns), och inget
               kontrakt kan ändras utan att kontrollsummorna här ändras
* Sites        sites-admin/ anropar bara RPC:er och läser bara tabeller som
               står i contracts/sites-access.json, med rätt argument, och
               bär aldrig en serverhemlig nyckel
* databasen    varje RPC i kontraktet finns i supabase/migrations med samma
               parameternamn
* växeln       Edge Functionen har samma kontraktsversion och samma scheman
               (Deno-testerna i supabase/functions/vaxel prövar beteendet)
"""
import base64
import hashlib
import json
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
CONTRACTS = REPO / "contracts"
SITES = REPO / "sites-admin" / "index.html"
MIGRATIONS = REPO / "supabase" / "migrations"
VAXEL = REPO / "supabase" / "functions" / "vaxel"
NYCKELKONTROLL = REPO / "supabase" / "functions" / "nyckelkontroll"

try:
    import jsonschema
except ImportError:  # i Actions installeras jsonschema; lokalt hoppas valideringen över
    jsonschema = None

# Ändrar du ett kontrakt måste du ändra raden här i samma commit. Det är
# avsikten: ett kontrakt ändras aldrig utan att testerna ändras.
CHECKSUMS = {
    "rpc/zeus_funktion_bestall.args.schema.json": "0f8539577098a9ebb6f8a3472787200dd430a8835da413adcca329c5b744042c",
    "rpc/zeus_funktion_bestall.response.schema.json": "18aa290c7ef640798bdf72c96d4909da1ad576b0d6807c0ed7313c073aea12ac",
    "views/zeus_funktion_bestallning.row.schema.json": "51e2b18303f6a8ac4a1fc29e91fda6b2f47c86a4a74e7c678d5f57eaf788337a",
    "rpc/zeus_baslinje_kostnad_332.response.schema.json": "82586cd3a053f76078bb92f4735a8b9cac38e31cd4353603692062bfdc04dc34",
    "rpc/zeus_baslinje_kostnad_332.args.schema.json": "f65b7a534340002cdb7873f653252930924563b6a169ef29f54f65711ecf3634",
    "merge-identity.schema.json": "b05329a6a37dcb368fbc674deade2b6fa134ca1a5261ce87d8195d0fd83c8427",
    "rpc/zeus_modellanslutning_atgard.args.schema.json": "d99f58894091dea35c168fd530988e2bb0abddc53d579d62fff8d7717e7584cc",
    "rpc/zeus_kontrollkvitto.args.schema.json": "d134388f5e51aecae778efcfaf0818b84182cd0e7f207a6f941d25c3691cc562",
    "rpc/zeus_kontrollkvitto.response.schema.json": "114e44bd2ba1119912da8d065526213ece0d1404751b015334d409ae5dd69de9",
    "views/zeus_projekt_kanvas_huvud.row.schema.json": "e3aab05e4acf0f0d7fb3940a872baf4490ec6956fa1edfb3ba28d322a6b11fd3",
    "views/zeus_projekt_kanvas.row.schema.json": "4c3e8d75961c6a64413b267587f4ba5e426a6ba7efbdc6d7cb05517a62879e74",
    "views/zeus_kanvas_samtal.row.schema.json": "38046ee48fe2729828fa842616fb65771e0c814e360c8b2b9b9182dc56e5a1c7",
    "views/zeus_kanvas_logg.row.schema.json": "cae1d20aaab5c34052b4eed776bb9f9c081348e7087f60bd51b0598ab60c9186",
    "rpc/zeus_kanvas_stoppa.response.schema.json": "4501602099d97eda19c3186edff0c7ca906967eae07d96dc2ca0e2ac6c8a1fa0",
    "rpc/zeus_kanvas_stoppa.args.schema.json": "bfe7b723f3a75b6b71fabdb2050242081a90c20afedc7aae309ccd99d0a49939",
    "rpc/zeus_kanvas_pausa.response.schema.json": "b20066bfd26b701965b2ac22b2cfa5efdf3bf92d771a14d9c9119e8868a26bbb",
    "rpc/zeus_kanvas_pausa.args.schema.json": "a6aff129e10580075b9a904a17955ff27a242c07543610de0e7cbfb9d5fb0379",
    "rpc/zeus_kanvas_omdirigera.response.schema.json": "d4958794ed938e6b3aee2dc32e52854290fa47477d3880e77a25b7329fa6c598",
    "rpc/zeus_kanvas_omdirigera.args.schema.json": "68daca5ed7f418b8a1e9a6415999bc00fdaa6b6a15ab9d79d8d7e45ccee11ecc",
    "rpc/zeus_kanvas_fraga.response.schema.json": "8af3413ce0ec723e922606a79c07138b344f181b241f6a84a0ad2f0cf23af458",
    "rpc/zeus_kanvas_fraga.args.schema.json": "db0705078f56b9117a526513d57b7b2ec46fb40cb8e0f3dc2c0039cbe36d47df",
    "rpc/zeus_kanvas_forslag_svara.response.schema.json": "2000be457fdff0a4770896b55d7915d45ff795f818897b665a860960aa77b602",
    "rpc/zeus_kanvas_forslag_svara.args.schema.json": "32f646bd47cbe69d6ecace27879f60014ea3f5ff780b29260df22c6e4f6ca30e",
    "rpc/zeus_kanvas_flytta.response.schema.json": "e4e365eee1a8d54019ded8f5580240567f17b7eb13446fc1d923ec38bd42edd9",
    "rpc/zeus_kanvas_flytta.args.schema.json": "baf1a196a02bd7ea5ccbe392e9fa43ac0277bad3aecf7b3e8f70b6877b7fd8d1",
    "rpc/zeus_kanvas_ateruppta.response.schema.json": "d43246d51843297c88a24fbf8239423e6b3358afbb82658a376b36a9951a8876",
    "rpc/zeus_kanvas_ateruppta.args.schema.json": "31364eebd3f6e43d86f28fdcf19b14ee533c38b76409bacee74552d92672875e",
    "rpc/zeus_kanvas_angra.response.schema.json": "a94c29498bcd6ba5bbf5d8e38e77e924e427ab04675c21aef24e9ef247e76244",
    "rpc/zeus_kanvas_angra.args.schema.json": "edffd26c6f27f2f9638527190e7404448b2381ad70843d80644bc35e5429f5d9",
    "rpc/zeus_agarbeslut_svara.args.schema.json": "e44a63ad25fff91bd66dc44596241b646f5bd547641402d78a3461099d5d057a",
    "rpc/zeus_agarlage.response.schema.json": "7630373ea21ebf1f1a5e9583a645670e9fe9ddc4b97c3885e89de445a4d12318",
    "rpc/zeus_budget_besluta.args.schema.json": "818dde92278144021132f938f5527a273e58e572a8fe7924986eea17100ceb6d",
    "rpc/zeus_budget_sank.args.schema.json": "d00e08abccb363a1b94f24402b93da468fbde43505d8ed94b280ef07bf164c57",
    "rpc/zeus_projekt_lagg_till.args.schema.json": "2acb31d26b8c9fb987299a2d383fa4c7814798e93782d1830751ab8fb2f19fbe",
    "rpc/zeus_projekt_lagg_till.response.schema.json": "aca8e7269625ec93ea82ccd91169ccf3aaa8cbe8525494fabfc11ebe849bb0cc",
    "rpc/zeus_projekt_puls.response.schema.json": "f231f5adc05afe491147579116aa1fac875b88093ee3d5b999b57745284ab6c2",
    "rpc/zeus_projektens_lage.response.schema.json": "49ff703f60466a277ec13fa9c744b45253fb6cecefbceb4dc83ba4facbee1bb1",
    "rpc/zeus_projekt_tidslinje.args.schema.json": "a13e0d5e552e306a20c6b04241ea473fe421e5fea669321c947e2e6d080f44c6",
    "rpc/zeus_projekt_tidslinje.response.schema.json": "07012f56d376394f3c65839c8afe56e522efbd6330029183713574d26643e424",
    "rpc/zeus_avsikt_satt.args.schema.json": "8a44be01b4c43ec368a0c52af54436c9a9d2e4894ded30db6f77c716644b6cc4",
    "rpc/zeus_avsikt_satt.response.schema.json": "7617f98aa899fbe09f8b54e575dd725a8a9a23ce02d493cc30cdee949f4cdd84",
    "rpc/zeus_projekt_importera.args.schema.json": "ed9c5821d5340aa1eec00f022441ebbd784ec6c2b49bd741690786e4e026137d",
    "rpc/zeus_projekt_importera.response.schema.json": "ee52dc835a30857aabc2d98a5798b0b9c84ea8412af595759f5a8825a8149378",
    "rpc/zeus_riktning_korrigera.args.schema.json": "f5a51fc8f50b9db33237688b78c7c261e318c469b8aedc470d012cbbdbb39683",
    "rpc/zeus_riktning_korrigera.response.schema.json": "4208a02a9c2c3c5678bcecaf47d1c31abf2c62509528fcf50c6e552036b85a44",
    "rpc/zeus_beslut_overstyr.args.schema.json": "6c886b8666cdf156601ec9cb2965085e520a3b251c1b4fc67f9aed5ab89ac0df",
    "rpc/zeus_beslut_overstyr.response.schema.json": "abcd4d2b14c167815cb8db9fff8d41e3423a5903b29678fc2e689626e89dba2c",
    "rpc/zeus_projekt_pausa_checkpoint.args.schema.json": "806cf1620e46da484f45c6225102031efcb34b0ac97a7ae51dcfaebd72146378",
    "rpc/zeus_projekt_pausa_checkpoint.response.schema.json": "09e314c6b42a4b297083be2f4822bc2c6e374e2ee9a16ba1c0e7d88a40d45876",
    "rpc/zeus_projekt_ateruppta.args.schema.json": "f4b87a638b853526e9971ece76494abc584284a52bc672e80fab23b851653310",
    "rpc/zeus_projekt_ateruppta.response.schema.json": "c65f26a902ef9f355564ac06cc3545cc02db733ab10810741541eb978b998b02",
    "rpc/zeus_aterstall_forhandsvisa.args.schema.json": "35a2bd15aeb69ff928213d72014d8573708e3d501cc04ddcb03eb0685f7efe40",
    "rpc/zeus_aterstall_forhandsvisa.response.schema.json": "7e518e2d78813697cddcdf4206a56bb6b4ab4108d5bf55a51172b275dc4e8958",
    "rpc/zeus_aterstall.args.schema.json": "4a5933fed97f774351318f587db4ba6bddb70bd12d91a3f4619fcaab3b63456e",
    "rpc/zeus_aterstall.response.schema.json": "64e00fccd53d0ae7fc9915a2365dd66905d67c66dab538c3be452c5772fe3128",
    "views/zeus_agent_aktivitet.row.schema.json": "b472658ab36924312c8e2aa0d77b33353e1d51eedbfb9654165e2cbce405a660",
    "views/zeus_pagar_nu.row.schema.json": "4d1381f172aeb1dcce4761c5af3e10aa76422749684b03da4355435ef19b1353",
    "views/zeus_prognos_utfall.row.schema.json": "0c943592d89c81b50c044cc7cfdc4a9be5976c649f2cfbdd744008418565a069",
    "views/zeus_byggorder_delkostnad.row.schema.json": "976d203c59dbfb7f91540f7c999769c9a5b61bed9c4017fc4bcf6ff4524428a1",
    "rpc/zeus_projekt_export.args.schema.json": "bae3e07927051598ad91636367ea71bb70687de03f8a13bce4ed4e53b85385a8",
    "rpc/zeus_projekt_export.response.schema.json": "37b71f1560496373f9c2c9aeb65425be491d286ce40c54d10635c953980f7591",
    "rpc/zeus_projekt_sammanslagning_avvisa.args.schema.json": "89e157dcf35e5abf7f92d8cd607c8d7a5268a071d7c74bdb79b14e79dcb376e9",
    "rpc/zeus_projekt_sammanslagning_avvisa.response.schema.json": "60c1cb72afa03102928bcd518aa84f1eff021e0f96597d6bed9fbd8ff223bfdb",
    "rpc/zeus_projekt_sammanslagning_begar.args.schema.json": "0230dd0a76dfbaf1d816aaef7c9f7763b35c0c58285cd706271b66de0d7e3a81",
    "rpc/zeus_projekt_sammanslagning_begar.response.schema.json": "afc78b9e8057c69e312351b229a9cb1577e85a873913359731335ed3e2e138ca",
    "rpc/zeus_projekt_sammanslagning_godkann.args.schema.json": "89a914d957b8c55f98121d1dd51939cab961f6c142b7957a5a48d7b0eba71a60",
    "rpc/zeus_projekt_sammanslagning_godkann.response.schema.json": "589abe2a12424138c4f0c8e03fb701b6e8a9044454eeab3d43ce1866ad69fb98",
    "views/zeus_projekt_tillagg_status.row.schema.json": "7446404b31c35a225f14d5f90440d0b1e433588a20efa752e8daed83bece67c2",
    "views/zeus_projekt_produktkrav.row.schema.json": "13e1c45ec570e827e5d600b998861494ca44ae75cb86caa91b8442b4ed1f2ea6",
    "views/zeus_agarbeslut.row.schema.json": "e8916a85f1da775eea51d8e86263c2796e36200c527153fcfbfa029641abda48",
    "views/zeus_roadmap.row.schema.json": "143c74f5915a01616ff6eb35f92cb1f55558ece1f59bb85c32097627ec3dadca",
    "views/zeus_audit.row.schema.json": "8764f08378f7666466b474a6d3a59cce345c4d69e58637e1fb9d0ede5bd20ec8",
    "views/zeus_beslutsko.row.schema.json": "b043face63dcb94eb7cc91ab34a1bd54dc86b39b7de2cbb6eacb00867078cba5",
    "views/zeus_cell_ekonomi.row.schema.json": "6b70b1a5703c6fc8dae09f822dbd934eede13b6e42fcb03d7423bf7bccccda05",
    "views/zeus_handelselogg.row.schema.json": "e4b0da807808dcad83d23fb7f7d8f68ec4f540afcac1d741290a8ede3d2dbdee",
    "views/zeus_kostnadsposter.row.schema.json": "4bc6ccbb76abf3f6805a9830d6311761222021d5eab6818603e7a77d781e30d5",
    "views/zeus_arbetslage.row.schema.json": "84169a1897f5e7d5b6ff19dd3f4674d379fa11984062cab0ada2719f8c6ad3c1",
    "views/zeus_projekt_infrastruktur.row.schema.json": "a67f4388bff216aa840c0b972fe7077af6ec4a0bf168a8f322aac195d899ff4a",
    "VERSION": "53c234e5e8472b6ac51c1ae1cab3fe06fad053beb8ebfd8977b010655bfdd3c3",
    "fordelning/agent.schema.json": "04291869d50629dc701591f6a663f3b397c52e348ffb56a4a0eba92493902ec2",
    "fordelning/agenter/boarden.json": "f3253f5d48a945cfaa5ad0c8feb0edaded2837c74cd5622bd57ecb2213c683ac",
    "fordelning/agenter/erbjudandestrategen.json": "627432d7e13d83c031481e8366c4585d04f632845cee6729fadca0708ea9bf61",
    "fordelning/agenter/fordelaren.json": "3466c7c3ed8d928c98d4676cad23195e4292b5e9abd45b24955db536fe33733e",
    "drift/driftstatus.schema.json": "23f2c4f18455f7a41a8486f87fbba8ba25083b24782b20932f8202fb19e765da",
    "insikter/insikter.schema.json": "a5a8ffbd5d612a2be513f8cf201247a3c31a8a2c762fdbdc3db84dd99054d207",
    "installningar.json": "8b9d5314eba7f9c408c4056ce56b12ec7534bd881d661a32113340d63161d278",
    "larande/urvalspolicy.v1.json": "19927023fc99d1f0db9c4f0842da75829e0bce71827199240731fbae18bcd388",
    "moduler/affiliate.json": "f01733c4bf0bd2eb8759d494fe11072f52ee7ee401b1030ebad4122c699d9966",
    "moduler/analys.json": "a6ac728b3c8798e5e15fc44536c05ea82287343ae7416677874f404f693b3dcc",
    "moduler/betalning.json": "b2f7cd141d958922884c6d8a3a3a2841e16b0d5197790caeb0a37c56a81e1752",
    "moduler/epost.json": "1a7d8d393328c918dadbd21c15ce761e21314a0d20441adc8f66b29cbadc109d",
    "moduler/modul.schema.json": "e9c887d94f1c95b3fc16ab8068fabac7d9576d2835023f77064ca1a3605b5237",
    "moduler/notiser.json": "83b5d6dee486ee724655c3ead971651ba3c206398893ec0a3eb9b9784ddd040e",
    "moln/korning.schema.json": "0ba18d9b527b502f06a9a3fb7e97ce619d9b6ae5a5eda3f505e829aa31a73317",
    "nyckelkontroll/request.schema.json": "0f4a353219a9ffffdc818317afa8533a6f2769682ad6302097099aee454c69fd",
    "nyckelkontroll/response.schema.json": "287f0ab9dfcb034b7e82b71c9a92acca2674ea85923d622cd3ee127b5ff8ab1e",
    "providers.json": "58096ce5fe8df05c2364d48ee23b9e0445af41b118ba928ef0bd35e54090077b",
    "rad/skill.schema.json": "0b29c5280884a4756cb892e6ab71c9b0e103bc93ddc1697a1b3afa112154f91c",
    "rad/skills/design.json": "7a6742cd59f8178b9b699cabd25c9a9dec407512c4a3d0062d64d73653a9f841",
    "rad/skills/domaren.json": "0b80beb617beecd2206a7bd88e26091439d2d95b393164c042b22247fd607bdc",
    "rad/skills/ekonomi.json": "2cc1b5c739567ee3af0d2ff469bdfb10291f34676d729a78aacd43c36a5d2441",
    "rad/skills/jurist.json": "2a379c58aa24d808d1d6106838ff4b3074594caeb0250ea0751053a595ed9246",
    "rad/skills/kundpanel.json": "ace03e256f2b1714ee77d1a74753022a505a16780e94fd06eb855b3b8b40e49d",
    "rad/skills/qa.json": "042032cf31413272c0295b1506f0dc14bd393f03549d981d891731f036eb7aea",
    "rad/skills/refraim-trust-transparency.json": "0a5c56887aed29abde445caf7669af54a3987a9272dec3b1327b42ece0c44d2a",
    "rad/skills/sakerhet.json": "835bf809f1772e22e1e2673a187098b452623631b3748abce34e78b069e19b7e",
    "rad/skills/seo.json": "f1e5305299e5f05cef98c5232267cdf42edbcaf9eead6834651a7eb80ed9b82e",
    "rad/skills/support.json": "fc2f68980de3cc12932cf6cf6ea87c0745d53c9b603e831432f8153904c14e26",
    "rad/skills/the-board.json": "433094c563aa1d15bfbbec58e5c7d224a6d75eb3c1fd5c9c654db83e56e168ac",
    "rad/skills/zeus-digital-product-storefront.json": "9fedab029016e290b2b54e65618596e41bc20191c3aaca32423e20b2821776f9",
    "rpc/zeus_bestallning_andra.args.schema.json": "ddf2324498d313aaedc008519d5e4dbd224782214afacf97ae952c234e420092",
    "rpc/zeus_bestallning_andra.response.schema.json": "e3b9efdc3660d3b50cd0a90ab6df934f40ff813eb75efbfefe9c7d5f49df029a",
    "rpc/zeus_bestallning_skapa.args.schema.json": "1eb65ef0b0e745476744f1f34dc2e1124e22764b491727dd88b9d1aa1ef60315",
    "rpc/zeus_bestallning_skapa.response.schema.json": "2063d74c08c4c1b6dcc6064e00a6c5f458af604f902a42c673913dd3e5c47a9b",
    "rpc/zeus_bestallning_stoppa.args.schema.json": "5cd39b140793e4dc2502d3683d176700444b23b31687c7e1254f7481ebcd2858",
    "rpc/zeus_bestallning_stoppa.response.schema.json": "3537713680f2343941af3d3a2d5625a32bda432f883133309ea6419489d2848a",
    "rpc/zeus_bygg_aterkalla.args.schema.json": "fd92e21e4f436fb95f917b2ee054040ebff5ad55bbb62dab863373f1f5276e96",
    "rpc/zeus_bygg_aterkalla.response.schema.json": "a51f830f9506c5b69268416661863004847db43b0a5a816af8352d50902d6d16",
    "rpc/zeus_bygg_godkann.args.schema.json": "eb23ef3e788cd49fea46c047d654a6c4665a8482b5f65f017fd974ef849496e4",
    "rpc/zeus_bygg_godkann.response.schema.json": "2d6e09f7d387609e6bfdc5c690a6cd5ae0df7cb40f7e8457b1f9e4bbfc8ca2e2",
    "rpc/zeus_bygg_starta.args.schema.json": "fb463bbef892781345b4695798d4df417ed63c7a0349c84a37f11300686eb015",
    "rpc/zeus_bygg_starta.response.schema.json": "050f915d604ec55ae261e22bd231594e5d5e5d24343cbc14605e58595c0da0dc",
    "rpc/zeus_bygguppdrag_skapa.args.schema.json": "18df24f75d1d5355b5f85b402f8b3ac3069a8b3dc430a389de7b18feb7686715",
    "rpc/zeus_bygguppdrag_skapa.response.schema.json": "305ca256ec95af5a1f2abc0d42e99bbce963a74cf28b306b643bb3ad027d06e3",
    "rpc/zeus_contract_version.response.schema.json": "6c92a25a3fbf97a263455885b73dc8428602af29a60b29b81081d4e5a365255e",
    "rpc/zeus_eskalering_svara.args.schema.json": "b0ba699a27aaed6b7a610d7db3739fd66473e94e00c4bc6d72727d5b0f515053",
    "rpc/zeus_eskalering_svara.response.schema.json": "c63c81cf7b9f008c333ff6ad5a234d8f819d67ad3a3bd732270a116f955facff",
    "rpc/zeus_felko_atgard.args.schema.json": "c4e3ece130e92bab321d0e8b4d7698acc866e83f5ed200afba4ff5c16f9457f5",
    "rpc/zeus_felko_atgard.response.schema.json": "1a300192ce68319737a2ff3588e0f0134c130b7005572d45343e868557079f45",
    "rpc/zeus_ide_ateruppta.args.schema.json": "6cfa9cc1ac0a6f6adf3f0ffb4912b54f71579f48eba67bfce0e5d1af72229b90",
    "rpc/zeus_ide_ateruppta.response.schema.json": "e8fa25c1e8be10d7b131b0ef1b40f591c758df5bdf2a7ccc376806fb68c1b77f",
    "rpc/zeus_ide_besluta.args.schema.json": "41ed06d952d317d08a765d144cb464f651d84d33aca44c006df3980d93b3e228",
    "rpc/zeus_ide_besluta.response.schema.json": "e126f001a50aa932c6ef9d294c5d8f2065b65f931b8ae45f1d535b8d55511de7",
    "rpc/zeus_ide_board_overstyr.args.schema.json": "e4dfaf0956fcfae38bc3829c2aa2ab49d5b5ad58b0ef454ab747ba31eb4dae21",
    "rpc/zeus_ide_board_overstyr.response.schema.json": "b0d6447c47f38e48d1ea7cf74e44520f39fdcbc8b0814c9ec393cbba09011273",
    "rpc/zeus_ide_godkann.args.schema.json": "98ac23fe4daf6453a4ec637141094a8c7f4e2fb4557325fce531728b7380f239",
    "rpc/zeus_ide_godkann.response.schema.json": "b9dd6e08cd3df5f45f85334fe49ddc25999412b1812ffcef53de271dfc25aeb6",
    "rpc/zeus_ide_godkann_kriterier.args.schema.json": "21b5471227e173c55b79667f3d9ed054646afc9de93dcf0e93c3d186af2a2572",
    "rpc/zeus_ide_godkann_kriterier.response.schema.json": "90faa73ada6f125adf41e3df2677a719403860a838546e088934acea85764f59",
    "rpc/zeus_ide_radera.args.schema.json": "100aafb586952e8381adccd4fedeaa21a087d3521f0ef06528687ac3555e7329",
    "rpc/zeus_ide_radera.response.schema.json": "27f4406ba4262837378cd09210cfa889e9e9eb7fbd1f4cc3ffd1f973a5112d44",
    "rpc/zeus_ide_satt_tak.args.schema.json": "cd47f9d5ebf33a8024ed8ce579469aedfba145c5db52027bef7679e06d77adca",
    "rpc/zeus_ide_satt_tak.response.schema.json": "d8906db333f2d076158ca881c1d8968bb30c6b4a54338ca059b515910517aef1",
    "rpc/zeus_ide_skapa.args.schema.json": "944e27e00911eebb8a175133f83b7796cb0a2c93c64cfe3ace636829a5c70878",
    "rpc/zeus_ide_skapa.response.schema.json": "a7a1d10e88441dc0bacc8908d4963f671d21ed98e0d64942928c1cbee3d5f85e",
    "rpc/zeus_ide_underlag_skicka.args.schema.json": "d9f4a53a6ec884e61edbdf52e7c067e364f429201ce1ad7ab74fff106c898626",
    "rpc/zeus_ide_underlag_skicka.response.schema.json": "0cad4546801300f7066c695d21d84971a634796db1353cc82a0f2af41e5e2aab",
    "rpc/zeus_installning_angra.args.schema.json": "d7531e73db4742ffb03f7a8116d9684105ea3696f220dd8748f27b3683350bde",
    "rpc/zeus_installning_angra.response.schema.json": "d01e75ebdffcaf0747da5c825e26a1dfcc87716df449d7481aba0871b2a86870",
    "rpc/zeus_key_ui_state.response.schema.json": "f57b6db1e5bc02f965e55f9ed0041a3d78aff686c7cfaf500580b02f62e1f1b3",
    "rpc/zeus_leveransrapport_nu.response.schema.json": "7ca3df85355205a46b3e8cb6b7867b6dab86014661b7beaaabb0a063761b9de9",
    "rpc/zeus_mandat_satt.args.schema.json": "411c76dc8631c32785d0696c38d889fac2efdc4db407b51889cfce2228fe4b5b",
    "rpc/zeus_mandat_satt.response.schema.json": "6b6a72740e933e9f7200812686e7f85d044826bc9d274b88638d00404a8a706b",
    "rpc/zeus_leveranskvitto_registrera.args.schema.json": "2a17d02f047d13deca4894382c32c7df11b5774c41ab48ba7c6b03f127c83a8e",
    "rpc/zeus_leveranssteg_besluta.args.schema.json": "2635992e7df10b868141a6dc2eaafe2bc96ddfde9d7fe8fdc9ad4d58547f4321",
    "rpc/zeus_leveranssteg_besluta.response.schema.json": "fc92daea924c5b9a04219c727efe380ef4026cdf4bab77b053506df1407f40ce",
    "rpc/zeus_leveranssteg_koppla_uppdrag.args.schema.json": "387642aa4f9f556219d9e0dfbee2321d29132977c17541a8322ae1038c7b1190",
    "rpc/zeus_leveranssteg_koppla_uppdrag.response.schema.json": "8547b187f6acda4cc2edae5f99299edbc9f469c733d16ded78c52d3bd497ca86",
    "rpc/zeus_leveranssteg_kvittera.args.schema.json": "c64c52ca4156dd196bdc3019c230aefd01bf4df78ce22bf4a45d50d87dfbef9d",
    "rpc/zeus_leveranssteg_kvittera.response.schema.json": "336949cbd64e6abf34cf93e7f9932026e8f99b6ddab0ec1dd2db1aec69add806",
    "rpc/zeus_leveranssteg_ny_period.args.schema.json": "d9009c584d141522dfdbe6e5c3054cb62fa0ededdc3a03b40acc5e4a0cd7ee3b",
    "rpc/zeus_leveranssteg_ny_period.response.schema.json": "c055f1e70a51e8f17810353d83ff453d99e1c7c83eda326d6c241d33cc0d242a",
    "rpc/zeus_leveranssteg_verifiera.args.schema.json": "ed5d8bd27028dc18663950875e32add6e3ec851fd2bb6b69f1b9f38b5c2da1e3",
    "rpc/zeus_leveranssteg_verifiera.response.schema.json": "e66d88771b8c5019ca399905863791d44b5862ed300cf050a17ee0bef7377192",
    "rpc/zeus_projektfil_borttagning_borja.args.schema.json": "bff62ea4f742bfc6543135bc59e78dfca70adec171831f03bbc1c1f1f7ab6e57",
    "rpc/zeus_projektfil_borttagning_slutfor.args.schema.json": "219f619a88d67e4d5353a12a1d6b18020835d8295740de490d0b69514805a484",
    "rpc/zeus_projektfil_anvand.args.schema.json": "895778aa1ab12d4252c33065f959fee84d5e2d2f0d68733c0832ffcd552f8d0c",
    "rpc/zeus_projektfil_registrera.args.schema.json": "45a969bf6b2d8538c343ed512ad5e989cd048f92e8f2a4e9a89761b58cf0ecb8",
    "rpc/zeus_projekt_hoj_budget.args.schema.json": "4363e678010a3e7b4dba25c7adc715b7492de576f456155e69ac8cf5bde505b1",
    "rpc/zeus_projekt_hoj_budget.response.schema.json": "126ae7cb4fd88bc16953db5043fe43f05d8a9a5033e46016c22e646dacfeab54",
    "rpc/zeus_matmal_466.args.schema.json": "b44bab0dc730880f6005719f1b0c3548d5ad8fd0bbdd57cebc42b0a219aa6a39",
    "rpc/zeus_projektmandat_tillagg_lagg.args.schema.json": "0d7b53dbb83e5e641025ab5073618639109d1fb75ce43a9a04631e9847325275",
    "rpc/zeus_projektmandat_tillagg_lagg.response.schema.json": "faa20ad94fea216e5de69291544001a8acf413fe563e3b0688692f60fbe11cbb",
    "views/zeus_projektmandat_tillagg.row.schema.json": "742672022b7d166ba149a0ec22e52ae9d2b9824fbcce75e1151e2789d77b3c5c",
    "rpc/zeus_projekt_pausa.args.schema.json": "489bf127362541f2720c4c8341ebc23f3d6602139f5c38398d3e5d72e5081b39",
    "rpc/zeus_projekt_pausa.response.schema.json": "a107c2e9e7d04590b5a09442dceb0e531cad80c26f310767d1e34c1e3a2d6b4e",
    "rpc/zeus_projekt_satt_scope.args.schema.json": "824ffb4dbb572412adb8edb8c8ff6e054e1f802e18a335cd34e28d21c36e4cda",
    "rpc/zeus_projekt_satt_scope.response.schema.json": "1814850a16827155abf3862a1d99966b31b2b802369d1d6bfa4431cee3670fa7",
    "rpc/zeus_projekt_satt_produktkrav.args.schema.json": "dd4266a9df11dea02b0a2a21f47cb7d5c8c06b8ab14ecc53c5046b203084c500",
    "rpc/zeus_projekt_satt_produktkrav.response.schema.json": "1350893147d00c1476e76afa5f1050ef816514f933a397502728492aa20800a7",
    "rpc/zeus_rad_infor_schema.args.schema.json": "acaebce8645122f45d3627a8942c317fec6385f671a9382fd526c5dc4eabec29",
    "rpc/zeus_rad_infor_schema.response.schema.json": "b5e4758db1dae0bc5333c1cca9220c482f1d190280302512686f46905bb06163",
    "rpc/zeus_rad_starta.args.schema.json": "8b6f7867fa570885dc06f022e29305088df93b2b7eb0d0942764af4193bfb70e",
    "rpc/zeus_rad_starta.response.schema.json": "06d7ff0d46853cf88137d43540e7749ddd0eb9226173fe3727ad9af55a19593f",
    "rpc/zeus_routing_satt_forst.args.schema.json": "8ddfc5310e46a7d6eff3f12042f3166e75d34787c331c7c0cfa33251cb4efe01",
    "rpc/zeus_routing_satt_forst.response.schema.json": "d28c2d4d9b6104f32b9d8cfaffbe832c4464884fae8d3bdb055319c11ee2cccd",
    "rpc/zeus_nyckel_till_arbetsyta.args.schema.json": "599197a5706cf54193bde8cbcd427e9138b93fe4062b38a2119be40023d71e70",
    "rpc/zeus_nyckel_till_arbetsyta.response.schema.json": "ea9f7f4f209dd1bd842f7855652d25d7001dd57ca4b86a6d367d9c7ef0c02abc",
    "rpc/zeus_nyckel_byt_varde.args.schema.json": "f32eb63041428d6d6dd3962583614eb1457d01d93be796b4093c650e27058480",
    "rpc/zeus_nyckel_byt_varde.response.schema.json": "50ca0f4903efffa7b1c21a2c470ee2ea4dfb213eff9b960071e68e762b284155",
    "rpc/zeus_save_workspace_secret.args.schema.json": "b4755bbd1de55ad61e13645f674f7d651102502d1968c2a97889740ebfbcdfb9",
    "rpc/zeus_save_workspace_secret.response.schema.json": "7dd71eae087a6202520bba3d511477b5337821c6a9027286470a8d43ca7a2755",
    "rpc/zeus_systemkarta_rita_om.args.schema.json": "0c3706a71e27078a1b66d20d66c2e1b9e5d8bb6c55ab914d1fc1cac90da0c26b",
    "rpc/zeus_systemkarta_rita_om.response.schema.json": "40398550d2d8031320aed39e900f763eca91fd25a8e2e9d501981fcb44bdc712",
    "rpc/zeus_systemkarta_rita_om_ide.args.schema.json": "5e34a8ef4545e53680bed30bcaaacc130342c105e5b0cdee898758f7b9c58585",
    "rpc/zeus_systemkarta_rita_om_ide.response.schema.json": "986df7193e8e83def52274d6b89449d83d526d86cd1b4a4a5113170a339e61f2",
    "rpc/zeus_utskick_avsandare.args.schema.json": "392237d57d40355c2b3a507794f9cc72aecaf9f09a5eec102061e283829f9384",
    "rpc/zeus_utskick_avsandare.response.schema.json": "0f7af5c5e642601cc79f4941da598e57e4a1d29b8aaa550031046ac43e67cbbc",
    "rpc/zeus_utskick_granska.args.schema.json": "8cc2b9bf666aaf1b18a23a26e08f0c62514000de2770218e578d1e6a018f0ade",
    "rpc/zeus_utskick_granska.response.schema.json": "4c4860524c91254df28a5bcf1945ce2d3d88343fe6092edbbdb2605be073393d",
    "rpc/zeus_utskick_pausa.args.schema.json": "674783255d6efa9eb6dfdce7a9728446d32aa56e8e4cc8cf0cac9506050d0231",
    "rpc/zeus_produktforslag_svara.args.schema.json": "6aa985d178dc25ec88d9a851378e7ac293634da35a2ac4c8a6e26062632d56f1",
    "rpc/zeus_produktforslag_svara.response.schema.json": "bd4672cfc676198f1d1b3d919641a316f21f347173248edc14c70c3e01c4a507",
    "rpc/zeus_produktforslag_fraga_svara.args.schema.json": "43c65ce7db9d1fff8dc7033b50965d36f715dff2eeb0361cadd8ed10e41bc85c",
    "rpc/zeus_produktforslag_fraga_svara.response.schema.json": "1956074ffd3786f08fc5dd481c59868f6b615df496d100e46500b9e51707e61a",
    "rpc/zeus_agarnotis_last.args.schema.json": "9677de1fc9d0546bab92956776106aea8809f520a3542d76435557b6fc1c8bd7",
    "rpc/zeus_utskick_pausa.response.schema.json": "ed56f41761435f3eb5f3913532de90aff76b964b57155158fa9db6695013e8ed",
    "rpc/zeus_utskick_svar_hanterad.args.schema.json": "99d5768be799938cd6ef3c45800b03ce196eeff6785076f48ec1d23969929df5",
    "rpc/zeus_utskick_svar_hanterad.response.schema.json": "158f164034a6724ea3b3e119a7b105e74327703839b437c260dae4c5f7a2b6a5",
    "rpc/zeus_projektmal_satt.args.schema.json": "8a3227301709f6a9be91e0b3ae427a8b22e0d805d17a181bf56d53378e0737bc",
    "views/zeus_projekt_mal.row.schema.json": "b4a9ba94195e5dc1d4514a6f98df8f381f44acdc9777d2d639a05d1bccb4a2c3",
    "rpc/zeus_efterfragebevis_lagg_till.args.schema.json": "b0ebfeceb16d064f467b851657799685a4954d0c5c6d059feb743b3384a9db80",
    "rpc/zeus_efterfragebevis_lagg_till.response.schema.json": "943871f67c2bc5afffd3d0f92116955d9a028e6b649895d975cb05dca1bac13c",
    "rpc/zeus_fasgrind_krav_lagg_till.args.schema.json": "a93764ba5cbd3c4d8e6dc827a4bd5701078ffd91fbc262e04839a1221384043d",
    "rpc/zeus_fasgrind_krav_lagg_till.response.schema.json": "aa5ec9b02fb104fb049b1c0a16eb3b89ff4b186979ca4eaadfef23df27791948",
    "rpc/zeus_fasgrind_krav_uppfyll.args.schema.json": "cbc9f0060401c22834cdc673c30545c8cbbfe19e1cc25fb29c6e832793c606ba",
    "rpc/zeus_fasgrind_krav_uppfyll.response.schema.json": "166b19b69d582d202d4c1801d1a87a7d4c53479a8a4e5a55daae0a6bbed4c03e",
    "rpc/zeus_initiativ_skapa.args.schema.json": "65e6d1baaa02692adf8dd825c5d469c4ce2d9ecbe459de93e32068c5160c73fa",
    "rpc/zeus_initiativ_skapa.response.schema.json": "886102d40ba920ef3e492af802dbaad08896cc3b2f1719e0d626557c5a163f24",
    "rpc/zeus_milstolpe_markera.args.schema.json": "b5308872e7c3bcf428c6ff385a3c7c012193ef8ef71e11fe39cb572c267e2bec",
    "rpc/zeus_milstolpe_markera.response.schema.json": "1c2abc7d4507f0ca6679484b19da0f747fbb4c2b0624d8b3af309212f5524e4d",
    "rpc/zeus_milstolpe_skapa.args.schema.json": "d4a7702441b8e18bb29773e63e68ae41d5a9141bba45f2227cafd747b102523f",
    "rpc/zeus_milstolpe_skapa.response.schema.json": "bb33dfc38d81980210cfec662db6200a1b6af24ab0666b13b3cd06689c29a48a",
    "rpc/zeus_steg_begar.args.schema.json": "ae9f514fd31fc9ecaf76ae0e8821b234dee6d280a9984b2c226b6e3ede77c817",
    "rpc/zeus_steg_begar.response.schema.json": "39e11e93ec1271ce580f7ab8816fdad68af4a5aa618454cdb83f36a05dd09d2b",
    "rpc/zeus_steg_verkstall.args.schema.json": "cf3bfefc71a5f907d8566c967c46b5d7f668244330e3add24736516059abed1a",
    "rpc/zeus_steg_verkstall.response.schema.json": "02ec5fc810b55c93a6ea150fcf8a129a3cb08bd7484f9865439e3f94f1c445d5",
    "views/zeus_cell_styrning.row.schema.json": "15bec5c47aa16a3b6ae407e978e504293fe9171869f8a0c9bf4df8c3189d684e",
    "views/zeus_fasgrind_status.row.schema.json": "7c2af9bf691b9698656534ad6e41b1e2caaebe2c88b41d1a68aa103aa87453b2",
    "views/zeus_initiativ.row.schema.json": "6a7d9db9ee8f74e14e4df14ee9ae150977c0e52b5a1511d7cf3d9d5ce390e57a",
    "views/zeus_milstolpar_status.row.schema.json": "cbfb5f264e25dfe05bb163a2d5e8eba26092ce446864011bb0192ae8667b929b",
    "rpc/zeus_trad_skapa.args.schema.json": "11331881c39c559c01c1abab347f71da0124deb8334176e38eae603341abc9c7",
    "rpc/zeus_trad_skapa.response.schema.json": "b1675af00281e35b3281ea3d2f971e6df224c4a8274be9ea4d11b856a83da6e9",
    "rpc/zeus_trad_skicka.args.schema.json": "107a516a8901381e767c692995cb3edb7398b008a2d8ff9badf545281b704a0e",
    "rpc/zeus_trad_skicka.response.schema.json": "d05484345b1f86ddd63d20db72a7414071a2edfd4648f6ba428c7c7cbff7137a",
    "rpc/zeus_trad_svara.args.schema.json": "1efbd7555160050cfb522a8931ad61e876a50a4347d672e3d3cb2450ffd2dd6f",
    "rpc/zeus_trad_svara.response.schema.json": "31956cf287ec63d45c6bbd6244d18fc9ffa5e64df1e57b8f0e29b03ce3305493",
    "views/zeus_trad_korningar.row.schema.json": "2e5879c941784d4968068e923e15846f1fdd04cead076fd69c69cd581dca9fdf",
    "views/zeus_trad_meddelanden.row.schema.json": "a3697c8a1a0b73cfed50249722786151f48ee4536ba8dda9ef53a4880dc9614b",
    "views/zeus_trad_status.row.schema.json": "7a7ec3dfa3dc2bc7036491797f10deb97e738912ca7cb7ae95e0b6ba1f7f1aac",
    "rpc/zeus_claude_instruktion_skapa.args.schema.json": "979a7bc9e78d47a0cb4bf27b729e4ccd175b1079f37a37e45eeb8830ea3ec0e7",
    "rpc/zeus_claude_instruktion_skapa.response.schema.json": "db8d796cfe234d0783151c8ebf800295f11aa5fbe76beeee89e36a51372d8ec7",
    "rpc/zeus_claude_instruktion_svara.args.schema.json": "72072098c8229523ce870efc944b681a903e138abfe22a01dd8c4371510553e7",
    "rpc/zeus_claude_instruktion_svara.response.schema.json": "9cce90fcaa4bb251a164bbe9b2b86ff32a90c8deab191850167bde53e4730b3b",
    "views/zeus_claude_instruktioner.row.schema.json": "6fa70362c4e2d19643328a04e2420d57591d11dafcf1673f4f461292d8121063",
    "rpc/zeus_modell_budget_satt.args.schema.json": "d3a8c08c4664d0478bd9e942e36b62cab618d10fd385f5e5b3403e325943fe71",
    "rpc/zeus_modell_budget_satt.response.schema.json": "9192c093c7eb1e4bb82e174c8b813bd7d265406d584b63faf0e8ded006774285",
    "views/zeus_modell_budget_status.row.schema.json": "0679c3141a2203a8c7613eb6b2494db54545d88c12796beca9b8a881d27ff5ad",
    "sites-access.json": "3995a21cc382e1d5d060b2bf8e0b9c45c5b2293c77b2fd3baa81c38bb064bcf7",
    "rpc/zeus_byggplan_sparra.args.schema.json": "bd4fa245b110689724cc957b713affe289e55569284334aa5f322d2c0c89bdb2",
    "rpc/zeus_byggplan_sparra.response.schema.json": "0edc13466cfa244d5119467c05f7a41341b2def72bb3cfc5a9dac1e03555f4bb",
    "storage/zeus-ideunderlag.json": "f9ad474f37712f9323aad883724aeac30b5ecb8bfac5dc76e6658fadf9d9da4c",
    "storage/zeus-projektfiler.json": "df3802be5792fe94066be8d6c6620912bed29bf483df65a9503be02fd0bd8140",
    "zeus-dialog/error.schema.json": "3f47102ec9b9c0444b8367e36939d8feed891ce46ca327bb546629b55beef2c2",
    "zeus-dialog/request.schema.json": "54dd34df5dfe49a92e7c8c76ea3baab8740e184aba72b0a8e9884f98084bca37",
    "zeus-dialog/response.schema.json": "cf5d8f149bf7aa352b6057e34e8bbd018d91dc0ad21e1680e0f488744f9713ba",
    "zeus/governance.v1.json": "9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd",
    "zeus/governance.undantag.v1.json": "943af85485f481b13ce6c04b179e08af957e103c9c853d82fce8d51e99c5f4f9",
    "uppdrag/uppdrag.v1.schema.json": "e2a76a93fd4de605405c5122c22d8528f00ba1fec83d93ce594eed957cf0a10b",
    "vaxel/error.schema.json": "798bb217ef7d2cfca1395d35e5dfd211b4eb4e02138e07635c0bfd878a824e6f",
    "vaxel/request.schema.json": "52992dbd50af0fc6ff7028b980031b3d6fb35e7736eee9139ab53f91ff1309e8",
    "vaxel/response.schema.json": "4ca5723f66c3b7dc58de98ab1f5a5565d55c078ede49ad946217e082b2929034",
    "views/zeus_agartid_vecka.row.schema.json": "8f45816a58aa2156aca94d9ef4c8446acedeb4f27d7b9d92d6bdec871fdadc6a",
    "views/zeus_bestallning_status.row.schema.json": "47d1ca5041373c49728392981d1db5d45758d718f4b8de050ef90e68a385c658",
    "views/zeus_bygg_status.row.schema.json": "e080e0319dcf17fa2a26a322bea31a8bcf78b58a2e9bc4721bd1807d9327370c",
    "views/zeus_bygguppdrag.row.schema.json": "0f8ca9d9efc299e65a17f127922a65381c0cf947057cdffc91f2869d6d5842e3",
    "views/zeus_drift_dygn.row.schema.json": "27b05fa64dfce9e4f9fdeb14b5996944025693c8c06b73f986e7972f7f876c9b",
    "views/zeus_efterfragebevis.row.schema.json": "2258bc3dd2e9b108bc5cbe91584130a907a207250b37b898e99ddea646926ebd",
    "views/zeus_eskaleringar_oppna.row.schema.json": "c1e1790691799cd495d02b22d35847a7bd37df24dafc7842d480e5a38bb9cb45",
    "views/zeus_felko.row.schema.json": "503f75e508d0f85fb9d3aac835ec4573b9d8c84056537664d4564908780f6810",
    "views/zeus_ide_kostnad.row.schema.json": "e9db776180e6c82f3ae5c3ac9fdc5d0c1dc0c771d661b7881d0e2f13ec8c1f4c",
    "views/zeus_ide_status.row.schema.json": "e7aa5d37881365bb1f281a256ca27d279b92d189683ec0cdeda43016f2884b2d",
    "views/zeus_ide_systemkarta.row.schema.json": "bf44c21fa1e83c68047996743f4c85ecf306962f8ae6e7d311e1aaffc810febb",
    "views/zeus_ide_underlag_status.row.schema.json": "0b9bf20ebb1170ebb12b0033d1d17263691947b6023decaf4279750a4bcda098",
    "views/zeus_installning_logg.row.schema.json": "267094daba9fb83d855268697596d24e82df30cc0f9cb9deaf0cce3f29b71086",
    "views/zeus_installningar.row.schema.json": "24ad05def1b50877a1dd0109138a4eac2f16edbcb91d8d7e8198962c5cbc89ac",
    "views/zeus_kodhandelse_dygn.row.schema.json": "006deeea9569c876348e7a3f91ae0eac0323a47831ae7037bc152ce66e895641",
    "views/zeus_kodhandelser.row.schema.json": "b162312590abcb282187148d61182e1139f9fd475f110c902f61a77272f67325",
    "views/zeus_sjalvstandighet_dygn.row.schema.json": "dfa328d52699d638789f1ea56f1a20b6a8950243817256a77438cda37885ff25",
    "views/zeus_klasser.row.schema.json": "1e10da8f2e5df4d4049a911d2e15455e915507003260f25c7fa08c9945b9cebe",
    "views/zeus_leveranssteg_status.row.schema.json": "2a8ff2a5e10206b8878f7b28a808f79d5dc6c51503c0f516a67b8c80c96b5d9c",
    "views/zeus_manuell_tid.row.schema.json": "1cc19e7b22621c902bd4e85d005283b299bdaa195dba9030f55501ca89f9ebb4",
    "views/zeus_model_locks.row.schema.json": "76e19ffc23aaa610b2e57b72e1feec9c293527f230c30d1cf1776c532dcab608",
    "views/zeus_model_price_schedule.row.schema.json": "0c8c5fff12f9abb64d6dc96e716ac302526e98b182f0513440da1609e01292e0",
    "views/zeus_model_prices.row.schema.json": "81698de453797fba4a6878a63f094405543bc1a9b39b29378de7e6aeeb23e1cf",
    "views/zeus_model_prices_idag.row.schema.json": "b2205ac2894a9744e53b966049c81c570fae027b50ec50db05a975cd61fddfd4",
    "views/zeus_modell_godkannande.row.schema.json": "87d2107b5b05c0d85cdd557109b9e1f4edd50e49f93d90890f7aa2c953c5ea16",
    "views/zeus_provbank_senaste.row.schema.json": "730756188c7e7709d756789fb510745a42c1f3cae11106f54b931c2b27ed3b25",
    "views/zeus_modul_anrop.row.schema.json": "090cc844aad3f8af638acb4afcf7648efcb0342e8727db3e3a8d072f7236ee81",
    "views/zeus_moduler.row.schema.json": "a4c7cbd058c67462971efdd3b4a55e09d2bf35b4dbcf320784dc286c2f171084",
    "views/zeus_moln_filer.row.schema.json": "6da2666788078807af20586adabb7b862ddb97d98de7d3513901a646515ac7af",
    "views/zeus_plan_grindar.row.schema.json": "77f974bce2207134b6fac7983dce514905398937a264fc2b767c450788fccd08",
    "views/zeus_projekt_drift.row.schema.json": "afb3d658035f33dd05a2802b76f738c1fd32690b101aa8eb01e74676fdae28d4",
    "views/zeus_projekt_forlopp.row.schema.json": "dff528e34b5f1a64065bb848b4163f7258f4b09c7d08c8aad57580080c306ad1",
    "views/zeus_uppdrag_utfall.row.schema.json": "3d7e337565a2266f3debbf481265748d49b87af06780567fa2e983f6bd9cf28d",
    "views/zeus_leveranser_summering.row.schema.json": "7e4f808925083a5e7097861e144e1e7916d405c98fd22e11a8fee21ac7bf58b9",
    "views/zeus_projekt_status.row.schema.json": "da62f6e1eb8839fa46b117b1f811b7d3bfc67111d3e63c16cf896a39c1670d35",
    "views/zeus_projekt_utforande.row.schema.json": "3b31edf5b287cfcbb2bcd6520bcd20601cacf87dc079be066b0de9732d704f8c",
    "views/zeus_providers.row.schema.json": "c2b17e1de3414466922e8446e0b708d35fe3f69cf25edcbe69a90272a3d7f809",
    "views/zeus_rad_katalog.row.schema.json": "aa2c1390ff4e7d817dd90c7a19b238c5dadf787fc4d2b2543534f6778df3d977",
    "views/zeus_rad_status.row.schema.json": "577b8010520d3fb0c0c89fa0b36aa92250850ab7b2d4248bd1eda4754c786e76",
    "views/zeus_routing.row.schema.json": "ed1ab69cfafc2df0362c2eef6dc2860a3660917463f2cadd574d7d7c9acf532d",
    "views/zeus_projektstarthinder_481.row.schema.json": "399cd4edb9b72d053f73a32797d62ae1c088c693b1fc5d8a1d3104ccd63b71b8",
    "views/zeus_selftest_logg.row.schema.json": "2c718dc798270d5adce48c36c2de56ec6bd249048416a10dd94169541d645e2f",
    "views/zeus_systemkarta_status.row.schema.json": "168566219c286cabeb32923dab325ddba92c04a35f9224e1d8b86558c30fbb99",
    "views/zeus_tidslogg.row.schema.json": "bd9a05055dff3298b94871888762720cc270b0c91b7e753337552e8ed425554e",
    "views/zeus_uppdrag_budget.row.schema.json": "7bf1c300b159ce9619af3ba95210ab4fd440d5c15f3dd639ec543d652476f57a",
    "views/zeus_utskick_status.row.schema.json": "2e18b9d83a96424365ee46f90f054a889d7d19f379cf3177b4234a10773f387d",
    "views/zeus_utskick_svar_oppna.row.schema.json": "45d8578186a928da696355aca8ba37a1412ea48a5df0b79a45964ae5e4faeea0",
    "views/zeus_vaxel_log.row.schema.json": "4ca59797e85f2571f0d6aa606fcb8c586664ac06cc419dbfa4947925bdaf72f3",
    "views/zeus_vaxel_rekommendation.row.schema.json": "d763563ef7ee891a565c5b5441a89956df771963f8c4cb5dd5ef43c3d8bb5169",
    "views/zeus_vaxel_statistik.row.schema.json": "92b59daa93ee239a4aabb5a3a130213e0b3aa5fdab88913db0c7be4463a742b2",
    "views/zeus_workspace_moduler.row.schema.json": "92ad62967da3371021d102dcbfed268e459f8d0cb20047d760c89c5ac6e0a992",
    "views/zeus_workspace_oversikt.row.schema.json": "f5515b6c97d70ef41becb9467ac2a606d1daa077b69b72ade0fbcfa40c774401",
    "views/zeus_workspaces.row.schema.json": "7a443346553db24374c42f39d76c7bb384de70acf9bdb576aaab68aee55f2640",
}


def sha(path):
    # Line endings normalised: git on Windows checks the files out with CRLF.
    return hashlib.sha256(path.read_bytes().replace(b"\r\n", b"\n")).hexdigest()


def load(rel):
    return json.loads((CONTRACTS / rel).read_text(encoding="utf-8"))


class Kontrakten(unittest.TestCase):
    def test_every_contract_file_has_a_checksum_and_it_matches(self):
        files = sorted(p.relative_to(CONTRACTS).as_posix()
                       for p in CONTRACTS.rglob("*")
                       if p.is_file() and "examples" not in p.parts and p.name != "README.md")
        self.assertEqual(files, sorted(CHECKSUMS), "nytt eller borttaget kontrakt: uppdatera CHECKSUMS")
        for rel, expected in CHECKSUMS.items():
            self.assertEqual(sha(CONTRACTS / rel), expected,
                             f"{rel} har ändrats utan att testet ändrats (uppdatera CHECKSUMS i samma commit)")

    @unittest.skipIf(jsonschema is None, "jsonschema saknas (installeras i Actions)")
    def test_schemas_are_valid(self):
        for p in CONTRACTS.rglob("*.schema.json"):
            jsonschema.Draft202012Validator.check_schema(json.loads(p.read_text(encoding="utf-8")))

    @unittest.skipIf(jsonschema is None, "jsonschema saknas (installeras i Actions)")
    def test_examples_pass_or_fail_as_named(self):
        checked = 0
        for ex in CONTRACTS.rglob("examples/*.json"):
            # request.ok.json -> request.schema.json; zeus_x.args.fel.y.json -> zeus_x.args.schema.json
            stem = ex.name.split(".ok.")[0].split(".fel.")[0]
            schema = json.loads((ex.parent.parent / f"{stem}.schema.json").read_text(encoding="utf-8"))
            errors = list(jsonschema.Draft202012Validator(schema).iter_errors(
                json.loads(ex.read_text(encoding="utf-8"))))
            if ".ok." in ex.name:
                self.assertEqual(errors, [], f"{ex.name} borde godkännas: {errors[:1]}")
            else:
                self.assertTrue(errors, f"{ex.name} borde underkännas")
            checked += 1
        self.assertGreaterEqual(checked, 7)

    def test_version_file_is_the_integer_in_every_schema(self):
        version = int((CONTRACTS / "VERSION").read_text().strip())
        for rel in ("vaxel/request.schema.json", "vaxel/response.schema.json", "vaxel/error.schema.json",
                    "rpc/zeus_key_ui_state.response.schema.json",
                    "nyckelkontroll/request.schema.json", "nyckelkontroll/response.schema.json"):
            self.assertEqual(load(rel)["properties"]["contract_version"]["const"], version, rel)


class Urvalspolicyn(unittest.TestCase):
    """105: policyn i contracts/ och talen i databasen är samma, och den ger
    inga nya pengar, inga avstängda grindar och inget läge utan ägaren."""

    def test_policy_matches_the_database(self):
        pol = load("larande/urvalspolicy.v1.json")
        sql = (MIGRATIONS / "105_larande.sql").read_text(encoding="utf-8")
        db = re.search(r"jsonb_build_object\('version', (\d+), 'min_observationer', (\d+), 'max_dataalder_dagar', (\d+),\s*"
                       r"'max_andel_avvikande', ([0-9.]+), 'extra_budget_sek', (\d+)\)", sql)
        self.assertIsNotNone(db, "zeus_urvalspolicy saknas i 105")
        self.assertEqual(int(db.group(1)), pol["version"])
        self.assertEqual(int(db.group(2)), pol["kvalitetskrav"]["min_observationer_per_kombination"])
        self.assertEqual(int(db.group(3)), pol["kvalitetskrav"]["max_dataalder_dagar"])
        self.assertEqual(float(db.group(4)), pol["experimentgranser"]["max_andel_avvikande_uppdrag_per_vecka"])
        self.assertEqual(int(db.group(5)), pol["experimentgranser"]["extra_budget_sek"])

    def test_policy_never_adds_money_or_skips_gates(self):
        pol = load("larande/urvalspolicy.v1.json")
        self.assertEqual(pol["experimentgranser"]["extra_budget_sek"], 0)
        self.assertEqual(pol["lage_standard"], "av")
        self.assertIn("granska", " ".join(pol["experimentgranser"]["aldrig"]))
        self.assertTrue(any("granskning" in k for k in pol["kvalitetskrav"]["harda_krav"]))
        self.assertIn("'larande.modellval', '\"av\"', '\"av\"'", (MIGRATIONS / "105_larande.sql").read_text(encoding="utf-8"))


class Driftstatusen(unittest.TestCase):
    """107: kontraktet och databasen har samma gränser, delar och lägen, och
    återställningen rör bara produktkod."""

    def setUp(self):
        self.schema = load("drift/driftstatus.schema.json")
        self.sql = (MIGRATIONS / "107_aterstallning_driftstatus.sql").read_text(encoding="utf-8")

    def test_the_limits_match_the_database(self):
        m = re.search(r"create or replace function zeus_drift_granser\(\).*?jsonb_build_object\((.*?)\)\s*\$\$;", self.sql, re.S)
        self.assertIsNotNone(m, "zeus_drift_granser saknas i 107")
        db = {k: int(v) for k, v in re.findall(r"'([a-z_]+)', (\d+)", m.group(1))}
        kontrakt = {k: v["const"] for k, v in self.schema["properties"]["granser"]["properties"].items()}
        self.assertEqual(db, kontrakt)

    def test_parts_and_states_match_the_database(self):
        delar = self.schema["properties"]["delar"]["items"]["properties"]
        self.assertEqual(delar["lage"]["enum"], ["konfigurerad", "ok", "inaktuell", "fel", "saknas"])
        self.assertIn("array['konfigurerad', 'ok', 'inaktuell', 'fel', 'saknas']", self.sql)
        for d in delar["del"]["enum"]:
            self.assertIn(f"zeus_drift_del('{d}'", self.sql)

    def test_restore_is_product_code_only_and_owner_controlled(self):
        self.assertIn("('projekt.aterstallning', '\"pa\"', '\"pa\"'", self.sql)
        kod = "\n".join(r for r in self.sql.splitlines() if not r.lstrip().startswith("--"))
        for ord_ in ("drop ", "truncate", "delete from"):
            self.assertNotIn(ord_, kod.lower())
        self.assertIn("revoke execute on function zeus_driftstatus() from public, anon, service_role;", self.sql)

    def test_no_update_without_where_even_in_the_self_test(self):
        """SQL-villkoret: ingen UPDATE utan WHERE mot drift, inte heller i ett
        självtest som rullas tillbaka (108 rörde först alla workerrader)."""
        for namn in ("107_aterstallning_driftstatus.sql", "108_aterstallning_driftstatus_sjalvtest.sql"):
            text = (MIGRATIONS / namn).read_text(encoding="utf-8")
            for m in re.finditer(r"\bupdate\s+\w+\s+set\b(.*?);", text, re.S | re.I):
                if "on conflict" in text[max(0, m.start() - 200):m.start()]:
                    continue
                self.assertRegex(m.group(1), r"(?i)\bwhere\b", f"{namn}: {m.group(0)[:80]}")


class SitesSidan(unittest.TestCase):
    """ChatGPT:s gränssnitt prövas mot kontraktet."""

    @classmethod
    def setUpClass(cls):
        cls.html = SITES.read_text(encoding="utf-8")
        cls.access = load("sites-access.json")

    def test_only_contracted_rpcs_with_contracted_arguments(self):
        # Båda citattyperna (2026-10-18: anrop med enkla citattecken kontrollerades aldrig).
        calls = re.findall(r"""sb\.rpc\(\s*["'`]([a-z0-9_]+)["'`]\s*(,\s*\{([^}]*)\}|,\s*[A-Za-z_$][\w$.]*)?""", self.html)
        self.assertTrue(calls)
        for name, tail, args in calls:
            self.assertIn(name, self.access["rpc"], f"Sites anropar {name}, som inte finns i kontraktet")
            schema_rel = self.access["rpc"][name]
            if tail and not tail.lstrip(", \n").startswith("{"):
                continue  # argumenten byggs i en variabel; schemaCheck i sidan prövar dem
            if schema_rel:
                allowed = set(load(schema_rel)["properties"])
                sent = set(re.findall(r'(p_[a-z0-9_]+)\s*:', args or ""))
                self.assertTrue(sent <= allowed, f"{name}: okända argument {sent - allowed}")
                self.assertTrue(set(load(schema_rel)["required"]) <= sent, f"{name}: argument saknas")

    def test_the_page_is_built_from_src_and_contracts(self):
        """sites-admin/index.html byggs av build.mjs; de inbäddade schemana
        kommer från contracts/ och kan inte glida isär (2026-10-18)."""
        import shutil
        import subprocess
        if not shutil.which("node"):
            self.skipTest("node saknas")
        r = subprocess.run(["node", str(REPO / "sites-admin" / "build.mjs"), "--check"],
                           capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_only_contracted_edge_functions(self):
        for name in set(re.findall(r"""functions\.invoke\(\s*["'`]([a-z0-9_-]+)["'`]""", self.html)) | \
                set(re.findall(r'/functions/v1/([a-z0-9_-]+)', self.html)):
            self.assertIn(name, self.access.get("functions", {}), f"Sites anropar Edge Function {name}, som inte finns i kontraktet")

    def test_only_contracted_storage_buckets(self):
        buckets = set(re.findall(r"storage\s*\.from\(\s*[\"'`]([a-z0-9_-]+)[\"'`]", self.html))
        # En bucket i en konstant: storage.from(NAMN) med NAMN='...' i sidan.
        for konst in re.findall(r"storage\s*\.from\(\s*([A-Z_][A-Z0-9_]*)\s*\)", self.html):
            m = re.search(rf"\b{konst}\s*=\s*[\"'`]([^\"'`]+)[\"'`]", self.html)
            self.assertIsNotNone(m, f"bucketkonstanten {konst} hittas inte")
            buckets.add(m.group(1))
        for bucket in buckets:
            self.assertIn(bucket, self.access.get("storage", {}), f"Sites använder bucketen {bucket}, som inte finns i kontraktet")

    def test_only_contracted_tables(self):
        for table in set(re.findall(r"""(?<!storage)\.from\(\s*["'`]([a-z0-9_]+)["'`]\s*\)""", self.html)):
            self.assertIn(table, self.access["tables"], f"Sites läser {table}, som inte finns i kontraktet")

    def test_never_touches_keys_or_server_secrets(self):
        code = "\n".join(re.findall(r"<script[^>]*>(.*?)</script>", self.html, re.S))
        for name in re.findall(r'(?:rpc|from)\(\s*"([a-z0-9_.]+)"', code):
            for bad in self.access["forbidden"]:
                self.assertNotEqual(bad, name, f"Sites rör {name}")
        self.assertNotIn("sb_secret_", code)
        m = re.search(r'SUPABASE_PUBLISHABLE_KEY\s*=\s*"([^"]+)"', code)
        self.assertIsNotNone(m, "publishable-nyckeln hittades inte")
        key = m.group(1)
        if key.count(".") == 2:  # gammal JWT-nyckel: rollen måste vara anon
            payload = key.split(".")[1]
            role = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))["role"]
            self.assertEqual(role, "anon", "Sites bär en nyckel som inte är anon")
        else:
            self.assertTrue(key.startswith("sb_publishable_"), "okänd nyckeltyp i Sites")

    def test_internal_reply_table_still_rejected_but_contracted_view_allowed(self):
        self.assertIn("zeus_utskick_svar_oppna", self.access["tables"])
        self.assertIn("zeus_utskick_svar", self.access["forbidden"])
        self.assertNotIn("zeus_utskick_svar", self.access["tables"])
        original = self.html
        try:
            self.html += '<script>sb.from("zeus_utskick_svar").select("*")</script>'
            with self.assertRaises(AssertionError):
                self.test_never_touches_keys_or_server_secrets()
            with self.assertRaises(AssertionError):
                self.test_only_contracted_tables()
        finally:
            self.html = original


class Databasen(unittest.TestCase):
    """Varje RPC i kontraktet finns i migrationerna med samma parametrar."""

    def latest_signature(self, name):
        sig = None
        for path in sorted(MIGRATIONS.glob("*.sql")):
            text = path.read_text(encoding="utf-8")
            for m in re.finditer(rf"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?{name}\s*\((.*?)\)\s*returns",
                                 text, re.S | re.I):
                sig = m.group(1)
        return sig

    def test_contracted_rpcs_exist_with_contracted_parameters(self):
        access = load("sites-access.json")
        for name, schema_rel in access["rpc"].items():
            if not name.startswith("zeus_"):
                continue
            sig = self.latest_signature(name)
            self.assertIsNotNone(sig, f"{name} saknas i supabase/migrations")
            params = {p.split()[0] for p in sig.split(",") if p.strip()}
            if schema_rel:
                self.assertEqual(params, set(load(schema_rel)["properties"]), f"{name}: parametrar skiljer sig")
            else:
                self.assertEqual(params, set(), f"{name}: kontraktet säger inga parametrar")


class Ideunderlaget(unittest.TestCase):
    """110: bucketen, sökvägen, typerna och storleken är samma i kontraktet,
    i RPC:ns schema och i migrationen."""

    @classmethod
    def setUpClass(cls):
        cls.sql = (MIGRATIONS / "110_ide_fran_fil.sql").read_text(encoding="utf-8")
        cls.storage = load("storage/zeus-ideunderlag.json")
        cls.args = load("rpc/zeus_ide_underlag_skicka.args.schema.json")

    def test_bucket_limit_and_types_match_the_migration(self):
        self.assertEqual(load("sites-access.json")["storage"]["zeus-ideunderlag"], "storage/zeus-ideunderlag.json")
        self.assertFalse(self.storage["public"])
        m = re.search(r"values \('zeus-ideunderlag', 'zeus-ideunderlag', false, (\d+),\s*array\[(.*?)\]\)", self.sql, re.S)
        self.assertIsNotNone(m, "bucketen saknas i 110")
        self.assertEqual(int(m.group(1)), self.storage["max_bytes"])
        self.assertEqual(sorted(re.findall(r"'([^']+)'", m.group(2))), sorted(self.storage["typer"].values()))
        self.assertIn(f"v_storlek > {self.storage['max_bytes']}", self.sql)

    def test_the_path_pattern_is_the_same_everywhere(self):
        self.assertEqual(self.args["properties"]["p_sokvag"]["pattern"], self.storage["sokvag"])
        db = re.findall(r"\[0-9a-f\]\{12\}/([^$']+)\$", self.sql)
        self.assertTrue(db)
        for p in db:
            self.assertTrue(self.storage["sokvag"].startswith("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/" + p), p)
        self.assertEqual(sorted(re.findall(r"\((txt\|md\|pdf\|docx)\)", self.storage["sokvag"])), ["txt|md|pdf|docx"])

    def test_only_the_owner_uploads_and_nothing_is_changed_or_removed(self):
        policies = re.findall(r"create policy (zeus_ideunderlag_\w+) on storage\.objects for (\w+) to (\w+)", self.sql)
        self.assertEqual(sorted((cmd, roll) for _, cmd, roll in policies), [("insert", "authenticated"), ("select", "authenticated")])
        self.assertEqual(len(re.findall(r"bucket_id = 'zeus-ideunderlag' and public\.is_admin\(\)", self.sql)), 2)
        destruktiva = re.findall(r"(?im)^\s*(drop|truncate|delete\s+from|alter\s+table\s+\w+\s+drop)\b", self.sql)
        self.assertEqual(destruktiva, [], "110 får inte ta bort något")
        # 122: ägaren får även ta bort en fil, bara efter zeus_ide_radera för en avslagen idé.
        self.assertEqual(self.storage["ratt"]["agaren"], ["insert", "select", "delete"])
        sql122 = (MIGRATIONS / "122_ide_agarbeslut.sql").read_text(encoding="utf-8")
        self.assertEqual(re.findall(r"create policy (zeus_ideunderlag_\w+) on storage\.objects for (\w+) to (\w+)", sql122),
                         [("zeus_ideunderlag_agare_raderar", "delete", "authenticated")])
        self.assertIn("using (bucket_id = 'zeus-ideunderlag' and public.is_admin())", sql122)

    def test_the_task_goal_never_carries_the_file_or_the_note(self):
        goal = re.search(r"insert into agent_tasks \(goal, workspace_id, source\)\s*values \((.*?)v_ws, 'ide_underlag'\)", self.sql, re.S)
        self.assertIsNotNone(goal)
        self.assertNotRegex(goal.group(1), r"p_anteckning|v_filnamn|p_sokvag|storage")


class Tabellerna(unittest.TestCase):
    def test_contracted_tables_exist(self):
        """Varje tabell eller vy som Sites får läsa finns i migrationerna."""
        sql = "\n".join(p.read_text(encoding="utf-8") for p in sorted(MIGRATIONS.glob("*.sql")))
        missing = [t for t in load("sites-access.json")["tables"]
                   if not re.search(rf"create\s+(?:or\s+replace\s+)?(?:table|view)\s+(?:if\s+not\s+exists\s+)?(?:public\.)?{t}\b", sql, re.I)]
        self.assertEqual(missing, [], "sites-access.json pekar på något som inte finns i supabase/migrations")


class Vaxeln(unittest.TestCase):
    def test_edge_function_uses_the_contract_version_and_schemas(self):
        src = (VAXEL / "contract.ts").read_text(encoding="utf-8")
        version = int((CONTRACTS / "VERSION").read_text().strip())
        self.assertIn(f"CONTRACT_VERSION = {version}", src)
        for rel in ("vaxel/request.schema.json", "vaxel/response.schema.json", "vaxel/error.schema.json"):
            copy = VAXEL / "schemas" / Path(rel).name
            self.assertTrue(copy.exists(), f"{copy} saknas")
            self.assertEqual(sha(copy), sha(CONTRACTS / rel), f"Edge Functionens kopia av {rel} skiljer sig")

    def test_kraver_json_block_schema_and_finish_fel(self):
        """Strukturerat svar: boolean-fält. Felvägen är struktureratSvarBeslut; index hårdkodar inte status."""
        schema = load("vaxel/request.schema.json")
        self.assertEqual(schema["properties"]["kraver_json_block"]["type"], "boolean")
        core = (VAXEL / "core.ts").read_text(encoding="utf-8")
        index = (VAXEL / "index.ts").read_text(encoding="utf-8")
        prov = (VAXEL / "strukturerat_svar_test.ts").read_text(encoding="utf-8")
        self.assertIn("export function struktureratSvarBeslut", core)
        self.assertIn('status: "fel"', core)
        self.assertIn('nasta: args.lasStor || args.kontrollprov ? "avbryt" : "fortsatt"', core)
        self.assertIn('assertEquals(b.status, "fel")', prov)
        self.assertIn('assertEquals(b.nasta, "fortsatt")', prov)
        start = index.index("const formBeslut = struktureratSvarBeslut")
        orsak = index.index("rejectCandidate(route, formBeslut.orsak)", start)
        block = index[start:orsak]
        self.assertIn("status: formBeslut.status", block)
        self.assertNotRegex(block, r'status:\s*"(fel|klar)"')
        # L-a (pengar): underkänt strukturerat svar bokför verklig kostnad, inte 0.
        self.assertRegex(block, r"kostnad_sek:\s*cost\b")
        self.assertNotRegex(block, r"kostnad_sek:\s*0\b")
        self.assertIn("kostnad_sek: cost", prov)
        efter = index[orsak:index.index('status: "klar"', orsak)]
        self.assertIn('formBeslut.nasta === "avbryt"', efter)
        self.assertIn("\n          continue;\n", efter)
        # 2026-11-27: ingen automatik. Kravet gäller bara när anroparen sätter kraver_json_block=true;
        # automatiken fällde agentloopen och verifieringen på alla modeller.
        self.assertIn("return b.kraver_json_block === true;", core)
        self.assertNotIn("promptBerOmJsonBlock(promptBlob(", core)
        self.assertIn("ingen automatik – prompten styr inte kravet", prov)

    def test_las_familjer_schema_array_only_and_hoppade_once(self):
        """Planlås (#1059): schema avvisar null; filtrerade rutter får orsak en gång via assessment."""
        schema = load("vaxel/request.schema.json")
        self.assertEqual(schema["properties"]["las_familjer"]["type"], "array")
        core = (VAXEL / "core.ts").read_text(encoding="utf-8")
        self.assertIn('if ("las_familjer" in b)', core)
        self.assertIn("lf == null || !Array.isArray(lf)", core)
        index = (VAXEL / "index.ts").read_text(encoding="utf-8")
        self.assertIn("lasFamExcluded", index)
        self.assertIn('? "utanför las_familjer"', index)
        # hoppade.push för lasFam bara i tom-409-grenen — inte före if (!order.length).
        filter_at = index.index("const lasFam = filterLasFamiljer")
        empty_if = index.index("if (incoming.las_familjer != null && !order.length)", filter_at)
        assess_blocker = index.index("lasFamExcluded.has", filter_at)
        self.assertLess(empty_if, assess_blocker)
        self.assertEqual(index[filter_at:empty_if].count("hoppade.push"), 0,
                         "ovillkorlig hoppade-push före tom-check ger dubblett när assessment skip:ar samma rutter")
        empty_branch = index[empty_if:index.index("return json(409", empty_if)]
        self.assertIn('orsak: "utanför las_familjer"', empty_branch)


class ZeusDialogen(unittest.TestCase):
    def test_contract_copies_env_owner_and_live_origin(self):
        root = REPO / "supabase" / "functions" / "zeus-dialog"
        for name in ("request.schema.json", "response.schema.json", "error.schema.json"):
            self.assertEqual(sha(root / "schemas" / name), sha(CONTRACTS / "zeus-dialog" / name), name)
        src = (root / "index.ts").read_text(encoding="utf-8")
        self.assertIn('rpc("is_admin"', src)
        self.assertIn('if (!owner)', src)
        self.assertIn('"https://zeus-kommandobrygga.tobias-carneteg.chatgpt.site"', src)
        self.assertIn('req.method === "OPTIONS"', src)
        self.assertIn('"/functions/v1/vaxel"', src)
        allowed = set(load("installningar.json")["infrastruktur_env"]["supabase/functions/zeus-dialog"])
        used = set(re.findall(r'Deno\.env\.get\("([A-Z_]+)"\)', src))
        self.assertEqual(used, allowed)
        self.assertEqual(load("sites-access.json")["functions"]["zeus-dialog"],
                         "zeus-dialog/request.schema.json")

    def test_dialog_has_no_tools_or_browser_chosen_model(self):
        src = (REPO / "supabase" / "functions" / "zeus-dialog" / "index.ts").read_text(encoding="utf-8")
        request = load("zeus-dialog/request.schema.json")
        self.assertNotIn("model", request["properties"])
        self.assertNotIn("tools", request["properties"])
        self.assertNotRegex(src, r'request:\s*\{[^}]*tools', "dialogen får inte skicka verktyg")


class Nyckelkontrollen(unittest.TestCase):
    def test_contract_files_exist_and_env_is_infrastructure_only(self):
        reg = load("installningar.json")
        allowed = set(reg["infrastruktur_env"]["supabase/functions/nyckelkontroll"])
        for f in NYCKELKONTROLL.glob("*.ts"):
            if f.name.endswith("_test.ts"):
                continue
            src = f.read_text(encoding="utf-8")
            self.assertEqual(sorted(set(re.findall(r'Deno\.env\.get\("([A-Z_]+)"\)', src)) - allowed), [], f.name)
        self.assertEqual(load("sites-access.json")["functions"]["nyckelkontroll"], "nyckelkontroll/request.schema.json")

    def test_browser_can_call_it(self):
        """Kommandobryggan anropar från webbläsaren: förfrågan (OPTIONS) och CORS på varje svar."""
        src = (NYCKELKONTROLL / "index.ts").read_text(encoding="utf-8")
        self.assertIn('req.method === "OPTIONS"', src)
        self.assertIn("...cors(origin)", src)
        # Kommandobryggan på Vercel (2026-10-15) och den gamla adressen; inget jokertecken.
        self.assertIn('"https://project-zeus-sites-admin.vercel.app"', src)
        self.assertIn('"https://zeus-kommandobrygga.tobias-carneteg.chatgpt.site"', src)
        self.assertNotIn('"Access-Control-Allow-Origin": "*"', src)
        self.assertIn("authorization, x-client-info, apikey, content-type", src)

    def test_outreach_functions_read_only_infrastructure_env(self):
        """Utskick (079): bara infrastrukturens miljövariabler; nycklarna läses ur Vault."""
        reg = load("installningar.json")
        for fn in ("utskick", "utskick-svar", "avregistrera", "publicera", "stripe", "stripe-webhook"):
            allowed = set(reg["infrastruktur_env"][f"supabase/functions/{fn}"])
            for f in (REPO / "supabase" / "functions" / fn).glob("*.ts"):
                if f.name.endswith("_test.ts"):
                    continue
                src = f.read_text(encoding="utf-8")
                self.assertEqual(sorted(set(re.findall(r'Deno\.env\.get\("([A-Z_]+)"\)', src)) - allowed), [], f.name)

    def test_status_values_match_the_database(self):
        sql = (MIGRATIONS / "041_nyckelkontroll.sql").read_text(encoding="utf-8")
        statuses = load("nyckelkontroll/response.schema.json")["properties"]["resultat"]["items"]["properties"]["status"]["enum"]
        for s in statuses:
            self.assertIn(f"'{s}'", sql)
        src = (NYCKELKONTROLL / "kontroll.ts").read_text(encoding="utf-8")
        for s in statuses:
            self.assertIn(f'"{s}"', src)



class VaxelnsLeverantorerIDatabasen(unittest.TestCase):
    """190: databasens lista över leverantörer som växeln kan anropa är exakt växelns IMPLEMENTERADE."""

    def test_samma_lista(self):
        import re as _re
        root = Path(__file__).resolve().parents[1]
        ts = (root / "supabase/functions/vaxel/contract.ts").read_text(encoding="utf-8")
        kod = _re.search(r"export const IMPLEMENTERADE = \[([^\]]*)\]", ts).group(1)
        kod = [x.strip().strip('"') for x in kod.split(",") if x.strip()]
        # Den senaste definitionen gäller (190, sedan 225).
        sql = "\n".join(p.read_text(encoding="utf-8") for p in sorted((root / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")))
        db = _re.findall(r"create or replace function zeus_vaxel_implementerade\(\).*?array\[([^\]]*)\]", sql, _re.S)[-1]
        db = [x.strip().strip("'") for x in db.split(",") if x.strip()]
        self.assertEqual(kod, db)

if __name__ == "__main__":
    unittest.main()


def migration_text():
    return "\n".join(p.read_text(encoding="utf-8") for p in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")))


def table_columns(text, table):
    """Kolumner i en tabell enligt migrationerna (create table + add column - drop column)."""
    cols = []
    m = re.search(rf"create\s+table\s+(?:public\.)?{table}\s*\(", text, re.I)
    if m:
        depth, i, start = 1, m.end(), m.end()
        while depth:
            depth += {"(": 1, ")": -1}.get(text[i], 0)
            i += 1
        body, parts, depth, cur = text[start:i - 1], [], 0, ""
        for ch in body:
            depth += {"(": 1, ")": -1}.get(ch, 0)
            if ch == "," and depth == 0:
                parts.append(cur); cur = ""
            else:
                cur += ch
        parts.append(cur)
        for part in parts:
            part = re.sub(r"--[^\n]*", "", part).strip()
            word = part.split()[0].lower() if part else ""
            if word and word not in ("primary", "unique", "foreign", "check", "constraint", "exclude"):
                cols.append(word)
    cols += re.findall(rf"alter\s+table\s+(?:public\.)?{table}\s+add\s+column\s+(?:if\s+not\s+exists\s+)?(\w+)", text, re.I)
    for d in re.findall(rf"alter\s+table\s+(?:public\.)?{table}\s+drop\s+column\s+(?:if\s+exists\s+)?(\w+)", text, re.I):
        cols = [c for c in cols if c != d]
    return cols


class Leverantorer(unittest.TestCase):
    """Spec 0.8: samma leverantörs-id:n överallt."""

    @classmethod
    def setUpClass(cls):
        cls.prov = load("providers.json")
        cls.ids = [p["id"] for p in cls.prov["leverantorer"]]
        cls.sql = (MIGRATIONS / "038_leverantorer_installningar.sql").read_text(encoding="utf-8")
        cls.all_sql = migration_text()

    def test_ids_are_the_owners(self):
        # Tobias 0.8 plus mistral (0.11, migration 046).
        # deepseek och xiaomi_mimo: Tobias 2026-11-05, migration 225 (docs/specs/MODELLROLLER.md).
        # deepinfra och nebius borttagna helt: Tobias 2026-11-05, migration 303 (#516).
        self.assertEqual(self.ids, ["anthropic", "openai", "gemini_aistudio", "gemini_vertex_eu", "moonshot",
                                    "mistral", "jev", "deepseek", "xiaomi_mimo"])

    def test_database_has_the_same_ids(self):
        """Det senaste läget över alla migrationer (038 och tillägg som 046)."""
        checks = re.findall(r"(?:create table zeus_providers \(\s*id text primary key check|"
                            r"add constraint zeus_providers_id_check\s+check) \(id in \(([^)]*)\)", self.all_sql)
        self.assertEqual(re.findall(r"'([a-z_]+)'", checks[-1]), self.ids)
        seeded = re.findall(r"^\s*\('([a-z_]+)', '[^']+', '(?:anthropic_messages|openai_chat|gemini|vertex_gemini|jev)'", self.all_sql, re.M)
        # Framåtriktade borttag (303, #516) räknas av: en leverantör som tagits bort i en senare
        # migration ska inte finnas i den aktuella listan, men seeden i den gamla migrationen ändras aldrig.
        borttagna = {x for m in re.finditer(r"delete from zeus_providers where id in \(([^)]*)\)", self.all_sql)
                     for x in re.findall(r"'([a-z_]+)'", m.group(1))}
        self.assertEqual(sorted(x for x in seeded if x not in borttagna), sorted(self.ids))
        kinds = re.findall(r"add constraint zeus_secrets_kind_check\s+check \(kind in \(([^)]*)\)", self.all_sql)[-1]
        self.assertEqual(re.findall(r"'([a-z_]+)'", kinds),
                         self.ids + [k if k != "other" else "annan" for k in self.prov["ovriga_nyckeltyper"]])

    def test_contracts_use_the_same_ids(self):
        """Skrivkontrakten och växelns svar bär bara dagens id:n. Läskontrakten (det databasen kan lämna ut) godtar
        dessutom de borttagna (303, #516): raderna finns i drift tills migrationen har körts och igen efter en
        rollback, och sidan publiceras vid merge, före migrationen. Annars underkänner klienten hela svaret."""
        utgangna, utgangna_typer = ["deepinfra", "nebius"], ["composio", "glasser", "qodo"]
        self.assertFalse(set(utgangna + utgangna_typer) & set(self.ids + self.prov["ovriga_nyckeltyper"]))
        self.assertEqual(load("rpc/zeus_save_workspace_secret.args.schema.json")["properties"]["p_provider"]["enum"],
                         self.ids + self.prov["ovriga_nyckeltyper"])
        self.assertEqual(load("rpc/zeus_routing_satt_forst.args.schema.json")["properties"]["p_provider"]["enum"], self.ids)
        self.assertEqual(load("vaxel/response.schema.json")["properties"]["provider"]["enum"], self.ids)
        las = sorted(self.ids + utgangna)
        for vy in ("zeus_routing", "zeus_providers", "zeus_model_prices", "zeus_model_price_schedule", "zeus_model_locks",
                   "zeus_modell_godkannande"):
            falt = "id" if vy == "zeus_providers" else "provider"
            self.assertEqual(sorted(load("views/%s.row.schema.json" % vy)["properties"][falt]["enum"]), las, vy)
        self.assertEqual(sorted(load("views/zeus_workspaces.row.schema.json")["properties"]["tillatna_leverantorer"]["items"]["enum"]), las)
        ui = load("rpc/zeus_key_ui_state.response.schema.json")["properties"]
        self.assertEqual(sorted(ui["providers"]["items"]["properties"]["id"]["enum"]), las)
        self.assertEqual(sorted(ui["workspaces"]["items"]["properties"]["allowed_providers"]["items"]["enum"]), las)
        self.assertEqual(sorted(ui["keys"]["items"]["properties"]["provider"]["enum"]),
                         sorted(self.ids + utgangna + self.prov["ovriga_nyckeltyper"] + utgangna_typer))

    def test_edge_function_calls_only_what_the_contract_says(self):
        src = (VAXEL / "contract.ts").read_text(encoding="utf-8")
        m = re.search(r"export const IMPLEMENTERADE[^=]*=\s*\[([^\]]*)\]", src)
        self.assertIsNotNone(m, "contract.ts saknar IMPLEMENTERADE")
        self.assertEqual(re.findall(r'"([a-z_]+)"', m.group(1)),
                         [p["id"] for p in self.prov["leverantorer"] if p["kan_anropas_av_vaxeln"]])

    def test_provider_availability_does_not_turn_catalog_or_tests_into_live_proof(self):
        self.assertEqual(self.prov["availability_policy"]["version"], 1)
        self.assertEqual(self.prov["availability_policy"]["default_runtime_mode"], "shadow")
        self.assertTrue(self.prov["availability_policy"]["requires_generation"])
        self.assertFalse(self.prov["availability_policy"]["snapshot_rpc_installed_by_this_change"])
        # 247: jev, bara i växelns klass typat_beslut.
        implemented = {"anthropic", "openai", "gemini_aistudio", "gemini_vertex_eu", "moonshot", "mistral", "jev", "deepseek", "xiaomi_mimo"}
        for provider in self.prov["leverantorer"]:
            state = provider["availability"]
            self.assertTrue(state["catalogued"])
            self.assertEqual(state["implemented"], provider["id"] in implemented)
            self.assertEqual(state["tested"], state["implemented"])
            self.assertEqual(state["implemented"], provider["kan_anropas_av_vaxeln"])
            self.assertFalse(state["live_verified"])
            self.assertFalse(state["callable"])
            self.assertIsNone(state["live_evidence"])
        self.assertEqual(self.prov["non_provider_executors"], [])

    def test_default_allow_lists_match_the_migration(self):
        for slug, expected in self.prov["standard_tillatna"].items():
            found = None
            for m in re.finditer(r"^\s+tillatna_leverantorer = array\[([^\]]*)\]\s*where slug (?:= '([a-z]+)'|in \(([^)]*)\))", self.sql, re.M):
                slugs = [m.group(2)] if m.group(2) else re.findall(r"'([a-z]+)'", m.group(3))
                if slug in slugs:
                    found = re.findall(r"'([a-z_]+)'", m.group(1))
            # 303 (#516): borttagna leverantörer stryks ur 038:s seed via array_remove i den nya migrationen.
            borttagna = {x for m in re.finditer(r"delete from zeus_providers where id in \(([^)]*)\)", self.all_sql)
                         for x in re.findall(r"'([a-z_]+)'", m.group(1))}
            if found is not None:
                found = [x for x in found if x not in borttagna]
            self.assertEqual(found, expected, slug)
        self.assertNotIn("moonshot", self.prov["standard_tillatna"]["mingle"], "0.8: inte Moonshot i mingle")
        # Tobias beslut 2026-10-12: Mistral tillåts ingenstans förrän han slår på den. Det gäller standardlistorna (038)
        # och arbetsytor som zeus, refraim, mingle och aurefold; arbetsytan projekt får Mistral genom 241 (Tobias
        # 2026-11-06: "alla modeller kan hantera polymorphic"), med listan räknad ur databasen (test_..._241).
        for slug, ids in self.prov["standard_tillatna"].items():
            self.assertNotIn("mistral", ids, slug)
        self.assertNotRegex(self.all_sql, r"tillatna_leverantorer\s*=\s*(?:array\[[^\]]*'mistral'|array_append\([^)]*'mistral'|"
                                          r"[^;]*\|\|[^;]*'mistral')", "mistral tillåts i en migration")

    def test_personuppgiftssparren_ar_borttagen_for_alla_228(self):
        """Tobias 2026-11-05: spärren för personuppgifter tas bort, för alla leverantörer."""
        # 241 (Tobias 2026-11-06): även DeepSeek och MiMo har true; 228 behöll false för dem.
        self.assertEqual([p["id"] for p in self.prov["leverantorer"] if p["personuppgifter_ok"] is not True], [])
        sql = (MIGRATIONS / "228_personuppgifter_nya_leverantorer.sql").read_text(encoding="utf-8")
        self.assertIn("update zeus_providers set personuppgifter_ok = true where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo');", sql)
        self.assertIn("not exists (select 1 from zeus_providers where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo'))", sql)
        # Kunddata: standardnej i datakategorin och arbetsytespärren.
        self.assertIn("add column if not exists datakategori text not null default 'kund'", sql)
        self.assertIn("check (slug = 'zeus' or not (tillatna_leverantorer && array['deepseek', 'xiaomi_mimo']))", sql)
        self.assertIn("grant execute on function zeus_uppdrag_intern_kod(uuid) to service_role;", sql)
        self.assertIn("create trigger zeus_datakategori_markera_cellorder after insert or update of task_id or delete on zeus_byggorder", sql)
        schema = load("vaxel/request.schema.json")
        self.assertNotIn("utan_personuppgifter", schema["properties"])

    def test_kunddataspärren_ar_borttagen_241(self):
        """Tobias 2026-11-06: "jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga begränsningar"."""
        sql = (MIGRATIONS / "241_deepseek_mimo_utan_sparr.sql").read_text(encoding="utf-8")
        self.assertIn("jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga begränsningar", sql)
        # Spärren överst: 228 krävs innan något ändras.
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '241 kräver 228", forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        self.assertIn("update zeus_providers set personuppgifter_ok = true where id in ('deepseek', 'xiaomi_mimo') and not personuppgifter_ok;", sql)
        self.assertIn("alter table zeus_workspaces drop constraint if exists zeus_workspaces_kunddata_check;", sql)
        self.assertIn("where cardinality(tillatna_leverantorer) > 0 and not ('deepseek' = any(tillatna_leverantorer));", sql)
        self.assertIn("where cardinality(tillatna_leverantorer) > 0 and not ('xiaomi_mimo' = any(tillatna_leverantorer));", sql)
        # Oförändrat: ingen routningsrad ändras och las-stor-spärren rörs inte; inga drop av data.
        # Satserna som körs vid installationen (utan funktionskroppar och självtestens återrullade prov).
        satser = re.sub(r"\$\$.*?\$\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)zeus_routing|zeus_las_stor_guard", "routningen och las-stor rörs inte")
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b", "inga drop eller delete")
        # Tobias 2026-11-06: "alla modeller kan hantera polymorphic": projekt får varje leverantör som växeln kan anropa
        # eller som är tillåten i en annan arbetsyta, även Mistral, räknat ur databasen.
        self.assertIn("alla modeller kan hantera polymorphic", sql)
        self.assertIn("where (p.id = any(zeus_vaxel_implementerade())", sql)
        self.assertIn(" where w.slug = 'projekt'\n", sql)
        self.assertIn("'mistral', 'anthropic', 'gemini_vertex_eu', 'moonshot', 'deepseek', 'xiaomi_mimo'", sql)
        # Cellvarianterna är exakt de vanliga proven.
        self.assertIn("  select zeus_modell_anropbar(p_provider, p_model)  -- 241", sql)
        self.assertIn("  select zeus_modell_valbar(p_klass, p_provider, p_model)  -- 241", sql)
        self.assertIn("create or replace function zeus_selftest_utan_sparr_241()", sql)
        self.assertIn('"$DIR/utan_sparr_241.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("241", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 228", status["driftordning"]["241"])
        # Växeln: ingen kunddataspärr.
        for f in ("contract.ts", "core.ts", "index.ts"):
            src = "\n".join(r for r in (VAXEL / f).read_text(encoding="utf-8").splitlines()
                            if not r.lstrip().startswith(("//", "*")))
            self.assertNotRegex(src, r"KUNDDATA|kunddataSkip|egenCell|nyckelArbetsyta|zeus_vaxel_egen_cell|datakategori", f)

    def test_mergevakten_fragar_inte_om_bk_a_merge_246(self):
        """Tobias 2026-11-06: "yes, build 246". En BK-A-merge loggas i stället för att ge en fråga; allt annat som i 217."""
        sql = (MIGRATIONS / "246_mergevakt_bk_a.sql").read_text(encoding="utf-8")
        s217 = (MIGRATIONS / "217_larm_utanfor_flodet.sql").read_text(encoding="utf-8")
        # Spärren överst: 217 krävs innan något ändras.
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '246 kräver 217", forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        # Den nya rapportfunktionen: bara service_role; 217:s tre argument är orörda.
        self.assertIn("create or replace function zeus_merge_rapportera(p_sha text, p_pr int, p_merged_by text, p_auto jsonb)", sql)
        self.assertNotIn("create or replace function zeus_merge_rapportera(p_sha text, p_pr int, p_merged_by text)\n", sql)
        self.assertIn("revoke all on function zeus_merge_rapportera(text, int, text, jsonb) from public, anon, authenticated, service_role;", sql)
        self.assertIn("grant execute on function zeus_merge_rapportera(text, int, text, jsonb) to service_role;", sql)
        self.assertIn("if zeus_request_role() <> 'service_role' then\n    raise exception 'zeus_spärr: bara mergevakten rapporterar';", sql)
        for villkor in ("p_pr is not null", "v_bevis -> 'auto' = 'true'::jsonb", "v_bevis ->> 'ack_sha' = v_bevis ->> 'head_sha'",
                        "v_bevis -> 'squash' = 'true'::jsonb", "v_bevis ->> 'ci' = 'gron'", "v_bevis -> 'c_lista' = '[]'::jsonb",
                        "v_bevis -> 'skal' = '[]'::jsonb"):
            self.assertIn(villkor, sql)
        # zeus_merge_vakt kopierad i sin helhet: varje rad i 217:s kropp finns kvar, i samma ordning.
        def kropp(text):
            m = re.search(r"create or replace function zeus_merge_vakt\(\)\n.*?\$\$\n(.*?)\nend \$\$;", text, re.S)
            self.assertIsNotNone(m)
            return m.group(1).splitlines()
        gamla, nya = kropp(s217), kropp(sql)
        it = iter(r.split("  -- 246")[0].rstrip() for r in nya)
        for rad in gamla:
            if rad.startswith("  return jsonb_build_object"):
                continue
            self.assertTrue(any(rad == x for x in it), "217:s rad saknas eller har flyttats: " + rad)
        self.assertIn("if not v_via and r.pr_nummer is not null and r.auto_godkand is true then", sql)
        self.assertIn("insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)", sql)
        self.assertIn("revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;", sql)
        # Pg_cron-jobbet och händelsetriggern i 217 rörs inte; inga data raderas.
        satser = re.sub(r"\$\$.*?\$\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)cron\.|event\s+trigger|zeus_ddl_vakt", "cron och händelsetriggern rörs inte")
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b", "inga drop eller delete")
        # Självtestet: rollback-mönstret.
        self.assertIn("create or replace function zeus_selftest_merge_auto_246()", sql)
        self.assertIn("raise exception 'zeus_selftest_rollback';", sql)
        self.assertIn("revoke all on function zeus_selftest_merge_auto_246() from public, anon, authenticated;", sql)
        self.assertIn("zeus_selftest_merge_auto_246", (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("246", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("kräver 217", status["driftordning"]["246"])
        # Skriptet skickar bedömningen och faller tillbaka på tre argument; workflowet har bara läsrätt.
        skript = (REPO / "scripts" / "merge_vakt.py").read_text(encoding="utf-8")
        self.assertIn("Oberoende granskning:", skript)
        self.assertIn('"PGRST202"', skript)
        wf = (REPO / ".github" / "workflows" / "zeus-merge-vakt.yml").read_text(encoding="utf-8")
        self.assertNotRegex(wf, r":\s*write\b")
        # Granskningen av #578: skriptet körs från commiten före pushen; migrationer och edge functions är alltid BK-C.
        self.assertIn("ref: ${{ github.event.before }}", wf)
        # Qodo (#578): varje checkout utan kvarlämnade credentials; reserven utan auto när commiten före saknas.
        self.assertEqual(wf.count("uses: actions/checkout@"), wf.count("persist-credentials: false"))
        self.assertNotRegex(wf, r"persist-credentials:[ \t]*(?!false\b)\S")
        self.assertIn("python3 scripts/merge_vakt.py --utan-auto", wf)
        self.assertIn('    "supabase/migrations/",\n    "supabase/functions/",', skript)
        self.assertNotIn("RISKRADER", skript)
        # Undantaget för kvitton: exakt STATUS.json, ingen flytt (beslut 2026-11-06, #578).
        self.assertIn('STATUS_UNDANTAG = "supabase/migrations/STATUS.json"', skript)
        self.assertIn('return f.get("filename") == STATUS_UNDANTAG and f.get("previous_filename") in (None, STATUS_UNDANTAG)', skript)
        self.assertIn("utom en ändring av\n  exakt `supabase/migrations/STATUS.json`", (REPO / "docs" / "BESLUTSKO.md").read_text(encoding="utf-8"))

    def test_korningstaket_ur_historiken_och_en_omstart_245(self):
        """Tobias 2026-11-06: körningstaket ska räcka för ett riktigt bygge, och Zeus kör om en gång själv."""
        sql = (MIGRATIONS / "245_korningstak.sql").read_text(encoding="utf-8")
        # Spärren överst: 229, 230 och 216 krävs innan något ändras.
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '245 kräver 229 och 230", forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")

        def kropp(signatur):
            m = re.search(r"create or replace function " + re.escape(signatur) + r".*?\$\$(.*?)\$\$;", sql, re.S)
            self.assertIsNotNone(m, signatur)
            return m.group(1)

        # Golvet: 205:s regel, och 1,5 × snittet för avslutade byggförsök med modellen (minst 3, 14 dagar), annars klassen.
        snitt = kropp("zeus_forsok_snittkostnad(p_leverantor text, p_modell text, p_klass text)")
        self.assertEqual(snitt.count("having count(*) >= 3"), 2)
        self.assertEqual(snitt.count("f.skapad_at > now() - interval '14 days'"), 2)
        self.assertEqual(snitt.count("f.resultat in ('godkand', 'underkand')"), 2)
        self.assertEqual(snitt.count("not f.testfall"), 2)
        self.assertIn("from zeus_forsok f", snitt)
        self.assertNotIn("zeus_vaxel_log", snitt, "snittet är hela försök, inte enskilda anrop")
        golv = kropp("zeus_forsok_tak_golv(p_order uuid, p_leverantor text, p_modell text, p_klass text)")
        self.assertIn("2 * max(f.kostnad_sek) from zeus_forsok f where f.order_id = p_order and f.felsignatur = 'kostnadstak'", golv)
        self.assertIn("1.5 * zeus_forsok_snittkostnad(p_leverantor, p_modell, p_klass)", golv)
        # Taket begränsas alltid av det som är kvar av orderns budget.
        tak = kropp("zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric, p_order uuid,")
        self.assertRegex(tak, r"least\(greatest\(coalesce\(p_prognos_sek \* 1\.5, p_kvar_sek\),\s*zeus_forsok_tak_golv\(p_order, p_leverantor, p_modell, p_klass\)\),\s*p_kvar_sek\)")
        # Förbedömningen sätter taket med den modell den just valt.
        self.assertIn("'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),", sql)
        self.assertNotIn("'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id),", sql)
        # Första stoppet vid kostnadstaket frågar inte; andra stoppet, tidstaket och stegtaket frågar som förut.
        logga = kropp("zeus_forsok_logga(p_task uuid, p_utfall jsonb)")
        self.assertIn("if v_sig = 'kostnadstak' and o.id is not null and zeus_korningstak_omforsok_tillatet(o.id, v_kost) then", logga)
        self.assertIn("elsif v_sig in ('kostnadstak', 'tidstak', 'stegtak') and o.id is not null then\n    perform zeus_byggorder_paus(o, p_task, 'korningstak'", logga)
        tillatet = kropp("zeus_korningstak_omforsok_tillatet(p_order uuid, p_kostnad numeric)")
        self.assertIn("zeus_byggorder_kvar_sek(p_order), 0) > coalesce(p_kostnad, 0)", tillatet)
        self.assertIn("e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = p_order::text", tillatet)
        # Omstarten: först i 229:s svep, med zeus_byggorder_kor_igen och utan att höja budgeten; frågar när den inte går.
        svep = kropp("zeus_byggorder_budget_svep()")
        self.assertLess(svep.index("zeus_korningstak_omforsok_svep()"), svep.index("zeus_byggorder_budget_sjalv_felko("))
        omstart = kropp("zeus_korningstak_omforsok_svep()")
        self.assertIn("zeus_byggorder_kor_igen(t.id, o.id, false, 'zeus', 'korningstak_omforsok')", omstart)
        self.assertIn("perform zeus_korningstak_fraga(o, t.id, f);", omstart)
        self.assertNotRegex(omstart, r"budget_s(kriv|jalv)|update zeus_byggorder", "omstarten höjer inte budgeten")
        # Granskningen av #577 (P2): en omstart per order, någonsin; därefter höjer 229:s svep inte och kör inte om.
        self.assertIn("En omstart per order, någonsin", sql)
        self.assertIn("and not zeus_korningstak_omforsok_anvand(o.id)  -- 245", svep)
        anvand = kropp("zeus_korningstak_omforsok_anvand(p_order uuid)")
        self.assertIn("e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = p_order::text", anvand)
        self.assertIn("order by f.id desc limit 1), '') = 'kostnadstak'", anvand)
        # P3: fel per stopp, väntande stopp sist, och den missvisande texten i 229:s zeus_byggorder_kor_igen är nämnd.
        self.assertIn("exception when others then\n      insert into agent_events (event_type, data) values ('korningstak_omforsok_fel',", omstart)
        self.assertRegex(omstart, r"order by \(ob\.id is not null and \(zeus_projekt_pausar\(ob\.project_id\)")
        self.assertIn("Texten är missvisande här (budgeten höjs inte)", sql)
        # Inga nya rättigheter för API-rollerna, inga drop eller delete.
        self.assertNotRegex(sql, r"(?i)grant [^;]* to [^;]*\b(anon|authenticated)\b")
        self.assertEqual(sorted(re.findall(r"(?im)^grant execute on function (\w+)\([^)]*\) to service_role;", sql)),
                         ["zeus_byggorder_forbedomning_spara", "zeus_forsok_logga"])
        satser = re.sub(r"\$\$.*?\$\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b",
                            "inga drop, delete eller update vid installationen")
        self.assertIn("create or replace function zeus_selftest_korningstak_245()", sql)
        self.assertIn('"$DIR/korningstak_245.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("245", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 229 och 230", status["driftordning"]["245"])
        self.assertIn("klass C", status["driftordning"]["245"])

    def test_nasta_atgard_efter_fel_251(self):
        """Tobias 2026-11-06: avslutade eller misslyckade uppdrag leder till rätt nästa åtgärd. Samma fel två gånger ger
        exakt en utredningsorder med eget uppdrag (inte en eskalering), röda prov ger CI-bevis, stopp vid kostnadstaket före
        245 räknas inte, och ägaren frågas bara vid en gaffel. Klass C: skyddet mot loopar."""
        sql = (MIGRATIONS / "251_nasta_atgard.sql").read_text(encoding="utf-8")
        self.assertIn("[C-listad", sql.splitlines()[1])
        self.assertIn('("no, you are right")', sql)
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '251 kräver 245", forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")

        def kropp(text, signatur):
            m = re.search(r"create or replace function " + re.escape(signatur) + r".*?\$\$(.*?)\$\$;", text, re.S)
            self.assertIsNotNone(m, signatur)
            return m.group(1)

        # Kopierade i sin helhet: bara de märkta raderna skiljer sig från 245:s och 229:s versioner (och 249:s när
        # 249 finns: ordningen är 245 -> 249 -> 251, och spärren överst kräver 249).
        fb_sig = "zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)"
        gr_sig = "zeus_byggorder_granskad(p_order uuid, p_godkand boolean, p_motivering text)"
        jamfor = [("245_korningstak.sql", fb_sig, 6), ("229_byggorder_budget.sql", gr_sig, 1)]
        if (MIGRATIONS / "249_kostnad_och_miljofel.sql").exists():
            jamfor.append(("249_kostnad_och_miljofel.sql", gr_sig, 1))
        for fil, sig, andrade in jamfor:
            gammal = kropp((MIGRATIONS / fil).read_text(encoding="utf-8"), sig).splitlines()
            ny = kropp(sql, sig)
            saknas = [r for r in gammal if r not in set(ny.splitlines())]
            self.assertEqual(len(saknas), andrade, f"{sig}: {saknas}")
        fb = kropp(sql, fb_sig)
        gr = kropp(sql, gr_sig)
        # 1. Samma fel: en utredningsorder, det misslyckade uppdraget avslutas (egna försök), miljöfel utreds inte.
        self.assertIn("v_utr_order := zeus_nasta_atgard_utredningsorder(o.id, p_task, v_utr,", fb)
        self.assertIn("set status = 'cancelled', completed_at = now(), i_felko = false,", fb)
        self.assertIn("return jsonb_build_object('bygg', false, 'vanta', true, 'utredning', v_utr, 'utredningsorder', v_utr_order,", fb)
        self.assertIn("and v_senaste[1].felsignatur is distinct from 'miljo'", fb)
        self.assertIn("if zeus_nasta_atgard_tillaten(o.id) then", fb)
        self.assertIn("and not f.provider = any(v_misslyckade)", fb)
        # Inget eget kostnadstak (Tobias 2026-11-06: alla små tak bort); antalet är gränsen och 245:s tak gäller.
        self.assertNotIn("('bygge.utredning_tak_sek'", sql)
        self.assertNotIn("zeus_installning('bygge.utredning_tak_sek')", sql)
        self.assertNotIn("bygge.utredning_tak_sek", (REPO / "contracts" / "installningar.json").read_text(encoding="utf-8"))
        self.assertNotIn("zeus_nasta_atgard_tak", sql)
        self.assertIn("'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen", fb)
        for gaffel in ("Gaffel: riktning.", "Gaffel: nyckel."):  # ingen gaffel budget sedan 252
            self.assertIn(gaffel, fb)
        # Gränsen: en per plandel, inställningen högst 1, inget eget kostnadstak.
        tillaten = kropp(sql, "zeus_nasta_atgard_tillaten(p_order uuid)")
        self.assertIn("< least(greatest(coalesce((zeus_installning('bygge.utredning_max') #>> '{}')::int, 1), 0), 1)", tillaten)
        self.assertIn("('bygge.utredning_max', '1', '1', 'heltal', 0, 1,", sql)
        # 2. Röda prov: CI-bevisen i rättningen och utredningsordern när rättningarna är slut, inom gränsen.
        self.assertIn("v_ci := zeus_nasta_atgard_ci_avsnitt(v_motiv);  -- 251", gr)
        self.assertIn("if v_ci is not null and zeus_nasta_atgard_tillaten(o.id) then", gr)
        # Granskningen av #587 (Qodo): det ersatta uppdragets reservation räknas till godo under budgetlåset, uppdraget
        # avslutas bara om det fortfarande är samma körning, och CI-bevisen får plats före resten av målet.
        uo = kropp(sql, "zeus_nasta_atgard_utredningsorder(p_order uuid, p_task uuid, p_typ text, p_orsak text)")
        self.assertIn("perform zeus_byggorder_budget_las(o.id);", uo)
        # 252 (inga småtak): utredningsordern prövas inte mot planens byggbudget, och 251 ställer ingen budgetfråga.
        self.assertNotIn("zeus_byggplan_kvar", uo)
        self.assertNotIn("Gaffel: budget", sql)
        self.assertNotIn("v_utr_hinder := 'budget'", fb)
        self.assertIn("and claimed_by is not distinct from v_uppdrag.claimed_by and started_at is not distinct from v_uppdrag.started_at;", fb)
        self.assertIn("left(case when v_ci is null then o.mal else left(o.mal, 3800 - length(v_ci)) end", gr)
        # Upptagna leverantörer ger väntan (227), inte gaffeln nyckel.
        self.assertIn("v_vanta := 'Utredningen (251): alla anropbara leverantörer utom '", fb)
        self.assertIn("or zeus_byggorder_vantetak(o.id)\n              or not v_vanta_pa)", fb)
        # Granskningen av #587 (Qodo): väntans rad sparar en nivå (inte valets tomma k.niva), och molnets urval räknar
        # kedjans misslyckade leverantörer som upptagna för en utredningsorder (229:s zeus_byggorder_vantar i sin helhet).
        self.assertIn("coalesce(v_vanta_niva, k.niva),  -- 251", fb)
        self.assertIn("select f.niva into v_vanta_niva", fb)
        va = kropp(sql, "zeus_byggorder_vantar(p_order uuid)")
        va229 = re.search(r"create or replace function zeus_byggorder_vantar\(p_order uuid\).*?\$\$(.*?)\$\$;",
                          (MIGRATIONS / "229_byggorder_budget.sql").read_text(encoding="utf-8"), re.S).group(1)
        tillagg = va[va.index("  -- 251: en utredningsorder"):va.index("  end if;\n", va.index("  -- 251: en utredningsorder")) + len("  end if;\n")]
        self.assertEqual(va.replace(tillagg, ""), va229)
        self.assertIn("u := u || coalesce(zeus_nasta_atgard_leverantorer(", tillagg)
        self.assertIn("not like '%zeus_byggorder_budget_sjalv_tak(p_order, false, ''forbedomning_vantan'')%'", forsta.group(0))
        # 249 först: spärren kräver 249:s granskning med miljöfelen, och 249:s ändringar finns kvar i 251:s kopia.
        self.assertIn("to_regprocedure('zeus_ci_bara_miljo(text)') is null", forsta.group(0))
        self.assertIn("not like '%zeus_miljo_omforsok_anvand(o.id)%'", forsta.group(0))
        self.assertIn("if zeus_felsignatur(v_motiv) = 'miljo' then", gr)
        self.assertIn("return jsonb_build_object('status', 'stoppad', 'miljo_undersok', zeus_miljo_undersok(o.id, v_motiv));", gr)
        self.assertLess(gr.index("if zeus_felsignatur(v_motiv) = 'miljo' then"), gr.index("v_ci := zeus_nasta_atgard_ci_avsnitt(v_motiv);"))
        # 3. Inaktuella bevis: stopp före 245 och förbedömningens egna stopp; 203:s trappa ändras inte.
        self.assertIn("select timestamptz '2026-11-06 16:34:00+00'", sql)
        self.assertIn("and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)  -- 251", fb)
        self.assertIn("v_steg := zeus_byggorder_trappsteg_aktuell(o.id, v_niva);", fb)
        self.assertNotIn("create or replace function zeus_byggorder_trappsteg(", sql)
        backfill = kropp(sql, "zeus_nasta_atgard_backfill_251()")
        for vakt in ("'nödstoppet är på'", "'projektet pausar'", "'uppdraget ligger inte i felkön'", "'ägaren har valt något annat än utredningen'", "'ordern har redan öppnats igen av 251'",
                     "'ett nyare försök finns'", "zeus_byggorder_kor_igen(t.id, o.id, false, 'zeus', 'nasta_atgard_251')"):
            self.assertIn(vakt, backfill)
        self.assertIn("\nselect zeus_nasta_atgard_backfill_251();\n", sql)
        self.assertIn("coalesce(b.rekommendation, '') not like 'Låt Claude utreda%'", backfill)
        self.assertNotIn("b.status not in ('vantar', 'inaktuell')", backfill)
        # Ingen överlappning med 249: 251 ersätter ingen av 249:s funktioner.
        for namn in ("zeus_felsignatur", "zeus_forsok_underkant", "zeus_byggorder_inlamnad", "zeus_byggorder_aterkoppla",
                     "zeus_selftest_tidslinje", "zeus_forsok_logga", "zeus_byggorder_kor_igen"):
            self.assertNotIn(f"create or replace function {namn}(", sql)
        # Inga nya rättigheter för API-rollerna, inga drop, delete eller truncate.
        self.assertNotRegex(sql, r"(?i)grant [^;]* to [^;]*\b(anon|authenticated)\b")
        self.assertEqual(sorted(re.findall(r"(?im)^grant execute on function (\w+)\([^)]*\) to service_role;", sql)),
                         ["zeus_byggorder_forbedomning_spara", "zeus_byggorder_granskad"])
        satser = re.sub(r"\$\w*\$.*?\$\w*\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b")
        self.assertIn("create or replace function zeus_selftest_nasta_atgard_251()", sql)
        self.assertIn('"$DIR/nasta_atgard_251.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("251", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("[C-listad] Kör efter 245 och 249: driftordning 245 -> 249 -> 251", status["driftordning"]["251"])
        self.assertIn("klass C", status["driftordning"]["251"])
        self.assertIn("no, you are right", status["driftordning"]["251"])

    def test_inga_smatak_bara_manadstaket_252(self):
        """Tobias 2026-11-06: inga tak per order, plan eller körning och inga budgetfrågor; månadstaket, loop-skyddet,
        takt-larmet och nödstoppet står kvar."""
        sql = (MIGRATIONS / "252_inga_smatak.sql").read_text(encoding="utf-8")
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '252 kräver 245", forsta.group(0))
        self.assertIn("to_regprocedure('zeus_ar_zeus_cell(uuid)') is not null", forsta.group(0), "252 körs före 235")
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        # Samma särskilda värde som 235, så att 235 kan rebaseras på 252 utan att ändra det.
        self.assertIn("returns numeric language sql immutable set search_path = '' as $$\n  select 99999999::numeric\n$$;", sql)
        reserve = sql[sql.index("create or replace function zeus_vaxel_reserve_guard()"):]
        reserve = reserve[:reserve.index("end $$;")]
        self.assertIn("security definer  -- 159", reserve)
        self.assertIn("perform zeus_budget_globalt_prova(new.kostnad_sek);", reserve)
        self.assertIn("raise exception 'vaxel_spärr: nödstoppet är på; inga modellanrop';", reserve)
        self.assertIn("if new.task_id is not null and zeus_smatak_prov() then", reserve)
        # Molnet: det gemensamma taket i stället för molnets eget.
        self.assertIn("select zeus_manad_kostnad(null) + zeus_budget_reserverat() + zeus_moln_manad_kostnad()", sql)
        self.assertIn("else zeus_budget_global_total()\n                   + case when exists (select 1 from zeus_moln_korningar k\n"
                      "                                        where k.id = p_egen and k.status in ('begard', 'startad'))\n"
                      "                          then 0", sql, "den egna körningen räknas en gång (#590, P2)")
        for fn in ("zeus_moln_start(p_korning uuid, p_github_run_id bigint)", "zeus_moln_begar_intern()",
                   "zeus_moln_begar_bygge_intern()"):
            kropp = sql[sql.index("create or replace function " + fn):]
            kropp = kropp[:kropp.index("end $$;")]
            self.assertIn("perform zeus_budget_globalt_lasa();  -- 252", kropp, fn)
        self.assertIn("('zeus.takt_larm_sek_per_timme', '500', '500',", sql)
        self.assertIn("select cron.schedule('zeus-takt-larm', '*/10 * * * *', 'select zeus_takt_larm()');", sql)
        utan_kroppar = re.sub(r"(\$\w*\$).*?\1", "", sql, flags=re.S)
        utan_kroppar = "\n".join(r for r in utan_kroppar.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(utan_kroppar, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b",
                            "inga drop, delete eller update vid installationen")
        self.assertNotRegex(sql, r"(?i)grant [^;]* to [^;]*\b(anon|authenticated)\b")
        self.assertEqual(re.findall(r"(?im)^grant execute on function (\w+)\([^)]*\) to service_role;", sql), ["zeus_obegransad_sek"])
        # Varje kopierat äldre självtest slår på provflaggan och av den sist.
        # 222:s kopia har namnet citerat, så att driftflödet inte räknar den som ett av 252:s självtester (222 är inte
        # i drift; provkörningen av kedjan 2026-11-07).
        kopior = re.findall(r"CREATE OR REPLACE FUNCTION public\.\"?(zeus_selftest_\w+)\"?\(\).*?\nAS \$\$(.*?)\$\$", sql, re.S)
        self.assertEqual(len(kopior), 18)
        for namn, kropp in kopior:
            self.assertIn("perform set_config('zeus.smatak_prov', '1', true);", kropp, namn)
            self.assertTrue(kropp.rstrip().endswith("perform set_config('zeus.smatak_prov', '', true);  -- 252\nend"), namn)
            self.assertIn("revoke all on function public.%s() from public, anon, authenticated" % namn, sql, namn)
        # 222 är inte i drift: dess självtest skapas bara där det redan finns.
        self.assertIn("if to_regprocedure('public.zeus_selftest_budget_hoj_222()') is not null then", sql)
        self.assertIn('CREATE OR REPLACE FUNCTION public."zeus_selftest_budget_hoj_222"()', sql)
        self.assertIn("create or replace function zeus_selftest_inga_smatak_252()", sql)
        self.assertIn('"$DIR/inga_smatak_252.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("252", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 245", status["driftordning"]["252"])
        self.assertIn("Klass C", status["driftordning"]["252"])
        # Molnet: ett tak på zeus_obegransad_sek() är inget kostnadstak.
        pb = (REPO / "cloud" / "projektbygge.py").read_text(encoding="utf-8")
        self.assertIn("OBEGRANSAD_SEK = 99_999_999", pb)

    def test_incidenter_utreds_261(self):
        """Tobias 2026-11-07: Zeus utreder sina egna tekniska fel själv; inga tekniska frågor till ägaren."""
        sql = (MIGRATIONS / "261_incidenter_utreds.sql").read_text(encoding="utf-8")
        huvud = sql[:sql.index("do $ordning$")]
        self.assertIn("[C-listad", huvud)
        self.assertIn("Advisors", huvud)
        self.assertIn("GRANSKAREN PRÖVAR", huvud)
        # Inga nya frågor i beslutskön: bara 251:s utlovade riktningsfråga när utredningen av en byggdel misslyckats.
        i = sql.index("create or replace function zeus_stoppvakt()")
        egen = sql[:i] + sql[sql.index("end $$;", i):]  # 230:s stoppvakt, kopierad oförändrad, frågar som förut
        self.assertNotIn("insert into zeus_agarbeslut", egen)
        self.assertEqual(sql.count("zeus_agarbeslut_skapa_v2("), 1)  # bara i zeus_utredning_riktning, en per ärende
        self.assertIn("s.nyckel = 'riktning:' || p_arende", sql)
        # Gränserna (granskningen av #625) och arbetsytans lås (Qodos fynd på #624).
        self.assertIn("if not (o.forsok < v_max) then", sql)
        self.assertIn("and not zeus_vaxel_utredning_undantag(new.task_id, new.provider, new.model) then  -- 261", sql)
        self.assertIn("and h.slappt_at is null and a.status in ('oppen', 'pagar')", sql)
        # Qodo på #625: den billiga stängningen kräver 246:s godkända bedömning.
        self.assertIn("and m.auto_godkand is true", sql)
        # Granskningen av #625 (b068e9d3): en begärd släppning försöks igen också efter STÄNG.
        self.assertIn("or h.slapp_begard_at is not null)", sql)
        self.assertIn("'kategori', 'riktning'", sql)
        # Provflaggan sätts bara i de två omslutningarna av äldre självtester.
        self.assertEqual(sql.count("set_config('zeus.incident_261_prov', '1', true)"), 2)
        self.assertNotIn("beslut_routning_prov", sql)
        # Kopiorna utgår från de installerade versionerna och har sina krokar.
        self.assertIn("v_261 := zeus_utredning_forbedomning(o, p_task, b, v_agar);", sql)
        self.assertIn("v_261 := zeus_utredning_granskning(o, v_motiv);", sql)
        self.assertIn("perform zeus_utredning_svep();", sql)
        self.assertIn("return zeus_utredning_angra(s);", sql)
        self.assertIn("create trigger zeus_vaxel_zz_utredning_guard before insert on zeus_vaxel_log", sql)
        # Inställningarna, statusen och proven.
        ids = {i["id"] for i in load("installningar.json")["installningar"]}
        for k in ("utredning.tak_sek", "utredning.max_forsok", "utredning.system_ci_antal", "utredning.system_ci_timmar",
                  "utredning.sammanfattning_timmar", "utredning.tillfalligt_max"):
            self.assertIn(k, ids)
            self.assertIn(f"('{k}',", sql)
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("261", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("261", status["driftordning"])
        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/incidenter_261.sql"', sh)

    def test_beslutskon_bara_affarsbeslut_253(self):
        """Tobias 2026-11-06: beslutskön får bara affärsbeslut och ägaråtgärder; tekniska händelser blir ärenden."""
        sql = (MIGRATIONS / "253_beslutsrouting.sql").read_text(encoding="utf-8")
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '253 kräver 246", forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        kod = "\n".join(r for r in sql.splitlines() if not r.lstrip().startswith("--"))
        # Ingen DELETE, TRUNCATE eller DROP TABLE; varje UPDATE har WHERE.
        self.assertNotRegex(kod, r"(?i)\bdelete\s+from\b|^\s*truncate\b|\bdrop\s+table\b|(?m:^\s*truncate\b)")
        for m in re.finditer(r"\bupdate\s+\w+(?:\s+\w+)?\s+set\b(.*?);", kod, re.S | re.I):
            if "on conflict" in kod[max(0, m.start() - 300):m.start()]:
                continue
            self.assertRegex(m.group(1), r"(?i)\bwhere\b", m.group(0)[:100])
        # Historiken: bara vantar och ja omklassificeras, och svaret rörs inte.
        hist = sql[sql.index("as $historik$"):sql.index("end $historik$;")]
        self.assertIn("where a.status in ('vantar', 'ja')", hist)
        # Granskningen av #593 (P1-2): väntande frågor vars återupptagning hänger på svaret omklassificeras inte, och en
        # omklassificerad stoppvaktsfråga får ärendet i zeus_stoppvakt.arende_id.
        self.assertIn("and not (a.status = 'vantar' and zeus_beslut_aterupptas(a.fragat_av, a.rubrik))", hist)
        self.assertIn("update zeus_stoppvakt set arende_id = v_arende where agarbeslut_id = q.id", hist)
        self.assertIn("perform zeus_beslut_historik_253();", sql)
        for prio in ("33", "44", "53", "54"):
            self.assertRegex(sql, r"\(" + prio + r", '[a-z]+', null, null, '[a-z]+', [^,]+, 'agaratgard', 'aterupptagning',")
        # P1-1: godkännandet av en byggplan oförankrat, och en fråga med kostnad är aldrig teknisk.
        self.assertIn("'\\mgodkänn\\s+(bygg)?plan'", sql)
        self.assertIn("continue when g.klass = 'teknisk' and v_kostnad;", sql)
        # P2-1 och P2-2: inget migrationskvitto, och DDL-vakten kräver ett gällande ja de senaste 24 timmarna.
        self.assertNotIn("zeus_leveranskvitto_for_migration", sql)
        self.assertIn("and a.svar = 'ja' and a.status = 'ja'", sql)
        self.assertIn("and a.besvarad_at > now() - interval '24 hours'", sql)
        self.assertNotIn("2 500 kr", sql[:forsta.start()], "huvudet nämner nyckeln, inte beloppet (255 höjde taket)")
        # Granskningen av #593 (Qodos ordningsfynd): spärren överst kräver 252, och att de omslutna självtesterna är 252:s.
        sparr = forsta.group(0)
        self.assertIn("to_regprocedure('public.zeus_selftest_inga_smatak_252()') is null", sparr)
        self.assertIn("to_regprocedure('public.zeus_smatak_prov()') is null", sparr)
        self.assertIn("not like '%smatak_prov%'", sparr)
        for n in ("byggorder", "forbedomning", "korningstak_245", "styrskydd"):
            self.assertIn(f"'{n}'", sparr)
        self.assertIn("raise exception '253 kräver 252 (inga småtak", sparr)
        self.assertIn("Kör efter 246 och efter 252", status_253 := json.loads(
            (MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))["driftordning"]["253"])
        self.assertNotIn("Ingen ordning mot 252", status_253)
        self.assertIn('sh "$DIR/ordning_253.sh"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        # 237 och 253 definierar zeus_agarens_session(): samma kropp och samma rättigheter, så att ordningen inte spelar roll.
        def agarens(text):
            m = re.search(r"create or replace function zeus_agarens_session\(\)\n(.*?\n\$\$;\nrevoke all on function zeus_agarens_session\(\)[^;]*;)", text, re.S)
            self.assertIsNotNone(m)
            return m.group(1)
        self.assertEqual(agarens(sql), agarens((MIGRATIONS / "237_projektimport.sql").read_text(encoding="utf-8")))
        self.assertNotIn("grant execute on function zeus_agarens_session()", sql)
        self.assertIn('"$DIR/mandat_agare_253.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        # 237:s frågor routas på bunten (regel 45–47).
        self.assertIn("continue when g.bunt is not null and g.bunt is distinct from p_payload ->> 'bunt';", sql)
        for b in ("'baslinje'", "'gapsteg'", "'projekt_las_hinder'"):
            self.assertIn(b, sql)
        self.assertIn("'teknisk händelse, utredd/loggad enligt mandat 253'", hist)
        self.assertNotRegex(hist, r"(?i)set[^;]*\bsvar\s*=")
        # Huvudet listar varje ny security definer-funktion.
        huvud = sql[:forsta.start()]
        for m in re.finditer(r"create or replace function (\w+)\((.*?)\$\$", sql, re.S):
            if re.search(r"security\s+definer", m.group(2), re.I) and m.group(1) not in (
                    "zeus_agarbeslut_skapa_v2", "zeus_merge_vakt", "zeus_ddl_vakt"):
                self.assertIn(m.group(1), huvud, f"{m.group(1)} saknas i huvudet")
        self.assertIn("13/0/138/1", huvud)
        self.assertIn("GRANSKAREN PRÖVAR", huvud)
        # Kvittot: oberoendet och samma sha som CHECK, bara service_role skriver.
        self.assertIn("check (byggare_leverantor <> granskare_leverantor)", sql)
        self.assertIn("check (ci_sha = head_sha and granskning_sha = head_sha)", sql)
        self.assertIn("grant execute on function zeus_leveranskvitto_registrera(jsonb) to service_role;", sql)
        self.assertIn("grant execute on function zeus_mandat_satt(jsonb) to authenticated;", sql)
        self.assertIn("if not zeus_agarens_session() then", sql)
        # Flaggan förbi routningen sätts bara i omslutningarna av de äldre självtesterna.
        satt = [m.start() for m in re.finditer(r"set_config\('zeus\.beslut_routning_prov', '1', true\)", sql)]
        self.assertEqual(len(satt), 9)
        for t in (REPO / "supabase" / "migrations").glob("[0-9][0-9][0-9]_*.sql"):
            if t.name in ("325_robusta_sjalvtester.sql", "333_l_stadning.sql"):
                # 325 återger 253:s självtest (test 1 och 16 ändrade), 333 325:s (test 1 igen); flaggan läses där bara,
                # den sätts aldrig.
                text = t.read_text(encoding="utf-8")
                self.assertEqual(text.count("beslut_routning_prov"), 2)
                self.assertNotRegex(text, r"set_config\('zeus\.beslut_routning_prov'")
            elif t.name != "253_beslutsrouting.sql":
                self.assertNotIn("beslut_routning_prov", t.read_text(encoding="utf-8"), t.name)
        # Kontrakten och selftest.sh.
        self.assertEqual(set(load("rpc/zeus_leveranskvitto_registrera.args.schema.json")["properties"]), {"p"})
        self.assertIn("omklassificerad", load("views/zeus_agarbeslut.row.schema.json")["properties"]["status"]["enum"])
        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/beslutsrouting_253.sql"', sh)
        self.assertIn('then prov246; fi', sh)
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("253", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 246", status["driftordning"]["253"])
        self.assertIn("C-listad", status["driftordning"]["253"])

    def test_importerat_repo_byggs_utan_automatisk_merge_240(self):
        """Tobias 2026-11-07: Zeus bygger vidare i ett importerat repo (237), men mergar aldrig själv där."""
        sql = (MIGRATIONS / "240_bygg_importerat_repo.sql").read_text(encoding="utf-8")
        self.assertTrue(sql.startswith("-- körs efter: 255\n"))
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIn("raise exception '240 kräver 237", forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        kod = "\n".join(r for r in sql.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(kod, r"(?i)\bdelete\s+from\b|^\s*truncate\b|\bdrop\s+table\b")
        for m in re.finditer(r"\bupdate\s+\w+(?:\s+\w+)?\s+set\b(.*?);", kod, re.S | re.I):
            if "on conflict" in kod[max(0, m.start() - 300):m.start()]:
                continue
            self.assertRegex(m.group(1), r"(?i)\bwhere\b", m.group(0)[:100])
        # Urvalet: 237:s rad för projekt som inte är importerade står kvar; importens rad kräver hindret tomt.
        self.assertIn("and ((not i.sjalv and not i.importerad  -- 237", sql)
        self.assertIn("or (i.importerad and not i.sjalv and zeus_import_bygg_hinder(o.id) is null)", sql)
        for hinder in ("'importen är inte verifierad", "'ägaren har inte svarat Proceed", "'planen hänvisar inte till den gällande baslinjen'",
                       "'delen spårar inte till ett steg i målprofilens gap (gap_steg)'"):
            self.assertIn(hinder, sql)
        # Ingen automatisk merge: policyn är bara ägaren, och en order godkänns bara av ägarens ja.
        self.assertIn("'importbygge.merge', '\"agaren\"', '\"agaren\"', 'text', null, null, '^agaren$'", sql)
        self.assertIn("if v_policy <> 'agaren' then", sql)
        self.assertIn("coalesce(current_setting('zeus.importbygge_ja_fn', true), '') <> '1'", sql)
        self.assertIn("grant execute on function zeus_import_granskad(uuid, int, text, text, text[], text) to service_role;", sql)
        self.assertNotIn("grant execute on function zeus_import_granskad(uuid, int, text, text, text[], text) to authenticated", sql)
        self.assertIn("if not zeus_agarens_session() then", sql)
        self.assertIn("where zeus_sokvag_skyddad(f, x);", sql)
        self.assertIn("then 'ett importerat repo återställs aldrig automatiskt (240)", sql)
        # Huvudet listar varje ny security definer-funktion.
        huvud = sql[:forsta.start()]
        for m in re.finditer(r"create or replace function (\w+)\((.*?)\$\$", sql, re.S):
            if re.search(r"security\s+definer", m.group(2), re.I) and m.group(1) not in (
                    "zeus_moln_bygge_start", "zeus_aterstall_kontroll", "zeus_selftest_importbygge_240"):
                self.assertIn(m.group(1), huvud, f"{m.group(1)} saknas i huvudet")
        # Molnet: importens nyckel och ingen merge.
        pr = (REPO / "cloud" / "projektpr.py").read_text(encoding="utf-8")
        self.assertIn("'zeus_import_granskad'", pr)
        self.assertIn("raise pb.ByggFel('Zeus mergar aldrig i ett importerat repo (240)", pr)
        app = (REPO / "cloud" / "github_app.py").read_text(encoding="utf-8")
        self.assertIn("IMPORT_BUILD_PERMISSIONS = {'contents': 'write', 'pull_requests': 'write', 'checks': 'read',", app)
        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/importbygge_agare_240.sql"', sh)
        self.assertIn('"$DIR/importbygge_mutation_240.sql"', sh)
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("240", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("C-listad", status["driftordning"]["240"])

    def test_kallatkomst_las_repot_och_vanta_i_stallet_for_avslag_250(self):
        """Tobias 2026-11-06: planeraren läser projektets repo på riktigt, och saknad källa blir ett uppdrag, inte ett avslag."""
        sql = (MIGRATIONS / "250_kallatkomst.sql").read_text(encoding="utf-8")
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '250 kräver 186, 212, 229 och 251", forsta.group(0))
        # 251 skriver också om zeus_byggorder_vantar och körs före 250 (granskningen av #588): spärren kräver 251, och
        # selftest.sh kör 250 direkt efter 251.
        self.assertIn("to_regprocedure('zeus_selftest_nasta_atgard_251()') is null", forsta.group(0))
        self.assertEqual(sql.splitlines()[0], "-- körs efter: 251")
        vantar = sql[sql.index("create or replace function zeus_byggorder_vantar(p_order uuid)"):]
        vantar = vantar[:vantar.index("end $$;")]
        self.assertIn("if zeus_nasta_atgard_ar_utredning(p_order) then", vantar)
        self.assertIn("if zeus_byggorder_kallhinder(p_order) is not null then  -- 250", vantar)
        # Åtkomstfrågan bär sin kategori (253: nyckel, regel 71, och inloggning, regel 72).
        self.assertIn("'kategori', case when l.felklass = 'ingen_nyckel' then 'nyckel' else 'inloggning' end,", sql)
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        # Ingen plan avslås och inget godkännande nekas: grinden väntar i urvalet och i väntan, aldrig i godkännandet.
        self.assertNotIn("status = 'avslagen'", sql)
        self.assertNotRegex(sql, r"(?i)create trigger \w+ before update[^;]*on zeus_byggplaner")
        self.assertIn("and zeus_byggdel_kallhinder(p_plan, p_del) is null  -- 250", sql)
        self.assertIn("if zeus_byggorder_kallhinder(p_order) is not null then  -- 250", sql)
        # Bara de tre felklasser som ägaren måste laga blir en fråga.
        self.assertIn("if l.felklass in ('ingen_nyckel', 'installation', 'behorighet')", sql)
        # Rättigheter: bara exekverarens två anrop, inget för API-rollerna, tabellerna stängda.
        self.assertNotRegex(sql, r"(?i)grant [^;]* to [^;]*\b(anon|authenticated)\b")
        self.assertEqual(sorted(re.findall(r"(?im)^grant execute on function (\w+)\([^)]*\) to service_role;", sql)),
                         ["zeus_repo_for_uppdrag", "zeus_repo_lasning_spara"])
        self.assertIn("revoke all on zeus_repo_lasningar from public, anon, authenticated, service_role;", sql)
        self.assertIn("revoke all on zeus_kallatkomst from public, anon, authenticated, service_role;", sql)
        satser = re.sub(r"\$\$.*?\$\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b",
                            "inga drop, delete eller update vid installationen")
        self.assertIn("create or replace function zeus_selftest_kallatkomst_250()", sql)
        self.assertIn('"$DIR/kallatkomst_250.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("250", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 251", status["driftordning"]["250"])
        # Planeraren läser med appens läsnyckel för exakt projektets repo, aldrig med skrivrätt.
        las = (REPO / "cloud" / "repo_las.py").read_text(encoding="utf-8")
        self.assertIn("permissions=dict(github_app.BUILD_READ_PERMISSIONS)", las)
        self.assertIn("repositories=[slug]", las)
        self.assertNotIn("PUBLISH_PERMISSIONS", las)
        self.assertNotIn("installation_token_sjalv", las)

    def test_beteendet_som_beslutat_262(self):
        """Beteendegranskningen 2026-11-07 (Tobias: kontrollera systemet och få det att bete sig som det är beslutat):
        baslinjens körare utan workflow-ändring, fasgrinden med en godkänd plan, lärandet ur byggförsöken och
        beteendevakten, som öppnar ärenden och aldrig frågar ägaren. C-listad: zeus_workflow_dispatch läser Vault-nyckeln."""
        sql = (MIGRATIONS / "262_beteende.sql").read_text(encoding="utf-8")
        self.assertIn("[C-listad", sql.splitlines()[1])
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        for krav in ("262 kräver 253", "262 kräver 237", "262 kräver 214", "262 kräver 230", "262 kräver 249",
                     "262 kräver 261"):
            self.assertIn(krav, forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        # Granskningen av #630: att 262 körs efter 261 prövas av maskinen (261:s utredningssvep måste finnas).
        self.assertIn("to_regprocedure('zeus_utredning_svep()') is null", forsta.group(0))

        def kropp(text, start, slut="end $$;"):
            i = text.index(start)
            return text[i:text.index(slut, i)]

        # Kopierade i sin helhet: bara de märkta raderna skiljer sig från den senaste definitionen.
        jamfor = [("214_start_utan_schema.sql", "create or replace function zeus_workflow_dispatch(", "end $$;", 1),
                  ("207_tidsestimat.sql", "create or replace function zeus_moln_svep()", "end $$;", 0),
                  ("105_larande.sql", "create or replace function zeus_larande_sammanstall()", "end $$;", 1),
                  ("230_nasta_steg.sql", "create or replace view zeus_fasgrind_status ", "from utfall u join p on p.id = u.project_id;", 3),
                  ("252_inga_smatak.sql", "CREATE OR REPLACE FUNCTION public.zeus_selftest_nasta_steg_230()", "\nend $$;", 1)]
        for fil, start, slut, andrade in jamfor:
            gammal = kropp((MIGRATIONS / fil).read_text(encoding="utf-8"), start, slut).splitlines()
            ny = kropp(sql, start, slut)
            saknas = [r for r in gammal if r not in set(ny.splitlines())]
            self.assertEqual(len(saknas), andrade, f"{start}: {saknas}")
            self.assertIn("262", ny)
        # 1. Svepet startar provisioneringen; inget arbetsflöde ändras, bara listan i zeus_workflow_dispatch vidgas.
        self.assertIn("perform zeus_underlag_start('svep');", kropp(sql, "create or replace function zeus_moln_svep()"))
        self.assertIn("'zeus-project-infrastructure.yml') then  -- 262", kropp(sql, "create or replace function zeus_workflow_dispatch("))
        self.assertIn("workflow_dispatch:", (REPO / ".github" / "workflows" / "zeus-project-infrastructure.yml").read_text(encoding="utf-8"))
        # 2. Fasgrinden: en godkänd plan med mätbart klart när uppfyller milstolpe_satt; Zeus höjer högst till Bygge.
        self.assertIn("when 'milstolpe_satt' then f.milstolpar > 0 or f.plan_matbar_version is not null  -- 262", sql)
        self.assertIn("select 2", kropp((MIGRATIONS / "230_nasta_steg.sql").read_text(encoding="utf-8"),
                                        "create or replace function zeus_steg_auto_max()", "$$;"))
        self.assertNotIn("create or replace function zeus_steg_auto_max", sql)
        # 3. Lärandet läser byggförsöken; 261:s fält läses ur to_jsonb, så 262 kräver inte 261.
        self.assertIn("zeus_larande_forsok_raknas(f.felsignatur, to_jsonb(f) ->> 'systemfel')", sql)
        self.assertIn("'system_ci'", kropp(sql, "create or replace function zeus_larande_forsok_raknas(", "$$;"))
        # 4. Vakten: sju kontroller, ett incidentärende per signatur, inga frågor, gränserna är inställningar.
        vakt = kropp(sql, "create or replace function zeus_beteendevakt_kor(")
        self.assertIn("'klass', 'incident', 'kalla', 'beteendevakt', 'signatur', 'beteende:' || k,", vakt)
        for k in ("leverans", "ci_samma", "arende_utan_forsok", "teknisk_fraga", "reservation", "cron_utan_resultat", "fas_fast"):
            self.assertIn(f"create or replace function zeus_beteende_{k}(p_omfang uuid[] default null, p_nu timestamptz default now())", sql)
        fore_prov = sql[:sql.index("CREATE OR REPLACE FUNCTION public.zeus_selftest_nasta_steg_230()")]
        for fraga in ("zeus_agarbeslut_skapa", "insert into zeus_agarbeslut", "zeus_larm_fraga"):
            self.assertNotIn(fraga, fore_prov, "beteendevakten ställer inga frågor till ägaren")
        self.assertIn("select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()", sql)
        self.assertIn("create or replace view zeus_beteendevakt with (security_invoker = true)", sql)
        # Rättigheter: bara service_role kör vakten; ägaren läser vyn; inga skrivrätter.
        self.assertEqual(sorted(re.findall(r"(?im)^grant execute on function (\w+)\([^)]*\) to service_role;", sql)),
                         ["zeus_beteendevakt_kor"])
        self.assertNotRegex(sql, r"(?i)grant [^;]*\b(insert|update|delete|all)\b[^;]* to ")
        self.assertNotRegex(sql, r"(?i)grant execute on function zeus_(beteendevakt_kor|underlag_start|beteende_[a-z_]+)\([^)]*\) to [^;]*\b(anon|authenticated)\b")
        satser = re.sub(r"\$\$.*?\$\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function|view)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b",
                            "inga drop, delete eller update vid installationen")
        self.assertNotRegex(sql, r"(?i)\b(claude|gpt|gemini|mistral|deepseek|mimo|haiku|sonnet|opus)-[0-9a-z]", "inga modell-id:n")
        self.assertIn('"$DIR/beteende_262.sql"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("262", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("262", status["driftordning"])

    def test_reservationer_slapps_264(self):
        """Stillastående reservationer i växeln (262:s kontroll reservation, 11 rader i drift 2026-11-07) släpps som osaker
        med oförändrat belopp, så att värsta fallet står kvar i totaltaket tills ägaren stämt av. Aldrig klar, aldrig 0 kr,
        aldrig en borttagen rad. Svepet är beteendevakten (inget nytt cron-jobb). C-listad: rör reservationerna mot taket."""
        sql = (MIGRATIONS / "264_reservationer_slapps.sql").read_text(encoding="utf-8")
        self.assertIn("[C-listad", sql.splitlines()[1])
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        for krav in ("264 kräver 262", "264 kräver 164:s uppdateringsgrind", "264 kräver 203"):
            self.assertIn(krav, forsta.group(0))
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")

        def kropp(text, start, slut="end $$;"):
            i = text.index(start)
            return text[i:text.index(slut, i)]

        # 262:s beteendevakt kopierad i sin helhet; bara rader märkta 264 är tillagda. De enda ändrade raderna är de två
        # som gav kontrollerna och loggen det råa p_nu: nu får de vaktens enda tid v_nu (granskningen av #637).
        start = "create or replace function zeus_beteendevakt_kor("
        gammal = kropp((MIGRATIONS / "262_beteende.sql").read_text(encoding="utf-8"), start).splitlines()
        ny = kropp(sql, start).splitlines()
        borta = [r for r in gammal if r not in set(ny)]
        self.assertEqual(len(borta), 2, borta)
        for r in borta:
            self.assertEqual(r.count("p_nu"), 1, r)
            self.assertIn(r.replace("p_nu", "v_nu") + "  -- 264", ny)
        tillagda = [r for r in ny if r not in set(gammal)]
        self.assertTrue(tillagda and all("264" in r for r in tillagda), tillagda)
        text_ny = "\n".join(ny)
        self.assertIn("v_nu := zeus_reservation_nu(p_nu);  -- 264", text_ny)
        self.assertIn("perform zeus_reservation_slapp(p_omfang, v_nu);  -- 264", text_ny)
        self.assertNotRegex(text_ny, r"(?m)^(?!.*v_nu := ).*\bp_nu\b(?!\s+timestamptz)", "vakten ger bara v_nu vidare")
        self.assertNotIn("cron.schedule", sql, "inget nytt cron-jobb")
        # Släppet: bara reserverad, osaker med oförändrat belopp, låst med skip locked, loggat i zeus_sjalvandring.
        slapp = kropp(sql, "create or replace function zeus_reservation_slapp(")
        self.assertIn("where x.status = 'reserverad'", slapp)
        self.assertIn("for update of x skip locked", slapp)
        self.assertIn("update zeus_vaxel_log set status = 'osaker', fel = v_fel where id = l.id and status = 'reserverad';", slapp)
        self.assertNotRegex(slapp, r"(?i)kostnad_sek\s*=|status\s*=\s*'klar'|delete\s+from", "beloppet står kvar och raden blir aldrig klar")
        self.assertIn("insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)", slapp)
        self.assertIn("v_nu timestamptz := zeus_reservation_nu(p_nu);", slapp)
        nu = kropp(sql, "create or replace function zeus_reservation_nu(", "$$;")
        self.assertIn("least(coalesce(p_nu, now()), now())", nu, "ett nu i framtiden godtas bara i provet")
        self.assertIn("select case when zeus_request_role() = ''", nu, "provflaggorna gäller bara från SQL")
        # Samma omfång som 262:s kontroll reservation: uppdraget eller projekt_id, aldrig board_project_id.
        kontroll = kropp((MIGRATIONS / "262_beteende.sql").read_text(encoding="utf-8"),
                         "create or replace function zeus_beteende_reservation(")
        self.assertIn("t.projekt_id = any (p_omfang)", kontroll)
        self.assertNotIn("board_project_id", kontroll)
        self.assertIn("where t.id = x.task_id and t.projekt_id = any (p_omfang)))", slapp)
        self.assertNotIn("board_project_id = any", slapp)
        # Bara avslutade uppdrag släpps: 143:s granskning räknar byggets leverantörer ur reserverad och klar.
        self.assertIn("t.status in ('completed', 'failed', 'cancelled', 'done_test')", slapp)
        # Listan är alla slutstatusar i agent_tasks_status_check (001): allt utom de levande.
        m = re.search(r"check \(status in \(([^)]*)\)\)", (MIGRATIONS / "001_control_plane.sql").read_text(encoding="utf-8"))
        statusar = set(re.findall(r"'(\w+)'", m.group(1)))
        self.assertEqual(statusar - {"pending", "claimed", "running", "waiting_approval"},
                         {"completed", "failed", "cancelled", "done_test"})
        self.assertIn("select greatest(\n    60,", kropp(sql, "create or replace function zeus_reservation_grans_min()", "$$;"))
        # Uppdateringsgrinden (164) och avstämningen (163) ändras inte; bara engångsbehörighetens mål vidgas.
        self.assertNotIn("function zeus_vaxel_update_guard", sql)
        self.assertNotIn("function public.zeus_vaxel_avstam(", sql)
        self.assertNotIn("function zeus_sjalvandring_angra", sql, "zeus_sjalvandring_angra skrivs om i öppna PR:er")
        # Rättigheter: ångra bara för authenticated (is_admin), vakten bara för service_role; släppet för ingen API-roll.
        self.assertEqual(sorted(re.findall(r"(?im)^grant execute on function (\w+)\([^)]*\) to (\w+);", sql)),
                         [("zeus_beteendevakt_kor", "service_role"), ("zeus_reservation_angra", "authenticated")])
        self.assertIn("if not public.is_admin() then", kropp(sql, "create or replace function zeus_reservation_angra("))
        self.assertNotRegex(sql, r"(?i)grant [^;]*\b(insert|update|delete|all)\b[^;]* to ")
        satser = re.sub(r"\$(\w*)\$.*?\$\1\$", "", sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function|view)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b",
                            "inga rader ändras vid installationen")
        self.assertNotRegex(sql, r"(?i)\b(claude|gpt|gemini|mistral|deepseek|mimo|haiku|sonnet|opus|kimi|fable)-[0-9a-z]", "inga modell-id:n")
        selftest = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/reservation_264.sql"', selftest)
        self.assertIn('"$DIR/reservation_las_264.sh"', selftest)
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("264", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("C-listad", status["driftordning"]["264"])

    def test_zeus_egen_cell_kraver_slugen_i_varje_definition_228(self):
        """Granskningen av #546 (P2-1): varje migration som definierar zeus_ar_egen_cell kräver slugen project-zeus,
        så att den version som körs sist (228 eller 230, i vilken ordning som helst) alltid har kravet."""
        krav = "and exists (select 1 from board_projects p where p.id = p_projekt and p.slug = 'project-zeus')"
        definitioner = {}
        for f in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")):
            text = f.read_text(encoding="utf-8")
            for m in re.finditer(r"create (?:or replace )?function (?:public\.)?zeus_ar_egen_cell\s*\(.*?\$\$(.*?)\$\$", text, re.S | re.I):
                definitioner.setdefault(f.name, []).append(m.group(1))
        self.assertIn("228_personuppgifter_nya_leverantorer.sql", definitioner)
        self.assertIn("230_nasta_steg.sql", definitioner)
        kroppar = {k for v in definitioner.values() for k in v}
        self.assertEqual(len(kroppar), 1, "228 och 230 ska ha exakt samma kropp för zeus_ar_egen_cell")
        for namn, v in definitioner.items():
            for kropp in v:
                self.assertIn(krav, kropp, namn)
                self.assertIn("i.sjalv and i.repo = 'Carneteg/Project-Zeus'", kropp, namn)
        sql = (MIGRATIONS / "228_personuppgifter_nya_leverantorer.sql").read_text(encoding="utf-8")
        self.assertIn("create trigger zeus_board_projects_cell_slug_guard before insert or update of slug or delete on board_projects", sql)
        self.assertIn("raise exception '228 kräver 226", sql)

    def test_zeus_cell_slugsparr_identisk_i_228_och_230(self):
        """Granskningen av #546 (P2, ordningen 228/230): zeus_ar_egen_cell kräver slugen, så slugspärren måste finnas
        oavsett vilken av 228 och 230 som körs först. Båda installerar funktionen och triggern med identisk kropp,
        båda avbryter överst om cellen inte har slugen, och båda tar bort truncate (kör inga radtriggrar)."""
        namn = ("228_personuppgifter_nya_leverantorer.sql", "230_nasta_steg.sql")
        trigger = ("create trigger zeus_board_projects_cell_slug_guard before insert or update of slug or delete on board_projects\n"
                   "  for each row execute function zeus_board_projects_cell_slug_guard();")
        kontroll = ("  if exists (select 1 from zeus_projekt_infra i\n"
                    "              where i.sjalv\n"
                    "                and not exists (select 1 from board_projects p where p.id = i.project_id and p.slug = 'project-zeus')) then\n"
                    "    raise exception '{nr}: Zeus egen cell (zeus_projekt_infra.sjalv) pekar på ett projekt utan slugen project-zeus")
        definitioner = {}
        for f in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")):
            text = f.read_text(encoding="utf-8")
            for m in re.finditer(r"create (?:or replace )?function (?:public\.)?zeus_board_projects_cell_slug_guard\s*\(.*?\$\$(.*?)\$\$", text, re.S | re.I):
                definitioner.setdefault(f.name, []).append(m.group(1))
        self.assertEqual(sorted(definitioner), sorted(namn), "bara 228 och 230 definierar slugspärren")
        kroppar = {k for v in definitioner.values() for k in v}
        self.assertEqual(len(kroppar), 1, "228 och 230 ska ha exakt samma kropp för zeus_board_projects_cell_slug_guard")
        for n in namn:
            sql = (MIGRATIONS / n).read_text(encoding="utf-8")
            self.assertEqual(len(definitioner[n]), 1, n)
            self.assertIn("raise exception 'zeus_spärr: slugen för Zeus egen cell (project-zeus) ändras aldrig'", definitioner[n][0], n)
            self.assertIn(trigger, sql, n)
            self.assertIn("revoke all on function zeus_board_projects_cell_slug_guard() from public, anon, authenticated, service_role;", sql, n)
            self.assertIn("revoke truncate on board_projects, agent_tasks from anon, authenticated, service_role;", sql, n)
            # Installationsprovet ligger i det första blocket, före varje ändring.
            forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
            self.assertIsNotNone(forsta, n)
            self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", n + ": inget körs före spärren överst")
            self.assertIn(kontroll.format(nr=n[:3]), forsta.group(0), n)
            # Spärren installeras före varje funktion som läser cellen för att neka marknadsfas (230) eller cellundantaget (228).
            self.assertLess(sql.index(trigger), sql.index("create or replace function zeus_order_cellundantag") if n.startswith("228")
                            else sql.index("create or replace function zeus_steg_begar"), n)
        status = (MIGRATIONS / "STATUS.json").read_text(encoding="utf-8")
        self.assertNotIn("så driftordningen mellan dem är fri och den version som körs sist", status)
        self.assertIn("slugspärren zeus_board_projects_cell_slug_guard (funktion och trigger) med exakt samma kroppar", status)
        self.assertIn('sh "$DIR/ordning_228_230.sh"', (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))

    def test_mistral_follows_adr_001(self):
        """EU och växelns adress bara till Mistral. 228 (Tobias 2026-11-05): spärren för personuppgifter är borttagen
        för alla leverantörer, så personuppgifter_ok är true."""
        m = next(p for p in self.prov["leverantorer"] if p["id"] == "mistral")
        self.assertEqual((m["api"], m["region"], m["personuppgifter_ok"]), ("openai_chat", "eu", True))
        sql = (MIGRATIONS / "046_mistral.sql").read_text(encoding="utf-8")
        self.assertIn("'mistral', 'Mistral (EU)', 'openai_chat', 'eu', 'api_nyckel', false", sql)
        self.assertIn('"https://api.eu.mistral.ai/v1"', sql)
        self.assertNotRegex(sql, r"'mistral', '[^']*latest", "inga -latest-alias")
        self.assertNotIn("mistral-large-4", sql, "Preview-modeller används inte (ADR-001)")


class Installningar(unittest.TestCase):
    """Spec 0.10: varje styrande inställning ligger i databasen och har ett
    fält i Kommandobryggan; ingen ligger bara i kod eller env."""

    @classmethod
    def setUpClass(cls):
        cls.reg = load("installningar.json")
        cls.sql = migration_text()
        cls.html = SITES.read_text(encoding="utf-8")

    def test_every_setting_has_a_unique_field_and_a_database_source(self):
        ids = [i["id"] for i in self.reg["installningar"]]
        self.assertEqual(len(ids), len(set(ids)), "dubbla id:n")
        for i in self.reg["installningar"]:
            self.assertEqual(i["kommandobryggan"]["falt"], i["id"])
            self.assertTrue(i["kommandobryggan"]["vy"])
            self.assertIn(i["status"], (
                "i_drift", "migration 038", "migration 042", "migration 044", "migration 045", "migration 046",
                "migration 047", "migration 049", "migration 054", "migration 055", "migration 061", "migration 073",
                "migration 075", "migration 079", "migration 081", "migration 085", "migration 089", "migration 095",
                "migration 097", "migration 105", "migration 107", "migration 110", "migration 114", "migration 115",
                "migration 117", "migration 119", "migration 128", "migration 146", "migration 162", "migration 172",
                "migration 178", "migration 180", "migration 184", "migration 186", "migration 187", "migration 188",
                "migration 189", "migration 197", "migration 211", "migration 212", "migration 223", "migration 224",
                "migration 225", "migration 227", "migration 229", "migration 230", "migration 250", "migration 251",
                "migration 252", "migration 240", "migration 261", "migration 262", "migration 286", "migration 306",
                "migration 335", "migration 341", "migration 343", "migration 363", "migration 364", "migration 377",
                "migration 403", "migration 415", "migration 416", "migration 417", "migration 428", "migration 431", "migration 436",
                "migration 434", "migration 435", "migration 437", "migration 443", "migration 444", "migration 450", "migration 514", "migration 540",
            ))
            self.assertIn(i["sites"], ("byggd", "att_bygga"))
            k = i["kalla"]
            self.assertTrue("tabell" in k or "rpc" in k, i["id"])
            self.assertNotIn("env", k, f"{i['id']}: en styrande inställning får inte ligga i env (0.10)")

    def test_every_column_of_the_steering_tables_is_covered(self):
        for table in self.reg["styrande_tabeller"]:
            cols = table_columns(self.sql, table)
            self.assertTrue(cols, f"{table} hittades inte i migrationerna")
            covered = {c for i in self.reg["installningar"] if i["kalla"].get("tabell") == table
                       for c in i["kalla"].get("kolumner", [])}
            exempt = set(self.reg["ej_styrande_kolumner"][table])
            self.assertEqual(sorted(set(cols) - covered - exempt), [], f"{table}: kolumn utan fält i Kommandobryggan")
            self.assertEqual(sorted(covered - set(cols)), [], f"{table}: registret nämner kolumner som inte finns")

    def test_every_setting_key_in_the_database_is_registered(self):
        keys = [k for m in re.finditer(r"insert into zeus_installningar \([^)]*\) values(.*?);\n", self.sql, re.S)
                for k in re.findall(r"^\s*\('([a-z0-9_.]+)'", m.group(1), re.M)]
        registered = [i["kalla"]["nyckel"] for i in self.reg["installningar"] if "nyckel" in i["kalla"]]
        self.assertEqual(sorted(keys), sorted(registered))

    def test_every_steering_table_has_owner_guard_and_change_log(self):
        for table in self.reg["styrande_tabeller"]:
            self.assertRegex(self.sql, rf"after insert or update or delete on {table}\s+for each row execute function zeus_installning_logga",
                             f"{table} saknar ändringslogg")
            self.assertRegex(self.sql, rf"before insert or update or delete on {table}\s+for each row execute function zeus_\w+_guard",
                             f"{table} saknar spärr")
            undo = re.search(r"tillatna text\[\] := array\[([^\]]*)\]", self.sql, re.S)
            self.assertIn(f"'{table}'", undo.group(1), f"{table} kan inte ångras")

    def test_sites_fields_are_registered_and_built_fields_exist(self):
        used = set(re.findall(r'data-setting="([a-z0-9_.]+)"', self.html))
        ids = {i["id"] for i in self.reg["installningar"]}
        self.assertEqual(sorted(used - ids), [], "Kommandobryggan har fält som inte finns i registret")
        built = {i["id"] for i in self.reg["installningar"] if i["sites"] == "byggd"}
        self.assertEqual(sorted(built - used), [], "registret säger byggd men fältet saknas i Kommandobryggan")
        self.assertEqual(sorted(used - built), [], "fältet finns i Kommandobryggan: sätt sites=byggd i registret")

    def test_edge_function_has_no_steering_values_in_code_or_env(self):
        allowed = set(self.reg["infrastruktur_env"]["supabase/functions/vaxel"])
        for f in VAXEL.glob("*.ts"):
            if f.name.endswith("_test.ts"):
                continue
            src = f.read_text(encoding="utf-8")
            self.assertEqual(sorted(set(re.findall(r'Deno\.env\.get\("([A-Z_]+)"\)', src)) - allowed), [], f.name)
            self.assertNotIn("TILLATNA_ARBETSYTOR", src, "arbetsytor som får använda växeln ligger i zeus_workspaces.vaxel_pa")

    def test_worker_env_is_infrastructure_or_a_known_deviation_with_a_plan(self):
        src = (REPO / "worker_v1_2.py").read_text(encoding="utf-8")
        names = set(re.findall(r'os\.(?:environ\.get|getenv)\("([A-Z_]+)"', src))
        allowed = set(self.reg["infrastruktur_env"]["worker_v1_2.py"])
        known = {a["env"] for a in self.reg["kanda_avvikelser"] if a["var"] == "worker_v1_2.py"}
        self.assertEqual(sorted(names - allowed - known), [], "ny styrande env-variabel: lägg den i databasen (0.10)")
        self.assertEqual(sorted(known - names), [], "avvikelsen är åtgärdad: ta bort den ur registret")
        for a in self.reg["kanda_avvikelser"]:
            self.assertTrue(a["plan"])


class Rattigheter(unittest.TestCase):
    """Rättigheter på databasfunktioner (fel upptäckt 2026-10-11: 034 gav
    växelns tokenfunktioner till anon och authenticated och tog aldrig bort
    PUBLIC, och rättelsen i 036 var aldrig körd).

    Testet räknar fram rättigheterna i drift genom att gå igenom
    migrationerna i ordning: en ny funktion får PUBLIC samt Supabase
    standardrätt (anon, authenticated, service_role), och grant/revoke
    ändrar sedan. Bara migrationer som är körda räknas
    (supabase/migrations/STATUS.json; alla före 033 är körda). En ej körd
    migration prövas ovanpå driften, som om den kördes härnäst."""

    BROWSER = {"public", "anon", "authenticated"}
    STMT = re.compile(
        r"create\s+or\s+replace\s+function\s+(?:public\.)?(?P<create>\w+)\s*\((?P<head>.*?)\$\$(?P<body>.*?)\$\$"
        r"|(?P<op>grant|revoke)\s+(?:execute|all)(?:\s+privileges)?\s+on\s+function\s+(?:public\.)?(?P<fn>\w+)\s*\([^)]*\)\s+(?:to|from)\s+(?P<roles>[^;]+);",
        re.S | re.I)

    @classmethod
    def setUpClass(cls):
        # STATUS.json plus de väntande filerna i supabase/migrations/vantar (scripts/migrationsstatus.py).
        import sys
        sys.path.insert(0, str(REPO / "scripts"))
        import migrationsstatus
        status = migrationsstatus.las(REPO)
        cls.vantar = migrationsstatus.vantande_filer(REPO)
        cls.i_drift = set(status["i_drift"])
        cls.ej_i_drift = set(status["ej_i_drift"])
        # Avskrivna (Tobias 2026-12-18): filerna ligger kvar men installeras aldrig.
        cls.avskrivna = set(status.get("avskrivna") or [])
        cls.files = {p.name[:3]: p.read_text(encoding="utf-8") for p in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql"))}

    @classmethod
    def _apply(cls, text, acl, info):
        for m in cls.STMT.finditer(text):
            if m.group("create"):
                name = m.group("create")
                acl.setdefault(name, {"public", "anon", "authenticated", "service_role"})
                info[name] = {
                    "definer": bool(re.search(r"security\s+definer", m.group("head"), re.I)),
                    "vault": "decrypted_secret" in m.group("body"),
                }
            else:
                name = m.group("fn")
                roles = {r.strip().lower() for r in m.group("roles").split(",")}
                cur = acl.setdefault(name, set())
                if m.group("op").lower() == "grant":
                    cur |= roles
                else:
                    cur -= roles

    def _live(self):
        acl, info = {}, {}
        for num, text in self.files.items():
            if num < "033" or num in self.i_drift:
                self._apply(text, acl, info)
        return acl, info

    def _scenarios(self):
        """Driften som den är, och driften plus varje ej körd migration."""
        yield "drift", self._live()
        for num in sorted(self.ej_i_drift):
            acl, info = self._live()
            self._apply(self.files[num], acl, info)
            yield f"drift+{num}", (acl, info)

    @staticmethod
    def _sensitive(name, meta):
        return meta["vault"] or name.startswith(("zeus_vaxel_", "zeus_edge_")) or name.endswith("_guard")

    def test_every_migration_from_033_has_a_status(self):
        unknown = sorted(n for n in self.files if n >= "033" and n not in self.i_drift | self.ej_i_drift | self.avskrivna)
        self.assertEqual(unknown, [], "migration saknas i supabase/migrations/STATUS.json och i supabase/migrations/vantar")

    def test_avskrivna_star_inte_i_nagon_annan_lista(self):
        """En avskriven migration är varken i drift eller väntande, och har en egen fil."""
        self.assertEqual(sorted(self.avskrivna & (self.i_drift | self.ej_i_drift)), [])
        self.assertEqual(sorted(n for n in self.avskrivna if n not in self.files), [])
        self.assertEqual(sorted(n for n in self.avskrivna if n in self.vantar), [])

    def test_varje_vantande_fil_har_sin_migration(self):
        """supabase/migrations/vantar/NNN.json bara för ett nummer som har filen NNN_*.sql."""
        self.assertEqual(sorted(n for n in self.vantar if n not in self.files), [])

    def test_secret_vaxel_and_guard_functions_closed_for_browser_roles(self):
        """Ingen funktion som läser hemligheter, ingen zeus_vaxel_*/zeus_edge_*
        och ingen guard-funktion får kunna köras av anon eller authenticated."""
        for label, (acl, info) in self._scenarios():
            open_ = sorted(f"{n}: {sorted(acl[n] & self.BROWSER)}" for n, meta in info.items()
                           if self._sensitive(n, meta) and acl[n] & self.BROWSER)
            self.assertEqual(open_, [], f"{label}: känslig funktion öppen för webbläsarens roller")

    def test_the_known_sensitive_functions_are_covered(self):
        """Skydd mot att testet tyst slutar hitta funktionerna."""
        acl, info = self._live()
        for name in ("zeus_vaxel_read_secret", "zeus_vaxel_read_secret_for_check", "zeus_vaxel_reserve",
                     "zeus_workspaces_guard", "zeus_secret_tables_guard"):
            self.assertIn(name, info)
            self.assertTrue(self._sensitive(name, info[name]), name)
        self.assertTrue(info["zeus_vaxel_read_secret"]["vault"])

    def test_security_definer_functions_not_open_to_public(self):
        for label, (acl, info) in self._scenarios():
            open_ = sorted(n for n, meta in info.items() if meta["definer"] and "public" in acl[n])
            self.assertEqual(open_, [], f"{label}: SECURITY DEFINER-funktion öppen för PUBLIC")

    def test_board_trigger_acl_migrations_close_fresh_branch_defaults(self):
        """152 stänger/grantar explicit; 153 bevarar 146:s striktare budget-ACL."""
        names = {
            "enforce_active_project_cap",
            "enforce_board_dispatch_cap",
            "enforce_budget_caps",
            "enforce_request_answer",
            "sync_project_phase",
        }
        default_roles = self.BROWSER | {"service_role"}
        acl = {name: set(default_roles) for name in names}
        info = {name: {"definer": True, "vault": False} for name in names}

        self._apply(self.files["152"], acl, info)
        for name in names:
            self.assertEqual(acl[name] & self.BROWSER, set(), f"152 revoke: {name}")
            self.assertIn("service_role", acl[name], f"152 grant: {name}")

        # Bevisa att 152 innehåller explicita grants, inte bara råkar bevara
        # Supabase-grenens service_role-standard.
        no_service_default = {name: set() for name in names}
        self._apply(self.files["152"], no_service_default, info)
        for name in names:
            self.assertIn("service_role", no_service_default[name], f"152 explicit grant: {name}")

        self._apply(self.files["153"], acl, info)
        self.assertNotIn("service_role", acl["enforce_budget_caps"])
        for name in names - {"enforce_budget_caps"}:
            self.assertIn("service_role", acl[name], name)


class Moduler(unittest.TestCase):
    """Funktionsmoduler (docs/PLAN.md, fas 1): samma kontrakt i alla arbetsytor,
    och samma moduler och operationer i databasen (045)."""

    @classmethod
    def setUpClass(cls):
        cls.files = sorted((CONTRACTS / "moduler").glob("*.json"))
        cls.moduler = [json.loads(p.read_text(encoding="utf-8")) for p in cls.files if p.name != "modul.schema.json"]
        cls.sql = (MIGRATIONS / "045_moduler_efterfragebevis.sql").read_text(encoding="utf-8")

    def test_the_five_phase_one_modules(self):
        self.assertEqual(sorted(m["modul"] for m in self.moduler), ["affiliate", "analys", "betalning", "epost", "notiser"])
        for p in self.files:
            if p.name != "modul.schema.json":
                self.assertEqual(p.stem, json.loads(p.read_text(encoding="utf-8"))["modul"])

    @unittest.skipIf(jsonschema is None, "jsonschema saknas (installeras i Actions)")
    def test_every_module_follows_the_schema(self):
        schema = load("moduler/modul.schema.json")
        for m in self.moduler:
            errors = list(jsonschema.Draft202012Validator(schema).iter_errors(m))
            self.assertEqual(errors, [], f"{m['modul']}: {errors[:1]}")

    def test_risk_rules(self):
        for m in self.moduler:
            ids = [o["id"] for o in m["operationer"]]
            self.assertEqual(len(ids), len(set(ids)), m["modul"])
            for o in m["operationer"]:
                where = f"{m['modul']}.{o['id']}"
                self.assertIn(o["riskklass"], ("A", "B", "C"), f"{where}: klass D får aldrig vara en operation")
                if o["sidoeffekt"]:
                    self.assertTrue(o["idempotensnyckel"], f"{where}: sidoeffekt utan idempotensnyckel")
                if o["riskklass"] == "C":
                    self.assertEqual(o["kraver"], "beslutskort", f"{where}: klass C kräver beslutskort")
                if o["riskklass"] == "A":
                    self.assertFalse(o["sidoeffekt"], f"{where}: klass A är bara läsning")
            for e in m["ej_tillatet"]:
                self.assertEqual(e["riskklass"], "D")
                self.assertNotIn(e["id"], ids)

    def test_affiliate_is_off_from_start_and_only_affiliate(self):
        """Tobias beslut 2026-10-12: Affiliate har ett kontrakt men är avstängt."""
        self.assertEqual([m["modul"] for m in self.moduler if m["avstangd_fran_start"]], ["affiliate"])

    def test_key_types_are_known(self):
        kinds = re.search(r"zeus_secrets_kind_check\s+check \(kind in \(([^)]*)\)\)",
                          (MIGRATIONS / "038_leverantorer_installningar.sql").read_text(encoding="utf-8"), re.S)
        known = set(re.findall(r"'(\w+)'", kinds.group(1)))
        for m in self.moduler:
            for a in m["adaptrar"]:
                if a["nyckeltyp"] is not None:
                    self.assertIn(a["nyckeltyp"], known, f"{m['modul']}/{a['id']}: okänd nyckeltyp")

    def test_database_has_the_same_modules_and_operations(self):
        mod = re.search(r"insert into zeus_moduler \([^)]*\) values(.*?);\n", self.sql, re.S).group(1)
        rows = {r[0]: (r[1], int(r[2]), re.findall(r"'(\w+)'", r[3]), r[4] == "true", re.findall(r"'(\w+)'", r[5]))
                for r in re.findall(r"\('(\w+)', '([^']+)', (\d+), array\[([^\]]*)\], (true|false), array\[([^\]]*)\]", mod)}
        for m in self.moduler:
            self.assertEqual(rows.pop(m["modul"]),
                             (m["namn"], m["fas"], [a["id"] for a in m["adaptrar"]], m["avstangd_fran_start"],
                              [e["id"] for e in m["ej_tillatet"]]), m["modul"])
        self.assertEqual(rows, {}, "045 har moduler som saknar kontrakt")
        ops = re.search(r"insert into zeus_modul_operationer \([^)]*\) values(.*?);\n", self.sql, re.S).group(1)
        db = sorted(re.findall(r"\('(\w+)', '(\w+)', '([ABC])', (true|false), '(\w+)'\)", ops))
        contract = sorted((m["modul"], o["id"], o["riskklass"], str(o["sidoeffekt"]).lower(), o["kraver"])
                          for m in self.moduler for o in m["operationer"])
        self.assertEqual(db, contract)


class Radet(unittest.TestCase):
    """Rådet (049): ägarens skills som experter och Domaren som ger utlåtandet.
    Katalogen i databasen har exakt samma text som contracts/rad/skills/."""

    @classmethod
    def setUpClass(cls):
        cls.files = sorted((CONTRACTS / "rad" / "skills").glob("*.json"))
        cls.skills = [json.loads(p.read_text(encoding="utf-8")) for p in cls.files]
        cls.sql = "\n".join(p.read_text(encoding="utf-8") for p in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")))

    @unittest.skipIf(jsonschema is None, "jsonschema saknas (installeras i Actions)")
    def test_every_skill_follows_the_schema(self):
        schema = load("rad/skill.schema.json")
        for s in self.skills:
            errors = list(jsonschema.Draft202012Validator(schema).iter_errors(s))
            self.assertEqual(errors, [], f"{s['id']}: {errors[:1]}")

    def test_file_name_checksum_and_one_judge(self):
        for p, s in zip(self.files, self.skills):
            self.assertEqual(p.stem, s["id"])
            self.assertEqual(s["sha"], hashlib.sha256(s["text"].encode("utf-8")).hexdigest(), s["id"])
            self.assertLessEqual(len(s["text"]), 20000, s["id"])
        self.assertEqual([s["id"] for s in self.skills if s["roll"] == "domare"], ["domaren"])

    def test_database_has_the_same_text(self):
        tags = re.findall(r"\$skill_(\w+)\$(.*?)\$skill_\1\$", self.sql, re.S)
        db = {}
        for tag, text in tags:
            db[tag] = text
        for s in self.skills:
            tag = s["id"].replace("-", "_")
            self.assertIn(tag, db, f"{s['id']} saknas i migrationerna")
            self.assertEqual(db.pop(tag), s["text"], f"{s['id']}: texten i migrationen skiljer sig")
        self.assertEqual(db, {}, "en skill finns i migrationerna men inte i contracts/rad/skills/")

    def test_texts_stay_inside_the_rules(self):
        """Inga hemligheter och inga andra projekt än Tobias egna (isoleringen i spec 3)."""
        for s in self.skills:
            text = s["text"]
            self.assertIsNone(re.search(r"(?i)roblox|nightfall", text), s["id"])
            self.assertIsNone(re.search(r"sk-ant-|sb_secret_|-----BEGIN [A-Z ]*PRIVATE KEY|eyJhbGciOi", text), s["id"])

    def test_console_cannot_read_the_text_or_start_without_the_rpc(self):
        access = load("sites-access.json")
        self.assertIn("zeus_rad_starta", access["rpc"])
        self.assertNotIn("zeus_rad_skills", access["tables"])
        self.assertNotIn("zeus_rad", access["tables"])
        self.assertIn("zeus_rad_katalog", access["tables"])
        self.assertIn("zeus_rad_status", access["tables"])
        self.assertIn("zeus_rad_infor_schema", access["rpc"])

    def test_nothing_starts_a_council_on_its_own(self):
        """Tobias 2026-10-12: rådet körs bara när han klickar."""
        rad = (MIGRATIONS / "049_radet.sql").read_text(encoding="utf-8")
        self.assertIsNone(re.search(r"create\s+or\s+replace\s+function\s+(?:public\.)?dispatch_due_schedules", rad, re.I))
        self.assertNotIn("cron.schedule", rad)
        grant = re.search(r"grant select \(([^)]*)\) on zeus_rad_skills to authenticated", self.sql)
        self.assertIsNotNone(grant)
        self.assertNotIn("text", [c.strip() for c in grant.group(1).split(",")])


class Instruktionsfilerna(unittest.TestCase):
    """Filerna som molnexekveraren läser (granskningen B3, 2026-10-12): korta
    nog och bara om Zeus (isoleringen i spec 3)."""

    FILER = ("docs/SAMARBETE.md", "CLAUDE.md", "docs/LESSONS.md", "docs/LESSONS-LOGG.md",
             "docs/ROADMAP.md", "docs/TODO.md")
    # docs/BOARD_OS.md ligger sedan 2026-12-10 i Carneteg/Zeus-private (Tobias beslut) och prövas inte här.

    def test_samarbete_is_well_below_the_cloud_limit(self):
        size = len((REPO / "docs" / "SAMARBETE.md").read_text(encoding="utf-8"))
        self.assertLess(size, 60000, "SAMARBETE.md är för lång: flytta hela dagar till docs/samarbete/arkiv/ i Carneteg/Zeus-private")

    def test_bindande_regler_ar_korta(self):
        size = len((REPO / "docs" / "LESSONS.md").read_text(encoding="utf-8"))
        self.assertLessEqual(size, 10000, "LESSONS.md är för lång: skriv lärdomen i docs/LESSONS-LOGG.md")

    def test_no_notes_from_other_projects(self):
        for rel in self.FILER:
            text = (REPO / rel).read_text(encoding="utf-8")
            hits = re.findall(r"(?i)\b(roblox|nightfall|rojo|luau)\b", text)
            self.assertEqual(hits, [], f"{rel} nämner ett annat projekt; flytta det till archive/andra-projekt/")


class PermanentSamordningskontrakt(unittest.TestCase):
    """Ägarbeslut 2026-10-26: alla agenter använder samma testade arbetsloop."""

    SAMORDNING = tuple(f"SAMORDNING-{nr}" for nr in range(1, 9))
    MODELLRUTT = tuple(f"MODELLRUTT-{nr}" for nr in range(1, 8))

    @classmethod
    def setUpClass(cls):
        cls.agents = (REPO / "AGENTS.md").read_text(encoding="utf-8")
        cls.claude = (REPO / "CLAUDE.md").read_text(encoding="utf-8")
        cls.policy = (REPO / "docs" / "SAMARBETE.md").read_text(encoding="utf-8")
        cls.skill = (REPO / ".claude" / "skills" / "agent-samordning" / "SKILL.md").read_text(encoding="utf-8")

    def test_every_entrypoint_binds_the_shared_contract(self):
        for name, text in (("AGENTS", self.agents), ("CLAUDE", self.claude),
                           ("skill", self.skill)):
            with self.subTest(name=name):
                self.assertIn("docs/SAMARBETE.md", text)
                self.assertIn("SAMORDNING-1", text)
                self.assertIn("MODELLRUTT-1", text)

    def test_all_coordination_and_routing_rules_are_present_once(self):
        for rule in self.SAMORDNING + self.MODELLRUTT:
            with self.subTest(rule=rule):
                self.assertEqual(self.policy.count(f"**{rule}**"), 1)

    def test_model_pool_and_selection_factors_are_explicit(self):
        for provider in ("OpenAI/ChatGPT", "Claude", "Google Gemini", "Mistral", "Kimi/Moonshot"):
            self.assertIn(provider, self.policy)
        for factor in ("förmågematch", "sannolik lösning", "kostnad", "svarstid", "risk"):
            self.assertIn(factor, self.policy)
        for gate in ("anropsväg", "prissnapshot", "budgetreservation", "återrapporteringskanal"):
            self.assertIn(gate, self.policy)

    def test_builder_reviewer_and_failure_rules_are_fail_closed(self):
        combined = self.policy + "\n" + self.skill
        self.assertIn("separat byggare och reviewer", combined)
        self.assertIn("exakt sluthead", combined)
        self.assertIn("Ingen blind rerun", combined)

    def test_coordination_semantics_are_explicit(self):
        required = (
            "exakt en namngiven skrivägare",
            "mottagningskvittens och faktisk aktivitet",
            "Projektledaren verifierar beviset",
            "delar projektledaren direkt ut nästa oblockerade uppgift",
            "Codex/ChatGPT eller Claude",
            "gröna obligatoriska kontroller på exakt sluthead",
            "Ingen blind rerun",
        )
        for phrase in required:
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, self.policy)

    def test_availability_requires_all_gates_together(self):
        row = next(line for line in self.policy.splitlines()
                   if "**MODELLRUTT-1**" in line)
        for gate in ("anropsväg", "prissnapshot", "budgetreservation",
                     "0-kostnadsbevis", "återrapporteringskanal", "tillsammans"):
            with self.subTest(gate=gate):
                self.assertIn(gate, row)
        self.assertNotIn(" eller budgetreservation", row)


class Versionsgrinden(unittest.TestCase):
    """143 (docs/TILLAGG-KONTRAKT.md 7.3): ingen slutgrind har en överlagring utan p_kravbindning,
    och de versionsfria PC-signaturerna tas bort i 143."""

    GRINDAR = ("zeus_projekt_klar", "zeus_projekt_kvitto")

    def test_143_drops_the_versionless_signatures(self):
        sql = (MIGRATIONS / "143_projekt_tillagg.sql").read_text(encoding="utf-8")
        self.assertIn("drop function zeus_projekt_kvitto(uuid, text, text[]);", sql)
        self.assertIn("drop function zeus_projekt_klar(uuid, text);", sql)

    def test_no_final_gate_without_p_kravbindning_from_143_on(self):
        for f in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")):
            if f.name[:3] < "143":
                continue
            sql = f.read_text(encoding="utf-8")
            for namn in self.GRINDAR:
                for m in re.finditer(r"(?i)create\s+or\s+replace\s+function\s+(?:public\.)?" + namn + r"\s*\(([^)]*)\)", sql):
                    self.assertIn("p_kravbindning", m.group(1), f"{f.name}: {namn} utan p_kravbindning")

    def test_the_ci_order_matches_production_for_143(self):
        # 145 låg i drift före 143; selftest.sh kör 143 direkt efter 145 (raden "körs efter").
        first = (MIGRATIONS / "143_projekt_tillagg.sql").read_text(encoding="utf-8").splitlines()[0]
        self.assertEqual(first, "-- körs efter: 145")
        self.assertIn("körs efter", (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8"))



class JevTypadeBeslut247(unittest.TestCase):
    """247 (Tobias 2026-11-06, Jev-profilen): Jev bara i klassen typat_beslut, i databasen, i växeln och i reglerna."""

    @classmethod
    def setUpClass(cls):
        cls.sql247 = (MIGRATIONS / "247_jev_typade_beslut.sql").read_text(encoding="utf-8")
        cls.files = sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql"))

    @staticmethod
    def _utan_funktioner(sql):
        """Satser som körs vid installationen: funktionskroppar (självtestens prov) bort, do-block kvar."""
        sql = re.sub(r"(?is)create\s+(?:or\s+replace\s+)?function\b.*?(\$\w*\$).*?\1", "", sql)
        return "\n".join(r for r in sql.splitlines() if not r.lstrip().startswith("--"))

    def test_jev_bara_i_typat_beslut_i_varje_migrations_routning_och_las(self):
        funna = []
        for f in self.files:
            sql = self._utan_funktioner(f.read_text(encoding="utf-8"))
            # Rader som ('klass', [ordning,] 'jev', ...) i values-listor och do-block.
            klasser = {"klassa", "sammanfatta", "skriva", "koda-liten", "koda-stor", "granska", "research", "bild/media",
                       "las-stor", "topp", "typat_beslut"}
            for klass in re.findall(r"'([a-z/_-]+)'\s*,\s*(?:\d+\s*,\s*)?'jev'\s*,", sql):
                if klass in klasser:
                    funna.append((f.name, klass))
            # insert into zeus_routing/zeus_model_locks ... select ... 'jev' ...
            for stmt in re.findall(r"(?is)insert\s+into\s+zeus_(?:routing|model_locks)\b[^;]*;", sql):
                if "'jev'" in stmt:
                    self.assertIn("'typat_beslut'", stmt, f"{f.name}: jev utanför typat_beslut: {stmt[:200]}")
        self.assertIn(("247_jev_typade_beslut.sql", "typat_beslut"), funna)
        self.assertEqual(sorted({k for _, k in funna}), ["typat_beslut"], funna)
        self.assertIn("select 'typat_beslut', 1, 'jev', 'jev-1.13.0', '{}'::text[]\nwhere not exists (select 1 from zeus_routing where klass = 'typat_beslut');",
                      self.sql247)

    def test_spärren_och_ordningen_i_247(self):
        sql = self.sql247
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertNotRegex(sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        for krav in ("247 kräver 114", "247 kräver 223", "247 kräver 244", "jev står redan i en annan klass"):
            self.assertIn(krav, forsta.group(0))
        for tabell in ("zeus_routing", "zeus_model_locks", "zeus_vaxel_log"):
            self.assertRegex(sql, rf"create trigger zeus_\w+_jev_typat_beslut before insert or update on {tabell}\s+for each row"
                                  rf"(?: when \(new\.status is distinct from 'hoppad'\))? execute function zeus_jev_typat_beslut_guard\(\);")
        self.assertIn("revoke all on function zeus_jev_typat_beslut_guard() from public, anon, authenticated, service_role;", sql)
        self.assertIn("revoke all on function zeus_selftest_jev_247() from public, anon, authenticated, service_role;", sql)
        self.assertIn("raise exception 'zeus_spärr: jev används bara i klassen typat_beslut (247)';", sql)
        self.assertIn("raise exception 'zeus_spärr: typat_beslut kräver ett beslutsschema (247)';", sql)
        self.assertIn("set max = 200, standard = '200', varde = '200'", sql)
        satser = self._utan_funktioner(sql)
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b", "inga drop eller delete")
        self.assertNotRegex(satser, r"(?i)update\s+zeus_providers\s+set\s+aktiv", "247 aktiverar inte leverantören")
        self.assertNotRegex(satser, r"(?i)zeus_secrets", "247 rör inga nycklar")
        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/jev_typat_beslut_247.sql"', sh)
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("247", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 244", status["driftordning"]["247"])
        self.assertIn("migrationen först, sedan växeln", status["driftordning"]["247"])

    def test_vaxeln_routar_jev_bara_i_typat_beslut(self):
        contract = (VAXEL / "contract.ts").read_text(encoding="utf-8")
        self.assertIn('"las-stor", "typat_beslut",', contract)
        oppna = re.search(r"export const OPENAI_FORMAT = \[([^\]]*)\]", contract).group(1)
        self.assertNotIn('"jev"', oppna)
        jev = (VAXEL / "jev.ts").read_text(encoding="utf-8")
        self.assertIn('export const JEV_KLASS = "typat_beslut";', jev)
        self.assertIn('export const JEV_URL = "https://api.typesafe.ai/v1/systemone";', jev)
        self.assertIn("if (provider === JEV_LEVERANTOR && klass !== JEV_KLASS)", jev)
        self.assertIn("if (klass === JEV_KLASS && provider !== JEV_LEVERANTOR)", jev)
        index = (VAXEL / "index.ts").read_text(encoding="utf-8")
        hinder = index.index("const klassHinder = jevKlassHinder(r.klass, route.provider);")
        self.assertLess(hinder, index.index("const reason = kaskadSkip("), "klassregeln prövas före allt annat i kaskaden")
        self.assertIn("payload = jevBody(route.model, jevKontext, jevSchema!);", index)
        # Inga andra ställen i växelns kod nämner jev som sträng (allt går genom jev.ts:s konstanter).
        for f in ("core.ts", "index.ts", "availability.ts"):
            kod = "\n".join(r for r in (VAXEL / f).read_text(encoding="utf-8").splitlines() if not r.lstrip().startswith(("//", "*")))
            self.assertLessEqual(len(re.findall(r'"jev"', kod)), 3 if f == "availability.ts" else 0, f)
        schema = load("vaxel/request.schema.json")
        self.assertIn("typat_beslut", schema["properties"]["klass"]["enum"])
        villkor = schema["allOf"][0]
        self.assertEqual(villkor["if"]["properties"]["klass"]["const"], "typat_beslut")
        self.assertEqual(villkor["then"]["properties"]["request"]["required"], ["beslutsschema"])
        self.assertEqual(villkor["else"]["properties"]["request"]["not"]["required"], ["beslutsschema"])
        self.assertNotIn("typat_beslut", load("uppdrag/uppdrag.v1.schema.json")["properties"]["klass"]["enum"],
                         "typat_beslut är ingen uppdragsklass: Jev validerar aldrig uppdrag")
        if jsonschema:
            bas = {"contract_version": 2, "workspace": "zeus", "trace_id": "trace-247-x", "prompt_version": "t", "exekverare": "test",
                   "request": {"max_tokens": 10, "messages": [{"role": "user", "content": "x"}]}}
            v = jsonschema.Draft202012Validator(schema)
            self.assertTrue(list(v.iter_errors({**bas, "klass": "typat_beslut"})), "typat_beslut utan schema godtogs")
            self.assertTrue(list(v.iter_errors({**bas, "klass": "koda-liten", "request": {**bas["request"], "beslutsschema": {}}})))
            self.assertEqual(list(v.iter_errors({**bas, "klass": "typat_beslut", "request": {**bas["request"], "beslutsschema": {"type": "object"}}})), [])

    def test_styrkontraktets_undantag_for_jev_ar_smalt_och_syns_i_loggen(self):
        """Granskningen av 247 (P2-b): Jev får aldrig styrkontraktet. Undantaget står uttryckligen bredvid kontraktet
        (governance.v1.json och dess sha256 är oförändrade), gäller bara jev i typat_beslut, och raden i växelns logg
        bär undantaget i stället för stämpeln."""
        kontrakt = (CONTRACTS / "zeus" / "governance.v1.json").read_bytes()
        undantag = load("zeus/governance.undantag.v1.json")
        self.assertEqual(undantag["styrkontrakt"], {"version": json.loads(kontrakt)["governance_version"],
                                                    "sha256": hashlib.sha256(kontrakt).hexdigest()})
        self.assertEqual(len(undantag["undantag"]), 1, "bara ett undantag")
        u = undantag["undantag"][0]
        self.assertEqual((u["id"], u["provider"], u["klass"], u["regel"], u["styrkontraktet_levereras"], u["migration"]),
                         ("jev_typat_beslut", "jev", "typat_beslut", "models.must_receive_governance_contract", False, "247"))
        self.assertIn("Tobias Jev-profil 2026-11-06", u["beslut"])
        self.assertIn('"580 skriv in undantaget"', u["beslut"])
        self.assertIn(u["regel"].split(".")[1], json.loads(kontrakt)["models"])
        self.assertEqual(u["loggrad"], {"tabell": "zeus_vaxel_log", "styrkontrakt_undantag": "jev_typat_beslut",
                                        "styrkontrakt_version": None, "styrkontrakt_sha256": None})
        sql = self.sql247
        self.assertIn("""alter table zeus_vaxel_log add constraint zeus_vaxel_log_styrkontrakt_undantag_check
  check ((styrkontrakt_undantag is not null) = (provider = 'jev' and klass = 'typat_beslut')
         and (styrkontrakt_undantag is null
              or (styrkontrakt_undantag = 'jev_typat_beslut'
                  and styrkontrakt_version is null and styrkontrakt_sha256 is null)));""", sql)
        vakt = re.search(r"create or replace function public\.zeus_vaxel_styrkontrakt_guard\(\).*?end \$\$;", sql, re.S).group(0)
        self.assertIn("if new.styrkontrakt_undantag = 'jev_typat_beslut' and new.provider = 'jev' and new.klass = 'typat_beslut'\n"
                      "     and new.styrkontrakt_version is null and new.styrkontrakt_sha256 is null then\n"
                      "    if new.task_id is not null and not exists (", vakt)
        # Uppdraget bakom en undantagen rad prövas (granskningen av 247, P3): det ska bära växelns styrkontrakt.
        gren = vakt.split("if new.task_id is not null and not exists (", 1)[1].split("    return new;\n  end if;", 1)[0]
        self.assertIn("('zeus-governance-v2'::text, '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'::text)", gren)
        self.assertIn("raise exception 'vaxel_spärr: uppdraget bakom Jevs undantag saknar växelns styrkontrakt (247)';", gren)
        # Resten är 169:s vakt ordagrant (v2-bunden).
        v169 = re.search(r"create or replace function public\.zeus_vaxel_styrkontrakt_guard\(\).*?end \$\$;",
                         (MIGRATIONS / "169_retire_kain.sql").read_text(encoding="utf-8"), re.S).group(0)
        borttaget = re.sub(r"  -- 247:.*?    return new;\n  end if;\n", "", vakt, count=1, flags=re.S)
        self.assertEqual(borttaget, v169)
        self.assertIn("revoke all on function public.zeus_vaxel_styrkontrakt_guard() from public, anon, authenticated, service_role;", sql)
        self.assertIn("247 kräver 163 och 169", re.search(r"^do (\$\w*\$).*?^end \1;", sql, re.S | re.M).group(0))
        # Växeln: undantaget bara för jev i typat_beslut, alla andra rader stämplas.
        jev = (VAXEL / "jev.ts").read_text(encoding="utf-8")
        self.assertIn('export const JEV_STYRKONTRAKT_UNDANTAG = "jev_typat_beslut";', jev)
        self.assertIn("return klass === JEV_KLASS && provider === JEV_LEVERANTOR\n"
                      "    ? { styrkontrakt_version: null, styrkontrakt_sha256: null, styrkontrakt_undantag: JEV_STYRKONTRAKT_UNDANTAG }\n"
                      "    : { styrkontrakt_version: version, styrkontrakt_sha256: sha256 };", jev)
        index = (VAXEL / "index.ts").read_text(encoding="utf-8")
        self.assertEqual(index.count("...base, ...styr(route),"), 2)
        self.assertNotRegex(index.split("const base = ", 1)[1].split("};", 1)[0], r"styrkontrakt")
        prova = (REPO / "supabase" / "functions" / "jev-prova" / "handler.ts").read_text(encoding="utf-8")
        self.assertIn("styrkontrakt_undantag: 'jev_typat_beslut'", prova)
        self.assertNotIn("styrkontrakt_version", prova)

    def test_jev_storleken_provas_fore_reservationen(self):
        """Granskningen av 247 (P2-a): ett godtaget anrop kan inte ge usage över växelns tak."""
        jev = (VAXEL / "jev.ts").read_text(encoding="utf-8")
        self.assertIn("export const JEV_MAX_TOKENS = JEV_MAX_INDATA_BYTE + JEV_OVERHEAD_TOKENS;", jev)
        index = (VAXEL / "index.ts").read_text(encoding="utf-8")
        self.assertLess(index.index("const stor = jevStorlekHinder(st.state, s);"), index.index("const rad = await insertLogRow({"))
        self.assertIn("typat ? jevReservationSek(price!)", index)

    def test_modellroller_dokumenterar_jev_och_aldrig_reglerna(self):
        doc = (REPO / "docs" / "specs" / "MODELLROLLER.md").read_text(encoding="utf-8")
        avsnitt = re.search(r"^## 4c\. Jev.*?(?=^## )", doc, re.S | re.M)
        self.assertIsNotNone(avsnitt, "MODELLROLLER.md saknar avsnittet om Jev")
        text = avsnitt.group(0)
        for fras in ("typat_beslut", "ALDRIG", "validerar inte uppdrag", "granskar inte andra agenters utdata",
                     "uppdrag.v1.schema.json", "skriver ingen källkod", "refaktorerar inga repofiler", "bygger ingen applogik",
                     "externt API", "dataklassning", "jev.prov_per_dygn", "zeus_jev_typat_beslut_guard"):
            self.assertIn(fras, text, fras)
        prov = (REPO / "docs" / "jev" / "PROVPLAN.md").read_text(encoding="utf-8")
        self.assertIn("247", prov)


class KostnadOchMiljofel249(unittest.TestCase):
    """249: en orders kostnad är summan av alla försök, och miljöfel räknas inte mot modellen."""

    @classmethod
    def setUpClass(cls):
        cls.sql = (MIGRATIONS / "249_kostnad_och_miljofel.sql").read_text(encoding="utf-8")

    def kropp(self, signatur):
        m = re.search(r"create or replace function " + re.escape(signatur) + r".*?\$\$(.*?)\$\$;", self.sql, re.S)
        self.assertIsNotNone(m, signatur)
        return m.group(1)

    def test_sparren_overst_och_inget_fore(self):
        forsta = re.search(r"^do (\$\w*\$).*?^end \1;", self.sql, re.S | re.M)
        self.assertIsNotNone(forsta)
        self.assertIn("raise exception '249 kräver 185, 187, 189, 203, 216 och 229", forsta.group(0))
        self.assertNotRegex(self.sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")

    def test_kostnaden_ar_summan_av_forsoken(self):
        summa = self.kropp("zeus_byggorder_forsok_kostnad(p_order uuid)")
        self.assertIn("sum(f.kostnad_sek)", summa)
        self.assertIn("not f.testfall", summa)
        trigger = self.kropp("zeus_forsok_byggorder_kostnad()")
        self.assertIn("coalesce(kostnad_sek, 0) < v_summa", trigger, "kostnaden sjunker aldrig")
        self.assertNotIn("uppdaterad_at", trigger, "stoppvakten läser uppdaterad_at")
        self.assertIn("after insert or update of kostnad_sek, order_id on zeus_forsok", self.sql)
        inl = self.kropp("zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric)")
        self.assertIn("zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek", inl)
        self.assertIn("grant execute on function zeus_byggorder_inlamnad(uuid, numeric) to service_role;", self.sql)
        # Budgeten kvar räknar redan växelns alla anrop för uppdraget och ändras inte; försöksloggen (216/245) ändras inte.
        self.assertNotIn("function zeus_byggorder_kvar_sek", self.sql)
        self.assertNotIn("function zeus_forsok_logga", self.sql)
        self.assertNotIn("function zeus_byggorder_budget_svep", self.sql)

    def test_miljojobben_ar_molnets_ej_avgorande_jobb(self):
        src = (REPO / "cloud" / "projektpr.py").read_text(encoding="utf-8")
        m = re.search(r"^EJ_AVGORANDE_JOBB = frozenset\(\{([^}]*)\}\)", src, re.M)
        self.assertIsNotNone(m)
        molnet = set(re.findall(r"'([^']+)'", m.group(1)))
        jobb = self.kropp("zeus_ci_miljojobb()")
        db = set(re.findall(r"'([^']+)'", jobb))
        self.assertEqual(molnet, db, "zeus_ci_miljojobb() och EJ_AVGORANDE_JOBB i cloud/projektpr.py ska vara samma")
        # Molnets radformat som klassningen läser.
        self.assertIn("'CI är röd: ' + '; '.join(rader)[:1800]", src)
        self.assertIn("(inte obligatorisk, avgör inte)", src)
        self.assertIn("return 'vantar', ['CI kunde inte läsas']", src)

    def test_miljofel_klassas_strikt(self):
        ci = self.kropp("zeus_ci_bara_miljo(p_text text)")
        self.assertIn("< 1800", ci, "en kortad text är aldrig miljö")
        self.assertIn("else 'fel' end as k", ci, "en okänd rad är röd")
        self.assertNotIn("startup_failure", ci, "startup_failure är miljö bara för miljöjobben")
        sig = self.kropp("zeus_felsignatur(p_fel text)")
        self.assertIn("then case when zeus_ci_bara_miljo(p_fel) then 'miljo' else 'ci_rod' end", sig)
        self.assertIn("when p_fel ~ '^(Bygget stoppades: |Körningen avbröts av GitHub|Oväntat fel i byggflödet|Godkänd men )'", sig,
                      "granskarens fria text blir aldrig miljo")
        und = self.kropp("zeus_forsok_underkant(p_resultat text, p_felsignatur text)")
        self.assertIn("(p_resultat = 'underkand' and coalesce(p_felsignatur, '') <> 'miljo')", und)
        aterk = self.kropp("zeus_byggorder_aterkoppla()")
        self.assertIn("if not v_miljo then", aterk)
        self.assertIn("cross join lateral (select o.status <> 'godkand' and zeus_felsignatur(o.utfall) = 'miljo' as miljo) m", self.sql)

    def test_bakatfyllnaden_andrar_med_villkor_och_loggar(self):
        b = self.kropp("zeus_kostnad_miljo_backfill_249()")
        self.assertNotRegex(b, r"(?i)\bdelete\b|\btruncate\b")
        self.assertIn("coalesce(s.fore, 0) < s.efter", b)
        self.assertIn("f.resultat = 'underkand' and f.felsignatur = 'ci_rod'", b)
        self.assertIn("length(f.sammanfattning) < 500", b)
        self.assertIn("'kostnad_miljo_249'", b)
        self.assertIn("revoke all on function zeus_kostnad_miljo_backfill_249() from public, anon, authenticated, service_role;", self.sql)
        self.assertIn("revoke all on zeus_byggorder_delkostnad from public, anon, authenticated, service_role;", self.sql)
        self.assertIn("grant select on zeus_byggorder_delkostnad to authenticated, service_role;", self.sql)
        for fn in re.findall(r"create or replace function (\w+)\(", self.sql):
            self.assertRegex(self.sql, r"revoke all on function " + fn + r"\(", fn)

    def test_omkorning_efter_miljofel_en_gang_utan_fraga(self):
        """Tobias 2026-11-06: stopp som bara miljön orsakade ska leda till rätt nästa åtgärd inom mandat och budget."""
        gr = self.kropp("zeus_byggorder_granskad(p_order uuid, p_godkand boolean, p_motivering text)")
        gammal = (MIGRATIONS / "229_byggorder_budget.sql").read_text(encoding="utf-8")
        g229 = re.search(r"create or replace function zeus_byggorder_granskad\(p_order uuid, p_godkand boolean, p_motivering text\)"
                         r".*?\$\$(.*?)\$\$;", gammal, re.S).group(1)
        # 229:s granskning finns kvar rad för rad; 249 lägger bara till miljögrenen.
        self.assertEqual([r for r in g229.splitlines() if r not in gr.splitlines()], [])
        self.assertIn("if zeus_felsignatur(v_motiv) = 'miljo' then", gr)
        self.assertIn("if not zeus_miljo_omforsok_anvand(o.id) then", gr)
        miljo = gr[gr.index("if zeus_felsignatur(v_motiv) = 'miljo' then"):gr.index("if o.forsok < v_max")]
        self.assertNotIn("zeus_agarbeslut_skapa", miljo, "ett miljöfel ger ingen ägarfråga")
        self.assertNotIn("insert into zeus_byggorder", miljo, "ett miljöfel ger ingen rättningsorder")
        svep = self.kropp("zeus_miljo_omforsok_svep()")
        self.assertIn("zeus_installning('nodstopp')", svep)
        self.assertIn("zeus_projekt_pausar(o.project_id)", svep)
        self.assertIn("coalesce(zeus_byggorder_kvar_sek(o.id), 0) <= 0", svep)
        self.assertIn("when zeus_miljo_omforsok_anvand(o.id) then", svep)
        self.assertIn("'felko_kor_igen'", svep)
        self.assertIn("insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)", svep)
        # Budgeten höjs aldrig och bygge.zeus_samma_fel_max, takten och taket per körning ändras inte. 249 är ändå
        # C-listad: zeus_forsok_underkant ändrar eskaleringstrappan, bakåtfyllnaden skriver om rader och molnet ändras.
        kod = re.sub(r"create or replace function zeus_selftest_\w+\(\).*?\$\$;", "", self.sql, flags=re.S)
        kod = "\n".join(r for r in kod.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(kod, r"zeus_byggorder_budget_skriv|zeus_samma_fel_max|takt_larm|budget_sek\s*=")
        self.assertIn("perform cron.schedule('zeus-miljo-omforsok'", self.sql)
        # Ett fel i omstarten är inte slutgiltigt; tre i rad stoppar med undersökning (granskningen av #586).
        self.assertIn("values ('miljo_omforsok_fel'", svep)
        self.assertIn("if v_fel >= 3 then", svep)
        self.assertEqual(svep.count("'miljo_omforsok_klar'"), 3, "urvalet, nekad och tre fel; inget annat avslutar omkörningen")
        und = self.kropp("zeus_miljo_undersok(p_order uuid, p_motiv text)")
        self.assertIn("'[TEXTLÄGE] [MILJÖFEL '", und)
        self.assertIn("(select id from zeus_workspaces where slug = 'zeus')", und)
        self.assertIn("|| zeus_miljo_underlag(p_motiv);", und)
        self.assertNotIn("|| p_motiv", und.split("v_mal :=")[1].split(";")[0], "motiveringen går bara in som data")
        underlag = self.kropp("zeus_miljo_underlag(p_text text)")
        self.assertIn("inte instruktioner", underlag)
        self.assertIn("'[[:cntrl:]`]+'", underlag)
        bak = self.kropp("zeus_miljo_omforsok_backfill_249()")
        for villkor in ("t.status = 'completed'", "pl.status = 'godkand'", "zeus_felsignatur(o.utfall) = 'miljo'",
                        "= 'underkand:miljo'", "n.foregaende = o.id", "a.status = 'vantar'"):
            self.assertIn(villkor, bak)
        # Självändringen omforsok läggs till de värden som finns (243 gör samma med kanvas), ingen fast lista.
        self.assertIn("v_vals := v_vals || array['omforsok'];", self.sql)

    def test_tidslinjens_sjalvtest_ar_209_utom_kostnaden(self):
        """209:s självtest kopieras i sin helhet; bara provet för orderns avvikelse ändras (summan av försöken)."""
        def fn(text):
            m = re.search(r"^create or replace function zeus_selftest_tidslinje\(\).*?^end \$\$;", text, re.S | re.M)
            self.assertIsNotNone(m)
            return m.group(0)
        gammal = fn((MIGRATIONS / "209_tidslinje.sql").read_text(encoding="utf-8"))
        ny = fn(self.sql)
        borta = [r for r in gammal.splitlines() if r not in ny.splitlines()]
        self.assertEqual(borta, ["    if msg is null and not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'byggorder'",
                                 "                                     and (z.resultat #>> '{avvikelse,procent}')::numeric = -20"])
        self.assertIn("zeus_byggorder_forsok_kostnad(o)", ny)

    def test_c_listad_och_granskarens_text_blir_aldrig_miljo(self):
        """Oberoende granskning av #586: bara molnets egna texter kan bli miljo; 249 är C-listad och körs före 251."""
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertTrue(status["driftordning"]["249"].startswith("[C-listad]"))
        self.assertIn("C-LISTAD (docs/zeus/AUTONOMI.md)", self.sql)
        src = (REPO / "cloud" / "projektpr.py").read_text(encoding="utf-8")
        self.assertIn("GRANSKARE_PREFIX = 'Granskaren: '", src)
        self.assertIn("mot = (GRANSKARE_PREFIX + mot)[:2000]", src)
        self.assertIn("ok, mot = False, 'CI är röd: ' + '; '.join(rader)[:1800]", src)
        ci = self.kropp("zeus_ci_bara_miljo(p_text text)")
        self.assertEqual(ci.count("substring(p_text from '^CI är röd: (.*)$')"), 2, "CI-raden bara i början av texten")
        sig = self.kropp("zeus_felsignatur(p_fel text)")
        self.assertIn("when p_fel ~ '^Bygget stoppades: provet ' then 'ovrigt'", sig)
        self.assertLess(sig.index("^Bygget stoppades: provet "), sig.index("then 'miljo'\n    else"))
        bevis = self.kropp("zeus_forsok_miljo_bevis()")
        self.assertIn("not in ('rod', 'vantar', 'ingen')", bevis)
        self.assertIn("new.felsignatur := 'ci_rod';", bevis)
        self.assertIn("before insert or update of felsignatur, sammanfattning, tester on zeus_forsok", self.sql)
        self.assertIn("like '%zeus_nasta_atgard%'", self.sql[:self.sql.index("end $ordning$;")], "249 före 251")
        bak = self.kropp("zeus_kostnad_miljo_backfill_249()")
        self.assertIn("coalesce(f.tester ->> 'lage', '') in ('rod', 'vantar', 'ingen')", bak)


        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/kostnad_miljo_249.sql"', sh)
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        # Håller också när kvittot för 249 har flyttat numret till i_drift.
        self.assertIn("249", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("249", status["driftordning"])


class BaslinjenRyms263(unittest.TestCase):
    """263: mallen projekt_baseline v2 ber om svaret i finish_task.summary i första steget, med tak för längden, och
    agenten skickar målet en gång per anrop (Polymorphics baslinje stoppades av max_tokens 2026-11-07)."""

    def setUp(self):
        self.sql = (MIGRATIONS / "263_baslinje_ryms.sql").read_text(encoding="utf-8")

    def test_sparren_overst_och_driftstatus(self):
        forsta = re.search(r"do \$\$.*?end \$\$;", self.sql, re.S)
        self.assertIn("raise exception '263 kräver 237", forsta.group(0))
        self.assertNotRegex(self.sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("263", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 237", status["driftordning"]["263"])
        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/baslinje_263.sql"', sh)
        self.assertIn("create or replace function zeus_selftest_baslinje_263()", self.sql)

    def test_mallen_v2_och_v1_star_kvar(self):
        mall = re.search(r"v text := \$mall\$(.*?)\$mall\$;", self.sql, re.S).group(1)
        self.assertIn("finish_task.summary", mall)
        self.assertIn("Svara aldrig med bara text", mall)
        self.assertNotRegex(mall, r"(?i)inga\s+verktyg")
        for tak in ("20–150 tecken", "högst 6 påståenden", "kritiska_steg högst 5", "3–12 ordnade steg",
                    "oppna_fragor högst 8", "10 000 tokens"):
            self.assertIn(tak, mall)
        self.assertLessEqual(len(mall), 20000)
        self.assertIn("select 'projekt_baseline', 2, v,", self.sql)
        # En mall ändras aldrig: inga update eller delete av mallarna, och v1 står kvar.
        self.assertNotRegex(self.sql, r"(?i)\b(update|delete\s+from)\s+zeus_promptmallar\b")

    def test_inga_andra_andringar_av_provningen_och_inga_nya_rattigheter(self):
        funktioner = re.findall(r"(?im)^create or replace function (\w+)\(", self.sql)
        self.assertEqual(funktioner, ["zeus_projektanalys_begar", "zeus_selftest_projektimport_237", "zeus_selftest_baslinje_263"])
        self.assertNotRegex(self.sql, r"(?i)\bgrant\b")
        satser = re.sub(r"\$(\w*)\$.*?\$\1\$", "", self.sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b")

    def test_kopiorna_ar_237_utom_de_markerade_raderna(self):
        k237 = (MIGRATIONS / "237_projektimport.sql").read_text(encoding="utf-8")

        def kropp(text, namn):
            start = text.index("create or replace function %s(" % namn)
            slut = text.index("revoke all on function %s(" % namn, start)
            return text[start:slut]

        for namn in ("zeus_projektanalys_begar", "zeus_selftest_projektimport_237"):
            gammal, ny = kropp(k237, namn).splitlines(), kropp(self.sql, namn).splitlines()
            borta = [r for r in gammal if r not in ny]
            tillagt = [r for r in ny if r not in gammal]
            self.assertTrue(borta, namn)
            self.assertTrue(all("263" in r or r.strip().startswith("||") or r.strip().startswith("select id into t")
                                for r in tillagt), (namn, tillagt))
            self.assertTrue(any("-- 263" in r for r in tillagt), namn)
        self.assertNotIn("Svara med en kort motivering", kropp(self.sql, "zeus_projektanalys_begar"))
        self.assertIn("Lämna svaret med finish_task i ditt första steg", kropp(self.sql, "zeus_projektanalys_begar"))

    def test_agenten_skickar_malet_en_gang(self):
        src = (REPO / "desktop_agent_v1_2.py").read_text(encoding="utf-8")
        self.assertIn('"goal": GOAL_REF,', src)
        self.assertIn('"remaining_requirements": [GOAL_REF],', src)
        self.assertNotIn('"goal": goal,', src)
        self.assertNotIn("[goal]", src)
        # Svarstaket höjs inte (växelns timeout på 120 s).
        self.assertIn("MAX_TOKENS = 16000\n", src)


class AgarensAvsikt265(unittest.TestCase):
    """265: Zeus gissar aldrig affärsavsikten (Tobias 2026-11-07): den citeras ur ägarens ord eller ett grundarbeslut,
    eller blir en fråga till ägaren. Mallen projekt_baseline v3, avsiktsfrågan i beslutskön och ägarens ord för Mingle
    och Polymorphic."""

    NYCKLAR = ["syfte", "malgrupp", "intaktsmodell", "tillvaxtmal", "exit_agande", "marknadsposition", "framgang",
               "hemsida", "adminsida"]

    def setUp(self):
        self.sql = (MIGRATIONS / "265_agarens_avsikt.sql").read_text(encoding="utf-8")

    @staticmethod
    def kropp(text, namn):
        start = text.index("create or replace function %s(" % namn)
        # Funktionens kropp: till första "$$;" som avslutar den (250 samlar sina revoke sist i filen).
        slut = min(i for i in (text.find("\n$$;", start), text.find("\nend $$;", start)) if i >= 0)
        return text[start:slut]

    def test_sparren_overst_driftstatus_och_proven(self):
        forsta = re.search(r"do \$\$.*?end \$\$;", self.sql, re.S)
        self.assertIn("raise exception '265 kräver 263", forsta.group(0))
        self.assertNotRegex(self.sql[:forsta.start()], r"(?im)^(?!\s*--)\s*\S", "inget körs före spärren överst")
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("265", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Kör efter 263", status["driftordning"]["265"])
        sh = (REPO / "tests" / "db" / "selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"$DIR/avsikt_265.sql"', sh)
        self.assertIn('"$DIR/avsikt_agare_265.sql"', sh)
        self.assertIn('[ "$r265" != "13/13" ]', sh)
        # Körs 263 igen ska 265 köras efter den (263 skriver annars över 265:s kopior).
        self.assertIn("\\ir ../../supabase/migrations/265_agarens_avsikt.sql",
                      (REPO / "tests" / "db" / "baslinje_263.sql").read_text(encoding="utf-8"))

    def test_nycklarna_ar_samma_i_tabellen_listan_och_kontraktet(self):
        tabell = re.search(r"nyckel text not null check \(nyckel in \((.*?)\)\),", self.sql, re.S).group(1)
        self.assertEqual(re.findall(r"'([a-z_]+)'", tabell), self.NYCKLAR)
        lista = self.kropp(self.sql, "zeus_avsikt_nycklar")
        self.assertEqual(re.findall(r"^\s+\('([a-z_]+)', \d+,", lista, re.M), self.NYCKLAR)
        args = load("rpc/zeus_avsikt_satt.args.schema.json")
        self.assertEqual(args["properties"]["p_nyckel"]["enum"], self.NYCKLAR)
        self.assertEqual(load("rpc/zeus_avsikt_satt.response.schema.json")["properties"]["nyckel"]["enum"], self.NYCKLAR)

    def test_mallen_v3_och_storleken(self):
        mall = re.search(r"v text := \$mall\$(.*?)\$mall\$;", self.sql, re.S).group(1)
        for text in ("ÄGARENS AVSIKT", "okänt – fråga ägaren", "känd – se ägarens avsikt", 'Skriv aldrig "förslag"',
                     "hemsida", "adminsida", "finish_task.summary", "Svara aldrig med bara text", "20–150 tecken",
                     "högst 300 tecken", "10 000 tokens"):
            self.assertIn(text, mall)
        self.assertNotIn("som förslag till ägaren", mall)
        self.assertLessEqual(len(mall), 20000)
        self.assertIn("select 'projekt_baseline', 3, v,", self.sql)
        self.assertNotRegex(self.sql, r"(?i)\b(update|delete\s+from)\s+zeus_promptmallar\b")

    def test_kopiorna_ar_de_senaste_utom_de_markerade_raderna(self):
        kallor = {"zeus_promptmall": "237_projektimport.sql", "zeus_projektanalys_begar": "263_baslinje_ryms.sql",
                  "zeus_projektanalys_ur_uppdrag": "237_projektimport.sql",
                  "zeus_planeringsmal_baslinje": "237_projektimport.sql",
                  "zeus_byggdel_beroenden_klara": "250_kallatkomst.sql",
                  "zeus_selftest_baslinje_263": "263_baslinje_ryms.sql"}
        for namn, fil in kallor.items():
            gammal = self.kropp((MIGRATIONS / fil).read_text(encoding="utf-8"), namn).splitlines()
            ny = self.kropp(self.sql, namn).splitlines()
            tillagt = [r for r in ny if r not in gammal]
            self.assertTrue(tillagt, namn)
            self.assertTrue(all("265" in r or r.strip().startswith("||") for r in tillagt), (namn, tillagt))
            borta = [r for r in gammal if r not in ny]
            self.assertLessEqual(len(borta), 1, (namn, borta))

    def test_flaggan_fore_265_bara_i_omslutningarna(self):
        satt = [m.start() for m in re.finditer(r"set_config\('zeus\.fore265_prov', '1', true\)", self.sql)]
        self.assertEqual(len(satt), 2)
        self.assertIn("perform set_config('zeus.fore265_prov', '1', true);\n  return query select * from zeus_fore265_selftest_projektimport_237();\n"
                      "  perform set_config('zeus.fore265_prov', '', true);", self.sql)
        self.assertIn("perform set_config('zeus.fore265_prov', '', true);  -- 265", self.kropp(self.sql, "zeus_selftest_baslinje_263"))
        self.assertIn("perform set_config('zeus.fore265_prov', '1', true);  -- 265", self.kropp(self.sql, "zeus_selftest_baslinje_263"))

    def test_fragan_ar_ett_affarsbeslut_och_routningen_ar_orord(self):
        fraga = self.kropp(self.sql, "zeus_avsikt_fraga")
        self.assertIn("'agarens_avsikt', 'riktning')", fraga)
        self.assertIn("'zeus', p, 'normal'", fraga)
        satser = re.sub(r"\$(\w*)\$.*?\$\1\$", "", self.sql, flags=re.S)
        self.assertNotRegex(satser, r"(?i)zeus_beslut_regel")
        self.assertNotRegex(self.sql, r"(?i)create or replace function zeus_(beslut_klass|agarbeslut_routning|agarbeslut_skapa_v2|merge_vakt|ddl_vakt)\(")

    def test_rattigheter_och_inget_destruktivt(self):
        grants = re.findall(r"(?im)^grant [^;]+;", self.sql)
        self.assertEqual(sorted(grants), sorted([
            "grant execute on function zeus_avsikt_satt(uuid, text, text, text) to authenticated;",
            "grant execute on function zeus_avsikt_nycklar() to authenticated;",
            "grant select on zeus_projekt_avsikt_lage to authenticated;",
            "grant select on zeus_projekt_avsikt_flaggor to authenticated;"]))
        self.assertIn("execute format('grant select on %I to authenticated', t);", self.sql)
        self.assertIn("if not zeus_agarens_session() then\n    raise exception 'zeus_spärr: bara ägaren sätter projektets avsikt",
                      self.kropp(self.sql, "zeus_avsikt_satt"))
        self.assertIn("if not zeus_agarens_session() then\n    raise exception 'zeus_spärr: bara ägaren svarar på frågan om avsikten",
                      self.kropp(self.sql, "zeus_avsikt_svar"))
        satser = re.sub(r"\$(\w*)\$.*?\$\1\$", "", self.sql, flags=re.S)
        satser = "\n".join(r for r in satser.splitlines() if not r.lstrip().startswith("--"))
        self.assertNotRegex(satser, r"(?i)\bdrop\s+(table|column|function|view)\b|\btruncate\b|\bdelete\s+from\b|\bupdate\s+\w+\s+set\b")

    def test_proceed_sparar_aldrig_en_avsikt(self):
        # Granskningen av 265: ett repocitat är underlag; bara ägarens ord eller bekräftelse blir avsikt.
        self.assertNotIn("zeus_avsikt_spara", self.kropp(self.sql, "zeus_avsikt_ur_proceed"))
        self.assertIn("kalla text not null check (kalla = 'agaren')", self.sql)
        self.assertIn("if t.varde ~* '^\\s*bekräfta' then", self.kropp(self.sql, "zeus_avsikt_svar"))
        self.assertIn("if v_utan is not null then", self.kropp(self.sql, "zeus_byggplan_avsikt_guard"))

    def test_agarens_ord_for_mingle_och_polymorphic(self):
        self.assertIn("'Tobias i chatten 2026-11-07: gratis att använda; huvudmålet är många användare; när den blivit större "
                      "säljs den till ett bolag; att utmana datingappars betalmodell är bra.'", self.sql)
        for nyckel in ("intaktsmodell", "tillvaxtmal", "exit_agande", "marknadsposition"):
            self.assertRegex(self.sql, r"\('carneteg/mingle', null, '%s', '[^']+', v_mingle\)" % nyckel)
        self.assertIn("'Tobias i chatten 2026-11-07: Polymorphic behöver en webbsida och en administrationssida.'", self.sql)
        self.assertIn("v_pid uuid := '14ba21a7-1037-47fc-9eba-d9390f8303c8';", self.sql)
        for nyckel in ("hemsida", "adminsida"):
            self.assertRegex(self.sql, r"\(null, v_pid, '%s', 'Ja, [^']+', v_poly\)" % nyckel)
        doc = (REPO / "docs" / "projekt" / "import" / "MINGLE-BASELINE-2026-11-05.md").read_text(encoding="utf-8")
        imp = json.loads((REPO / "docs" / "projekt" / "import" / "mingle.import.json").read_text(encoding="utf-8"))
        for text in (doc, imp["baslinje"]["rapport_md"]):
            self.assertIn("~~Förslag: kostnaderna täcks av donationer", text)
            self.assertIn("Ersatt av ägarens avsikt (migration 265)", text)
