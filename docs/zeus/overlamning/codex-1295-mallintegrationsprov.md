# Patch till #1295:s mallintegration

Codex arbetar separat på `codex/1295-mallintegrationsprov` från Claudes `f660972618e8a30f4ca07a939ec0a6ed7e6cdf88`. Originalgrenen är orörd. Reservation anmäld i #1295 kommentar7407859955. Det är en patch för Claude att förena med aktuell main och sitt befintliga arbete; ingen ersättande PR öppnas här.

## Reproducerat

Alla80 mallblobbar verifierades mot GitHub. Basens8 mallprov passerade. När endast statiska mallens AGENTS.md uppdaterades till redan godkänd main `c0d2ad635ac973d60c647f8fbc22ce1f244e5973` föll likhetsprovet. Efter synkning av samma fil till de två andra mallarna passerade likheten men storleksprovet gav47665>46976byte för supabase-app med30teckensslug.

## Rättning och prov

Alla tre AGENTS.md är byteidentiska med main:s godkända mallinstruktioner, inklusive regel10. Supabase-mallens README komprimeras med bibehållna instruktioner för ORDER/PROJEKT, CI, publicerade filer, RLS/auth.uid, konfiguration utan hemligheter, produktprov och ordinarie mergekontroll. Ingen körbar kod, SQL, budgetgräns eller marginal ändras.

Mallstorlekar vid längsta slug: statisk42890, vercel-api44306, supabase-app46966byte. MALL_MAX är48000 och den oförändrade provgränsen46976. Supabase-mallen har1034byte till absolut tak.

Alla8 befintliga mallprov passerar, inklusive npm test i tre separat provisionerade kopior och verktygens Node-prov. Proven är utan nycklar och nätanrop. RLS-SQL är oförändrad; detta är ingen ny nativePostgreSQL-körning.

## Nästa

Fristående Codex-granskning gäller denna exakta patchversion, inte ett slut-GODKÄNN på originalPR1295. Claude integrerar patchen tillsammans med aktuell main, kör fullCI och fristående slutgranskning på sin nya head samt kontrollerar inga aktiva molnbyggen vid gruppbytet. Den historiska f660-CI:n är inte aktuell integration. Ingen merge, produktpublicering eller databasåtgärd görs av denna patch.

