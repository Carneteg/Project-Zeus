-- 365: en byggorder lämnas in med sin PR och sin SHA i samma sats, och ett tekniskt hinder i granskningen stoppar
-- ordern med ett ärende i stället för att lämna den hängande. Beställt av Codex i PR #1104 (ärende #1096, steg 1).
--
-- Driftfyndet (Codex, 23-26/11): rökprovet nådde steget pr fyra nätter i rad och slutade på sluttid med ordern i
-- granskas utan granskare. Rotorsaken, läst i repot: 273:s kandidatgrind zeus_modellanslutning_kandidat (klassen
-- granska) kräver zeus_byggorder.head_sha på orderns uppdrag, men 249:s zeus_byggorder_inlamnad(uuid, numeric) sätter
-- bara status och kostnad. head_sha och pr_nummer sätts först av 245:s zeus_forsok_logga, som molnet anropar när
-- körningen slutar (cloud/projektpr.py, finally), alltså efter granskningen. Växeln (index.ts, steget före varje
-- granskningsanrop med recovery) hoppar då över varje granskarmodell: "reservmodellen saknar verifierad behörighet för
-- arbetsrollen".
--
-- 365 gör (inga ändrade befintliga funktioner, inga nya tabeller eller kolumner, inga nya inställningar, inga nya
-- rättigheter för anon eller authenticated; två nya triggrar, en på zeus_forsok och en på agent_tasks; en ny
-- händelsetyp i agent_events, granskningshinder_365_fel, som bara skrivs när avfärdandet ur felkön självt går fel):
--   1. Överlagringen zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text), returns
--      void som den gamla. Samma behörighet (bara service_role eller ett anrop utan API-roll), samma kostnadsregel och
--      samma övergång byggs -> granskas som 249:s, och i samma sats pr_nummer = p_pr och head_sha = p_head. Raden låses
--      (select ... for update) före prövningen. p_pr ska vara > 0 och p_head exakt 40 hexadecimala gemener (som
--      kolumnens check och molnets SHA-mönster). Står ordern redan i granskas med samma PR och SHA ändras ingenting
--      (idempotent, kostnaden räknas inte om); med en annan PR eller SHA nekas anropet med zeus_spärr. Den gamla
--      signaturen (två parametrar) är orörd: källkontrollen nedan kräver dess md5 före och efter.
--   2. zeus_byggorder_granskningshinder(p_order uuid, p_head text, p_motivering text), returns jsonb. Molnet anropar den
--      när reservgranskningen inte kan göras (ingen granskarfamilj skild från byggaren, en kortad eller binär diff, ett
--      ogiltigt utlåtande); svaret läses inte av molnet. Behörighet som ovan. Ordern ska stå i granskas och p_head vara
--      exakt den inlämnade SHA:n (en order som lämnats in med 249:s två parametrar har ingen och nekas); motiveringen
--      10-2000 tecken. Funktionen tar 343:s lås för projektet (pg_advisory_xact_lock, samma nyckel som rökprovets svep)
--      före orderns rad, så att hindret och svepet inte kan låsa varandra. Då, i samma transaktion:
--        - ett ärende via 253:s zeus_arende_oppna: klass arbete, kalla granskningshinder, ansvarig codex (molnets
--          reservgranskning, som 337:s tekniska baslinjehinder hos codex), med order, uppdrag, PR och SHA. Ett ärende
--          med klass arbete och ansvarig codex startar ingen utredning (261/284) och ingen ägarfråga (253/269).
--          Signaturen: i ett vanligt projekt granskningshinder365:<order>:<sha> (samma order och SHA ger samma ärende).
--          I rökprovets sandlåda (zeus_rokprov_projekt) granskningshinder365:rokprov:<projekt>:del<nr>: sandlådan får
--          en ny plan och en ny order varje natt, så med orderns id i signaturen blev det ett nytt öppet ärende per
--          natt så länge samma hinder består. Nu räknas samma öppna ärende upp (antal, senast sedd, beskrivning och
--          underlag från den senaste natten; order, PR och SHA i ärendets kolumner är den första nattens). Är ärendet
--          löst öppnas ett nytt. Spärren mot betalda följder beror inte på den signaturen: den ligger i 339:s ärende
--          (per order) och i orderns eget utfall, se punkt 3.
--        - ordern blir stoppad med motiveringen i utfall. Inget underkänt bygge: status blir aldrig underkand, 189/249:s
--          återkoppling (zeus_vaxel_log.godkand) körs inte, och ingen rättning läggs.
--        - 339:s eget ärende för ett tekniskt fel i en stoppad del (zeus_stopp_arende_339, typ tekniskt_fel: kalla
--          stoppad_del, klass arbete, ansvarig claude), med hindret i klartext. Det är spärren mot betalda följder: med
--          det ärendet tar 339:s stoppvakt delen som redan hanterad (zeus_stopp_hantera_339, "redan hanterat"), så den
--          gör aldrig sitt försök med en annan modellfamilj och ställer ingen fråga till ägaren, oavsett vilka försök
--          delens kedja har sedan tidigare och oavsett om och när molnet loggar sitt försök. Ärendet öppnas en gång per
--          order och stängs av 339:s svep när delen inte längre är stoppad eller planen inte längre gäller.
--          339 gör ändå sitt försök om delen redan har en väntande fråga till ägaren (bunten stopp339:<plan>:<del>)
--          eller om orderns ärende hos 339 redan finns som ett tillfälligt hinder (typ hinder): det kan vara läget när
--          delen stoppades tidigare, ägaren hämtade ordern igen (229, 243) och bygget når hindret innan 339:s svep
--          har städat. Hindret stänger därför båda vägarna i samma transaktion, utan att röra 339:s funktioner: en
--          väntande stopp339-fråga för delen blir inaktuell (med hindret i resultatet, som 339 själv gör när en fråga
--          inte längre gäller), och ett befintligt 339-ärende av typen hinder för ordern får typen tekniskt_fel (den
--          tidigare typen sparas i underlaget, och beskrivningen och nästa åtgärd skrivs om så att ärendet säger vad
--          som gäller nu). Efter det ger zeus_stopp_hantera_339 "redan hanterat". Bara orderns eget ärende och bara
--          typen hinder ändras; en besvarad fråga i bunten, andra delars frågor och andra ordrars ärenden rörs inte.
--        - Går hindret självt inte igenom (ett av ärendena går inte att öppna, eller något annat fel i anropet) rullas
--          hela anropet tillbaka och ordern står kvar i granskas. Det läget är INTE fritt från betalda följder: molnet
--          får ett fel och ger runtime_fel, uppdraget avslutas som failed med ett okänt fel ("Oväntat fel i
--          byggflödet") och hamnar i felkön (042). Ordern står i granskas, så 188, 339 och 365 rör den inte. Då gäller
--          Zeus vanliga reaktion på ett okänt fel: i ett vanligt projekt frågar stoppvakten "Zeus har stannat", och
--          261 (regel 29) gör frågan till ett incidentärende hos zeus med en betald modellutredning. Det är samma
--          följd som för varje annat okänt fel i byggflödet, synligt och inte tyst, men det kan kosta en utredning.
--        - uppdraget avfärdas ur felkön om det redan ligger där (failed) när hindret anmäls, med samma uppdatering
--          och samma händelse som triggern i punkt 3. Följden ska inte bero på molnets ordning: #1104 anropar hindret
--          före avslutet, men också ordningen "uppdraget failed först, hindret sedan" slutar utan uppdrag i felkön.
--          (Kör stoppvakten mellan de två stegen i den omvända ordningen kan den redan ha frågat; den luckan stänger
--          365 inte, och molnets ordning i #1104 har den inte.) Går avfärdandet inte att göra står hindret kvar
--          (ordern stoppad, ärendena öppna) och felet loggas som händelsen granskningshinder_365_fel.
--        - rökprovets öppna natt för orderns plan (zeus_rokprov, 343) avslutas med avslut hinder och hindret i klartext;
--          en öppen natt för en annan plan rörs inte.
--        - händelsen granskningshinder i agent_events.
--      Ett andra anrop för en stoppad order med samma SHA och ett befintligt ärende ger samma svar och ändrar ingenting.
--   3. Efter hindret, i molnets ordning (cloud/projektpr.py i PR #1104: hindret anropas i run_order, sedan avslutas
--      uppdraget som failed med reservgranskare_saknas, och sist loggas försöket i finally). Ett granskningshinder är
--      ett systemfel (ingen granskare fanns), inte ett fel hos byggaren:
--        - zeus_granskningshinder_365(order): sant bara när ordern står som stoppad med hindrets eget utfall
--          ("Granskningshinder (365): ...", som bara zeus_byggorder_granskningshinder skriver), har en inlämnad SHA
--          och har hindrets ärende (ordern och SHA:n, eller sandlådans ärende för delen). En order som stoppats på
--          annat sätt träffas inte, och inte heller samma order om den läggs om, byggs igen och stoppas av något annat
--          efter att hindret är löst. Vilka som skriver utfallet: 188 (uppdraget avbrutet eller avfärdat) och 343
--          (rökprovets stopp) skriver över det när de ändrar orderns status. Andra vägar stoppar en order utan att
--          skriva utfallet (185, 211, 229, 240, 249, 251 och 261), men var och en utgår från ett läge där utfallet
--          redan är omskrivet, i samma funktion eller i vägen dit (granskad eller underkänd, eller ett miljöfel).
--          Ingen av dem kan alltså ärva hindrets utfall utan en ändring för hand i SQL.
--        - triggern zeus_z_felko_granskningshinder_365 på agent_tasks (bara när ett uppdrag just gått in i felkön, 042):
--          uppdraget för en sådan order avfärdas direkt (cancelled, händelsen felko_avfarda med orsak
--          granskningshinder), som stoppvakten avfärdar uppdrag i en ersatt plan. Annars frågar stoppvakten "Zeus har
--          stannat", som 261 (regel 29) gör till ett incidentärende hos zeus med en betald modellutredning som kan
--          köra uppdraget igen. 188:s zeus_byggorder_folj_uppdrag rör inte en stoppad order. Andra uppdrag rörs inte:
--          ett äkta fel i en annan order står kvar i felkön. Triggern har ett felblock: går avfärdandet fel går
--          molnets uppdatering ändå igenom (uppdraget blir failed och står i felkön som vilket fel som helst) och
--          felet loggas som händelsen granskningshinder_365_fel. Valet: utan felblock rullas molnets avslut
--          tillbaka, uppdraget står kvar som running tills hängvakten ger timeout och 042 lägger ett nytt försök,
--          tyst. Med felblocket är läget synligt, till priset att Zeus vanliga reaktion på ett uppdrag i felkön
--          gäller (stoppvakten frågar, regel 29 kan ge en betald utredning). 339:s spärr mot ett nytt bygge står
--          kvar i båda fallen.
--        - triggern zeus_forsok_granskningshinder_365 på zeus_forsok (before insert): molnets försök för en sådan order
--          (resultat stoppad, byggarens leverantör och modell, 245:s felsignatur ovrigt) får signaturen system_ci, med
--          den ursprungliga i felsignatur_fore. 261:s zeus_nasta_atgard_leverantorer och _niva, 249:s
--          zeus_forsok_underkant och lärandet bortser redan från system_ci, så byggarens familj räknas inte som
--          misslyckad och utesluts inte ur senare val. Andra försök rörs inte (ett tidigare underkänt bygge i delens
--          kedja räknas som förut).
--   Följden, prövad i tests/db/rokprov_inlamning_365.sh med två valbara modellfamiljer och två varv av stoppvakten:
--     - I ett vanligt projekt (delens första order, och en rättning efter ett underkänt bygge): ordern står kvar som
--       stoppad. Ingen ny order, inget 339-försök, inget nytt uppdrag, ingen molnkörning: inget betalt. Ingen fråga till
--       ägaren, inget incidentärende och ingen utredning av en modell. Uppdraget är avfärdat ur felkön. Projektet har
--       exakt två öppna ärenden: granskningshinder hos codex (rätta granskningen) och stoppad_del hos claude (lägg om
--       delen för hand när granskningen fungerar). Planen fryser alltså inte tyst: 339:s ärende är projektets synliga
--       blockerare, stoppvakten frågar inte om nästa steg medan det är öppet (339) och delen går inte vidare av sig
--       själv. Platstaket (028/044) räknar aktiva projekt och påverkas inte.
--     - I rökprovets sandlåda: samma sak, och 343:s svep (var femte minut) stänger sandlådans plan (ersatt); 339:s svep
--       stänger då ärendet om den stoppade delen, och natten står kvar med avslut hinder och steget pr i stället för
--       att vänta till sluttiden 04:30 UTC. Ärendet hos codex står kvar öppet.
--   Utan punkt 3 och 339:s ärende (läget i granskningen av 52f1d427): försöket räknades som byggarfamiljens
--   misslyckande, 339 gjorde ordern underkänd och lade en betald utredningsorder med en annan familj inom en
--   stoppvaktsrunda, och uppdraget i felkön blev en incident hos zeus. Provet visar det läget med rättningen avslagen.
--
-- Ordningen mot molnet: molnet efter PR #1104 skickar p_pr och p_head i varje projektbygge (granskarfamiljer sätts i
-- _projekt_forbered), inte bara i rökprovet. 365 ska därför vara i drift INNAN #1104 mergas; annars hittar PostgREST
-- ingen funktion med de parametrarna och varje projektbygge stoppas vid inlämningen (runtime_fel). Av samma skäl ska
-- #1104 återställas först om 365 någon gång återställs.
--
-- Källkontroll överst (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning, scripts/isolerat_prov.bas_ordning;
-- inte läst i drift av Claude, så drift-ja:ts kontroll-SELECT i STATUS.json ska visa samma värden):
--   zeus_byggorder_inlamnad(uuid,numeric)                      c50088dfa5c6fd089043f77869633fc0 (249, oförändrad)
--   zeus_arende_oppna(jsonb)                                   edc154d151da430068e777f26ea865f9 (253)
--   zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)   7709f06b2742c69a8803afca9792adbc (273)
--   zeus_byggorder_forsok_kostnad(uuid)                        3f085f4869eb7225e8013a135dd036b1 (249)
--   zeus_request_role()                                        4d2dcb5228d8caa4dfe88777e03a882f
--   zeus_stopp_arende_339(uuid,text,text)                      9eeb427302cc39b3a81d453056285799 (339, anropas, oförändrad)
-- med ägare, ACL, security och search_path, tabellerna zeus_byggorder (pr_nummer, head_sha från 209), zeus_arende,
-- zeus_rokprov, zeus_forsok (felsignatur_fore från 261) och agent_tasks (felkön från 042), och att 339:s
-- zeus_stopp_hantera_339, 261:s zeus_nasta_atgard_leverantorer och _niva och 245:s zeus_forsok_logga finns (deras
-- beteende prövas av självtestet, inte med md5). Driftordning: kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343 (i drift).
-- Nya: de två RPC:erna ovan (bara service_role), zeus_granskningshinder_365(uuid), triggerfunktionerna
-- zeus_forsok_granskningshinder_365() och zeus_felko_granskningshinder_365() och självtestet
-- zeus_selftest_rokprov_inlamning_365() (8 delar, rullas tillbaka; fixturen låser de inställningar självtestet beror på); ingen API-roll kör de fyra sista. Ägare postgres,
-- security definer, search_path public.
-- Självtest: select * from zeus_selftest_rokprov_inlamning_365(); Prov: tests/db/rokprov_inlamning_365.sh (i
-- tests/db/selftest.sh) och tests/test_migration_365.py. Återställning: supabase/rollback/365_rokprov_inlamning_sha.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kalla365$
declare
  r record;
