"""Användarresa i en riktig webbläsare: idé från fil i Kommandobryggan
(Tobias 2026-10-18, TikTok-researchen paket 3, punkt 1: egen Playwright-resa
före en eventuell extern testtjänst).

Röktestet och den visuella granskningen laddar sidor men går aldrig igenom
ett flöde. Här körs Kommandobryggan (sites-admin/index.html) i Chromium och
hela resan klickas igenom:

  inloggning -> uppladdning -> analys (Zeus skapar idékortet) -> visa idé
  -> godkännande med budget, mandat och låsta acceptanskriterier (118)
  -> idén står som godkänd och kriterierna visas;
  en andra idé avslås och hamnar i Arkiv.

Supabase byts mot en liten fejkad server i testet (page.route): auth, REST,
RPC och lagring svarar med samma former som kontrakten i contracts/. Inget
anrop når produktionen, och inga nycklar används. Bara supabase-js från
esm.sh får hämtas från nätet; allt annat utåt stoppas.

Databassidan av flödet prövas av självtesterna 111 och 113. Det här testet
visar att sidan, kontrakten och knapparna hänger ihop som en resa.

Uppladdningen öppnas bara när en worker som är online rapporterar förmågan
ide_underlag (121). Den fejkade databasen har en sådan worker; utan den är
formuläret dolt (prövas i test_utan_filstod_ar_uppladdningen_stangd).

Kräver Playwright med Chromium. Utan dem hoppas testet över, utom när
ZEUS_KRAV_WEBBLASARE=1 (CI), då det fallerar i stället.
"""
import importlib.util
import json
import os
import re
import time
import unittest
import uuid
from pathlib import Path
from urllib.parse import urlparse, parse_qs

REPO = Path(__file__).resolve().parents[1]
SIDA = REPO / "sites-admin" / "index.html"
SUPABASE = "https://zxxxmxrhvhxpvgqebqhb.supabase.co"
HEM = "https://kommandobryggan.test/"  # säker kontext: sidan använder crypto.randomUUID
KRAV = os.environ.get("ZEUS_KRAV_WEBBLASARE") == "1"
HAR_PLAYWRIGHT = importlib.util.find_spec("playwright") is not None
SHA = "a" * 64
KORT = {
    "problem": "Småföretag tappar bokningar när telefonen inte besvaras.",
    "malgrupp": "Frisörer och hantverkare med 1-5 anställda.",
    "konkurrenter": "Bokadirekt, egna formulär.",
    "intaktsmodell": "Abonnemang 199 kr per månad.",
    "kostnad": "Bygge inom befintlig budget.",
    "risker": "Låg betalningsvilja.",
    "stoppvillkor": "Färre än 10 intresseanmälningar på 30 dagar.",
    "efterfragan": [{"belagg": "Forumtrådar om missade samtal", "kalla": "Exempelkälla",
                     "url": "https://example.com/belagg"}],
}
KRITERIER = ["Köpknappen leder till Stripe", "Mobilvyn har inga horisontella rullister",
             "Priset syns ovanför vecket på desktop"]
UTLATANDE = ("KÖR med villkor.\nEFFORT: S — en enkel sida\nTEKNISK SVÅRIGHET: LÅG — statisk sajt\n"
             "AFFÄRSPOTENTIAL: MEDEL — tydligt problem")


def nu():
    return time.strftime("%Y-%m-%dT%H:%M:%S+00:00", time.gmtime())


