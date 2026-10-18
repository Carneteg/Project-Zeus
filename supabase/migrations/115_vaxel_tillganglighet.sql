-- 115: växeln går bara på leverantörer som är tillgängliga (Tobias 2026-10-18).
--
-- Regeln: växeln anropar bara leverantörer som är online. Saknar en
-- leverantör krediter, eller avvisas nyckeln, tar nästa tillgängliga modell i
-- klassens ordning över. Ordningen ändras inte: den är fortfarande bästa
-- effekt per krona och token, billigast först, med topp efter underkännanden.
--
-- Växeln (supabase/functions/vaxel) sätter då nyckelns status saldo_slut
-- eller fel_nyckel med zeus_edge_report_check (041), samma status som
-- nyckelkontrollen sätter. Kommande anrop hoppar över leverantören för 0 kr
-- tills vilotiden nedan har gått; därefter prövas den igen, så att påfyllda
-- krediter tas i bruk utan handpåläggning. "Kontrollera igen" i
-- Kommandobryggan släpper den direkt när kontrollen svarar fungerar.
--
-- Bara en ny inställning; ingen data tas bort eller skrivs över.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('vaxel.otillganglig_minuter', '60', '60', 'heltal', 5, 1440, null, 'minuter',
   'Så länge hoppar växeln över en leverantör vars nyckel saknade krediter eller avvisades (115). Därefter prövas den igen.')
on conflict (nyckel) do nothing;