begin
  if to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_arende') is null
     or to_regclass('public.zeus_rokprov') is null or to_regclass('public.agent_events') is null
     or to_regprocedure('public.zeus_stopp_svep_339()') is null or to_regprocedure('public.zeus_rokprov_svep(timestamptz)') is null
     or to_regprocedure('public.zeus_byggorder_uppdrag(uuid)') is null
     or to_regprocedure('public.zeus_byggorder_starta(uuid,uuid)') is null
     or to_regprocedure('public.zeus_byggorder_granskad(uuid,boolean,text)') is null
     or to_regclass('public.zeus_forsok') is null or to_regclass('public.agent_tasks') is null
     or to_regprocedure('public.zeus_forsok_logga(uuid,jsonb)') is null
     or to_regprocedure('public.zeus_nasta_atgard_leverantorer(uuid)') is null
     or to_regprocedure('public.zeus_nasta_atgard_niva(uuid)') is null
     or to_regprocedure('public.zeus_stopp_hantera_339(uuid,boolean)') is null
     or to_regprocedure('public.zeus_stopp_bunt_339(uuid,integer)') is null then
    raise exception '365 kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343. Ingenting ändrat.';
  end if;
  if (select count(*) from pg_attribute a where a.attrelid = 'public.zeus_byggorder'::regclass and not a.attisdropped
        and (a.attname, format_type(a.atttypid, a.atttypmod)) in (('pr_nummer', 'integer'), ('head_sha', 'text'))) <> 2 then
    raise exception '365: zeus_byggorder saknar pr_nummer eller head_sha (209). Ingenting ändrat.';
  end if;
  if (select count(*) from pg_attribute a where a.attrelid = 'public.zeus_forsok'::regclass and not a.attisdropped
        and (a.attname, format_type(a.atttypid, a.atttypmod)) in (('felsignatur', 'text'), ('felsignatur_fore', 'text'),
                                                                 ('testfall', 'boolean'))) <> 3
     or (select count(*) from pg_attribute a where a.attrelid = 'public.agent_tasks'::regclass and not a.attisdropped
           and (a.attname, format_type(a.atttypid, a.atttypmod)) in (('i_felko', 'boolean'), ('felko_orsak', 'text'))) <> 2 then
    raise exception '365: zeus_forsok saknar felsignatur_fore (261) eller agent_tasks saknar felkön (042). Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric)', 'c50088dfa5c6fd089043f77869633fc0',
       '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_arende_oppna(jsonb)', 'edc154d151da430068e777f26ea865f9',
       '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)', '7709f06b2742c69a8803afca9792adbc',
       '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_byggorder_forsok_kostnad(uuid)', '3f085f4869eb7225e8013a135dd036b1',
       '{postgres=X/postgres}|postgres|false|search_path=public'),
      ('public.zeus_request_role()', '4d2dcb5228d8caa4dfe88777e03a882f',
       '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}|postgres|false|search_path=public'),
      ('public.zeus_stopp_arende_339(uuid,text,text)', '9eeb427302cc39b3a81d453056285799',
       '{postgres=X/postgres}|postgres|true|search_path=public')
    ) x(fn, md5, lage) loop
    if to_regprocedure(r.fn) is null
       or md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.md5 then
      raise exception '365: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn)) is distinct from r.lage then
      raise exception '365: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'f37084478774a6481c58af242cbe2476'),
      ('public.zeus_byggorder_granskningshinder(uuid,text,text)', '4c9fdd52df49b1c17513b9eed79828bb'),
      ('public.zeus_granskningshinder_365(uuid)', '248515bf83e1513d371171a6ef8de58e'),
      ('public.zeus_forsok_granskningshinder_365()', '9a10e16b6a5a4919d34025c7a8687992'),
      ('public.zeus_felko_granskningshinder_365()', '28f249ebee21f2b6ecfeafd40c759760'),
      ('public.zeus_selftest_rokprov_inlamning_365()', 'a4ff07ceb06ca5fd27be578d02bf9201')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '365: % finns redan med en annan källa. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  -- Triggernamnen är 365:s egna: finns de redan på en annan funktion är läget okänt.
  if exists (select 1 from pg_trigger t where not t.tgisinternal
               and ((t.tgname = 'zeus_forsok_granskningshinder_365'
                     and (t.tgrelid, t.tgfoid) is distinct from ('public.zeus_forsok'::regclass::oid, to_regprocedure('public.zeus_forsok_granskningshinder_365()')::oid))
                    or (t.tgname = 'zeus_z_felko_granskningshinder_365'
                        and (t.tgrelid, t.tgfoid) is distinct from ('public.agent_tasks'::regclass::oid, to_regprocedure('public.zeus_felko_granskningshinder_365()')::oid)))) then
    raise exception '365: en trigger med 365:s namn finns redan på en annan tabell eller funktion. Ingenting ändrat.';
  end if;