class FejkadSupabase:
    """Håller tillståndet för resan och svarar som Supabase gör."""

    def __init__(self):
        self.underlag = []
        self.ideer = []
        self.anrop = []
        self.kartor = []  # 123: systemkartor per projekt
        self.uppladdat = []
        self.raderade_filer = []
        # 121: en worker online som kan läsa filer; utan den är uppladdningen stängd.
        self.uppgifter = []
        self.workers = [{"name": "tobias-pc-1", "enabled": True, "last_seen_at": nu(),
                         "capabilities": ["board", "nudge", "ide_underlag"]}]

    # --- tillstånd som workern och rådet annars skapar ---
    def zeus_skapar_ide(self, underlag_id, titel):
        ide = str(uuid.uuid4())
        for u in self.underlag:
            if u["underlag_id"] == underlag_id:
                u.update(lage="ide_skapad", status="ide_skapad", ide_id=ide, uppdrag_status="completed")
        self.ideer.insert(0, {
            "ide_id": ide, "titel": titel, "kalla": "tobias", "status": "vantar_godkannande", "kort": KORT,
            "project_id": None, "created_at": nu(), "updated_at": nu(), "ronder": 1, "max_ronder": 3,
            "domare_kod": "KÖR", "domare_utlatande": "Domaren: tydligt avgränsat.", "board_version": 1,
            "board_kod": "KÖR", "board_sakerhet": "medel", "board_utlatande": UTLATANDE, "board_sha": SHA,
            "budget_bygge_sek": None, "budget_verktyg_sek": None, "budget_annonser_sek": None,
            "budget_utskick_sek": None, "mandat": None, "acceptanskriterier": None, "designreferens": None,
        })
        return ide

    def lagg_till_ide(self, titel, status, **extra):
        """En idé direkt i ett visst läge (rådet och Styrelsen har redan arbetat)."""
        ide = {"ide_id": str(uuid.uuid4()), "titel": titel, "kalla": "tobias", "status": status, "kort": KORT,
               "project_id": None, "created_at": nu(), "updated_at": nu(), "ronder": 1, "max_ronder": 3,
               "domare_kod": "ÄNDRA", "domare_utlatande": "Domaren: oklart.", "board_version": None,
               "board_kod": None, "board_sakerhet": None, "board_utlatande": None, "board_sha": None,
               "budget_bygge_sek": None, "budget_verktyg_sek": None, "budget_annonser_sek": None,
               "budget_utskick_sek": None, "mandat": None, "acceptanskriterier": None, "designreferens": None,
               "board_uppdrag_id": None, "board_uppdrag_status": None, "board_uppdrag_i_felko": None}
        ide.update(extra)
        self.ideer.insert(0, ide)
        return ide

    # --- HTTP ---
    def svara(self, route):
        req = route.request
        url = urlparse(req.url)
        path = url.path
        self.anrop.append((req.method, path))
        if path.startswith("/auth/v1/"):
            return self._auth(route, path)
        if path.startswith("/storage/v1/object/"):
            return self._lagring(route, path)
        if path.startswith("/rest/v1/rpc/"):
            return self._rpc(route, path.rsplit("/", 1)[1], req)
        if path.startswith("/rest/v1/"):
            return self._tabell(route, path.rsplit("/", 1)[1], parse_qs(url.query), req)
        return route.fulfill(status=404, body="{}")

    def _json(self, route, data, status=200, headers=None):
        h = {"content-type": "application/json", "access-control-allow-origin": "*",
             "access-control-expose-headers": "content-range"}
        h.update(headers or {})
        return route.fulfill(status=status, headers=h, body=json.dumps(data))

    def _auth(self, route, path):
        if route.request.method == "OPTIONS":
            return self._cors(route)
        user = {"id": "11111111-1111-4111-8111-111111111111", "aud": "authenticated", "role": "authenticated",
                "email": "agare@zeus.test", "app_metadata": {"provider": "email"}, "user_metadata": {},
                "created_at": nu()}
        if path.endswith("/token"):
            return self._json(route, {"access_token": "test-token", "token_type": "bearer", "expires_in": 3600,
                                      "expires_at": int(time.time()) + 3600, "refresh_token": "test-refresh",
                                      "user": user})
        if path.endswith("/user"):
            return self._json(route, user)
        return self._json(route, {})

    def _cors(self, route):
        return route.fulfill(status=200, headers={
            "access-control-allow-origin": "*", "access-control-allow-headers": "*",
            "access-control-allow-methods": "GET,POST,PATCH,DELETE,HEAD,OPTIONS"}, body="")

    def _lagring(self, route, path):
        if route.request.method == "OPTIONS":
            return self._cors(route)
        nyckel = path.split("/storage/v1/object/", 1)[1]
        if route.request.method == "DELETE":
            self.raderade_filer.extend(json.loads(route.request.post_data or "{}").get("prefixes", []))
            return self._json(route, [])
        self.uppladdat.append((nyckel, route.request.post_data_buffer or b""))
        return self._json(route, {"Key": nyckel, "Id": str(uuid.uuid4())})

    def _rpc(self, route, namn, req):
        if req.method == "OPTIONS":
            return self._cors(route)
        args = json.loads(req.post_data or "{}")
        if namn == "is_admin":
            return self._json(route, True)
        if namn == "zeus_ide_underlag_skicka":
            sokvag = args["p_sokvag"]
            uid, task = str(uuid.uuid4()), str(uuid.uuid4())
            filnamn = sokvag.split("/", 1)[1]
            storlek = next((len(b) for k, b in self.uppladdat if k.endswith(sokvag)), 1)
            self.underlag.insert(0, {"underlag_id": uid, "filnamn": filnamn, "typ": filnamn.rsplit(".", 1)[1],
                                     "storlek": max(storlek, 1), "status": "vantar", "saknas": None, "ide_id": None,
                                     "uppdrag_status": "pending", "lage": "analyseras", "created_at": nu(),
                                     "updated_at": None, "_task": task, "_anteckning": args.get("p_anteckning")})
            return self._json(route, {"underlag_id": uid, "task_id": task, "status": "vantar"})
        if namn == "zeus_ide_godkann_kriterier":
            ide = next(i for i in self.ideer if i["ide_id"] == args["p_ide"])
            if args["p_board_sha"] != ide["board_sha"] or ide["status"] != "vantar_godkannande":
                return self._json(route, {"message": "zeus_spärr: inte Styrelsens senaste utlåtande"}, 400)
            summa = sum(args[k] for k in ("p_budget_bygge_sek", "p_budget_verktyg_sek",
                                          "p_budget_annonser_sek", "p_budget_utskick_sek"))
            projekt = str(uuid.uuid4())
            ide.update(status="godkand", project_id=projekt, mandat=args["p_mandat"],
                       acceptanskriterier=args["p_acceptanskriterier"], designreferens=args.get("p_designreferens"),
                       budget_bygge_sek=args["p_budget_bygge_sek"], budget_verktyg_sek=args["p_budget_verktyg_sek"],
                       budget_annonser_sek=args["p_budget_annonser_sek"],
                       budget_utskick_sek=args["p_budget_utskick_sek"], updated_at=nu())
            return self._json(route, {"ide_id": ide["ide_id"], "project_id": projekt, "status": "godkand",
                                      "budget_sek": summa, "mandat": args["p_mandat"]})
        if namn == "zeus_felko_atgard":
            t = next(t for t in self.uppgifter if t["id"] == args["p_task_id"])
            t.update(status="pending", i_felko=False)
            for i in self.ideer:
                if i.get("board_uppdrag_id") == t["id"]:
                    i.update(board_uppdrag_status="pending", board_uppdrag_i_felko=False)
            for u in self.underlag:
                if u.get("_task") == t["id"]:
                    u.update(lage="analyseras", uppdrag_status="pending")
            return self._json(route, args["p_atgard"])
        if namn == "zeus_ide_board_overstyr":
            ide = next(i for i in self.ideer if i["ide_id"] == args["p_ide"])
            if ide["status"] != "analys" or len(args["p_motivering"]) < 20:
                return self._json(route, {"message": "zeus_spärr: inte möjligt"}, 400)
            text = "ÄGARENS BESLUT: Styrelsen lämnade inget utlåtande i den här ronden. Motivering: " + args["p_motivering"]
            ide.update(status="vantar_godkannande", board_kod="OKLAR", board_utlatande=text, board_version=1,
                       board_sha="b" * 64, board_uppdrag_status="cancelled", board_uppdrag_i_felko=False)
            return self._json(route, {"ide_id": ide["ide_id"], "status": "vantar_godkannande", "board_sha": "b" * 64})
        if namn == "zeus_ide_ateruppta":
            ide = next(i for i in self.ideer if i["ide_id"] == args["p_ide"])
            ide.update(status="vantar_godkannande" if ide["board_sha"] else "analys")
            return self._json(route, {"ide_id": ide["ide_id"], "status": ide["status"]})
        if namn == "zeus_ide_radera":
            ide = next(i for i in self.ideer if i["ide_id"] == args["p_ide"])
            if ide["status"] != "avslagen":
                return self._json(route, {"message": "zeus_spärr: bara en avslagen idé kan raderas"}, 400)
            self.ideer.remove(ide)
            filer = [u["_sokvag"] for u in self.underlag if u.get("ide_id") == ide["ide_id"] and u.get("_sokvag")]
            return self._json(route, {"ide_id": ide["ide_id"], "raderad": True, "filer": filer})
        if namn == "zeus_ide_besluta":
            ide = next(i for i in self.ideer if i["ide_id"] == args["p_ide"])
            if args["p_beslut"] == "avslagen":
                ide.update(status="avslagen", updated_at=nu())
            return self._json(route, {"ide_id": ide["ide_id"], "status": ide["status"]})
        return self._json(route, None)

    def _tabell(self, route, tabell, q, req):
        if req.method == "OPTIONS":
            return self._cors(route)
        if req.method != "GET" and req.method != "HEAD":
            return self._json(route, [], 201)
        if tabell == "zeus_ide_underlag_status":
            rader = [{k: v for k, v in u.items() if not k.startswith("_")} for u in self.underlag]
        elif tabell == "zeus_systemkarta_status":
            rader = list(self.kartor)
        elif tabell == "agent_workers":
            rader = list(self.workers)
        elif tabell == "agent_tasks":
            rader = [t for t in self.uppgifter if t["status"] == q.get("status", ["eq.failed"])[0].removeprefix("eq.")]
        elif tabell == "zeus_ide_status":
            rader = list(self.ideer)
            status = q.get("status", [""])[0]
            m = re.match(r"in\.\((.*)\)", status)
            if m:
                tillatna = [s.strip('"') for s in m.group(1).split(",")]
                rader = [r for r in rader if r["status"] in tillatna]
        else:
            rader = []
        rng = req.headers.get("range")
        start = 0
        if rng and re.match(r"\d+-\d+", rng):
            a, b = map(int, rng.split("-"))
            start, rader_ut = a, rader[a:b + 1]
        else:
            rader_ut = rader
        cr = (f"{start}-{start + len(rader_ut) - 1}/{len(rader)}" if rader_ut else f"*/{len(rader)}")
        return self._json(route, [] if req.method == "HEAD" else rader_ut, headers={"content-range": cr})


