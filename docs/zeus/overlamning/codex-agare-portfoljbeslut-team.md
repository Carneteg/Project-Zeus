# Ägarvyn i Kommandobryggan

Öppna **Alla projekt** eller **Portfölj** och välj ett projekt. Den befintliga projektlänken visar projektledarens sparade förslag, senaste dokumenterade arbetsläge, fas, team, ägarbeslut och verifierat orderkvitto. Ekonomin kommer från verifierade intäktsposter. Kundupplevelsen står som okänd när det saknas ett mätunderlag.

Teamkort finns för Engineering, Development, Customer Intelligence, Sales, Marketing, Customer Care, Finance och Risk & Compliance. Migration 375 ger underlag för teknisk ledning, utveckling och ekonomi. Ett annat team får en länkbar vy med okänd status tills det har en projektspecifik källa. Pågående arbete är senaste rapporterade status i roll-loggen. Fritext från rollen används endast genom de avgränsade sammanfattningar som byggorder, granskning och rökprov skriver.

Projektledarens förslag i 377:s skuggläge och arbetsläget i 390 är olika källor. En länk från projektledarens underlag till ett beslut kräver att den sparade 390-raden pekar på samma beslut, och att beslutet kan läsas med samma projekt-ID. Beslutsvyn visar frågeställare, sparat svar, tid för verkställighet, utfall och ändringsskäl. Svar och sparad svarare hämtas från beslutsposten. Ett äldre svarsdatum kan visas även när svaret är okänt. Om bara en historisk markör eller generell ägarroll finns visas svararen som okänd. Verkställaren visas som okänd eftersom händelsevyn använder frågeställaren som aktör på verkställighetsraden. Oenighet visas som okänd när beslutskällan saknar en strukturerad uppgift. Ägaren svarar genom den ordinarie beslutskön.

Frontendkanalen `zeus-agarvy` använder privat Supabase Broadcast. Signalen `underlag_andrat` begär omläsning av aktiv projekt- eller portföljvy. Den ordinarie läsrytmen används också när kanalen saknas eller återansluter. En separat migrationsgren behövs för att leverera signaler i drift. Webbklienten skiljer tidpunkten för sista hämtning från senaste dokumenterade källhändelse.

Det riktade provet körs mot den byggda v3-sidan med `node sites-admin/test-v3-agarvy.cjs`. Det använder kontrollerade lässvar för projektscope, rolloggens data, beslutsutfall och privata ändringssignaler.