end $kalla365$;

-- ================================================================ 1. inlämningen med PR och SHA
create or replace function public.zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)
returns void language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
begin
  -- 249:s behörighet och kostnadskrav, ordagrant.
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus lämnar in en byggorder';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden ska anges';
  end if;
  -- 365: den inlämnade versionen.
  if p_pr is null or p_pr <= 0 then
    raise exception 'zeus_spärr: PR-numret ska vara ett positivt heltal (365)';
  end if;
  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: SHA:n ska vara exakt 40 hexadecimala tecken med gemener (365)';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is not null and o.status = 'granskas' then
    if o.pr_nummer is not distinct from p_pr and o.head_sha is not distinct from p_head then
      return;  -- samma inlämning igen: ingenting ändras
    end if;
    raise exception 'zeus_spärr: ordern är redan inlämnad med PR #% och SHA %; PR #% med SHA % nekas (365)',
      coalesce(o.pr_nummer::text, '-'), coalesce(o.head_sha, '-'), p_pr, p_head;
  end if;
  if o.id is null or o.status <> 'byggs' then
    raise exception 'zeus_spärr: ordern byggs inte';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas',
         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),
         pr_nummer = p_pr, head_sha = p_head,
         uppdaterad_at = now()
   where id = o.id and status = 'byggs';
  if not found then
    raise exception 'zeus_spärr: ordern byggs inte';
  end if;
  perform set_config('zeus.byggorder_fn', v_flagga, true);
end $$;
revoke all on function public.zeus_byggorder_inlamnad(uuid, numeric, integer, text) from public, anon, authenticated;
grant execute on function public.zeus_byggorder_inlamnad(uuid, numeric, integer, text) to service_role;

-- ================================================================ 2. ett tekniskt hinder i granskningen
create or replace function public.zeus_byggorder_granskningshinder(p_order uuid, p_head text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_motiv text := btrim(coalesce(p_motivering, ''));
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
  v_sig text;
  v_arende uuid;
  v_stopp uuid;
  v_projekt uuid;
  v_natt int;
  v_uflagga text := coalesce(current_setting('zeus.uppdrag_fn', true), '');
  v_avf int := 0;
  v_fel text;
  v_fragor int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus anmäler ett granskningshinder';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningshindret (10–2000 tecken)';
  end if;
  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: SHA:n ska vara exakt 40 hexadecimala tecken med gemener (365)';
  end if;
  -- 343:s lås för projektet före orderns rad (samma ordning som rökprovets svep: låset, sedan raderna), så att
  -- hindret och svepet inte kan låsa varandra.
  select x.project_id into v_projekt from zeus_byggorder x where x.id = p_order;
  if v_projekt is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  perform pg_advisory_xact_lock(hashtext('zeus_rokprov'), hashtext(v_projekt::text));
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  -- Ärendets signatur. I ett vanligt projekt per order och SHA. I rökprovets sandlåda per projekt och del: sandlådan
  -- får en ny plan och en ny order varje natt, och samma hinder ska då räkna upp ett öppet ärende i stället för att
  -- öppna ett nytt per natt. Spärren mot betalda följder beror inte på signaturen (339:s ärende och orderns utfall).
  v_sig := case when o.project_id = zeus_rokprov_projekt()
                then 'granskningshinder365:rokprov:' || o.project_id::text || ':del' || o.del_nr
                else 'granskningshinder365:' || o.id::text || ':' || p_head end;
  -- Samma hinder igen: ordern är redan stoppad av hindret för just den SHA:n och ärendet finns.
  if o.status = 'stoppad' and o.head_sha is not distinct from p_head and zeus_granskningshinder_365(o.id) then
    select a.id into v_arende from zeus_arende a where a.kalla = 'granskningshinder' and a.signatur = v_sig
     order by a.skapad_at desc limit 1;
    if v_arende is not null then
      return jsonb_build_object('status', 'stoppad', 'arende', v_arende, 'ny', false);
    end if;
  end if;
  if o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte (%)', o.status;
  end if;
  if o.head_sha is null then
    raise exception 'zeus_spärr: ordern har ingen inlämnad SHA (365)';
  end if;
  if o.head_sha <> p_head then
    raise exception 'zeus_spärr: SHA:n % är inte den inlämnade (%) (365)', p_head, o.head_sha;
  end if;
  v_arende := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'granskningshinder', 'signatur', v_sig, 'ansvarig', 'codex',
    'project_id', o.project_id, 'order_id', o.id, 'task_id', o.task_id, 'pr_nummer', o.pr_nummer, 'head_sha', p_head,
    'migration', '365',
    'rubrik', left('Granskningshinder: del ' || o.del_nr || ', PR #' || coalesce(o.pr_nummer::text, '?'), 200),
    'beskrivning', left('Molnet kunde inte granska PR #' || coalesce(o.pr_nummer::text, '?') || ' (SHA ' || p_head || ') för del '
                        || o.del_nr || ' (' || o.titel || '): ' || v_motiv, 4000),
    'nasta_atgard', 'Codex utreder hindret i molnets reservgranskning. Ordern är stoppad utan underkänt bygge och utan '
                    || 'rättning. Zeus gör inget betalt försök med en annan modellfamilj och frågar inte ägaren; ärendet '
                    || 'om den stoppade delen ligger hos Claude (339).',
    'underlag', jsonb_build_object('typ', 'granskningshinder', 'order', o.id, 'head_sha', p_head, 'pr', o.pr_nummer,
                                   'motivering', left(v_motiv, 2000))));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = left('Granskningshinder (365): ' || v_motiv, 2000),
         uppdaterad_at = now()
   where id = o.id and status = 'granskas';
  perform set_config('zeus.byggorder_fn', v_flagga, true);
  -- Hindret är ett systemfel (ingen granskare fanns), inte byggarens: 339:s eget ärende för ett tekniskt fel (kalla
  -- stoppad_del, hos Claude) öppnas i samma transaktion. Med det ärendet tar stoppvakten delen som redan hanterad
  -- (zeus_stopp_hantera_339): inget försök med en annan modellfamilj och ingen fråga till ägaren, oavsett vad delens
  -- kedja har för tidigare försök och oavsett när molnet loggar sitt försök. Går ärendet inte att öppna avbryts hela
  -- anropet och ordern står kvar i granskas; molnet ger då runtime_fel, uppdraget hamnar i felkön och Zeus vanliga
  -- reaktion på ett okänt fel gäller (stoppvakten frågar, och 261 regel 29 kan ge en betald utredning).
  v_stopp := zeus_stopp_arende_339(o.id, 'tekniskt_fel',
    left('Granskningshinder (365): ingen granskare kunde pröva PR #' || coalesce(o.pr_nummer::text, '?') || ' (SHA ' || left(p_head, 12)
         || '). Det är ett systemfel, inte byggarens: Zeus gör inget betalt försök med en annan modellfamilj, lägger ingen '
         || 'rättning och frågar inte ägaren. Codex utreder hindret (ärende ' || v_arende || ', kalla granskningshinder); delen '
         || 'läggs om för hand när granskningen fungerar.', 1000));
  -- 339 gör sitt försök med en annan modellfamilj om delen har en väntande fråga till ägaren, eller om orderns ärende
  -- redan finns som ett tillfälligt hinder (zeus_stopp_hantera_339): så kan det stå om delen stoppades tidigare, ägaren
  -- hämtade ordern igen och bygget når hindret innan 339:s svep har städat. Båda vägarna stängs här, utan att 339:s
  -- funktioner ändras: frågan blir inaktuell (som 339 själv gör med en fråga som inte längre gäller), och ärendet får
  -- typen tekniskt_fel med den tidigare typen sparad i underlaget.
  update zeus_agarbeslut
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = left('Granskningshinder (365): ingen granskare kunde pröva PR #' || coalesce(o.pr_nummer::text, '?')
                         || ' för delen. Det är ett systemfel, inte byggarens, så Zeus gör inget försök med en annan modellfamilj '
                         || 'och frågan gäller inte längre. Codex utreder hindret (ärende ' || v_arende || '); delen läggs om för '
                         || 'hand när granskningen fungerar.', 2000)
   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';
  get diagnostics v_fragor = row_count;
  -- Bara orderns eget ärende (v_stopp) och bara typen hinder: ett ärende om ägarens ja eller ett tekniskt fel står som
  -- det är (339 läser bara typen hinder). Texten följer med typen, så ärendet inte fortsätter beskriva det gamla hindret.
  update zeus_arende
     set underlag = underlag || jsonb_build_object('typ', 'tekniskt_fel', 'typ_fore_365', underlag ->> 'typ', 'granskningshinder_365', v_arende),
         beskrivning = left(beskrivning || E'\n' || 'Granskningshinder (365): ordern hämtades igen och ingen granskare kunde pröva PR #'
                            || coalesce(o.pr_nummer::text, '?') || ' (SHA ' || left(p_head, 12) || '). Det tidigare tillfälliga hindret gäller '
                            || 'inte längre; Zeus gör inget försök med en annan modellfamilj. Codex utreder hindret (ärende ' || v_arende || ').', 4000),
         nasta_atgard = 'Claude: lägg om delen för hand när granskningen fungerar (ärendet hos Codex, kalla granskningshinder). '
                        || 'Zeus gör inget eget försök med delen och frågar inte ägaren (365).',
         uppdaterad_at = now()
   where id = v_stopp and kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';
  -- Rökprovets öppna natt för planen avslutas med hindret i stället för att vänta till sluttiden.
  update zeus_rokprov
     set avslut = 'hinder', avslutad_at = now(),
         hinder = left('Granskningshinder (365) för PR #' || coalesce(o.pr_nummer::text, '?') || ' (SHA ' || left(p_head, 12)
                       || '): ' || v_motiv, 2000)
   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;
  get diagnostics v_natt = row_count;
  -- Följden ska inte bero på molnets ordning. Triggern zeus_z_felko_granskningshinder_365 avfärdar uppdraget när det
  -- går in i felkön efter hindret (molnets ordning i #1104). Ligger uppdraget redan i felkön när hindret anmäls
  -- (uppdraget failed först, hindret sedan) avfärdas det här, med samma uppdatering och samma händelse, så att
  -- stoppvakten inte frågar "Zeus har stannat" och 261 (regel 29) inte startar en betald utredning. Går avfärdandet
  -- fel står hindret kvar (ordern är stoppad och ärendena öppna, vilket väger tyngst) och felet loggas som händelse.
  begin
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Avfärdad av Zeus: granskningshindret (365) har ett ärende hos '
                              || 'Codex; uppdraget körs inte igen och utreds inte av en modell.', 2000)
     where id = o.task_id and i_felko and status = 'failed';
    get diagnostics v_avf = row_count;
    perform set_config('zeus.uppdrag_fn', v_uflagga, true);
    if v_avf > 0 then
      insert into agent_events (task_id, event_type, data)
      values (o.task_id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'orsak', 'granskningshinder', 'via', '365', 'order', o.id));
    end if;
  exception when others then
    v_fel := sqlerrm;
    v_avf := 0;
    perform set_config('zeus.uppdrag_fn', v_uflagga, true);
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'granskningshinder_365_fel', jsonb_build_object('steg', 'hindret', 'order', o.id, 'fel', left(v_fel, 500)));
  end;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'granskningshinder', jsonb_build_object('order', o.id, 'project_id', o.project_id, 'pr', o.pr_nummer,
          'head_sha', p_head, 'arende', v_arende, 'stoppad_del', v_stopp, 'rokprov', v_natt > 0,
          'uppdrag_avfardat', v_avf > 0, 'fragor_inaktuella', v_fragor, 'motivering', left(v_motiv, 300)));
  return jsonb_build_object('status', 'stoppad', 'arende', v_arende, 'stoppad_del', v_stopp, 'ny', true, 'rokprov', v_natt > 0,
                            'uppdrag_avfardat', v_avf > 0, 'fragor_inaktuella', v_fragor);
