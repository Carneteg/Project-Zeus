# K1 · overifierade antaganden och namnkontroll (485)

Gren claude/k1-overifierad-485. Claude som reserv åt Codex (ägare av K1, #1601), på Tobias ord 2026-12-19 "rätta k1" och kortet "Ja, tills tjänsten finns".

- Fel 1: 466 kräver https-källa och datum för varje rad i alternativ och antaganden. pm har ingen webbsökning, så Pro-uppdragen 4116bfdf och c4c945b5 (18/12) underkändes i verifieringen. 485 godtar kalla "overifierad" och rollpaketet visar radernas form.
- Fel 2: Godkänn kräver ett kvitterat namnprov, men rollerna zeus_namn_las_466 och zeus_namn_spara_466, JWT:erna och ZEUS_PRV_SOK_API finns inte. 485 kräver namnprovet bara när båda rollerna finns och loggar annars namnkontroll_ej_aktiv_485.
- Prov: lokalt på PG16 mot G0:s exakta källor (md5 e4e04dbb för zeus_forslagskrav_466, 75d99d36 för rollpaketet): självtest 12/12, påhittad kalla nekas, Godkänn utan roller ger en händelse, med roller nekas, återställningen ger exakt samma md5. I CI: X7-basen (tests/db/k1_overifierad_485.sql) och G0-klonen efter 481.
- Kommandobryggan (v3, Produktförslag): ny del Antaganden och Alternativ. En https-källa visas som länk med datum, annars står "overifierat". Prov i sites-admin/test-v3-produktforslag.cjs.