@unittest.skipUnless(HAR_PLAYWRIGHT or KRAV, "Playwright saknas (sätt ZEUS_KRAV_WEBBLASARE=1 för att kräva testet)")
class ResaIdeFranFil(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from playwright.sync_api import sync_playwright
        cls.html = SIDA.read_text(encoding="utf-8")
        cls.pw = sync_playwright().start()
        try:
            cls.browser = cls.pw.chromium.launch(headless=True)
        except Exception as e:  # Chromium saknas
            cls.pw.stop()
            if KRAV:
                raise
            raise unittest.SkipTest(f"Chromium saknas: {e}")

    @classmethod
    def tearDownClass(cls):
        cls.browser.close()
        cls.pw.stop()

    def setUp(self):
        self.db = FejkadSupabase()
        self.utat = []
        self.fel = []
        self.ctx = self.browser.new_context(viewport={"width": 1280, "height": 900})
        self.page = self.ctx.new_page()
        self.page.on("pageerror", lambda e: self.fel.append(str(e)))
        self.page.on("dialog", lambda d: d.accept())
        self.ctx.route("**/*", self._styr)

    def tearDown(self):
        self.ctx.close()

    def _styr(self, route):
        url = route.request.url
        if url.startswith(HEM):
            return route.fulfill(status=200, content_type="text/html; charset=utf-8", body=self.html)
        if url.startswith(SUPABASE):
            return self.db.svara(route)
        if urlparse(url).hostname == "esm.sh":
            return route.continue_()
        self.utat.append(url)
        return route.abort()

    def _logga_in(self):
        p = self.page
        p.goto(HEM)
        p.fill("#email", "agare@zeus.test")
        p.fill("#password", "testlosen")
        p.click("#signin")
        p.wait_for_selector("#app:not(.hidden)", timeout=15000)

    def _ladda_upp(self, text):
        p = self.page
        p.goto(HEM + "#ideas")
        p.wait_for_selector("#ideaNew", timeout=15000)
        if p.is_hidden("#ideaOwnForm"):
            p.click("#ideaNew")  # Ny idé öppnar uppladdningen i en egen panel
        p.wait_for_selector("#ideaUpload:not([hidden])")
        p.check("input[name=source][value=text]")
        p.fill("#ideaText", text)
        p.fill("#ideaNote", "Från resetestet")
        p.wait_for_function("!document.getElementById('ideaUploadSend').disabled", timeout=15000)
        p.click("#ideaUploadSend")
        p.wait_for_selector("#ideaUploadList [data-upload-state=analyseras]", timeout=15000)

    def _visa_ide(self):
        """Klicka på Visa idé och vänta tills sidan har ritat klart. Knappen startar
        en egen hämtning och ritar om beslutsformuläret när den är klar; ett fält
        som fylls i före det skrivs över (kapplöpning i CI)."""
        p = self.page
        p.click("#ideaUploadList [data-upload-idea]", timeout=15000)
        p.wait_for_selector("#ideaDetail [data-idea-id]", timeout=15000)
        p.wait_for_load_state("networkidle")

    def _fyll(self, selektor, varde):
        """Fyll i ett fält och kontrollera att värdet står kvar."""
        p = self.page
        for _ in range(5):
            p.fill(selektor, varde)
            p.wait_for_timeout(200)
            if p.input_value(selektor) == varde:
                return
        self.fail(f"{selektor} behöll inte värdet {varde!r}")

    def test_upload_analysis_approval(self):
        p = self.page
        self._logga_in()
        self._ladda_upp("Bokningssida för frisörer som missar samtal.")

        # Uppladdningen gick privat till rätt hink, och uppdraget köades.
        self.assertEqual(len(self.db.uppladdat), 1)
        self.assertTrue(self.db.uppladdat[0][0].startswith("zeus-ideunderlag/"))
        self.assertIn(("POST", "/rest/v1/rpc/zeus_ide_underlag_skicka"), self.db.anrop)
        self.assertIn("väntar i kö", p.inner_text("#ideaUploadList"))

        # Workern läser underlaget och skapar idékortet; rådet och Styrelsen bedömer.
        self.db.zeus_skapar_ide(self.db.underlag[0]["underlag_id"], "Bokningssida för frisörer")
        p.click("#ideaUploadRefresh")
        self._visa_ide()
        p.wait_for_selector("#ideaDetail [data-idea-status=vantar_godkannande]", timeout=15000)
        self.assertIn("Bokningssida för frisörer", p.inner_text("#ideaDetail"))

        # Ägaren godkänner med budget, mandat och låsta acceptanskriterier (118).
        self._fyll("[data-idea-budget=bygge]", "300")
        for post in ("verktyg", "annonser", "utskick"):
            self._fyll(f"[data-idea-budget={post}]", "0")  # fälten börjar tomma; 0 skrivs aktivt
        self.assertIn("max 300", p.inner_text("[data-idea-action=approve]"))
        p.check("[data-idea-mandat=publicera]")
        p.click("[data-idea-action=approve]")
        self.assertIn("acceptanskriterier", p.inner_text("[data-idea-field-error]"))  # utan kriterier skickas inget
        self.assertNotIn(("POST", "/rest/v1/rpc/zeus_ide_godkann_kriterier"), self.db.anrop)
        self._fyll("[data-idea-kriterier]", "\n".join(KRITERIER))
        self._fyll("[data-idea-designref]", "https://example.com/referens.png")
        p.click("[data-idea-action=approve]")
        p.wait_for_selector("#ideaDetail [data-idea-status=godkand]", timeout=15000)
        self.assertIn("Godkännandet är sparat", p.inner_text("#ideaMessage"))
        ide = self.db.ideer[0]
        self.assertEqual((ide["status"], ide["budget_bygge_sek"], ide["mandat"]), ("godkand", 300, ["publicera"]))
        self.assertEqual((ide["acceptanskriterier"], ide["designreferens"]), (KRITERIER, "https://example.com/referens.png"))
        p.wait_for_selector("#ideaDetail .idea-criteria", timeout=15000)
        self.assertIn(KRITERIER[0], p.inner_text("#ideaDetail .idea-criteria"))

        # 123: efter godkännandet ritar Zeus systemkartan; den visas i idén och stoppar inte bygget.
        p.wait_for_function("document.querySelector('[data-systemkarta]')?.textContent.includes('Ingen systemkarta')"
                            " || document.querySelector('[data-systemkarta]')?.textContent.includes('ritar')", timeout=15000)
        self.db.kartor.append({"project_id": ide["project_id"], "projekt": "Bokningssida för frisörer", "version": 1,
                               "ritad_at": nu(), "uppdrag_status": "completed", "uppdrag_skapat": nu(),
                               "karta": {"sammanfattning": "Bokningssida med påminnelser; sms saknas.",
                                         "komponenter": [
                                             {"id": "sida", "namn": "Bokningssida", "lager": "gransnitt",
                                              "status": "finns", "kalla": "plattform.publicering", "utforande": "automatiskt"},
                                             {"id": "sms", "namn": "Sms-påminnelser", "lager": "extern",
                                              "status": "saknas", "atgard": "Välj sms-leverantör", "utforande": "blockerat"}],
                                         "kanter": [{"fran": "sida", "till": "sms", "text": "påminnelse"}]}})
        p.click("#ideaRefresh")
        p.click("#ideaTab-godkand")
        p.click("#ideaList [data-idea-select][data-idea-status=godkand]", timeout=15000)
        p.wait_for_selector("[data-systemkarta] svg.systemkarta-svg", timeout=15000)
        self.assertIn("Välj sms-leverantör", p.inner_text("[data-systemkarta]"))

        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_without_file_support_the_upload_still_opens_and_waits_in_the_queue(self):
        """122: uppladdningen är alltid öppen och knappen säger vad den gör. Utan en
        worker med filstöd väntar uppdraget i kön (121) i stället för att köras blint."""
        self.db.workers[0]["capabilities"] = ["board", "nudge"]
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_function("document.getElementById('ideaUploadGate').textContent.includes('väntar i kön')", timeout=15000)
        self.assertEqual(p.inner_text("#ideaUploadSend", timeout=15000).strip(), "Ladda upp och analysera")
        self._ladda_upp("Idé som väntar på en worker med filstöd.")
        self.assertIn(("POST", "/rest/v1/rpc/zeus_ide_underlag_skicka"), self.db.anrop)
        self.assertEqual(self.fel, [])

    def test_a_stuck_board_can_run_again_or_be_overridden_by_the_owner(self):
        """Styrelsens uppdrag misslyckades (tomt modellsvar): idén får Kör Styrelsen
        igen och Gå vidare utan Styrelsen, i stället för att fastna i Analyseras."""
        tid = str(uuid.uuid4())
        self.db.uppgifter.append({"id": tid, "status": "failed", "i_felko": True, "goal": "[RÅD] board",
                                  "result": "No executable action returned.", "error": None})
        ide = self.db.lagg_till_ide("Fast idé", "analys", board_uppdrag_id=tid,
                                    board_uppdrag_status="failed", board_uppdrag_i_felko=True)
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("#ideaDetail .idea-owner-panel", timeout=15000)
        self.assertIn("Styrelsen kunde inte bedöma idén", p.inner_text("#ideaDetail"))
        p.click("[data-idea-action=board-retry]")
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('Styrelsen körs igen')", timeout=15000)
        self.assertEqual(self.db.uppgifter[0]["status"], "pending")

        # Om den misslyckas igen går ägaren vidare med en egen motivering.
        ide.update(board_uppdrag_status="failed", board_uppdrag_i_felko=True)
        self.db.uppgifter[0].update(status="failed", i_felko=True)
        p.click("#ideaRefresh")
        p.wait_for_selector("[data-idea-action=override-open]", timeout=15000)
        p.click("[data-idea-action=override-open]")
        self._fyll("[data-idea-motivering]", "Jag känner marknaden och vill pröva idén ändå.")
        p.click("[data-idea-action=override]")
        p.wait_for_selector("#ideaDetail [data-idea-status=vantar_godkannande]", timeout=15000)
        self.assertIn("Du gick vidare utan Styrelsens utlåtande", p.inner_text("#ideaDetail"))
        self.assertIn(("POST", "/rest/v1/rpc/zeus_ide_board_overstyr"), self.db.anrop)
        self.assertEqual(self.fel, [])
        self.assertEqual(self.utat, [])

    def test_the_owner_can_approve_against_the_boards_verdict(self):
        self.db.lagg_till_ide("Stoppad idé", "vantar_godkannande", board_kod="STOPPA", board_version=1,
                              board_utlatande=UTLATANDE, board_sha=SHA, board_uppdrag_status="completed")
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("[data-idea-action=approve]", timeout=15000)
        self.assertEqual(p.inner_text("[data-idea-action=approve]").strip(), "Godkänn version 1 (mot rekommendationen)")
        self.assertIn("Styrelsen rekommenderar Stoppa", p.inner_text("#ideaDetail"))
        self.assertFalse(p.is_disabled("[data-idea-action=approve]"))

    def test_a_rejected_idea_can_be_reopened_or_deleted(self):
        sparad = self.db.lagg_till_ide("Avslagen men värd ett nytt försök", "avslagen", board_sha=SHA,
                                       board_utlatande=UTLATANDE, board_kod="ÄNDRA", board_version=1)
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.click("#ideaTab-avslagen", timeout=15000)
        p.click("#ideaList [data-idea-select][data-idea-status=avslagen]", timeout=15000)
        p.click("[data-idea-action=reopen]", timeout=15000)
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('återupptagen')", timeout=15000)
        self.assertEqual(sparad["status"], "vantar_godkannande")

        bort = self.db.lagg_till_ide("Idé som ska bort", "avslagen")
        uid = str(uuid.uuid4())
        self.db.underlag.append({"underlag_id": uid, "filnamn": "bort.docx", "typ": "docx", "storlek": 100,
                                 "status": "ide_skapad", "saknas": None, "ide_id": bort["ide_id"],
                                 "uppdrag_status": "completed", "lage": "ide_skapad", "created_at": nu(),
                                 "updated_at": nu(), "_sokvag": uid + "/bort.docx"})
        p.click("#ideaRefresh")
        p.click("#ideaTab-avslagen", timeout=15000)
        p.click("#ideaList [data-idea-select][data-idea-status=avslagen]", timeout=15000)
        p.click("[data-idea-action=delete]", timeout=15000)
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('raderad')", timeout=15000)
        self.assertNotIn(bort, self.db.ideer)
        self.assertEqual(self.db.raderade_filer, [uid + "/bort.docx"])
        self.assertEqual(self.fel, [])
        self.assertEqual(self.utat, [])

    def test_a_failed_file_analysis_can_run_again(self):
        """En fil som en worker utan filstöd misslyckades med körs igen via
        felkön: samma uppdrag, samma lagrade fil, efter ägarens bekräftelse."""
        uid, tid = str(uuid.uuid4()), str(uuid.uuid4())
        self.db.underlag.append({"underlag_id": uid, "filnamn": "Board-mote.docx", "typ": "docx", "storlek": 12000,
                                 "status": "vantar", "saknas": None, "ide_id": None, "uppdrag_status": "failed",
                                 "lage": "misslyckad", "created_at": nu(), "updated_at": nu(), "_task": tid})
        self.db.uppgifter.append({"id": tid, "status": "failed", "i_felko": True,
                                  "goal": "[TEXTLÄGE] [IDÉUNDERLAG] " + uid + " Tobias har lämnat ett underlag.",
                                  "result": "Maximum 32 steps reached without completion.", "error": None})
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.click("#ideaUploadList [data-upload-retry]", timeout=15000)
        p.wait_for_selector("#ideaUploadList [data-upload-state=analyseras]", timeout=15000)
        self.assertIn(("POST", "/rest/v1/rpc/zeus_felko_atgard"), self.db.anrop)
        self.assertEqual(self.db.uppgifter[0]["status"], "pending")
        self.assertEqual(self.utat, [])
        self.assertEqual(self.fel, [])

    def test_rejected_idea_lands_in_the_archive(self):
        p = self.page
        self._logga_in()
        self._ladda_upp("En idé som inte håller.")
        self.db.zeus_skapar_ide(self.db.underlag[0]["underlag_id"], "Idé som avslås")
        p.click("#ideaUploadRefresh")
        self._visa_ide()
        p.click("[data-idea-action=reject]", timeout=15000)
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('avslagen')", timeout=15000)
        self.assertEqual(self.db.ideer[0]["status"], "avslagen")

        p.goto(HEM + "#archive")
        p.wait_for_selector("#archiveIdeas .archive-entry", timeout=15000)
        self.assertIn("Idé som avslås", p.inner_text("#archiveIdeas"))
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")


if __name__ == "__main__":
    unittest.main()