end $$;
revoke all on function public.zeus_byggorder_granskningshinder(uuid, text, text) from public, anon, authenticated;
grant execute on function public.zeus_byggorder_granskningshinder(uuid, text, text) to service_role;

-- ================================================================ 3. efter hindret: systemfel, inte byggarens
-- Sant bara när ordern är stoppad av zeus_byggorder_granskningshinder. Tre saker ska gälla samtidigt:
--   - ordern står som stoppad och har en inlämnad SHA;
--   - orderns utfall är hindrets eget ("Granskningshinder (365): ..."). Bara hindret skriver det. 188 och 343
--     skriver över utfallet när de ändrar orderns status; de vägar som stoppar en order utan att skriva utfallet
--     (185, 211, 229, 240, 249, 251, 261) utgår alla från ett läge där utfallet redan är omskrivet. En order som
--     stoppats på annat sätt har alltså ett annat utfall, också samma order om den läggs om, byggs igen och stoppas
--     av något annat efter att hindret är löst;
--   - hindrets ärende finns (vilken status det än har; molnets avslut hör till samma körning): för ordern och SHA:n i
--     ett vanligt projekt, eller sandlådans ärende för projektet och delen.
-- Allt annat lämnas orört av de två triggrarna nedan.
create or replace function public.zeus_granskningshinder_365(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_byggorder o
     where o.id = p_order and o.status = 'stoppad'
       and (o.head_sha is not null
            and o.utfall like 'Granskningshinder (365): %'
            and exists (select 1 from zeus_arende a
                         where a.kalla = 'granskningshinder'
                           and a.signatur in ('granskningshinder365:' || o.id::text || ':' || o.head_sha,
                                              'granskningshinder365:rokprov:' || o.project_id::text || ':del' || o.del_nr))))
$$;
revoke all on function public.zeus_granskningshinder_365(uuid) from public, anon, authenticated, service_role;

-- Molnet loggar försöket när körningen slutar (cloud/projektpr.py, finally), alltså efter hindret: resultat stoppad med
-- byggarens leverantör och modell, och 245:s zeus_felsignatur ger ovrigt. 261:s zeus_nasta_atgard_leverantorer och
-- _niva räknar varje försök som inte är godkänt och inte har signaturen miljo eller system_ci som byggarfamiljens
-- misslyckande. Försöket för en order som hindret har stoppat får därför signaturen system_ci (261:s värde för ett fel
-- som är kedjans och inte byggarens); den ursprungliga sparas i felsignatur_fore. Inget annat försök rörs.
create or replace function public.zeus_forsok_granskningshinder_365()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.order_id is null or coalesce(new.testfall, false) or new.resultat = 'godkand'
     or coalesce(new.felsignatur, '') in ('miljo', 'system_ci') or not zeus_granskningshinder_365(new.order_id) then
    return new;
  end if;
  new.felsignatur_fore := new.felsignatur;
  new.felsignatur := 'system_ci';
  return new;
end $$;
revoke all on function public.zeus_forsok_granskningshinder_365() from public, anon, authenticated, service_role;
drop trigger if exists zeus_forsok_granskningshinder_365 on public.zeus_forsok;
create trigger zeus_forsok_granskningshinder_365 before insert on public.zeus_forsok
  for each row execute function public.zeus_forsok_granskningshinder_365();

-- Molnet avslutar uppdraget som failed (reservgranskare_saknas) och 042 lägger det i felkön. Utan 365 frågar
-- stoppvakten "Zeus har stannat", som 261 (regel 29) gör till ett incidentärende hos zeus med en betald
-- modellutredning. Hindret har redan sina ärenden, så uppdraget för en order som hindret har stoppat avfärdas ur
-- felkön direkt (som stoppvakten avfärdar uppdrag i en ersatt plan): ingen fråga, ingen incident, ingen utredning och
-- ingen omkörning. 188:s zeus_byggorder_folj_uppdrag rör inte en stoppad order. Bara uppdrag som just gick in i felkön,
-- och bara för en order som hindret har stoppat (zeus_granskningshinder_365): ett äkta fel i en annan order står kvar
-- i felkön och behandlas som vanligt.
-- Felblocket: triggern körs i molnets egen uppdatering (avsluta_uppdrag). Kastar avfärdandet utan felblock rullas
-- molnets uppdatering tillbaka: uppdraget står kvar som running tills hängvakten ger timeout och 042 lägger ett nytt
-- försök, och inget syns. Med felblocket går molnets uppdatering igenom (uppdraget blir failed och står i felkön som
-- vilket annat fel som helst) och felet loggas som händelsen granskningshinder_365_fel. Priset är att Zeus vanliga
-- reaktion på ett uppdrag i felkön då gäller (stoppvakten frågar "Zeus har stannat", och 261 regel 29 kan ge en
-- betald utredning). Det valet är gjort för att ett fel i 365 aldrig ska dölja molnets avslut; 339:s ärende spärrar
-- ett nytt bygge i båda fallen. Går inte ens händelsen att skriva blir det en varning i databasens logg.
-- Triggerns namn (zeus_z_...) lägger den efter de andra efter-triggrarna på agent_tasks (197:s självläkning och
-- modellbyte, som bara rör en planerad order, har då redan gått) och före 356:s zeus_zz_byggplan_nekad_356, som ska gå sist.
create or replace function public.zeus_felko_granskningshinder_365()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_order uuid;
  v_flagga text := coalesce(current_setting('zeus.uppdrag_fn', true), '');
  v_n int;
  v_fel text;
begin
  begin
    select o.id into v_order from zeus_byggorder o
     where o.task_id = new.id and zeus_granskningshinder_365(o.id) order by o.created_at desc limit 1;
    if v_order is null then
      return null;
    end if;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Avfärdad av Zeus: granskningshindret (365) har ett ärende hos '
                              || 'Codex; uppdraget körs inte igen och utreds inte av en modell.', 2000)
     where id = new.id and i_felko and status = 'failed';
    get diagnostics v_n = row_count;
    perform set_config('zeus.uppdrag_fn', v_flagga, true);
    if v_n > 0 then
      insert into agent_events (task_id, event_type, data)
      values (new.id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'orsak', 'granskningshinder', 'via', '365', 'order', v_order));
    end if;
  exception when others then
    v_fel := sqlerrm;
    perform set_config('zeus.uppdrag_fn', v_flagga, true);
    begin
      insert into agent_events (task_id, event_type, data)
      values (new.id, 'granskningshinder_365_fel', jsonb_build_object('steg', 'felkon', 'order', v_order, 'fel', left(v_fel, 500)));
    exception when others then
      raise warning '365: uppdraget % kunde inte avfärdas ur felkön (%), och händelsen gick inte att skriva (%)', new.id, v_fel, sqlerrm;
    end;
  end;
  return null;
