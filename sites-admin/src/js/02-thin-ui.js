// ---------- Thin v4 contract UI ----------
const VIEW_SCHEMAS={"zeus_installning_logg":@contract("views/zeus_installning_logg.row.schema.json"),"zeus_model_prices_idag":@contract("views/zeus_model_prices_idag.row.schema.json"),"zeus_model_price_schedule":@contract("views/zeus_model_price_schedule.row.schema.json"),"zeus_klasser":@contract("views/zeus_klasser.row.schema.json"),"zeus_model_locks":@contract("views/zeus_model_locks.row.schema.json"),"zeus_vaxel_log":@contract("views/zeus_vaxel_log.row.schema.json"),"zeus_model_prices":@contract("views/zeus_model_prices.row.schema.json"),"zeus_modell_godkannande":@contract("views/zeus_modell_godkannande.row.schema.json"),"zeus_installningar":@contract("views/zeus_installningar.row.schema.json"),"zeus_workspace_oversikt":@contract("views/zeus_workspace_oversikt.row.schema.json"),"zeus_vaxel_rekommendation":@contract("views/zeus_vaxel_rekommendation.row.schema.json"),"zeus_workspaces":@contract("views/zeus_workspaces.row.schema.json"),"zeus_bygguppdrag":@contract("views/zeus_bygguppdrag.row.schema.json"),"zeus_providers":@contract("views/zeus_providers.row.schema.json"),"zeus_routing":@contract("views/zeus_routing.row.schema.json"),"zeus_vaxel_statistik":@contract("views/zeus_vaxel_statistik.row.schema.json"),"zeus_felko":@contract("views/zeus_felko.row.schema.json"),"zeus_plan_grindar":@contract("views/zeus_plan_grindar.row.schema.json"),"zeus_drift_dygn":@contract("views/zeus_drift_dygn.row.schema.json"),"zeus_agartid_vecka":@contract("views/zeus_agartid_vecka.row.schema.json"),"zeus_selftest_logg":@contract("views/zeus_selftest_logg.row.schema.json"),"zeus_tidslogg":@contract("views/zeus_tidslogg.row.schema.json"),"zeus_bestallning_status":@contract("views/zeus_bestallning_status.row.schema.json"),"zeus_eskaleringar_oppna":@contract("views/zeus_eskaleringar_oppna.row.schema.json"),"zeus_bygg_status":@contract("views/zeus_bygg_status.row.schema.json")};
const SETTING_REGISTRY=[{"id":"arbetsyta.beskrivning","omrade":"arbetsytor och mandat","kalla":{"tabell":"zeus_workspaces","kolumner":["name","purpose","phase","repo_url","database_ref","site_url"]},"kommandobryggan":{"vy":"Projekt","falt":"arbetsyta.beskrivning"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"arbetsyta.regler","omrade":"arbetsytor och mandat","kalla":{"tabell":"zeus_workspaces","kolumner":["rules"]},"kommandobryggan":{"vy":"Projekt","falt":"arbetsyta.regler"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"arbetsyta.mandat","omrade":"arbetsytor och mandat","kalla":{"tabell":"zeus_workspaces","kolumner":["mandate"]},"kommandobryggan":{"vy":"Projekt","falt":"arbetsyta.mandat"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"arbetsyta.status","omrade":"nödstopp och paus per arbetsyta","kalla":{"tabell":"zeus_workspaces","kolumner":["status"]},"kommandobryggan":{"vy":"Projekt","falt":"arbetsyta.status"},"angra":true,"status":"i_drift","sites":"byggd","anmarkning":"pausad = arbetsytan pausad; växeln och claim vägrar."},{"id":"arbetsyta.test","omrade":"arbetsytor och mandat","kalla":{"tabell":"zeus_workspaces","kolumner":["is_test"]},"kommandobryggan":{"vy":"Projekt","falt":"arbetsyta.test"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"arbetsyta.budget","omrade":"budgetar","kalla":{"tabell":"zeus_workspaces","kolumner":["monthly_budget_sek"]},"kommandobryggan":{"vy":"Projekt","falt":"arbetsyta.budget"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"arbetsyta.leverantorer","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_workspaces","kolumner":["tillatna_leverantorer"]},"kommandobryggan":{"vy":"Nycklar","falt":"arbetsyta.leverantorer"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"arbetsyta.vaxel","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_workspaces","kolumner":["vaxel_pa"]},"kommandobryggan":{"vy":"Växeln","falt":"arbetsyta.vaxel"},"angra":true,"status":"migration 038","sites":"byggd","anmarkning":"Ersätter konstanten TILLATNA_ARBETSYTOR i växeln. Den tunna versionen: bara zeus."},{"id":"nycklar","omrade":"nycklar och tillåtna leverantörer","kalla":{"rpc":"zeus_save_workspace_secret","tabell":"zeus_secrets"},"kommandobryggan":{"vy":"Nycklar","falt":"nycklar"},"angra":false,"status":"i_drift","sites":"byggd","anmarkning":"Skrivbar men aldrig läsbar. Ångras inte: det gamla värdet sparas aldrig. Inaktivera i stället. Loggas i nyckelsidans audit."},{"id":"leverantor.aktiv","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_providers","kolumner":["aktiv"]},"kommandobryggan":{"vy":"Växeln","falt":"leverantor.aktiv"},"angra":true,"status":"migration 038","sites":"byggd","anmarkning":"Stänger leverantören i alla arbetsytor."},{"id":"leverantor.personuppgifter","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_providers","kolumner":["personuppgifter_ok"]},"kommandobryggan":{"vy":"Nycklar","falt":"leverantor.personuppgifter"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"leverantor.beskrivning","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_providers","kolumner":["namn","anteckning"]},"kommandobryggan":{"vy":"Nycklar","falt":"leverantor.beskrivning"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"routning","omrade":"routningstabell och modellåsningar","kalla":{"tabell":"zeus_routing","kolumner":["klass","ordning","provider","model","verktyg"]},"kommandobryggan":{"vy":"Växeln","falt":"routning"},"angra":true,"status":"i_drift","sites":"byggd","anmarkning":"verktyg finns när 038 körts. Rekommendationens knapp: zeus_routing_satt_forst."},{"id":"modellas","omrade":"routningstabell och modellåsningar","kalla":{"tabell":"zeus_model_locks","kolumner":["workspace_id","klass","provider","model","orsak","giltig_till"]},"kommandobryggan":{"vy":"Växeln","falt":"modellas"},"angra":true,"status":"i_drift","sites":"byggd","anmarkning":"orsak och giltig_till finns när 038 körts."},{"id":"priser","omrade":"routningstabell och modellåsningar","kalla":{"tabell":"zeus_model_prices","kolumner":["tier","sek_per_mtok_in","sek_per_mtok_out","sek_per_mtok_cache_las","sek_per_mtok_cache_skriv","lang_kontext_troskel","lang_kontext_faktor","aktiv","kalla","kontrollerad_den"]},"kommandobryggan":{"vy":"Växeln","falt":"priser"},"angra":true,"status":"i_drift","sites":"byggd","anmarkning":"Cache- och långa-underlag-kolumnerna finns när 038 körts."},{"id":"prisandringar","omrade":"routningstabell och modellåsningar","kalla":{"tabell":"zeus_model_price_schedule","kolumner":["giltig_fran","sek_per_mtok_in","sek_per_mtok_out","sek_per_mtok_cache_las","kalla"]},"kommandobryggan":{"vy":"Växeln","falt":"prisandringar"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"klasser","omrade":"uppgiftsklasser och token-tak","kalla":{"tabell":"zeus_klasser","kolumner":["beskrivning","max_tokens_tak","aktiv"]},"kommandobryggan":{"vy":"Växeln","falt":"klasser"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"nodstopp","omrade":"nödstopp och paus per arbetsyta","kalla":{"tabell":"zeus_installningar","nyckel":"nodstopp"},"kommandobryggan":{"vy":"Översikt","falt":"nodstopp"},"angra":true,"status":"migration 038","sites":"byggd","anmarkning":"Växeln vägrar allt. Exekveraren läser samma värde i steg 5."},{"id":"kaskad.underkannanden_fore_topp","omrade":"kaskadens trösklar","kalla":{"tabell":"zeus_installningar","nyckel":"kaskad.underkannanden_fore_topp"},"kommandobryggan":{"vy":"Växeln","falt":"kaskad.underkannanden_fore_topp"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"vaxel.max_forsok","omrade":"kaskadens trösklar","kalla":{"tabell":"zeus_installningar","nyckel":"vaxel.max_forsok"},"kommandobryggan":{"vy":"Växeln","falt":"vaxel.max_forsok"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"vaxel.timeout_s","omrade":"kaskadens trösklar","kalla":{"tabell":"zeus_installningar","nyckel":"vaxel.timeout_s"},"kommandobryggan":{"vy":"Växeln","falt":"vaxel.timeout_s"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"modellas.max_dagar","omrade":"routningstabell och modellåsningar","kalla":{"tabell":"zeus_installningar","nyckel":"modellas.max_dagar"},"kommandobryggan":{"vy":"Växeln","falt":"modellas.max_dagar"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"rekommendation.min_godkanda","omrade":"kaskadens trösklar","kalla":{"tabell":"zeus_installningar","nyckel":"rekommendation.min_godkanda"},"kommandobryggan":{"vy":"Växeln","falt":"rekommendation.min_godkanda"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"rekommendation.dagar","omrade":"kaskadens trösklar","kalla":{"tabell":"zeus_installningar","nyckel":"rekommendation.dagar"},"kommandobryggan":{"vy":"Växeln","falt":"rekommendation.dagar"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"leverantor.gemini_vertex_eu.region","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_installningar","nyckel":"leverantor.gemini_vertex_eu.region"},"kommandobryggan":{"vy":"Nycklar","falt":"leverantor.gemini_vertex_eu.region"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"leverantor.mistral.bas_url","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_installningar","nyckel":"leverantor.mistral.bas_url"},"kommandobryggan":{"vy":"Nycklar","falt":"leverantor.mistral.bas_url"},"angra":true,"status":"i_drift","sites":"byggd","anmarkning":"EU-endpointen som standard (ADR-001). Bara Mistrals egna adresser godtas."},{"id":"nyckel.rotera_efter_dagar","omrade":"nycklar och tillåtna leverantörer","kalla":{"tabell":"zeus_installningar","nyckel":"nyckel.rotera_efter_dagar"},"kommandobryggan":{"vy":"Nycklar","falt":"nyckel.rotera_efter_dagar"},"angra":true,"status":"migration 038","sites":"byggd"},{"id":"exekverare.omforsok","omrade":"exekveraren","kalla":{"tabell":"zeus_installningar","nyckel":"exekverare.omforsok"},"kommandobryggan":{"vy":"Drift","falt":"exekverare.omforsok"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"exekverare.omforsok_forsta_s","omrade":"exekveraren","kalla":{"tabell":"zeus_installningar","nyckel":"exekverare.omforsok_forsta_s"},"kommandobryggan":{"vy":"Drift","falt":"exekverare.omforsok_forsta_s"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"exekverare.las_s","omrade":"exekveraren","kalla":{"tabell":"zeus_installningar","nyckel":"exekverare.las_s"},"kommandobryggan":{"vy":"Drift","falt":"exekverare.las_s"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"exekverare.tillfalliga_fel","omrade":"exekveraren","kalla":{"tabell":"zeus_installningar","nyckel":"exekverare.tillfalliga_fel"},"kommandobryggan":{"vy":"Drift","falt":"exekverare.tillfalliga_fel"},"angra":true,"status":"i_drift","sites":"byggd"},{"id":"scheman","omrade":"scheman","kalla":{"tabell":"agent_schedules","kolumner":["name","goal","run_at","run_dow","run_dom","enabled","budget_gated","requires_capability","workspace_id"]},"kommandobryggan":{"vy":"Schema","falt":"scheman"},"angra":true,"status":"i_drift","sites":"byggd","anmarkning":"Spärr och ändringslogg när 038 körts."},{"id":"beslutskon","omrade":"beslutskön","kalla":{"tabell":"board_decisions"},"kommandobryggan":{"vy":"Beslut","falt":"beslutskon"},"angra":false,"status":"i_drift","sites":"byggd","anmarkning":"Beslut fattas här; agenter lägger förslag. Ett beslut ångras med ett nytt beslut."},{"id":"boardos.platser_max","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"boardos.platser_max"},"kommandobryggan":{"vy":"Styrelsen","falt":"boardos.platser_max"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"boardos.platser_fran_start","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"boardos.platser_fran_start"},"kommandobryggan":{"vy":"Styrelsen","falt":"boardos.platser_fran_start"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"boardos.max_kop_sek","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"boardos.max_kop_sek"},"kommandobryggan":{"vy":"Styrelsen","falt":"boardos.max_kop_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"boardos.manadstak_sek","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"boardos.manadstak_sek"},"kommandobryggan":{"vy":"Styrelsen","falt":"boardos.manadstak_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"boardos.styrelseuppdrag_per_dygn","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"boardos.styrelseuppdrag_per_dygn"},"kommandobryggan":{"vy":"Styrelsen","falt":"boardos.styrelseuppdrag_per_dygn"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"trappa.steg2_sek","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"trappa.steg2_sek"},"kommandobryggan":{"vy":"Styrelsen","falt":"trappa.steg2_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"trappa.steg3_sek","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"trappa.steg3_sek"},"kommandobryggan":{"vy":"Styrelsen","falt":"trappa.steg3_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"trappa.steg4_sek","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"trappa.steg4_sek"},"kommandobryggan":{"vy":"Styrelsen","falt":"trappa.steg4_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"trappa.steg5_sek","omrade":"Board OS och intäktstrappan","kalla":{"tabell":"zeus_installningar","nyckel":"trappa.steg5_sek"},"kommandobryggan":{"vy":"Styrelsen","falt":"trappa.steg5_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"arbetsyta.moduler","omrade":"funktionsmoduler per arbetsyta","kalla":{"tabell":"zeus_workspace_moduler","kolumner":["adapter","pa"]},"kommandobryggan":{"vy":"Moduler","falt":"arbetsyta.moduler"},"angra":true,"status":"i_drift","sites":"att_bygga","anmarkning":"Av/på och adapter per arbetsyta och modul. Affiliate slås bara på av ägaren (beslut 2026-10-12). Klass D finns inte som operation."},{"id":"projekt.bevis_betalningar","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.bevis_betalningar"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.bevis_betalningar"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.bevis_registreringar","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.bevis_registreringar"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.bevis_registreringar"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.bevis_svar","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.bevis_svar"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.bevis_svar"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.bevis_grans_sek","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.bevis_grans_sek"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.bevis_grans_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.bevis_grans_dagar","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.bevis_grans_dagar"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.bevis_grans_dagar"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.stopp_efterfragan_dagar","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.stopp_efterfragan_dagar"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.stopp_efterfragan_dagar"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.stopp_intakt_manader","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.stopp_intakt_manader"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.stopp_intakt_manader"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.stopp_lag_intakt_manader","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.stopp_lag_intakt_manader"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.stopp_lag_intakt_manader"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"projekt.stopp_lag_intakt_sek","omrade":"efterfrågebevis och stoppkriterier","kalla":{"tabell":"zeus_installningar","nyckel":"projekt.stopp_lag_intakt_sek"},"kommandobryggan":{"vy":"Projekt","falt":"projekt.stopp_lag_intakt_sek"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"moln.checkpoint_fil_max_kb","omrade":"molnexekveraren","kalla":{"tabell":"zeus_installningar","nyckel":"moln.checkpoint_fil_max_kb"},"kommandobryggan":{"vy":"Drift","falt":"moln.checkpoint_fil_max_kb"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"moln.checkpoint_totalt_max_kb","omrade":"molnexekveraren","kalla":{"tabell":"zeus_installningar","nyckel":"moln.checkpoint_totalt_max_kb"},"kommandobryggan":{"vy":"Drift","falt":"moln.checkpoint_totalt_max_kb"},"angra":true,"status":"i_drift","sites":"att_bygga"},{"id":"rad.max_skills","omrade":"rådet","kalla":{"tabell":"zeus_installningar","nyckel":"rad.max_skills"},"kommandobryggan":{"vy":"Rådet","falt":"rad.max_skills"},"angra":true,"status":"migration 049","sites":"att_bygga"},{"id":"rad.per_dygn","omrade":"rådet","kalla":{"tabell":"zeus_installningar","nyckel":"rad.per_dygn"},"kommandobryggan":{"vy":"Rådet","falt":"rad.per_dygn"},"angra":true,"status":"migration 049","sites":"att_bygga"},{"id":"utskick.ore_per_mejl","omrade":"utskick","kalla":{"tabell":"zeus_installningar","nyckel":"utskick.ore_per_mejl"},"kommandobryggan":{"vy":"Utskick","falt":"utskick.ore_per_mejl"},"angra":true,"status":"migration 079","sites":"att_bygga","anmarkning":"Vad ett skickat mejl räknas som mot projektets utskicksbudget, i öre (standard 50). Täcker Instantly, domän och brevlådor."},{"id":"utskick.instantly_konton","omrade":"utskick","kalla":{"tabell":"zeus_installningar","nyckel":"utskick.instantly_konton"},"kommandobryggan":{"vy":"Utskick","falt":"utskick.instantly_konton"},"angra":true,"status":"migration 079","sites":"att_bygga","anmarkning":"Avsändarkonton i Instantly (kommaseparerade) på utskicksdomänen, aldrig huvuddomänen."},{"id":"utskick.scb_bas_url","omrade":"utskick","kalla":{"tabell":"zeus_installningar","nyckel":"utskick.scb_bas_url"},"kommandobryggan":{"vy":"Utskick","falt":"utskick.scb_bas_url"},"angra":true,"status":"migration 079","sites":"att_bygga","anmarkning":"Adressen till SCB:s API för företagsregistret. Tom tills Tobias har åtkomst; bara scb.se godtas."}];
const EXTRA_PROJECT_SETTINGS=[
  ['projekt.uppdrag_budget_sek','Budget per projektuppdrag (kr)','Standardbudget för ett bygg- eller marknadsuppdrag.'],
  ['projekt.uppdrag_per_dygn','Projektuppdrag per dygn','0 stoppar nya projektuppdrag.'],
  ['projekt.marknad_per_vecka','Marknadsuppdrag per vecka','Gäller när projektet har mandatet organiskt.'],
  ['projekt.repo','GitHub-repo för projekt','En mapp per projekt.'],
  ['projekt.vercel_team','Vercel-team','Tomt betyder personligt Vercel-konto.'],
  ['projekt.doman','Projektdomän','Tomt tills domänen är köpt och kopplad.'],
  ['granskning.bygge','Oberoende granskning av leverans','Ett bygge levereras först efter godkänd granskning.'],
  ['granskning.projekt','Oberoende granskning av projekt','Ett projekt publiceras först efter godkänd granskning.'],
  ['granskning.annan_leverantor','Annan leverantör som granskare','Granskaren ska skilja sig från byggaren.'],
  ['bygge.max_rattningar','Max automatiska rättningar','Antal rättningar innan eskalering.'],
  ['projekt.max_underkanda','Max underkända granskningar i rad','Därefter pausas projektet.'],
  ['stripe.livelage','Stripe-liveläge','På = bara skarpa Stripe-betalningar räknas.'],
  ['godkannande.vanta_s','Väntetid före parkering (sekunder)','Hur länge köragenten väntar på ditt svar.'],
  ['godkannande.giltig_timmar','Godkännande giltigt (timmar)','Därefter räknas frågan som nej.'],
  ['komponent.per_vecka','Komponentuppdrag per vecka','0 stänger komponentbevakningen.'],
  ['komponent.uppdrag_budget_sek','Budget per komponentuppdrag (kr)','Räknas mot projektets byggbudget.'],
  ['komponent.licenser','Tillåtna komponentlicenser','SPDX-licenser, kommaseparerade.'],
  ['komponent.max_kb','Max komponentstorlek (KB)','Sammanlagd storlek för komponentfiler.'],
  ['rad.tak_per_ide_sek','Kostnadstak per idé och rond (kr)','Analysen av en idé stoppas när ronden kostat taket. Höj taket för en enskild idé på idékortet.']
].map(([id,label,anmarkning])=>({id,omrade:'projekt och leveransgrindar',kalla:{tabell:'zeus_installningar',nyckel:id},kommandobryggan:{vy:'Projekt',falt:id},angra:true,status:'migration',sites:'byggd',anmarkning}));
SETTING_REGISTRY.push(...EXTRA_PROJECT_SETTINGS);
const PROVIDER_CONTRACT={"description":"Leverantörer i växeln (spec 0.8). Samma id:n i zeus_providers (migration 038, mistral i 046), i nyckelsidans kontrakt och i routningen. kan_anropas_av_vaxeln = det finns kod för leverantören i Edge Functionen; övriga hoppas över och loggas.","leverantorer":[{"id":"anthropic","namn":"Anthropic (Claude)","api":"anthropic_messages","region":"us","nyckelformat":"api_nyckel","personuppgifter_ok":true,"kan_anropas_av_vaxeln":true},{"id":"openai","namn":"OpenAI (GPT)","api":"openai_chat","region":"us","nyckelformat":"api_nyckel","personuppgifter_ok":true,"kan_anropas_av_vaxeln":false},{"id":"gemini_aistudio","namn":"Google Gemini (AI Studio)","api":"gemini","region":"global","nyckelformat":"api_nyckel","personuppgifter_ok":false,"kan_anropas_av_vaxeln":false},{"id":"gemini_vertex_eu","namn":"Google Gemini (Vertex AI, EU)","api":"vertex_gemini","region":"eu","nyckelformat":"servicekonto_json","personuppgifter_ok":true,"kan_anropas_av_vaxeln":true},{"id":"moonshot","namn":"Moonshot (Kimi K3)","api":"openai_chat","region":"cn","nyckelformat":"api_nyckel","personuppgifter_ok":false,"kan_anropas_av_vaxeln":false},{"id":"deepinfra","namn":"DeepInfra (Kimi K3)","api":"openai_chat","region":"us","nyckelformat":"api_nyckel","personuppgifter_ok":false,"kan_anropas_av_vaxeln":false},{"id":"nebius","namn":"Nebius Token Factory (Kimi K3, EU)","api":"openai_chat","region":"eu","nyckelformat":"api_nyckel","personuppgifter_ok":false,"kan_anropas_av_vaxeln":false},{"id":"mistral","namn":"Mistral (EU)","api":"openai_chat","region":"eu","nyckelformat":"api_nyckel","personuppgifter_ok":false,"kan_anropas_av_vaxeln":true},{"id":"jev","namn":"Jev (TypeSafe AI)","api":"jev","region":"okand","nyckelformat":"api_nyckel","personuppgifter_ok":false,"kan_anropas_av_vaxeln":false}],"ovriga_nyckeltyper":["composio","stripe","github","supabase","instantly","other"],"servicekonto_json":{"galler":"gemini_vertex_eu","kravda_falt":["type","project_id","client_email","private_key","private_key_id"],"type":"service_account","last4":"de fyra sista tecknen i private_key_id","region":"inställningen leverantor.gemini_vertex_eu.region (zeus_installningar), inte en del av nyckeln"},"standard_tillatna":{"zeus":["anthropic","openai","gemini_aistudio","gemini_vertex_eu","moonshot","deepinfra","nebius"],"refraim":["anthropic","openai","gemini_aistudio","gemini_vertex_eu","moonshot","deepinfra","nebius"],"mingle":["anthropic","openai","gemini_vertex_eu"],"aurefold":["anthropic","openai","gemini_aistudio","gemini_vertex_eu","moonshot","deepinfra","nebius"]}};
VIEW_SCHEMAS.zeus_rad_status=@contract("views/zeus_rad_status.row.schema.json");
VIEW_SCHEMAS.zeus_rad_katalog=@contract("views/zeus_rad_katalog.row.schema.json");
VIEW_SCHEMAS.zeus_projekt_drift=@contract("views/zeus_projekt_drift.row.schema.json");
RPC_SCHEMAS['zeus_rad_starta.args.schema']=@contract("rpc/zeus_rad_starta.args.schema.json");
RPC_SCHEMAS['zeus_rad_starta.response.schema']=@contract("rpc/zeus_rad_starta.response.schema.json");
RPC_SCHEMAS['zeus_contract_version.response.schema']=@contract("rpc/zeus_contract_version.response.schema.json");
RPC_SCHEMAS['zeus_projekt_pausa.args.schema']=@contract("rpc/zeus_projekt_pausa.args.schema.json");
RPC_SCHEMAS['zeus_projekt_pausa.response.schema']=@contract("rpc/zeus_projekt_pausa.response.schema.json");
VIEW_SCHEMAS.zeus_vaxel_log=@contract("views/zeus_vaxel_log.row.schema.json");
VIEW_SCHEMAS.zeus_modul_anrop=@contract("views/zeus_modul_anrop.row.schema.json");
VIEW_SCHEMAS.zeus_projekt_forlopp=@contract("views/zeus_projekt_forlopp.row.schema.json");
VIEW_SCHEMAS.zeus_projekt_infrastruktur=@contract("views/zeus_projekt_infrastruktur.row.schema.json");
VIEW_SCHEMAS.zeus_projekt_produktkrav=@contract("views/zeus_projekt_produktkrav.row.schema.json");
VIEW_SCHEMAS.zeus_projekt_tillagg_status=@contract("views/zeus_projekt_tillagg_status.row.schema.json");
VIEW_SCHEMAS.zeus_uppdrag_blockerade=@contract("views/zeus_uppdrag_blockerade.row.schema.json");
VIEW_SCHEMAS.zeus_arbetslage=@contract("views/zeus_arbetslage.row.schema.json");
const THIN_TABLES={
  zeus_rad_status:()=>sb.from('zeus_rad_status'),
  zeus_rad_katalog:()=>sb.from('zeus_rad_katalog'),
  zeus_tidslogg:()=>sb.from("zeus_tidslogg"),zeus_drift_dygn:()=>sb.from("zeus_drift_dygn"),zeus_agartid_vecka:()=>sb.from("zeus_agartid_vecka"),zeus_selftest_logg:()=>sb.from("zeus_selftest_logg"),
  zeus_felko:()=>sb.from("zeus_felko"),
  zeus_uppdrag_blockerade:()=>sb.from("zeus_uppdrag_blockerade"),
  zeus_arbetslage:()=>sb.from("zeus_arbetslage"),
  zeus_projekt_drift:()=>sb.from("zeus_projekt_drift"),
  zeus_projekt_forlopp:()=>sb.from("zeus_projekt_forlopp"),
  zeus_projekt_infrastruktur:()=>sb.from('zeus_projekt_infrastruktur'),
  zeus_projekt_produktkrav:()=>sb.from('zeus_projekt_produktkrav'),
  zeus_projekt_tillagg_status:()=>sb.from('zeus_projekt_tillagg_status'),
  zeus_workspaces:()=>sb.from("zeus_workspaces"),zeus_workspace_oversikt:()=>sb.from("zeus_workspace_oversikt"),
  zeus_providers:()=>sb.from("zeus_providers"),zeus_routing:()=>sb.from("zeus_routing"),
  zeus_model_locks:()=>sb.from("zeus_model_locks"),zeus_model_prices:()=>sb.from("zeus_model_prices"),
  zeus_model_price_schedule:()=>sb.from("zeus_model_price_schedule"),zeus_klasser:()=>sb.from("zeus_klasser"),
  zeus_installningar:()=>sb.from("zeus_installningar"),zeus_installning_logg:()=>sb.from("zeus_installning_logg"),
  zeus_vaxel_statistik:()=>sb.from("zeus_vaxel_statistik"),zeus_vaxel_log:()=>sb.from("zeus_vaxel_log"),
  zeus_vaxel_rekommendation:()=>sb.from("zeus_vaxel_rekommendation"),zeus_model_prices_idag:()=>sb.from("zeus_model_prices_idag"),
  zeus_modell_godkannande:()=>sb.from("zeus_modell_godkannande"),agent_schedules:()=>sb.from("agent_schedules"),
  zeus_bygguppdrag:()=>sb.from("zeus_bygguppdrag"),
  zeus_bestallning_status:()=>sb.from("zeus_bestallning_status"),
  zeus_eskaleringar_oppna:()=>sb.from("zeus_eskaleringar_oppna"),
  zeus_bygg_status:()=>sb.from("zeus_bygg_status")
};
const THIN_PK={zeus_workspaces:['id'],zeus_providers:['id'],zeus_routing:['id'],zeus_model_locks:['id'],zeus_model_prices:['provider','model'],zeus_model_price_schedule:['provider','model','giltig_fran'],zeus_klasser:['klass'],zeus_installningar:['nyckel'],agent_schedules:['id']};
const FIELD_LABELS={name:'Namn',purpose:'Syfte',phase:'Fas',repo_url:'GitHub-adress',database_ref:'Databasreferens',site_url:'Webbadress',rules:'Regler',mandate:'Mandat',status:'Status',is_test:'Testarbetsyta',monthly_budget_sek:'Månadsbudget (kr)',tillatna_leverantorer:'Tillåtna leverantörer',vaxel_pa:'Modellvalet aktiverat',aktiv:'Aktiv',personuppgifter_ok:'Personuppgifter tillåtna',namn:'Namn',anteckning:'Anteckning',klass:'Uppgiftsklass',ordning:'Ordning',provider:'Leverantör',model:'Modell-id',verktyg:'Tillåtna verktyg',orsak:'Orsak till lås',giltig_till:'Gäller till (datum och tid)',tier:'Nivå',sek_per_mtok_in:'Inmatning: kr / miljon tokens',sek_per_mtok_out:'Svar: kr / miljon tokens',sek_per_mtok_cache_las:'Cacheläsning: kr / miljon tokens',sek_per_mtok_cache_skriv:'Cacheskrivning: kr / miljon tokens',lang_kontext_troskel:'Tröskel för långt underlag',lang_kontext_faktor:'Prisfaktor för långt underlag',kalla:'Priskälla',kontrollerad_den:'Pris kontrollerat datum',giltig_fran:'Gäller från (datum och tid)',beskrivning:'Beskrivning',max_tokens_tak:'Token-tak',varde:'Värde',goal:'Uppdrag',run_at:'Tid (Europe/Stockholm)',run_dow:'Veckodag (0–6, tomt = varje dag)',run_dom:'Dag i månaden (1–31, tomt = varje dag)',enabled:'Aktivt',budget_gated:'Budgetvillkor',requires_capability:'Krävd köragentförmåga',workspace_id:'Arbetsyta'};
const SCHEDULE_FIELDS={name:{type:'string'},goal:{type:'string'},run_at:{type:'string'},run_dow:{type:['integer','null']},run_dom:{type:['integer','null']},enabled:{type:'boolean'},budget_gated:{type:'boolean'},requires_capability:{type:['string','null']},workspace_id:{type:'string'}};
let thinReady=false,thinLoading=false,thinGeneration=0,thinLoaded=false,thinDirty=false,thinData={},thinWorkspace=null,buildPending=null;
const UNDO_MIGRATION_READY=true;
const driftBusy=new Set(),driftUncertain=new Set();
const thinActions=new Map();let thinActionId=0;
function thinMessage(s){($("projectDriftMessage")||$("thinMessage")).textContent=s;}
function thinAction(fn,label,disabled=false){const id=String(++thinActionId);thinActions.set(id,fn);return `<button type="button" data-thin-action="${id}" ${disabled?'disabled':''}>${esc(label)}</button>`;}
function resetThin(){resetDriftStatus();if(typeof resetOutreach==='function')resetOutreach();if(typeof resetIdeas==='function')resetIdeas();if(typeof resetArchive==='function')resetArchive();if(typeof resetCosts==='function')resetCosts();if(typeof resetProduktkrav==='function')resetProduktkrav();if(typeof resetProjektTillagg==='function')resetProjektTillagg();++thinGeneration;reviewSelection.clear();proposalBusy=false;proposalUncertain=false;deliveryBusy.clear();$('proposalTitle').value='';$('proposalMessage').textContent='';$('proposalReset').hidden=true;$('enqueue').disabled=true;timeBusy=false;timeUncertain=false;$('timeMinutes').value='';$('timeNote').value='';$('timeMessage').textContent='';$('timeEntries').innerHTML='';$('timeSave').disabled=true;driftBusy.clear();driftUncertain.clear();$('driftFelko').innerHTML='';$('driftMessage').textContent='';thinReady=false;thinLoaded=false;thinDirty=false;thinWorkspace=null;thinData={};projectDriftReport=null;projectDriftReportLoaded=false;projectDriftReportLoading=false;thinActions.clear();buildPending=null;ZEUS_WORKSPACE_ID=null;$('buildSend').disabled=true;['thinStats','thinCalls','thinRecommendations','thinAudit','thinApproved','thinPricesToday','buildList','overviewGates','deliveryStatus','deliveryMessage','overviewTime','overviewBudget','overviewStability','overviewSelftests','reviewSkills','proposalCouncils'].forEach(id=>$(id).innerHTML='');document.querySelectorAll('.setting-body').forEach(n=>{n.innerHTML='Väntar på inloggning.';});}
function thinTable(headers,rows){return rows.length?'<div class="table-scroll" tabindex="0" role="region" aria-label="Tabell"><table><thead><tr>'+headers.map(h=>'<th>'+esc(h)+'</th>').join('')+'</tr></thead><tbody>'+rows.map(r=>'<tr>'+r.map(c=>'<td>'+c+'</td>').join('')+'</tr>').join('')+'</tbody></table></div>':'<p class="muted">Inga registrerade data.</p>';}
function thinMoney(v){return v===null||v===undefined||!Number.isFinite(Number(v))?'—':Number(v).toLocaleString('sv-SE',{minimumFractionDigits:2,maximumFractionDigits:4})+' kr';}
// 131: projektuppdrag ligger i arbetsytan projekt (081); deras blockerare ska synas bredvid Zeus egna.
const BLOCKERADE_ARBETSYTOR=['zeus','projekt'];
// Felkön visar båda arbetsytorna (197): ett projektbygge som fastnat syns här, inte bara Zeus egna uppdrag.
const FELKO_ARBETSYTOR=['zeus','projekt'];
function rowScope(table,row){if(table==='zeus_felko')return FELKO_ARBETSYTOR.includes(row.arbetsyta);if(table==='zeus_rad_status')return row.arbetsyta==='zeus';if(table==='zeus_uppdrag_blockerade')return BLOCKERADE_ARBETSYTOR.includes(row.arbetsyta);return table==='zeus_workspaces'||table==='zeus_workspace_oversikt'?row.id===thinWorkspace?.id:['zeus_model_locks','agent_schedules','zeus_vaxel_statistik','zeus_vaxel_log'].includes(table)?row.workspace_id===thinWorkspace?.id:true;}
async function thinReadProjektTillagg(){
  const rows=[];
  for(let start=0;start<5000;start+=200){
    const {data,error}=await THIN_TABLES.zeus_projekt_tillagg_status().select('*').order('tillagg_id',{ascending:true}).range(start,start+199);
    if(error||!Array.isArray(data)||data.some(row=>!schemaCheck(VIEW_SCHEMAS.zeus_projekt_tillagg_status,row)))return {rows:[],error:true};
    rows.push(...data.filter(r=>rowScope('zeus_projekt_tillagg_status',r)));
    if(data.length<200)return {rows,error:false};
  }
  return {rows:[],error:true};
}
async function thinRead(table){
  if(table==='zeus_projekt_tillagg_status')return thinReadProjektTillagg();
  let q=THIN_TABLES[table]().select('*');
  if(table==='zeus_tidslogg')q=q.order('created_at',{ascending:false}).limit(20);
  if(table==='zeus_drift_dygn')q=q.order('dag',{ascending:false}).limit(14);
  if(table==='zeus_agartid_vecka')q=q.order('vecka',{ascending:false}).limit(4);
  if(table==='zeus_selftest_logg')q=q.order('kord_at',{ascending:false}).limit(200);
  if(table==='zeus_projekt_drift')q=q.order('godkand_at',{ascending:false});
  if(table==='zeus_projekt_produktkrav')q=q.order('version',{ascending:false}).limit(200);
  if(table==='zeus_rad_status')q=q.eq('arbetsyta','zeus').order('created_at',{ascending:false});
  if(table==='zeus_felko')q=q.in('arbetsyta',FELKO_ARBETSYTOR).order('felko_at',{ascending:false}).limit(100);
  if(table==='zeus_uppdrag_blockerade')q=q.in('arbetsyta',BLOCKERADE_ARBETSYTOR).order('created_at',{ascending:true}).limit(50);
  if(table==='zeus_arbetslage')q=q.order('ordning',{ascending:true}).limit(200);
  if(['zeus_workspaces','zeus_workspace_oversikt'].includes(table))q=q.eq('slug','zeus');
  if(['zeus_model_locks','agent_schedules','zeus_vaxel_statistik','zeus_vaxel_log'].includes(table))q=q.eq('workspace_id',thinWorkspace.id);
  if(['zeus_installning_logg','zeus_vaxel_log','zeus_bygguppdrag'].includes(table))q=q.order('created_at',{ascending:false}).limit(100);
  const {data,error}=await q;
  // En vy som inte finns i databasen (migrationen är inte installerad) är inte ett läsfel: funktionen finns inte än.
  if(error&&(error.code==='PGRST205'||error.code==='42P01'))return {rows:[],error:true,saknas:true};
  if(error||!Array.isArray(data))return {rows:[],error:true};
  if(VIEW_SCHEMAS[table]&&data.some(row=>!schemaCheck(VIEW_SCHEMAS[table],row)))return {rows:[],error:true};
  return {rows:data.filter(r=>rowScope(table,r)),error:false};
}
async function loadThin(force=false){
  if(thinLoading||thinLoaded&&!force)return;
  if(force&&thinDirty&&!confirm('Uppdatera och kasta osparade inställningar?'))return;
  thinLoading=true;const generation=thinGeneration;
  try{
    const version=await sb.rpc("zeus_contract_version");
    if(generation!==thinGeneration)return;
    const v=version.data;
    thinReady=!version.error&&schemaCheck(RPC_SCHEMAS['zeus_contract_version.response.schema'],v)&&['nycklar','arbetsytor','vaxel','installningar'].every(k=>v[k]===2);
    const ws=await sb.from("zeus_workspaces").select('*').eq('slug','zeus').maybeSingle();
    if(generation!==thinGeneration)return;
    if(ws.error||!ws.data||!KEY_UUID.test(ws.data.id))throw new Error('workspace');
    thinWorkspace=ws.data;
    const tables=Object.keys(THIN_TABLES).filter(t=>t!=='zeus_workspaces');
    const result=await Promise.all(tables.map(async t=>[t,await thinRead(t)]));
    if(generation!==thinGeneration)return;
    thinData=Object.fromEntries(result);thinData.zeus_workspaces={rows:[thinWorkspace],error:thinReady&&!schemaCheck(VIEW_SCHEMAS.zeus_workspaces,thinWorkspace)};
    thinLoaded=true;thinDirty=false;thinActions.clear();
    ensureProjectDriftUi();
    ($("projectDriftBackend")||$("thinBackend")).textContent=thinReady?'Ansluten. Dina ändringar loggas.'+(UNDO_MIGRATION_READY?'':' Ångra är tills vidare avstängd.'):'Väntar på godkänd aktivering av migration 036/038. Tillgängliga data visas; redigering, bygguppdrag och Ångra är avstängda.';
    $("buildSend").disabled=!thinReady;
    if(!thinData.zeus_felko.error)driftUncertain.clear();
    renderThin();
  }catch(e){
    if(generation!==thinGeneration)return;
    console.error('Zeus settings refresh failed:',e?.stack||e?.message);
    thinReady=false;$("buildSend").disabled=true;updateProposalActionState();($("projectDriftBackend")||$("thinBackend")).textContent='Vyn kunde inte färdigställas. Uppdatera och kontrollera Kör. Inget sparande är aktiverat.';
  }finally{thinLoading=false;}
}
function fieldSchema(table,column,row){
  if(table==='zeus_installningar'&&column==='varde')return {type:row.typ==='bool'?'boolean':row.typ==='heltal'?'integer':'string',minimum:row.min==null?undefined:Number(row.min),maximum:row.max==null?undefined:Number(row.max),pattern:row.monster||undefined};
  return VIEW_SCHEMAS[table]?.properties[column]||SCHEDULE_FIELDS[column]||{type:'string'};
}
function fieldHtml(table,col,row){
  const schema=fieldSchema(table,col,row),value=row[col],types=Array.isArray(schema.type)?schema.type:[schema.type];
  const nullable=types.includes('null'),label=FIELD_LABELS[col]||col,attr=`name="${esc(col)}" data-column="${esc(col)}" ${!thinReady?'disabled':''}`;
  let input;
  if(col==='workspace_id')input=`<input ${attr} value="${esc(thinWorkspace.id)}" readonly>`;
  else if(schema.enum)input=`<select ${attr}>${schema.enum.filter(x=>!KEY_RETIRED.includes(x)||x===value).map(x=>`<option value="${esc(x??'')}" ${x===value?'selected':''}>${esc(x??'Alla klasser')}</option>`).join('')}</select>`;
  else if(types.includes('boolean'))input=`<select ${attr}><option value="true" ${value===true?'selected':''}>Ja</option><option value="false" ${value===false?'selected':''}>Nej</option></select>`;
  else if(types.includes('array')&&schema.items?.enum)input=`<select ${attr} multiple size="${Math.min(schema.items.enum.length,7)}">${schema.items.enum.filter(x=>!KEY_RETIRED.includes(x)||(value||[]).includes(x)).map(x=>`<option value="${esc(x)}" ${(value||[]).includes(x)?'selected':''}>${esc(KEY_PROVIDERS[x]||x)}</option>`).join('')}</select><small>Välj en eller flera.</small>`;
  else if(types.includes('integer')||types.includes('number'))input=`<input ${attr} type="number" step="${types.includes('integer')?'1':'any'}" value="${esc(value??'')}" ${schema.minimum!==undefined?`min="${schema.minimum}"`:''} ${schema.maximum!==undefined?`max="${schema.maximum}"`:''}>`;
  else input=`<textarea ${attr} rows="${['rules','purpose','goal','beskrivning'].includes(col)?3:1}">${esc(value??'')}</textarea>`;
  return `<label>${esc(label)}${input}${nullable?'<small>Tomt = inget värde.</small>':''}</label>`;
}
function fieldValue(table,col,row,node){
  const schema=fieldSchema(table,col,row),types=Array.isArray(schema.type)?schema.type:[schema.type],s=node.value.trim();
  let value;
  if(schema.enum)value=s===''&&schema.enum.includes(null)?null:s;
  else if(types.includes('array'))value=[...node.selectedOptions].map(x=>x.value);
  else if(types.includes('boolean'))value=s==='true';
  else if(s===''&&types.includes('null'))value=null;
  else if(types.includes('integer')||types.includes('number')){if(s==='')throw new Error('Fyll i '+(FIELD_LABELS[col]||col));value=Number(s);}
  else value=node.value;
  if(!schemaCheck(schema,value))throw new Error('Kontrollera '+(FIELD_LABELS[col]||col));
  return value;
}
function pkFilter(q,table,row){for(const k of THIN_PK[table]||[])q=q.eq(k,row[k]);return q;}
function settingForm(item,row,create=false){
  const table=item.kalla.tabell;
  const columns=item.kalla.nyckel?['varde']:item.kalla.kolumner;
  const fields=create?[...new Set([...(THIN_PK[table]||[]).filter(k=>k!=='id'),...columns])]:columns;
  const title=table==='zeus_workspaces'?'zeus':row.klass||row.nyckel||[row.provider,row.model].filter(Boolean).join(' / ')||row.namn||row.name||row.id||'Ny rad';
  return `<form class="setting-form" data-thin-form="${esc(item.id)}" data-row-id="${esc(create?'new':row.id||JSON.stringify((THIN_PK[table]||[]).map(k=>row[k])))}"><b>${esc(create?'Lägg till':title)}</b>${fields.map(col=>fieldHtml(table,col,row)).join('')}<button type="submit" ${!thinReady?'disabled':''}>${item.id==='modellas'?'Besluta och spara lås':'Spara ändring'}</button>${!create&&table==='zeus_model_locks'?thinAction(()=>removeLock(row),'Ta bort modellåset',!thinReady):''}<span role="status" class="setting-result"></span></form>`;
}
function renderSettings(){
  for(const item of SETTING_REGISTRY){
    if(['nycklar','beslutskon'].includes(item.id))continue;
    const el=document.getElementById('setting-'+item.id);if(!el)continue;
    const table=item.kalla.tabell,result=thinData[table];
    if(!result||result.error){el.innerHTML='<p class="muted">Inställningen kunde inte läsas från databasen och kan därför inte ändras just nu. Sidan försöker igen vid nästa uppdatering.</p>';continue;}
    const rows=result.rows.filter(r=>!item.kalla.nyckel||r.nyckel===item.kalla.nyckel);
    el.innerHTML=rows.map(r=>settingForm(item,r)).join('')||'<p class="muted">Ingen inställning registrerad.</p>';
    if(['zeus_model_locks','zeus_routing','zeus_model_price_schedule','agent_schedules'].includes(table)){
      const fresh={workspace_id:thinWorkspace.id};
      el.innerHTML+=`<details><summary>Lägg till</summary>${settingForm(item,fresh,true)}</details>`;
    }
    el.querySelectorAll('form').forEach(form=>{
      const id=form.dataset.rowId;const row=id==='new'?{workspace_id:thinWorkspace.id}:rows.find(r=>(r.id||JSON.stringify((THIN_PK[table]||[]).map(k=>r[k])))===id);
      form.oninput=()=>{thinDirty=true;};form.onsubmit=e=>{e.preventDefault();saveSetting(form,item,row,id==='new');};
    });
  }
}
async function saveSetting(form,item,row,create){
  if(!thinReady||form.dataset.busy)return;
  const table=item.kalla.tabell,button=form.querySelector('button[type="submit"]'),message=form.querySelector('.setting-result');
  const generation=thinGeneration;
  try{
    if(!rowScope(table,row))throw new Error('Endast zeus är öppet för ändring.');
    const patch={};for(const node of form.querySelectorAll('[data-column]'))patch[node.dataset.column]=fieldValue(table,node.dataset.column,row,node);
    if(table==='zeus_model_locks'){
      const until=new Date(patch.giltig_till).getTime(),now=Date.now();
      if(!Number.isFinite(until)||until<=now||until>now+30*86400000)throw new Error('Välj en sluttid inom 30 dagar, enligt Tobias beslut.');
      if(!patch.orsak?.trim())throw new Error('Ange orsaken till ditt modellås.');
    }
    if(table==='zeus_installningar'&&row.nyckel==='modellas.max_dagar'&&patch.varde>30)throw new Error('Spec 0.9 tillåter högst 30 dagar.');
    if(table==='agent_schedules')patch.workspace_id=thinWorkspace.id;
    if(create&&['zeus_model_locks','zeus_routing','agent_schedules'].includes(table))patch.id=crypto.randomUUID();
    form.dataset.busy='true';button.disabled=true;message.textContent='Sparar…';
    let q=create?THIN_TABLES[table]().insert(patch):pkFilter(THIN_TABLES[table]().update(patch),table,row);
    if(!create){
      if(row.updated_at)q=q.eq('updated_at',row.updated_at);
      else for(const col of Object.keys(patch))if(row[col]===null)q=q.is(col,null);else if(typeof row[col]!=='object'&&row[col]!==undefined)q=q.eq(col,row[col]);
    }
    const result=await q.select('*');
    if(generation!==thinGeneration)return;
    if(result.error){message.textContent='Databasen avvisade ändringen. Ingen bekräftelse. Uppdatera och kontrollera loggen.';return;}
    if(!result.data?.length){message.textContent='Raden har ändrats eller åtkomst saknas. Uppdatera före nytt försök.';return;}
    thinDirty=false;message.textContent=UNDO_MIGRATION_READY?'Sparad och loggad. Ångra finns i ändringsloggen.':'Sparad och loggad. Ångra väntar på migration 039.';
    Object.assign(row,result.data[0]);await refreshThinAudit(generation);await loadKeys(true);
  }catch(e){if(generation===thinGeneration)message.textContent=e.message||'Kunde inte bekräfta ändringen.';}
  finally{if(generation===thinGeneration){delete form.dataset.busy;button.disabled=!thinReady;}}
}
// Proposal review uses the existing owner-only council contract; never the task insert.
const reviewSelection=new Set();
let proposalBusy=false,proposalUncertain=false;
function updateProposalActionState(){
 const catalog=thinData.zeus_rad_katalog,available=catalog&&!catalog.error&&catalog.rows.some(s=>s.roll==='expert'&&s.aktiv&&s.tillatna_arbetsytor.includes('zeus'));
 const title=$('proposalTitle').value.trim(),goal=$('goal').value.trim(),selected=reviewSelection.size;
 const missing=!thinReady?'Väntar på verifierad anslutning.':!available?'Expertgranskningarna är inte tillgängliga. Uppdatera listan.':title.length<3?'Skriv en titel med minst 3 tecken.':goal.length<10?'Beskriv vad du vill få utvärderat med minst 10 tecken.':!selected?'Välj minst en expertskill.':selected>8?'Välj högst åtta expertskills.':'';
 $('enqueue').disabled=!!missing||proposalBusy||proposalUncertain;
 $('enqueue').title=missing;
 $('proposalHint').textContent=proposalUncertain?'Kontrollera rådens lista innan ett nytt försök.':proposalBusy?'Skickar för utvärdering…':missing||'Klart att skicka till rådet. Inget bygge startas.';
}
$('proposalTitle').addEventListener('input',updateProposalActionState);
$('goal').addEventListener('input',updateProposalActionState);
function renderProposalCouncils(){
 const councils=thinData.zeus_rad_status;
 if(!councils||councils.error){$('proposalCouncils').textContent='Rådens status kunde inte hämtas.';return;}
 const rows=councils.rows.filter(r=>r.arbetsyta==='zeus').slice().sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at))).slice(0,5);
 $('proposalCouncils').innerHTML=rows.length?'<h3>Senaste utvärderingar</h3>'+rows.map(r=>'<article class="task-card"><b>'+esc(recentTaskTitle(r.fraga))+'</b><p class="muted">'+esc(r.status==='klar'?(r.domare_status==='completed'?'Utlåtande klart':'Avslutat — kontrollera resultatet'):r.status==='domaren'?'Domaren granskar':r.status==='experterna'?'Expertskills arbetar':'I kö')+'</p>'+(r.utlatande?'<details><summary>Rådets utlåtande</summary><p class="full-text">'+esc(r.utlatande)+'</p></details>':'')+(r.utlatande_fil?'<button data-council-report="'+esc(r.id)+'">Öppna hela utlåtandet</button>':'')+'</article>').join(''):'<p class="muted">Inga utvärderingar startade ännu.</p>';
 $('proposalCouncils').querySelectorAll('[data-council-report]').forEach(b=>{b.onclick=()=>{const row=rows.find(r=>r.id===b.dataset.councilReport);if(row?.utlatande_fil)openReportByPath(row.utlatande_fil);};});
}
async function startProposal(){
 if(proposalBusy||proposalUncertain)return;
 const title=$('proposalTitle').value.trim(),goal=$('goal').value.trim(),catalog=thinData.zeus_rad_katalog;
 if(!thinReady||!catalog||catalog.error){$('proposalMessage').textContent='Väntar på verifierad skillkatalog. Ingen beställning startas.';return;}
 const selected=[...reviewSelection];
 const allowed=new Set(catalog.rows.filter(s=>s.roll==='expert'&&s.aktiv&&s.tillatna_arbetsytor.includes('zeus')).map(s=>s.id));
 const args={p_titel:title,p_fraga:goal,p_skills:selected};
 if(selected.some(id=>!allowed.has(id))||!schemaCheck(RPC_SCHEMAS['zeus_bestallning_skapa.args.schema'],args)){$('proposalMessage').textContent='Ange en titel (3–200 tecken), en fråga (10–4 000 tecken) och 1–8 tillgängliga expertskills.';return;}
 const generation=thinGeneration;proposalBusy=true;$('enqueue').disabled=true;$('proposalMessage').textContent='Skapar beställningen och startar rådets utvärdering…';
 try{
   const {data,error}=await sb.rpc('zeus_bestallning_skapa',args);
   if(generation!==thinGeneration)return;
   if(error||!schemaCheck(RPC_SCHEMAS['zeus_bestallning_skapa.response.schema'],data))throw new Error();
   if($('goal').value.trim()===goal)$('goal').value='';if($('proposalTitle').value.trim()===title)$('proposalTitle').value='';
   reviewSelection.clear();
   $('proposalMessage').textContent='Inget bygge har startats. Beställningen är skapad och rådets utvärdering pågår.';
   await refreshDelivery(generation);
   if(generation!==thinGeneration)return;
   renderReviewSkills();renderProposalCouncils();renderDeliveryProgress();
 }catch{
   if(generation!==thinGeneration)return;
   proposalUncertain=true;$('proposalMessage').textContent='Beställningen kunde inte bekräftas. Kontrollera statusen innan du skickar igen.';
   $('proposalReset').hidden=false;
 }finally{if(generation===thinGeneration){proposalBusy=false;updateProposalActionState();}}
}

$('reviewSkills').onchange=e=>{
 const input=e.target.closest?.('input[data-review-skill]');if(!input||input.disabled)return;
 if(input.checked)reviewSelection.add(input.dataset.reviewSkill);else reviewSelection.delete(input.dataset.reviewSkill);
 updateProposalActionState();
};
$('proposalReset').onclick=()=>{
 if(proposalBusy||!confirm('Har du kontrollerat rådens lista? Ett nytt försök kan skapa ytterligare en utvärdering om den första startades.'))return;
 proposalUncertain=false;updateProposalActionState();$('proposalReset').hidden=true;$('proposalMessage').textContent='Kontroll genomförd av dig. Du kan lämna ett nytt förslag när expertgranskningarna är tillgängliga.';
};

function renderReviewSkills(){
 const catalog=thinData.zeus_rad_katalog,el=$('reviewSkills');
 if(!catalog||catalog.error){el.textContent='Expertgranskningarna kunde inte hämtas. Uppdatera listan för att försöka igen. Förslag kan inte skickas förrän katalogen är verifierad.';updateProposalActionState();return;}
 const order={expert:0,domare:1,board:2};
 const rows=catalog.rows.slice().sort((a,b)=>order[a.roll]-order[b.roll]||a.namn.localeCompare(b.namn,'sv'));
 const allowed=new Set(rows.filter(s=>s.roll==='expert'&&s.aktiv&&s.tillatna_arbetsytor.includes('zeus')).map(s=>s.id));
 for(const id of reviewSelection)if(!allowed.has(id))reviewSelection.delete(id);
 el.innerHTML=rows.length?rows.map(s=>{
 const available=allowed.has(s.id),judge=s.roll==='domare',board=s.roll==='board';
 const status=!s.aktiv?'Pausad':!s.tillatna_arbetsytor.includes('zeus')?'Inte tillgänglig för Zeus':board?'Sista bedömningen efter ronderna':judge?'Sammanfattar rådets granskning':'Expertskill · tillgänglig';
 return '<div class="skill-row"><div class="skill-choice">'+(judge||board?'<b>'+esc(s.namn)+'</b>':'<label><input type="checkbox" data-review-skill="'+esc(s.id)+'"'+(reviewSelection.has(s.id)?' checked':'')+(!available?' disabled':'')+'>'+esc(s.namn)+'</label>')+'<span class="muted">'+esc(status)+'</span></div><details><summary>Om denna skill</summary><p>'+esc(s.beskrivning)+'</p></details></div>';
 }).join(''):'<p class="muted">Inga expertgranskningar är registrerade i Zeus rådskatalog ännu.</p>';
 updateProposalActionState();
}
$('reviewSkillsRefresh').onclick=()=>loadThin(true);

let projectDriftSelected=null,projectDriftBusy=false,projectDriftReport=null,projectDriftReportLoading=false,projectDriftReportLoaded=false;
const PROJECT_BUILD_LABELS={vantar:'Väntar på första bygget',bygger:'Byggs',klar:'Klart, marknadsförs'};
function ensureProjectDriftUi(){
  const card=$("card-project-v2");if(!card||card.dataset.projectDriftReady)return;
  card.dataset.projectDriftReady='true';
  const workspaceLabels={'arbetsyta.mandat':'Mandat','arbetsyta.status':'Arbetsytans status','arbetsyta.budget':'Arbetsytans budget','arbetsyta.beskrivning':'Beskrivning och kopplingar','arbetsyta.regler':'Projektregler','arbetsyta.test':'Testarbetsyta'};
  const workspaceSettings=SETTING_REGISTRY.filter(item=>Object.hasOwn(workspaceLabels,item.id));
  card.innerHTML=`<div class="row" style="justify-content:space-between"><h2>Projekt</h2><button id="projectDriftRefresh" type="button">Uppdatera projekt</button></div><p id="projectDriftBackend" role="status" aria-live="polite">Kontrollerar kontraktet…</p><p class="muted">Projekt hämtas från den verifierade körvyn. Zeus bygger, publicerar och marknadsför inom ditt godkända mandat; här kan du följa och pausa.</p><div id="projectDriftList"></div><section id="projectDriftDetail" class="project-panel" hidden></section><p id="projectDriftMessage" role="status" aria-live="polite"></p><details class="advanced"><summary>Projektinställningar</summary><p class="muted">Ändringar loggas och börjar gälla för kommande projektuppdrag.</p>${workspaceSettings.map(item=>`<details class="setting-group" data-setting="${esc(item.id)}"><summary>${esc(workspaceLabels[item.id])}</summary><div id="setting-${esc(item.id)}" class="setting-body">Väntar på verifierade data.</div></details>`).join('')}${EXTRA_PROJECT_SETTINGS.map(item=>`<details class="setting-group" data-setting="${esc(item.id)}"><summary>${esc(item.anmarkning||item.id)}</summary><div id="setting-${esc(item.id)}" class="setting-body">Väntar på verifierade data.</div></details>`).join('')}</details>`;
  $("card-portfolio")?.setAttribute('hidden','');
  $("projectDriftRefresh").onclick=()=>loadThin(true);
  card.addEventListener('click',e=>{const select=e.target.closest('[data-project-drift-id]');if(select){projectDriftSelected=select.dataset.projectDriftId;renderProjectDrift();return;}const pause=e.target.closest('[data-project-pause]');if(pause)projectPause(pause.dataset.projectPause,pause.dataset.projectPauseAction==='pause');});
}
function projectDriftStatus(row){return row.projekt_status==='pausad'?'Pausat':row.projekt_status==='dödad'?'Stoppat':'Aktivt';}
function projectDriftBuild(row){const lage=typeof projektByggLage==='function'&&typeof forloppRad==='function'?projektByggLage(forloppRad(row.project_id)):null;if(lage)return lage.etikett+' · ingen körning pågår';return row.bygg_status?PROJECT_BUILD_LABELS[row.bygg_status]||'Okänd byggstatus':'Ej publicering i mandatet';}
function projectDriftMoney(v){return v===null||v===undefined?'—':thinMoney(v);}
function renderProjectDrift(){
  const data=thinData.zeus_projekt_drift, list=$("projectDriftList"), detail=$("projectDriftDetail");if(!list||!detail)return;
  const rows=data&&!data.error?data.rows||[]:[];
  commandProjectRows=data&&!data.error?rows:null;updateCommandProject();
  const link=document.querySelector('[data-view-link="projects"]');if(link){let badge=link.querySelector('[data-project-count]');if(!badge){badge=document.createElement('span');badge.dataset.projectCount='true';badge.className='chip';link.append(' ',badge);}const failed=!data||data.error,active=rows.filter(r=>r.projekt_status==='aktiv').length;badge.textContent=failed?'—':String(active);badge.title=failed?'Status okänd: projektlistan kunde inte hämtas':'';badge.hidden=!failed&&!active;}
  if(typeof renderBlockers==='function')renderBlockers();
  if(!data||data.error){list.innerHTML='<p class="muted">Projektlistan kunde inte hämtas. Projektstatus är okänd. Uppdatera projekt; om felet kvarstår, kontrollera Kör.</p>';detail.hidden=true;return;}
  if(!rows.some(r=>r.project_id===projectDriftSelected))projectDriftSelected=rows[0]?.project_id||null;
  list.innerHTML=rows.length?`<div class="project-drift-list">${rows.map(r=>`<button type="button" class="project-drift-card" data-project-drift-id="${esc(r.project_id)}" aria-pressed="${r.project_id===projectDriftSelected}"><span><strong>${esc(r.projekt)}</strong><small>${esc(projectDriftStatus(r))} · ${esc(projectDriftBuild(r))}</small></span>${r.url&&r.url.startsWith('https://')?'<span class="project-drift-link">Öppna</span>':''}</button>`).join('')}</div>`:'<p class="muted">Inga projekt med körmandat ännu.</p>';
  const row=rows.find(r=>r.project_id===projectDriftSelected);if(!row){detail.hidden=true;return;}detail.hidden=false;
  const mandate=(row.mandat||[]).map(x=>`<li>${esc(IDEA_MANDAT[x]||(x==='research'?'Research':x))}</li>`).join('')||'<li>Inget mandat registrerat.</li>';
  const url=row.url&&row.url.startsWith('https://')?`<a href="${esc(row.url)}" target="_blank" rel="noopener noreferrer">${esc(row.url)}</a>`:'Ingen publicerad adress ännu.';
  // Rita bara om när innehållet ändras: annars försvinner det ägaren skriver vid varje uppdatering.
  const detailHtml=`<div class="project-detail-top"><div><span class="project-status${row.projekt_status==='dödad'?' status-dead':row.projekt_status==='pausad'?' status-paused':''}">${esc(projectDriftStatus(row))}</span>${row.projekt_status==='dödad'?'<p class="project-delivery-warning" role="status">Projektet har stoppats. Det betyder inte att något är färdigbyggt eller levererat.</p>':''}<h3>${esc(row.projekt)}</h3><p>${url}</p></div><button type="button" data-project-pause="${esc(row.project_id)}" data-project-pause-action="${row.projekt_status==='aktiv'?'pause':'resume'}">${row.projekt_status==='aktiv'?'Pausa projekt':'Återstarta'}</button></div><div class="project-metrics"><article class="project-metric"><h3>Bygge</h3><strong>${projectDriftMoney(row.forbrukat_bygge_sek)} av ${projectDriftMoney(row.budget_bygge_sek)}</strong></article><article class="project-metric"><h3>Utskick</h3><strong>${projectDriftMoney(row.forbrukat_utskick_sek)} av ${projectDriftMoney(row.budget_utskick_sek)}</strong></article><article class="project-metric"><h3>Annonser bokade</h3><strong>${projectDriftMoney(row.bokat_annonser_sek)} av ${projectDriftMoney(row.budget_annonser_sek)}</strong></article><article class="project-metric"><h3>Verktyg</h3><strong>${projectDriftMoney(row.budget_verktyg_sek)}</strong></article><article class="project-metric"><h3>Försäljning</h3><strong>${projectDriftMoney(row.intakt_verifierad_sek)}</strong><p>${row.erbjudanden??0} erbjudanden i Stripe</p></article></div><div class="project-detail-grid"><section class="project-panel"><h3>Vad Zeus har gjort</h3><p>${esc(row.sammanfattning||'Ingen sammanfattning ännu.')}</p><p class="muted">Publicerad: ${esc(projectDate(row.publicerad_at))} · Klar: ${esc(projectDate(row.klar_at))} · Senaste uppdrag: ${esc(projectDate(row.senaste_uppdrag))}</p><h3>Veckorapport</h3><pre id="projectDriftReport" style="white-space:pre-wrap;word-break:break-word">${projectDriftReportLoading?'Hämtar senaste projektrapport…':esc(projectDriftReport?.content||'Ingen projektrapport har publicerats ännu.')}</pre></section><aside><section class="project-panel"><h3>Mandat</h3><ul>${mandate}</ul></section><section class="weekly-report"><h3>Stoppvillkor</h3><p>${esc(row.stoppvillkor||'Inget stoppvillkor registrerat.')}</p></section></aside></div>`;
  if(detail.dataset.sig!==detailHtml){detail.innerHTML=detailHtml;detail.dataset.sig=detailHtml;}
  if(!projectDriftReportLoaded)loadProjectDriftReport();
  if(typeof renderProjektForlopp==='function')renderProjektForlopp(row.project_id);
  if(typeof renderProjektProduktkrav==='function')renderProjektProduktkrav(row.project_id);
}
async function loadProjectDriftReport(){
  if(projectDriftReportLoading)return;projectDriftReportLoading=true;const generation=thinGeneration;
  try{const r=await sb.from('agent_reports').select('id,path,title,content,updated_at').like('path','docs/rapporter/projekt-%').order('updated_at',{ascending:false}).limit(1);if(generation!==thinGeneration)return;projectDriftReport=r.error||!r.data?.length?null:r.data[0];}
  catch{if(generation===thinGeneration)projectDriftReport=null;}finally{if(generation===thinGeneration){projectDriftReportLoading=false;projectDriftReportLoaded=true;renderProjectDrift();}}
}
async function projectPause(id,pause,bekraftat=false){
  if(!thinReady||projectDriftBusy||!KEY_UUID.test(id))return;const args={p_projekt:id,p_pausa:pause};if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_pausa.args.schema'],args))return;
  if(!bekraftat&&!confirm(pause?'Allt arbete i projektet stoppas: bygge, marknadsföring, utskick och annonser.':'Projektet återstartas och får ta emot nya uppdrag inom sitt mandat.'))return;
  projectDriftBusy=true;thinMessage(pause?'Pausar projekt…':'Återstartar projekt…');
  try{const r=await sb.rpc("zeus_projekt_pausa",{p_projekt:args.p_projekt,p_pausa:args.p_pausa});if(r.error){const msg=String(r.error.message||'').replace(/^.*zeus_spärr:\s*/,'');throw Error(msg||'Åtgärden kunde inte bekräftas.');}if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_pausa.response.schema'],r.data)||r.data.project_id!==id||r.data.status!==(pause?'pausad':'aktiv'))throw Error('Åtgärden kunde inte bekräftas.');thinMessage(pause?'Projektet är pausat.':'Projektet är återstartat.');await loadThin(true);}catch(e){thinMessage(e.message||'Åtgärden kunde inte bekräftas. Uppdatera projektvyn.');}finally{projectDriftBusy=false;}
}
function renderThin(readOnly=false){
  ensureProjectDriftUi();
  if(!readOnly)renderReviewSkills();renderProposalCouncils();
  const standardBudget=thinData.zeus_installningar?.rows.find(r=>r.nyckel==='uppdrag.standardbudget_sek');
  $('proposalBudget').textContent=standardBudget? 'Budget per rådsuppdrag: '+thinMoney(standardBudget.varde)+'. Expertgranskningarna och Domaren delar Zeus månadstak.':'Standardbudget kunde inte hämtas. Zeus kontrollerar budgeten innan modellanrop.';
  const stats=thinData.zeus_vaxel_statistik;
  $("thinStats").innerHTML=stats.error?'Statistik kunde inte hämtas.':thinTable(['Klass','Leverantör / modell','Anrop','Godkända','Underkända','Kostnad','Kr / godkänt resultat'],stats.rows.map(r=>[esc(r.klass),esc(r.provider+' / '+r.model),esc(r.anrop),esc(r.godkanda),esc(r.underkanda),thinMoney(r.kostnad_sek),r.godkanda>0?thinMoney(r.kostnad_per_godkant_sek):'Saknar godkända resultat']));
  const calls=thinData.zeus_vaxel_log;
  $("thinCalls").innerHTML=calls.error?'Anropslogg v2 väntar på migration / anslutning.':thinTable(['Tid','Klass / modell','Tokens in / ut','Kostnad','Resultat','Promptversion','Trace-id'],calls.rows.map(r=>[esc(r.created_at),esc(r.klass+' / '+r.provider+' / '+r.model),esc((r.tokens_in??'—')+' / '+(r.tokens_out??'—')),thinMoney(r.kostnad_sek),esc(r.status)+' · '+esc(r.godkand===null?'ej bedömd':r.godkand?'godkänd':'underkänd')+(r.fel?'<br>'+esc(r.fel):''),esc(r.prompt_version||'—'),esc(r.trace_id||'—')]));
  const rec=thinData.zeus_vaxel_rekommendation;
  $("thinRecommendations").innerHTML=rec.error?'Rekommendationerna kunde inte läsas; inga visas.':rec.rows.length?thinTable(['Klass','Nuvarande','Rekommenderad','Kr / godkänt','Underlag','Ditt val'],rec.rows.map(r=>[esc(r.klass),esc(r.nuvarande_model)+'<br>'+thinMoney(r.nuvarande_kostnad_per_godkant_sek),esc(r.rekommenderad_provider+' / '+r.rekommenderad_model),thinMoney(r.rekommenderad_kostnad_per_godkant_sek),esc(r.underlag_godkanda)+' godkända',thinAction(()=>applyRecommendation(r),'Använd billigare godkänd modell',!thinReady||!thinWorkspace.tillatna_leverantorer?.includes(r.rekommenderad_provider)||r.underlag_godkanda<1)])):'Inga billigare godkända modeller med tillräckligt underlag. Ingen modell utses till gratis för att den saknar godkända resultat.';
  $("thinApproved").innerHTML=thinData.zeus_modell_godkannande.error?'Godkännanden kunde inte hämtas.':thinTable(['Klass','Modell','Godkänd'],thinData.zeus_modell_godkannande.rows.map(r=>[esc(r.klass),esc(r.provider+' / '+r.model),esc(r.godkand?'Ja':'Nej')]));
  $("thinPricesToday").innerHTML=thinData.zeus_model_prices_idag.error?'Dagens priser kunde inte hämtas.':thinTable(['Modell','In / ut per miljon tokens'],thinData.zeus_model_prices_idag.rows.map(r=>[esc(r.provider+' / '+r.model),thinMoney(r.sek_per_mtok_in)+' / '+thinMoney(r.sek_per_mtok_out)]));
  if(!readOnly){renderSettings();renderThinAudit();}renderProjectDrift();renderBuildList();renderFelko();renderOverview();
  if(typeof renderArbetslage==='function')renderArbetslage();
}
async function applyRecommendation(r){
  if(!thinReady||!thinWorkspace.tillatna_leverantorer?.includes(r.rekommenderad_provider))return;
  const generation=thinGeneration;
  const {data,error}=await sb.rpc("zeus_routing_satt_forst",{p_klass:r.klass,p_provider:r.rekommenderad_provider,p_model:r.rekommenderad_model});
  if(generation!==thinGeneration)return;
  if(error||!schemaCheck(RPC_SCHEMAS['zeus_routing_satt_forst.response.schema'],data)){thinMessage('Bytet kunde inte bekräftas. Uppdatera och kontrollera ändringsloggen före nytt försök.');return;}
  thinMessage('Routningen ändrad av dig. Databasen loggar ändringen; provuppgifterna ska köras på servern.');await loadThin(true);
}
async function removeLock(row){
  if(!thinReady||!rowScope('zeus_model_locks',row)||!confirm('Ta bort modellåset? Ändringen loggas och kan ångras.'))return;
  const generation=thinGeneration;
  const {data,error}=await sb.from("zeus_model_locks").delete().eq('id',row.id).eq('workspace_id',thinWorkspace.id).eq('giltig_till',row.giltig_till).select('id');
  if(generation!==thinGeneration)return;
  thinMessage(error||!data?.length?'Låset kunde inte tas bort eller har ändrats. Uppdatera och kontrollera loggen.':'Modellåset borttaget av dig och loggat.');
  await loadThin(true);
}
function auditInScope(r){const val=r.efter||r.fore||{};return r.tabell==='zeus_workspaces'?val.id===thinWorkspace.id:['zeus_model_locks','agent_schedules'].includes(r.tabell)?val.workspace_id===thinWorkspace.id:true;}
function renderThinAudit(){
  const data=thinData.zeus_installning_logg;
  if(!data||data.error){$("thinAudit").innerHTML='Ändringslogg och Ångra väntar på migration 038 / anslutning.';return;}
  const undone=new Set(data.rows.filter(r=>r.angrar).map(r=>r.angrar));
  $("thinAudit").innerHTML=thinTable(['Vem / när','Inställning','Före → efter','Transaktion','Åtgärd'],data.rows.filter(auditInScope).map(r=>[esc(r.aktor)+'<br>'+esc(r.created_at),esc(r.tabell)+'<br>'+esc((r.andrade_falt||[]).join(', ')),`<details><summary>Visa ändring</summary><pre>${esc(JSON.stringify(r.fore,null,2))}</pre><pre>${esc(JSON.stringify(r.efter,null,2))}</pre></details>`,esc(r.transaktion),undone.has(r.id)?'Ångrad':thinAction(()=>undoSetting(r),'Ångra hela ändringen',!thinReady||!UNDO_MIGRATION_READY)]));
}
function renderFelko(){
  const data=thinData.zeus_felko;
  if(!data||data.error){$('driftFelko').innerHTML='<p class="muted">Fastnade uppdrag kunde inte verifieras. Inga åtgärder är aktiverade.</p>';return;}
  const rows=data.rows.filter(r=>rowScope('zeus_felko',r));
  $('driftFelko').innerHTML=rows.length?thinTable(['Uppdrag','Försök / kostnad','Senaste fel','Fastnat sedan','Åtgärd'],rows.map(r=>[
    '<span class="status-pill">'+esc(r.arbetsyta==='projekt'?'Projekt':'Zeus')+'</span> '+esc(r.mal||r.id),esc(r.forsok)+' / '+thinMoney(r.cost_sek),esc(r.felko_orsak)+(r.senaste_fel?'<br>'+esc(r.senaste_fel):''),esc(r.felko_at),
    thinAction(()=>felkoAtgard(r.id,'kor_igen'),'Kör igen',!thinReady||driftBusy.has(r.id)||driftUncertain.has(r.id))+' '+thinAction(()=>felkoAtgard(r.id,'avfarda'),'Avfärda',!thinReady||driftBusy.has(r.id)||driftUncertain.has(r.id))
  ])):'<p class="muted">Inga uppdrag har fastnat.</p>';
}
async function refreshFelko(generation=thinGeneration){
  const data=await thinRead('zeus_felko');if(generation!==thinGeneration)return;
  thinData.zeus_felko=data;renderFelko();
}
async function felkoAtgard(id,action){
  const row=thinData.zeus_felko?.rows.find(r=>r.id===id&&rowScope('zeus_felko',r));
  const args={p_task_id:id,p_atgard:action};
  if(!thinReady||!row||driftBusy.has(id)||driftUncertain.has(id)||!schemaCheck(RPC_SCHEMAS['zeus_felko_atgard.args.schema'],args))return;
  if(!confirm(action==='kor_igen'?'Köa uppdraget igen? Kontrollera först tidigare resultat och eventuella sidoeffekter. Tidigare kostnad ligger kvar.':'Avfärda det fastnade uppdraget? Det avbryts och körs inte igen.'))return;
  const generation=thinGeneration;driftBusy.add(id);renderFelko();$('driftMessage').textContent='Skickar din åtgärd…';
  try{
    const {data,error}=await sb.rpc('zeus_felko_atgard',args);
    if(generation!==thinGeneration)return;
    if(error||!schemaCheck(RPC_SCHEMAS['zeus_felko_atgard.response.schema'],data)||data!==action)throw new Error('unconfirmed');
    $('driftMessage').textContent=action==='kor_igen'?'Uppdraget är köat igen. Köragenten följer budget och mandat.':'Uppdraget är avfärdat.';
    await refreshFelko(generation);
  }catch{
    if(generation!==thinGeneration)return;
    driftUncertain.add(id);$('driftMessage').textContent='Åtgärden kunde inte bekräftas. Uppdatera körstatus och kontrollera uppdraget före nytt försök.';
  }finally{
    if(generation===thinGeneration){driftBusy.delete(id);renderFelko();}
  }
}
$('driftRefresh').onclick=()=>loadThin(true);
async function refreshThinAudit(generation=thinGeneration){const data=await thinRead('zeus_installning_logg');if(generation!==thinGeneration)return;thinData.zeus_installning_logg=data;renderThinAudit();}
async function undoSetting(row){
  if(!thinReady||!UNDO_MIGRATION_READY||!confirm('Ångra alla ändringar i transaktion '+row.transaktion+'? Databasen kontrollerar om något har ändrats sedan dess.'))return;
  const generation=thinGeneration;
  const {data,error}=await sb.rpc("zeus_installning_angra",{p_logg_id:row.id});
  if(generation!==thinGeneration)return;
  if(error||!schemaCheck(RPC_SCHEMAS['zeus_installning_angra.response.schema'],data)){thinMessage('Ångra avvisades eller kunde inte bekräftas. Ändringen kan redan vara ångrad eller ha ändrats igen. Uppdatera loggen.');await refreshThinAudit(generation);return;}
  thinMessage('Ångrat: '+data.andringar+' ändringar i samma transaktion.');await loadThin(true);
}
function renderBuildList(){
  const data=thinData.zeus_bygguppdrag;
  $("buildList").innerHTML=data?.error?'Bygguppdrag väntar på migration 038.':thinTable(['Titel','Ansvarig','Status','GitHub'],(data?.rows||[]).map(r=>[esc(r.titel),esc(r.byggare),esc(r.status==='ny'?'Köat — väntar på serverfunktionen':r.status),safeGithub(r.github_url)?`<a href="${esc(r.github_url)}" target="_blank" rel="noopener">#${esc(r.github_nummer)}</a>`:'Inget ärende skapat än']));
}
function safeGithub(url){try{const u=new URL(url);return u.protocol==='https:'&&u.hostname==='github.com'&&/^\/Carneteg\/Project-Zeus\/issues\/\d+$/i.test(u.pathname);}catch{return false;}}
$("thinRefresh").onclick=async()=>{await loadThin(true);await loadKeys(true);};
$("buildSend").onclick=async()=>{
  if(!thinReady||$("buildSend").disabled)return;
  const p={p_byggare:$("buildOwner").value,p_titel:$("buildTitle").value.trim(),p_beskrivning:$("buildDescription").value.trim()};
  const fingerprint=JSON.stringify(p);if(!buildPending||buildPending.fingerprint!==fingerprint)buildPending={fingerprint,id:crypto.randomUUID()};
  const args={...p,p_request_id:buildPending.id};
  if(!schemaCheck(RPC_SCHEMAS['zeus_bygguppdrag_skapa.args.schema'],args)){$("buildMessage").textContent='Fyll i titel och beskrivning enligt kontraktet.';return;}
  $("buildSend").disabled=true;const generation=thinGeneration;
  try{
    const {data,error}=await sb.rpc("zeus_bygguppdrag_skapa",{p_byggare:args.p_byggare,p_titel:args.p_titel,p_beskrivning:args.p_beskrivning,p_request_id:args.p_request_id});
    if(generation!==thinGeneration)return;
    if(error||!schemaCheck(RPC_SCHEMAS['zeus_bygguppdrag_skapa.response.schema'],data))throw new Error();
    $("buildMessage").textContent=data.status==='skapad'?'GitHub-ärendet är skapat.':data.status==='ny'?'Bygguppdraget är köat. Serverfunktionen för GitHub återstår; inget ärende har skapats än.':'Servern rapporterar fel. Kontrollera listan före nytt försök.';
    thinData.zeus_bygguppdrag=await thinRead('zeus_bygguppdrag');if(generation===thinGeneration)renderBuildList();
  }catch{if(generation===thinGeneration)$("buildMessage").textContent='Kunde inte bekräfta resultatet. Samma uppdrag använder samma request-id vid nytt försök; kontrollera listan först.';}
  finally{if(generation===thinGeneration)$("buildSend").disabled=!thinReady;}
};
document.addEventListener('click',async e=>{
  const button=e.target.closest('[data-thin-action]');if(!button||button.disabled)return;
  const fn=thinActions.get(button.dataset.thinAction);if(!fn)return;
  button.disabled=true;
  try{await fn();}catch{thinMessage('Åtgärden kunde inte bekräftas. Uppdatera och kontrollera loggen.');}
  finally{if(button.isConnected)button.disabled=!thinReady;}
});
function renderNextSchedule(rows,error){
 if(error){$('overviewNext').textContent='Scheman kunde inte hämtas.';return;}
 const now=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date()).replace(',','');
 const day=now.slice(0,10),clock=now.slice(-5),base=new Date(day+'T12:00:00Z'),candidates=[];
 for(const row of rows||[]){if(!row.enabled||!/^\d{2}:\d{2}/.test(String(row.run_at)))continue;
  for(let i=0;i<40;i++){const d=new Date(base);d.setUTCDate(d.getUTCDate()+i);const date=d.toISOString().slice(0,10),time=String(row.run_at).slice(0,5);
   if(row.run_dom!=null&&d.getUTCDate()!==Number(row.run_dom)||row.run_dow!=null&&d.getUTCDay()!==Number(row.run_dow)||date===row.last_run_on||i===0&&time<=clock)continue;
   candidates.push({when:date+' '+time,name:row.name});break;
  }
 }
 candidates.sort((a,b)=>a.when.localeCompare(b.when));const next=candidates[0];
 $('overviewNext').innerHTML=next?'<b>'+esc(next.name)+'</b><br>'+esc(next.when)+' svensk tid<p class="muted">Schemat köar ett uppdrag. Körningen beror på kapacitet, budget och godkännanden.</p>':'Inga kommande aktiva scheman.';
}