end $$;
revoke all on function public.zeus_felko_granskningshinder_365() from public, anon, authenticated, service_role;
drop trigger if exists zeus_z_felko_granskningshinder_365 on public.agent_tasks;
create trigger zeus_z_felko_granskningshinder_365 after update on public.agent_tasks
  for each row when (new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed')
  execute function public.zeus_felko_granskningshinder_365();

-- ================================================================ 4. självtestet (rullas tillbaka)
create or replace function public.zeus_selftest_rokprov_inlamning_365()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst text := '{"role":"service_role"}';
  namn text[] := array[
    '1. rättigheter: bara service_role kör de två nya RPC:erna, ingen API-roll kör självtestet, och den gamla inlämningen (två parametrar) är orörd',
    '2. driftens fel: den gamla inlämningen sparar ingen SHA, och 273:s kandidatgrind släpper ingen granskare för ordern',
    '3. inlämning med PR och SHA: ordern granskas med PR, SHA och 249:s kostnad i samma sats, och grinden släpper en granskare i en annan familj men inte i byggarens',
    '4. idempotent och nekad: samma PR och SHA ändrar inget; annan SHA eller PR, ogiltig SHA, PR eller kostnad, en order som inte byggs och en API-roll utan service_role nekas',
    '5. granskningshindret: fel SHA, en order utan inlämnad SHA, kort motivering och en order som inte granskas nekas; rätt anrop stoppar ordern med ett ärende hos codex (arbete, order och SHA) och 339:s ärende för ett tekniskt fel hos claude, samma ärende igen, inget underkänt bygge, ingen rättning, nattens rad avslutad med hindret och en annan plans natt orörd',
    '6. efteråt: molnets försök (stoppad, byggarens leverantör) får signaturen system_ci och byggarens familj räknas inte som misslyckad, uppdraget avfärdas ur felkön utan fråga och utan incident, stoppvakten (339) tar delen som redan hanterad och lägger ingen ny order, rökprovets svep ersätter planen och natten står kvar med hindret och steget pr, granskningen nekar ordern',
    '7. hela kedjan: inlämnad med PR och SHA, en granskare finns, godkänd: natten når mergad och klar',
    '8. negativt prov och omvänd ordning: ett äkta fel utan hinder står i felkön, avfärdas inte av 365 och försöket märks inte om, en order som stoppats av annat än hindret räknas inte som stoppad av hindret, samma order som läggs om och byggs igen efter ett hinder får sitt äkta fel och sitt stoppade försök behandlade som vanligt, och när uppdraget redan ligger i felkön avfärdar hindret det'];
  fel text[] := array_fill(null::text, array[8]);
  rulla constant text := 'zeus_selftest_365_del';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  v_natt date := ((zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours') at time zone 'UTC')::date;
  sha1 constant text := repeat('a1', 20);
  sha2 constant text := repeat('b2', 20);
  mot constant text := 'Reservgranskningen behöver hela ändringen som läsbar diff.';
  akta constant text := 'Bygget stoppades: ordern går inte att bygga (självtest 365)';
  plan2 uuid;
  fo zeus_forsok;
  pid uuid;
  ide uuid;
  plan uuid;
  o1 uuid;
  tk uuid;
  t2 uuid;
  tlog uuid;
  gl text; gm text;  -- granskaren
  bl text; bm text;  -- byggaren, i en annan familj
  r jsonb;
  r2 jsonb;
  o zeus_byggorder;
  a zeus_arende;
  rad zeus_rokprov;
  v text;
  n int;
  k numeric;
  j int;
begin
  -- 1
  begin
    for v in select unnest(array['public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)',
                                 'public.zeus_byggorder_granskningshinder(uuid,text,text)']) loop
      if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
                 || coalesce(array_to_string(p.proconfig, ','), '') from pg_proc p where p.oid = to_regprocedure(v))
         is distinct from '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public'
         or has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute')
         or not has_function_privilege('service_role', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' har fel ägare, ACL, security eller search_path';
      end if;
    end loop;
    if has_function_privilege('anon', 'public.zeus_selftest_rokprov_inlamning_365()', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_selftest_rokprov_inlamning_365()', 'execute')
       or has_function_privilege('service_role', 'public.zeus_selftest_rokprov_inlamning_365()', 'execute') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en API-roll kör självtestet';
    end if;
    if md5(pg_get_functiondef('public.zeus_byggorder_inlamnad(uuid,numeric)'::regprocedure)) <> 'c50088dfa5c6fd089043f77869633fc0'
       or (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_byggorder_inlamnad(uuid,numeric)'::regprocedure)
          <> '{postgres=X/postgres,service_role=X/postgres}' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'den gamla inlämningen är ändrad';
    end if;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2-7: en egen sandlåda (som 343:s självtest) med en order som byggs
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    -- 042 avgör med de här två om ett uppdrag som blir failed går till felkön eller till ett nytt försök (pending).
    -- Ägaren kan ändra dem i drift; del 6 och del 8 förutsätter felkön för sina feltexter, så de låses här (som i
    -- självtesten för 319, 328 och 332). Allt rullas tillbaka med fixturen.
    update zeus_installningar set varde = '1' where nyckel = 'exekverare.omforsok';
    update zeus_installningar set varde = to_jsonb('timeout|tillfällig|\m503\M'::text) where nyckel = 'exekverare.tillfalliga_fel';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 365', 'Fixtur för självtest 365. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 365.', 'selftest-rokprov-365')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 365', '{"sammanfattning":"Fixtur för självtest 365."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 365.', 'import');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() <> pid then
      raise exception 'fixturprojektet pekas inte ut som sandlåda';
    end if;
    r := zeus_rokprov_starta(t_in);
    plan := (r ->> 'plan')::uuid;
    o1 := (r ->> 'order')::uuid;
    if o1 is null then
      raise exception 'drivaren lade ingen order: %', r;
    end if;
    -- Granskaren: den första granskarmodellen i routningen som katalogen tillåter (utan godkännandet och belägget, som
    -- fixturen lägger). Byggaren: en aktiv modell i en annan familj.
    select q.provider, q.model into gl, gm
      from zeus_routing q
      join zeus_providers p on p.id = q.provider and p.aktiv
      join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
      join zeus_workspaces w on w.id = ws and w.status = 'aktiv' and w.vaxel_pa and q.provider = any (w.tillatna_leverantorer)
     where q.klass = 'granska' and q.provider = any (zeus_vaxel_implementerade())
       and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
     order by q.ordning, q.provider, q.model limit 1;
    select mp.provider, mp.model into bl, bm from zeus_model_prices_idag mp
     where mp.aktiv and zeus_modellanslutning_familj(mp.provider) <> zeus_modellanslutning_familj(gl)
     order by mp.provider, mp.model limit 1;
    if gl is null or bl is null then
      raise exception 'katalogen har ingen granskarmodell (%) eller byggare (%)', gl, bl;
    end if;
    insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt)
    values ('granska', gl, gm, true, 1, 1)
    on conflict (klass, provider, model) do update set godkand = true;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = bl, bygg_modell = bm, klass = 'koda-liten' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    tk := zeus_byggorder_uppdrag(o1);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    perform zeus_byggorder_starta(o1, tk);
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 365: granskarens belägg', ws, 'completed')
    returning id into tlog;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
    values (ws, tlog, 'granska', gl, gm, 'reserverad', 0.01, 'selftest365');
    update zeus_vaxel_log set status = 'klar', tokens_in = 100, tokens_out = 50 where task_id = tlog;
    if (select status from zeus_byggorder where id = o1) <> 'byggs' then
      raise exception 'fixturens order byggs inte';
    end if;

    -- 2
    begin
      perform zeus_byggorder_inlamnad(o1, 1.5);
      select * into o from zeus_byggorder where id = o1;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
      perform set_config('request.jwt.claims', '', true);
      if o.status <> 'granskas' or o.head_sha is not null or o.pr_nummer is not null then
        fel[2] := 'den gamla inlämningen gav ' || o.status || ' med SHA ' || coalesce(o.head_sha, '-');
      elsif (r ->> 'allowed')::boolean then
        fel[2] := 'grinden släppte en granskare utan SHA';
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 3
    begin
      k := greatest(coalesce((select kostnad_sek from zeus_byggorder where id = o1), 0), zeus_byggorder_forsok_kostnad(o1) + 1.5);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      select * into o from zeus_byggorder where id = o1;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
      perform set_config('request.jwt.claims', '', true);
      if (o.status, o.pr_nummer, o.head_sha, o.kostnad_sek) is distinct from ('granskas', 4851, sha1, k) then
        fel[3] := 'inlämningen gav ' || o.status || ' PR ' || coalesce(o.pr_nummer::text, '-') || ' SHA '
                  || coalesce(o.head_sha, '-') || ' kostnad ' || coalesce(o.kostnad_sek::text, '-') || ' (väntat ' || k || ')';
      elsif not coalesce((r ->> 'allowed')::boolean, false) then
        fel[3] := 'grinden släppte ingen granskare i en annan familj (' || gl || '/' || gm || ')';
      end if;
      if fel[3] is null and coalesce(current_setting('zeus.byggorder_fn', true), '') <> '' then
        fel[3] := 'inlämningen lämnade flaggan zeus.byggorder_fn satt';
      end if;
      if fel[3] is null then
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set bygg_leverantor = gl, bygg_modell = gm where id = o1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform set_config('request.jwt.claims', tjanst, true);
        r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
        perform set_config('request.jwt.claims', '', true);
        if coalesce((r ->> 'allowed')::boolean, false) then
          fel[3] := 'grinden släppte en granskare i byggarens familj';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4
    begin
      -- En order som inte byggs (planerad) nekas, före inlämningen.
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'planerad' where id = o1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
        fel[4] := 'en planerad order lämnades in';
      exception when others then
        if fel[4] is null and sqlerrm <> 'zeus_spärr: ordern byggs inte' then fel[4] := 'en planerad order: ' || sqlerrm; end if;
      end;
      perform set_config('zeus.byggorder_fn', '', true);
      for j in 1 .. 7 loop
        begin
          case j
            when 1 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, left(sha1, 39));
            when 2 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, upper(sha1));
            when 3 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, null);
            when 4 then perform zeus_byggorder_inlamnad(o1, 1.5, 0, sha1);
            when 5 then perform zeus_byggorder_inlamnad(o1, 1.5, null, sha1);
            when 6 then perform zeus_byggorder_inlamnad(o1, null, 4851, sha1);
            else perform zeus_byggorder_inlamnad(gen_random_uuid(), 1.5, 4851, sha1);
          end case;
          fel[4] := coalesce(fel[4], 'fall ' || j || ' lämnades in');
        exception when others then
          if sqlerrm not like 'zeus_spärr:%' then fel[4] := coalesce(fel[4], 'fall ' || j || ': ' || sqlerrm); end if;
        end;
      end loop;
      foreach v in array array[agare, '{"role":"anon"}'] loop
        begin
          perform set_config('request.jwt.claims', v, true);
          perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
          fel[4] := coalesce(fel[4], 'rollen ' || (v::jsonb ->> 'role') || ' lämnade in');
        exception when others then
          if sqlerrm <> 'zeus_spärr: bara Zeus lämnar in en byggorder' then
            fel[4] := coalesce(fel[4], 'rollen ' || (v::jsonb ->> 'role') || ': ' || sqlerrm);
          end if;
        end;
      end loop;
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_byggorder where id = o1) <> 'byggs' then
        fel[4] := coalesce(fel[4], 'en nekad inlämning ändrade ordern');
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      perform set_config('request.jwt.claims', '', true);
      select * into o from zeus_byggorder where id = o1;
      perform zeus_byggorder_inlamnad(o1, 9, 4851, sha1);
      if (select (status, pr_nummer, head_sha, kostnad_sek) is distinct from (o.status, o.pr_nummer, o.head_sha, o.kostnad_sek)
            from zeus_byggorder where id = o1) then
        fel[4] := coalesce(fel[4], 'samma inlämning igen ändrade ordern');
      end if;
      for j in 1 .. 3 loop
        begin
          case j
            when 1 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha2);
            when 2 then perform zeus_byggorder_inlamnad(o1, 1.5, 4852, sha1);
            else perform zeus_byggorder_inlamnad(o1, 1.5);
          end case;
          fel[4] := coalesce(fel[4], 'en annan inlämning (' || j || ') godtogs');
        exception when others then
          if (j < 3 and sqlerrm not like 'zeus_spärr: ordern är redan inlämnad med PR #4851 och SHA ' || sha1 || '%')
             or (j = 3 and sqlerrm <> 'zeus_spärr: ordern byggs inte') then
            fel[4] := coalesce(fel[4], 'en annan inlämning (' || j || '): ' || sqlerrm);
          end if;
        end;
      end loop;
      if (select (pr_nummer, head_sha) is distinct from (4851, sha1) from zeus_byggorder where id = o1) then
        fel[4] := coalesce(fel[4], 'en nekad inlämning ändrade PR eller SHA');
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 5 och 6
    begin
      -- En order som byggs har inget att granska.
      begin
        perform zeus_byggorder_granskningshinder(o1, sha1, mot);
        fel[5] := 'ett hinder för en order som byggs godtogs';
      exception when others then
        if fel[5] is null and sqlerrm <> 'zeus_spärr: ordern granskas inte (byggs)' then fel[5] := 'en order som byggs: ' || sqlerrm; end if;
      end;
      -- En order som lämnats in med 249:s två parametrar har ingen inlämnad SHA: hindret nekas (och ordern rörs inte).
      begin
        perform zeus_byggorder_inlamnad(o1, 1.5);
        begin
          perform zeus_byggorder_granskningshinder(o1, sha1, mot);
          fel[5] := coalesce(fel[5], 'ett hinder för en order utan inlämnad SHA godtogs');
        exception when others then
          if sqlerrm <> 'zeus_spärr: ordern har ingen inlämnad SHA (365)' then
            fel[5] := coalesce(fel[5], 'en order utan inlämnad SHA: ' || sqlerrm);
          end if;
        end;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
      end;
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      -- En öppen natt för en annan plan i samma projekt: hindret får inte röra den.
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
      select pl.project_id, pl.version + 90, pl.delar, pl.total_sek, repeat('e', 64), 'ersatt', 'Självtest 365: en annan plan.', now()
        from zeus_byggplaner pl where pl.id = plan
      returning id into plan2;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into zeus_rokprov (natt, project_id, plan_id, steg) values (v_natt - 1, pid, plan2, 'pr');
      for j in 1 .. 5 loop
        begin
          case j
            when 1 then perform zeus_byggorder_granskningshinder(o1, sha2, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
            when 2 then perform zeus_byggorder_granskningshinder(o1, sha1, 'kort');
            when 3 then perform zeus_byggorder_granskningshinder(o1, upper(sha1), 'Reservgranskningen behöver hela ändringen som läsbar diff.');
            when 4 then perform zeus_byggorder_granskningshinder(gen_random_uuid(), sha1, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
            else
              perform set_config('request.jwt.claims', agare, true);
              perform zeus_byggorder_granskningshinder(o1, sha1, mot);
          end case;
          fel[5] := coalesce(fel[5], 'fall ' || j || ' godtogs');
        exception when others then
          if sqlerrm not like 'zeus_spärr:%' or (j = 1 and sqlerrm not like 'zeus_spärr: SHA:n % är inte den inlämnade%') then
            fel[5] := coalesce(fel[5], 'fall ' || j || ': ' || sqlerrm);
          end if;
        end;
        perform set_config('request.jwt.claims', '', true);
      end loop;
      if (select status from zeus_byggorder where id = o1) <> 'granskas' then
        fel[5] := coalesce(fel[5], 'ett nekat hinder ändrade ordern');
      end if;
      n := (select count(*) from zeus_byggorder x where x.plan_id = plan);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_byggorder_granskningshinder(o1, sha1, mot);
      r2 := zeus_byggorder_granskningshinder(o1, sha1, mot);
      perform set_config('request.jwt.claims', '', true);
      select * into o from zeus_byggorder where id = o1;
      select * into a from zeus_arende x where x.id = (r ->> 'arende')::uuid;
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[5] is null and (o.status <> 'stoppad' or o.utfall not like 'Granskningshinder (365): Reservgranskningen%'
                             or o.head_sha <> sha1 or o.pr_nummer <> 4851) then
        fel[5] := 'ordern efter hindret: ' || o.status || ' ' || coalesce(o.utfall, '');
      elsif coalesce(current_setting('zeus.byggorder_fn', true), '') <> '' then
        fel[5] := coalesce(fel[5], 'hindret lämnade flaggan zeus.byggorder_fn satt');
      elsif fel[5] is null and (a.id is null or a.klass <> 'arbete' or a.kalla <> 'granskningshinder' or a.ansvarig <> 'codex'
                                or a.status <> 'oppen' or a.signatur <> 'granskningshinder365:' || o1 || ':' || sha1
                                or a.order_id is distinct from o1 or a.task_id is distinct from tk
                                or a.pr_nummer is distinct from 4851 or a.head_sha is distinct from sha1 or a.antal <> 1
                                or a.project_id is distinct from pid) then
        fel[5] := 'ärendet: ' || coalesce(to_jsonb(a)::text, 'saknas');
      elsif fel[5] is null and (r2 ->> 'arende' is distinct from r ->> 'arende' or (r2 ->> 'ny')::boolean
                                or (r ->> 'ny')::boolean is not true or (r ->> 'rokprov')::boolean is not true) then
        fel[5] := 'svaren: ' || r::text || ' ' || r2::text;
      elsif fel[5] is null and (select count(*) from zeus_arende x where x.kalla = 'granskningshinder' and x.order_id = o1) <> 1 then
        fel[5] := 'fler än ett ärende för ordern';
      elsif fel[5] is null and (exists (select 1 from zeus_forsok f where f.order_id = o1)
                                or exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'byggorder_aterkoppling')
                                or exists (select 1 from zeus_vaxel_log l where l.task_id = tk and l.godkand is not null)
                                or (select count(*) from zeus_byggorder x where x.plan_id = plan) <> n
                                or exists (select 1 from zeus_byggorder x where x.foregaende = o1)) then
        fel[5] := 'hindret registrerade ett underkänt bygge eller en rättning';
      elsif fel[5] is null and (rad.avslut is distinct from 'hinder' or rad.avslutad_at is null
                                or coalesce(rad.hinder, '') not like 'Granskningshinder (365) för PR #4851 (SHA ' || left(sha1, 12) || '): Reservgranskningen%') then
        fel[5] := 'nattens rad: ' || coalesce(rad.avslut, '-') || ' ' || coalesce(rad.hinder, '-');
      elsif fel[5] is null and not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'granskningshinder'
                                             and e.data ->> 'head_sha' = sha1 and e.data ->> 'arende' = a.id::text) then
        fel[5] := 'händelsen granskningshinder saknas';
      elsif fel[5] is null and not exists (select 1 from zeus_rokprov x where x.natt = v_natt - 1 and x.project_id = pid
                                             and x.plan_id = plan2 and x.avslutad_at is null and x.avslut is null and x.hinder is null) then
        fel[5] := 'en annan plans öppna natt avslutades av hindret';
      elsif fel[5] is null and not exists (select 1 from zeus_arende x where x.id = (r ->> 'stoppad_del')::uuid
                                             and x.kalla = 'stoppad_del' and x.klass = 'arbete' and x.ansvarig = 'claude'
                                             and x.status = 'oppen' and x.order_id = o1 and x.underlag ->> 'typ' = 'tekniskt_fel'
                                             and x.beskrivning like '%Granskningshinder (365): ingen granskare kunde pröva PR #4851%') then
        fel[5] := '339:s ärende för den stoppade delen saknas: ' || r::text;
      elsif fel[5] is null and r2 ->> 'stoppad_del' is not null then
        fel[5] := 'samma hinder igen öppnade 339:s ärende på nytt: ' || r2::text;
      end if;
      delete from zeus_rokprov x where x.natt = v_natt - 1 and x.project_id = pid and x.plan_id = plan2;
      -- 6: stoppvakten, sedan rökprovets svep, sedan granskningen.
      begin
        -- Molnets avslut som i PR #1104: uppdraget failed (reservgranskare_saknas), sedan försöket i finally med
        -- byggarens leverantör och modell och felet som text (245:s zeus_felsignatur ger ovrigt).
        n := (select count(*) from zeus_agarbeslut b where b.project_id = pid);
        update agent_tasks set status = 'failed', completed_at = now(),
               error = 'PR #4851 byggd; leveransen är inte verifierad. ' || mot
         where id = tk;
        perform set_config('request.jwt.claims', tjanst, true);
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'stoppad', 'leverantor', bl, 'modell', bm, 'fel', mot,
                'sammanfattning', mot, 'minuter', 4, 'pr_nummer', 4851, 'head_sha', sha1));
        perform set_config('request.jwt.claims', '', true);
        select * into fo from zeus_forsok f where f.order_id = o1 order by f.id desc limit 1;
        r := zeus_stopp_hantera_339(o1);
        if (select count(*) from zeus_forsok f where f.order_id = o1) <> 1
           or (fo.resultat, fo.provider, fo.model, fo.felsignatur, fo.felsignatur_fore) is distinct from ('stoppad', bl, bm, 'system_ci', 'ovrigt') then
          fel[6] := 'molnets försök: ' || coalesce(fo.resultat, '-') || ' ' || coalesce(fo.provider, '-') || ' '
                    || coalesce(fo.felsignatur, '-') || ' (före ' || coalesce(fo.felsignatur_fore, '-') || ')';
        elsif cardinality(zeus_nasta_atgard_leverantorer(o1)) <> 0 or zeus_nasta_atgard_niva(o1) is not null then
          fel[6] := 'byggarens familj räknas som misslyckad: ' || array_to_string(zeus_nasta_atgard_leverantorer(o1), ', ');
        elsif (select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk) <> 'cancelled:false'
              or not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'task_to_felko')
              or not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'felko_avfarda'
                               and e.data ->> 'orsak' = 'granskningshinder' and e.data ->> 'order' = o1::text) then
          fel[6] := 'uppdraget avfärdades inte ur felkön: ' || (select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk);
        elsif coalesce(current_setting('zeus.uppdrag_fn', true), '') <> '' then
          fel[6] := 'avfärdandet lämnade flaggan zeus.uppdrag_fn satt';
        elsif r ->> 'atgard' is distinct from 'inget' or r ->> 'orsak' is distinct from 'redan hanterat'
              or not exists (select 1 from zeus_arende x where x.id = (r ->> 'arende')::uuid and x.kalla = 'stoppad_del'
                               and x.order_id = o1 and x.underlag ->> 'typ' = 'tekniskt_fel') then
          fel[6] := 'stoppvakten (339) tar inte delen som redan hanterad: ' || coalesce(r::text, '-');
        elsif (select count(*) from zeus_agarbeslut b where b.project_id = pid) <> n
              or exists (select 1 from zeus_arende x where x.kalla = 'stoppvakt' and x.project_id = pid)
              or exists (select 1 from zeus_stoppvakt x where x.task_id = tk)
              or exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok' and e.data ->> 'order' = o1::text) then
          fel[6] := 'hindret gav en fråga, en incident eller ett 339-försök';
        end if;
        -- Ett godkänt försök märks aldrig om, inte heller för en order som hindret har stoppat.
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
        values (pid, o1, tk, 'bygg', 2, bl, bm, 0, 1, 'godkand', 'ovrigt') returning * into fo;
        if fel[6] is null and (fo.felsignatur is distinct from 'ovrigt' or fo.felsignatur_fore is not null) then
          fel[6] := 'ett godkänt försök märktes om: ' || coalesce(fo.felsignatur, '-');
        end if;
        delete from zeus_forsok f where f.id = fo.id;
        perform zeus_stopp_svep_339();
        if fel[6] is null and (exists (select 1 from zeus_byggorder x where x.plan_id = plan and x.id <> o1)
           or exists (select 1 from zeus_byggorder x where x.project_id = pid and x.status in ('planerad', 'byggs', 'granskas'))
           or (select status from zeus_byggorder where id = o1) <> 'stoppad') then
          fel[6] := 'stoppvakten lade en ny order för delen';
        end if;
        r := zeus_rokprov_svep(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        if fel[6] is null and ((rad.steg, rad.avslut) is distinct from ('pr', 'hinder')
                               or coalesce(rad.hinder, '') not like 'Granskningshinder (365)%'
                               or (select status from zeus_byggplaner where id = plan) <> 'ersatt'
                               or (select status from zeus_byggorder where id = o1) <> 'stoppad') then
          fel[6] := 'svepet gav ' || coalesce(rad.steg, '-') || ':' || coalesce(rad.avslut, '-') || ', planen '
                    || coalesce((select status from zeus_byggplaner where id = plan), '-');
        end if;
        perform zeus_stopp_svep_339();
        if fel[6] is null and exists (select 1 from zeus_byggorder x where x.project_id = pid and x.id <> o1) then
          fel[6] := 'stoppvakten lade en order efter svepet';
        end if;
        begin
          perform zeus_byggorder_granskad(o1, false, 'Granskaren: provet ska inte nå hit.');
          fel[6] := coalesce(fel[6], 'granskningen tog emot den stoppade ordern');
        exception when others then
          if sqlerrm <> 'zeus_spärr: ordern granskas inte' then fel[6] := coalesce(fel[6], 'granskningen: ' || sqlerrm); end if;
        end;
      exception when others then fel[6] := coalesce(fel[6], sqlerrm);
      end;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); fel[6] := coalesce(fel[6], 'del 5: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 7
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
      perform set_config('request.jwt.claims', '', true);
      if not coalesce((r ->> 'allowed')::boolean, false) then
        fel[7] := 'ingen granskare för den inlämnade ordern';
      else
        r := zeus_byggorder_granskad(o1, true, 'Godkänd av granskaren i självtest 365.');
        perform zeus_rokprov_svep(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        if r ->> 'status' <> 'godkand' or (rad.steg, rad.avslut) is distinct from ('mergad', 'klar')
           or (select verifierad_sha from zeus_byggorder where id = o1) is distinct from sha1 then
          fel[7] := 'kedjan gav ' || coalesce(r::text, '-') || ', natten ' || coalesce(rad.steg, '-') || ':' || coalesce(rad.avslut, '-')
                    || ', verifierad ' || coalesce((select verifierad_sha from zeus_byggorder where id = o1), '-');
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 8: negativt prov. De två triggrarna ska bara träffa en order som hindret har stoppat.
    begin
      -- a) Ett äkta fel i en order utan hinder: 365 avfärdar inte uppdraget och märker inte om försöket. Sedan står
      --    ordern som stoppad av något annat (188:s utfall när ägaren avfärdar uppdraget): ett sent försök märks inte om.
      begin
        update agent_tasks set status = 'failed', completed_at = now(), error = akta where id = tk;
        perform set_config('request.jwt.claims', tjanst, true);
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', bl, 'modell', bm, 'fel', akta,
                'sammanfattning', akta, 'minuter', 3));
        perform set_config('request.jwt.claims', '', true);
        select * into fo from zeus_forsok f where f.order_id = o1 order by f.id desc limit 1;
        if (select x.status from agent_tasks x where x.id = tk) = 'cancelled'
           or exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'felko_avfarda' and e.data ->> 'via' = '365') then
          fel[8] := 'ett äkta fel utan hinder avfärdades ur felkön av 365';
        elsif (select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk) is distinct from 'failed:true'
              or not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'task_to_felko') then
          -- Positiv kontroll: uppdraget ska verkligen stå i felkön, annars har felkötriggern inte prövats.
          fel[8] := 'fixturen: det äkta felet gick inte till felkön: ' || coalesce((select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk), '-');
        elsif fo.id is null or fo.felsignatur is not distinct from 'system_ci' or fo.felsignatur_fore is not null then
          fel[8] := 'ett äkta fel utan hinder märktes om: ' || coalesce(fo.felsignatur, '-') || ' (före ' || coalesce(fo.felsignatur_fore, '-') || ')';
        end if;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'stoppad', utfall = 'Ägaren avfärdade orderns uppdrag.', uppdaterad_at = now() where id = o1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform set_config('request.jwt.claims', tjanst, true);
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'stoppad', 'leverantor', bl, 'modell', bm,
                'fel', 'Något annat stoppade ordern (självtest 365)', 'sammanfattning', 'Stoppad av annat.', 'minuter', 3));
        perform set_config('request.jwt.claims', '', true);
        select * into fo from zeus_forsok f where f.order_id = o1 order by f.id desc limit 1;
        if fel[8] is null and (zeus_granskningshinder_365(o1) or fo.resultat is distinct from 'stoppad'
                               or fo.felsignatur is not distinct from 'system_ci' or fo.felsignatur_fore is not null) then
          fel[8] := 'en order som stoppats utan hinder räknas som stoppad av hindret: ' || coalesce(fo.resultat, '-') || ' '
                    || coalesce(fo.felsignatur, '-') || ' (före ' || coalesce(fo.felsignatur_fore, '-') || ')';
        end if;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[8] := coalesce(fel[8], 'a: ' || sqlerrm); end if;
      end;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '', true);
      -- c) Omvänd ordning (uppdraget failed först, hindret sedan): uppdraget ligger i felkön med ordern i granskas, och
      --    hindret självt avfärdar det.
      begin
        perform set_config('request.jwt.claims', tjanst, true);
        perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
        perform set_config('request.jwt.claims', '', true);
        update agent_tasks set status = 'failed', completed_at = now(),
               error = 'PR #4851 byggd; leveransen är inte verifierad. ' || mot where id = tk;
        if (select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk) is distinct from 'failed:true'
           or (select status from zeus_byggorder where id = o1) is distinct from 'granskas' then
          fel[8] := coalesce(fel[8], 'fixturen: uppdraget står inte i felkön med ordern i granskas före hindret: '
                    || coalesce((select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk), '-'));
        end if;
        perform set_config('request.jwt.claims', tjanst, true);
        r := zeus_byggorder_granskningshinder(o1, sha1, mot);
        perform set_config('request.jwt.claims', '', true);
        if fel[8] is null and ((select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk) is distinct from 'cancelled:false'
           or (r ->> 'uppdrag_avfardat')::boolean is not true
           or not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'felko_avfarda'
                            and e.data ->> 'orsak' = 'granskningshinder' and e.data ->> 'order' = o1::text)) then
          fel[8] := 'omvänd ordning: hindret avfärdade inte uppdraget som redan låg i felkön: '
                    || coalesce((select x.status || ':' || x.i_felko from agent_tasks x where x.id = tk), '-') || ' ' || coalesce(r::text, '-');
        elsif fel[8] is null and zeus_stopp_hantera_339(o1) ->> 'orsak' is distinct from 'redan hanterat' then
          fel[8] := 'omvänd ordning: stoppvakten (339) tar inte delen som redan hanterad';
        end if;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[8] := coalesce(fel[8], 'c: ' || sqlerrm); end if;
      end;
      perform set_config('request.jwt.claims', '', true);
      -- b) Samma order efter ett hinder: hindret, sedan läggs delen om för hand (samma order planeras igen, med PR,
      --    SHA, utfall och hindrets ärenden kvar, och med samma PR och SHA i de senare försöken, som är det svåraste
      --    läget), byggs igen och får ett äkta fel.
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      r := zeus_byggorder_granskningshinder(o1, sha1, mot);
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'PR #4851 byggd; leveransen är inte verifierad. ' || mot where id = tk;
      if fel[8] is null and (not zeus_granskningshinder_365(o1) or (select x.status from agent_tasks x where x.id = tk) <> 'cancelled'
                             or not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'task_to_felko')) then
        fel[8] := 'fixturen: hindret stoppade inte ordern, eller uppdraget gick inte till felkön och avfärdades';
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', task_id = null, uppdaterad_at = now() where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if fel[8] is null and zeus_granskningshinder_365(o1) then
        fel[8] := 'en omlagd order räknas som stoppad av hindret';
      end if;
      t2 := zeus_byggorder_uppdrag(o1);
      update agent_tasks set status = 'running', started_at = now() where id = t2;
      perform zeus_byggorder_starta(o1, t2);
      update agent_tasks set status = 'failed', completed_at = now(), error = akta where id = t2;
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_forsok_logga(t2, jsonb_build_object('resultat', 'fel', 'leverantor', bl, 'modell', bm, 'fel', akta,
              'sammanfattning', akta, 'minuter', 3, 'pr_nummer', 4851, 'head_sha', sha1));
      perform set_config('request.jwt.claims', '', true);
      select * into fo from zeus_forsok f where f.order_id = o1 order by f.id desc limit 1;
      if fel[8] is null and (t2 = tk or (select x.status from agent_tasks x where x.id = t2) = 'cancelled'
         or exists (select 1 from agent_events e where e.task_id = t2 and e.event_type = 'felko_avfarda' and e.data ->> 'via' = '365')) then
        fel[8] := 'det äkta felet efter ett löst hinder avfärdades ur felkön av 365';
      elsif fel[8] is null and ((select x.status || ':' || x.i_felko from agent_tasks x where x.id = t2) is distinct from 'failed:true'
            or not exists (select 1 from agent_events e where e.task_id = t2 and e.event_type = 'task_to_felko')) then
        fel[8] := 'fixturen: det äkta felet efter ett löst hinder gick inte till felkön: '
                  || coalesce((select x.status || ':' || x.i_felko from agent_tasks x where x.id = t2), '-');
      elsif fel[8] is null and (fo.resultat is distinct from 'fel' or fo.felsignatur is not distinct from 'system_ci' or fo.felsignatur_fore is not null) then
        fel[8] := 'det äkta felet efter ett löst hinder märktes om: ' || coalesce(fo.resultat, '-') || ' ' || coalesce(fo.felsignatur, '-');
      end if;
      -- Utfallet börjar som hindrets men är inte hindrets: bara det exakta prefixet "Granskningshinder (365): " räknas.
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'stoppad', utfall = 'Granskningshinder lämnat utan åtgärd; ägaren avfärdade orderns uppdrag.',
             uppdaterad_at = now() where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_forsok_logga(t2, jsonb_build_object('resultat', 'stoppad', 'leverantor', bl, 'modell', bm,
              'fel', 'Något annat stoppade ordern (självtest 365)', 'sammanfattning', 'Stoppad av annat.', 'minuter', 3,
              'pr_nummer', 4851, 'head_sha', sha1));
      perform set_config('request.jwt.claims', '', true);
      select * into fo from zeus_forsok f where f.order_id = o1 order by f.id desc limit 1;
      if fel[8] is null and (select x.head_sha from zeus_byggorder x where x.id = o1) is distinct from sha1 then
        fel[8] := 'fixturen: den omlagda ordern har inte kvar SHA:n från hindret';
      elsif fel[8] is null and (zeus_granskningshinder_365(o1) or fo.resultat is distinct from 'stoppad'
                             or fo.felsignatur is not distinct from 'system_ci' or fo.felsignatur_fore is not null) then
        fel[8] := 'samma order, stoppad av annat efter ett löst hinder, räknas som stoppad av hindret: '
                  || coalesce(fo.felsignatur, '-') || ' (före ' || coalesce(fo.felsignatur_fore, '-') || ')';
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    raise exception 'zeus_selftest_365';
  exception when others then
    if sqlerrm <> 'zeus_selftest_365' then
      for j in 2 .. 8 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  for j in 1 .. 8 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_rokprov_inlamning_365() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter365$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric)', 'c50088dfa5c6fd089043f77869633fc0', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'f37084478774a6481c58af242cbe2476', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_byggorder_granskningshinder(uuid,text,text)', '4c9fdd52df49b1c17513b9eed79828bb', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_granskningshinder_365(uuid)', '248515bf83e1513d371171a6ef8de58e', '{postgres=X/postgres}'),
      ('public.zeus_forsok_granskningshinder_365()', '9a10e16b6a5a4919d34025c7a8687992', '{postgres=X/postgres}'),
      ('public.zeus_felko_granskningshinder_365()', '28f249ebee21f2b6ecfeafd40c759760', '{postgres=X/postgres}'),
      ('public.zeus_stopp_arende_339(uuid,text,text)', '9eeb427302cc39b3a81d453056285799', '{postgres=X/postgres}'),
      ('public.zeus_selftest_rokprov_inlamning_365()', 'a4ff07ceb06ca5fd27be578d02bf9201', '{postgres=X/postgres}')) x(fn, efter, acl) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.proconfig = array['search_path=public']) then
      raise exception '365: % har inte 365:s källa, ägare, ACL och search_path', r.fn;
    end if;
    if has_function_privilege('anon', r.fn, 'execute') or has_function_privilege('authenticated', r.fn, 'execute') then
      raise exception '365: % kan köras av anon eller authenticated', r.fn;
    end if;
  end loop;
  -- De två triggrarna: exakt en var, på rätt tabell, påslagna, med 365:s villkor.
  if (select count(*) from pg_trigger t where not t.tgisinternal and t.tgenabled = 'O'
        and ((t.tgname = 'zeus_forsok_granskningshinder_365' and t.tgrelid = 'public.zeus_forsok'::regclass
              and t.tgfoid = 'public.zeus_forsok_granskningshinder_365()'::regprocedure
              and pg_get_triggerdef(t.oid) = 'CREATE TRIGGER zeus_forsok_granskningshinder_365 BEFORE INSERT ON public.zeus_forsok FOR EACH ROW EXECUTE FUNCTION zeus_forsok_granskningshinder_365()')
             or (t.tgname = 'zeus_z_felko_granskningshinder_365' and t.tgrelid = 'public.agent_tasks'::regclass
                 and t.tgfoid = 'public.zeus_felko_granskningshinder_365()'::regprocedure
                 and pg_get_triggerdef(t.oid) = 'CREATE TRIGGER zeus_z_felko_granskningshinder_365 AFTER UPDATE ON public.agent_tasks FOR EACH ROW WHEN ((new.i_felko AND (NOT COALESCE(old.i_felko, false)) AND (new.status = ''failed''::text))) EXECUTE FUNCTION zeus_felko_granskningshinder_365()'))) <> 2 then
    raise exception '365: triggrarna på zeus_forsok och agent_tasks är inte 365:s';
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_rokprov_inlamning_365() s;
  if st.alla <> 8 or st.gron <> 8 then
    raise exception '365: självtestet är inte 8/8 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter365$;
