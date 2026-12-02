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
AUTO_KRITERIER = ["Kostnaden överstiger aldrig den godkända budgeten",
                  "Inga siffror eller prestandapåståenden publiceras utan källa eller mätning",
                  "Resultatet redovisas med källor eller mätningar före nästa beslut"]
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
        self.idekartor = []  # 127: systemkartor per idé före beslut
        self.steg = []  # 124: leveranssteg
        self.projektuppdrag = []  # 124: projektuppdrag som kan kopplas till automatiska steg
        self.projekt = []  # board_projects: projekten som får egna flikar
        self.projekt_fel = False  # board_projects svarar med fel (läsfel i projektfliken)
        self.forlopp = []  # zeus_projekt_forlopp (133): byggförlopp per projekt
        self.projektbyggen = []  # agent_tasks med board_project_id (portföljens uppdrag) eller bara projekt_id (081)
        self.projekt_uppdrag_fel = False  # projektsidans egen uppdragsläsning svarar med fel
        self.infra = []  # zeus_projekt_infrastruktur
        self.felko = []  # zeus_felko
        self.arbetslage = None  # zeus_arbetslage (147); None = tabellen svarar med fel
        self.agarbeslut = []  # zeus_agarbeslut (183)
        self.zeus_yta = False  # zeus_workspaces svarar även utan förlopp (Zeus bygglogg)
        self.felko_fel = False  # zeus_felko svarar med läsfel
        self.projektmal = []  # zeus_projekt_mal (171): mätbart mål per projekt
        self.uppladdat = []
        self.raderade_filer = []
        self.underlag_tak = None  # satt: zeus_ide_underlag_skicka nekar med dygnets tak (ide.underlag_per_dygn)
        # 121: en worker online som kan läsa filer; utan den är uppladdningen stängd.
        self.uppgifter = []
        self.godkannanden = []  # agent_approvals: godkännanden för uppdrag (slice 4 beslutar dem i Översikten)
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

    def lagg_till_steg(self, projekt, titel, lage, **extra):
        """124: ett leveranssteg som agenten har föreslagit (och ägaren kanske beslutat)."""
        s = {"steg_id": str(uuid.uuid4()), "project_id": projekt, "projekt": "Testprodukt", "komponent_id": None,
             "titel": titel, "lage": lage, "lage_version": 1, "version": 1, "period": 1, "status": "oppen",
             "forsta_klar_at": None, "foreslaget_lage": None, "forslag_motivering": None, "forslag_detaljer": None,
             "forslag_vantar_pa": [], "agarbeslutat": lage != "blockerat", "uppdrag_status": None, "ansvarig": None, "orsak": None, "instruktion": [], "verifiering": None,
             "senast": None, "aterkommande": "engang", "uppskattad_min": None, "konsekvens_blockerad": None,
             "automation_kostnad_sek": None, "troskel_min_manad": None, "uppdrag_id": None, "redo": True,
             "vantar_pa": [], "senaste_faktisk_min": None, "senast_kvitterad": None, "senast_verifierad_ok": None,
             "created_at": nu(), "uppdaterad_at": nu()}
        s.update(extra)
        self.steg.append(s)
        return s

    def _steg_redo(self):
        klara = {s["steg_id"] for s in self.steg if s["forsta_klar_at"]}
        for s in self.steg:
            s["redo"] = all(v in klara for v in s["vantar_pa"])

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
        if namn == "zeus_contract_version":
            return self._json(route, {"nycklar": 2, "arbetsytor": 2, "vaxel": 2,
                                      "installningar": 2, "datum": "2026-10-26"})
        if namn == "zeus_agarbeslut_svara":
            b = next(x for x in self.agarbeslut if x["id"] == args["p_id"])
            if b["status"] != "vantar":
                return self._json(route, {"message": "zeus_spärr: frågan är redan besvarad"}, 400)
            b.update(status=args["p_svar"], kommentar=args.get("p_kommentar"), besvarad_at=nu())
            return self._json(route, {"id": b["id"], "status": b["status"], "startad": True})
        if namn == "zeus_ide_underlag_skicka":
            if self.underlag_tak is not None:
                return self._json(route, {"message": "zeus_spärr: dygnets tak för underlag (%d) är nått (ide.underlag_per_dygn)"
                                          % self.underlag_tak}, 400)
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
        if namn == "zeus_leveranssteg_besluta":
            s = next(s for s in self.steg if s["steg_id"] == args["p_steg"])
            if s["version"] != args["p_version"]:
                return self._json(route, {"message": "zeus_spärr: steget har ändrats sedan du läste det"}, 400)
            if args.get("p_anta_forslag"):
                s.update(s["forslag_detaljer"] or {})
                s["vantar_pa"] = sorted(set(s["vantar_pa"]) | set(s["forslag_vantar_pa"]))
                s.update(forslag_detaljer=None, forslag_vantar_pa=[])
            s.update(args.get("p_detaljer") or {})
            if args["p_lage"] == "manuellt_godkant" and not (s["instruktion"] and s["ansvarig"]):
                return self._json(route, {"message": "zeus_spärr: manuellt arbete kräver ansvarig, instruktion, uppskattad tid och hur det verifieras"}, 400)
            s.update(lage=args["p_lage"], lage_version=s["lage_version"] + 1, version=s["version"] + 1, agarbeslutat=True)
            self._steg_redo()
            return self._json(route, {"steg_id": s["steg_id"], "lage": s["lage"], "lage_version": s["lage_version"],
                                      "version": s["version"]})
        if namn == "zeus_leveranssteg_ny_period":
            s = next(s for s in self.steg if s["steg_id"] == args["p_steg"])
            if s["period"] == args["p_period"]:
                return self._json(route, {"steg_id": s["steg_id"], "period": s["period"], "status": s["status"], "ny": False})
            if s["status"] != "klar" or args["p_period"] != s["period"] + 1:
                return self._json(route, {"message": "zeus_spärr: perioden är inte klar"}, 400)
            s.update(period=args["p_period"], status="oppen", version=s["version"] + 1)
            return self._json(route, {"steg_id": s["steg_id"], "period": s["period"], "status": "oppen", "ny": True})
        if namn == "zeus_leveranssteg_koppla_uppdrag":
            s = next(s for s in self.steg if s["steg_id"] == args["p_steg"])
            u = next((u for u in self.projektuppdrag if u["id"] == args["p_task"]), None)
            if not u or u["_projekt"] != s["project_id"]:
                return self._json(route, {"message": "zeus_spärr: uppdraget hör inte till stegets projekt"}, 400)
            s.update(uppdrag_id=u["id"], uppdrag_status=u["status"], version=s["version"] + 1)
            return self._json(route, {"steg_id": s["steg_id"], "period": s["period"], "task_id": u["id"],
                                      "uppdrag_status": u["status"], "ny": True})
        if namn == "zeus_leveranssteg_kvittera":
            s = next(s for s in self.steg if s["steg_id"] == args["p_steg"])
            if s["lage"] != "manuellt_godkant" or s["status"] != "oppen" or not s["redo"]:
                return self._json(route, {"message": "zeus_spärr: bara ett manuellt godkänt steg kvitteras"}, 400)
            s.update(status="kvitterad", senaste_faktisk_min=args["p_faktisk_min"], senast_kvitterad=nu(), version=s["version"] + 1)
            return self._json(route, {"steg_id": s["steg_id"], "kvitto_id": str(uuid.uuid4()), "period": s["period"],
                                      "status": "kvitterad"})
        if namn == "zeus_leveranssteg_verifiera":
            s = next(s for s in self.steg if s["steg_id"] == args["p_steg"])
            if s["lage"] == "automatiskt" and args["p_ok"] and s["uppdrag_status"] != "completed":
                return self._json(route, {"message": "zeus_spärr: ett automatiskt steg är klart först när dess uppdrag är slutfört"}, 400)
            forst = args["p_ok"] and not s["forsta_klar_at"]
            s.update(status="klar" if args["p_ok"] else "oppen", senast_verifierad_ok=args["p_ok"], version=s["version"] + 1)
            if args["p_ok"]:
                s["forsta_klar_at"] = s["forsta_klar_at"] or nu()
            self._steg_redo()
            avbl = [x["steg_id"] for x in self.steg if forst and s["steg_id"] in x["vantar_pa"] and x["redo"]]
            return self._json(route, {"steg_id": s["steg_id"], "status": s["status"], "period": s["period"], "avblockerade": avbl})
        if namn == "zeus_projektmal_satt":
            rad = next(r for r in self.projektmal if r["project_id"] == args["p_projekt"])
            # Stripe räknar betalda köp; besöksräknaren räknar besök de senaste 30 dagarna (null om aldrig besökt).
            varde = rad.get("_kop") if args["p_kalla"] == "stripe" else rad.get("_besok") if args["p_kalla"] == "besok" else None
            rad.update(mal=args["p_mal"], enhet=args["p_enhet"], kalla=args["p_kalla"],
                       verifierad=varde is not None, varde=varde)
            return self._json(route, {"project_id": args["p_projekt"], "mal": args["p_mal"],
                                      "enhet": args["p_enhet"], "kalla": args["p_kalla"]})
        if namn == "zeus_ide_besluta":
            ide = next(i for i in self.ideer if i["ide_id"] == args["p_ide"])
            if args["p_beslut"] == "avslagen":
                ide.update(status="avslagen", updated_at=nu())
            return self._json(route, {"ide_id": ide["ide_id"], "status": ide["status"]})
        return self._json(route, None)

    def _tabell(self, route, tabell, q, req):
        if req.method == "OPTIONS":
            return self._cors(route)
        if tabell == "agent_approvals" and req.method == "PATCH":
            ident = q.get("id", [""])[0].removeprefix("eq.")
            for g in self.godkannanden:
                if g["id"] == ident:
                    g.update(json.loads(req.post_data or "{}"))
            return self._json(route, [], 200)
        if tabell == "agent_tasks" and req.method == "PATCH":
            ident = q.get("id", [""])[0].removeprefix("eq.")
            rader = [u for u in self.uppgifter if u["id"] == ident
                     and ("status" not in q or u["status"] == q["status"][0].removeprefix("eq."))]
            for u in rader:
                u.update(json.loads(req.post_data or "{}"))
            return self._json(route, [{"id": u["id"], "budget_sek": u.get("budget_sek")} for u in rader], 200)
        if req.method != "GET" and req.method != "HEAD":
            return self._json(route, [], 201)
        if tabell == "agent_approvals":
            rader = [g for g in self.godkannanden if "status" not in q or g["status"] == q["status"][0].removeprefix("eq.")]
        elif tabell == "zeus_ide_underlag_status":
            rader = [{k: v for k, v in u.items() if not k.startswith("_")} for u in self.underlag]
        elif tabell == "zeus_systemkarta_status":
            rader = list(self.kartor)
        elif tabell == "zeus_projekt_mal":
            pid = q.get("project_id", [""])[0].removeprefix("eq.")
            rader = [{k: v for k, v in r.items() if not k.startswith("_")} for r in self.projektmal if r["project_id"] == pid]
        elif tabell == "zeus_ide_systemkarta":
            iid = q.get("ide_id", [""])[0].removeprefix("eq.")
            rader = [k for k in self.idekartor if k["ide_id"] == iid]
        elif tabell == "zeus_ide_kostnad":
            iid = q.get("ide_id", [""])[0].removeprefix("eq.")
            rader = [{"ide_id": iid, "rad_id": None, "kostnad_sek": 3.2, "tak_sek": 25, "eget_tak": False, "motivering": None}]
        elif tabell == "zeus_leveranssteg_status":
            pid = q.get("project_id", [""])[0].removeprefix("eq.")
            rader = [s for s in self.steg if s["project_id"] == pid] if pid else list(self.steg)
        elif tabell == "zeus_projekt_utforande":
            pid = q.get("project_id", [""])[0].removeprefix("eq.")
            mina = [s for s in self.steg if s["project_id"] == pid]
            n = {l: sum(1 for s in mina if s["lage"] == l) for l in ("automatiskt", "manuellt_godkant", "blockerat")}
            rader = [{"project_id": pid, "steg": len(mina), **n, "sjalvstandig": n["automatiskt"] == len(mina)}] if mina else []
        elif tabell == "zeus_manuell_tid":
            pid = q.get("project_id", [""])[0].removeprefix("eq.")
            man = [s for s in self.steg if s["project_id"] == pid and s["lage"] == "manuellt_godkant"]
            rader = [{"project_id": pid, "manuella_steg": len(man), "aterkommande_min_manad": 0,
                      "faktisk_min_30d": sum(s["senaste_faktisk_min"] or 0 for s in man),
                      "faktisk_min_totalt": sum(s["senaste_faktisk_min"] or 0 for s in man)}] if man else []
        elif tabell == "board_projects":
            if self.projekt_fel:
                return self._json(route, {"message": "testfel: läsningen nekades"}, 500)
            rader = list(self.projekt)
        elif tabell == "zeus_workspaces" and (self.forlopp or self.zeus_yta):
            # Förloppet läses i samma omgång som arbetsytan (02-thin-ui); bara när testet har ett förlopp.
            ws = {"id": "5a5a5a5a-1111-4222-8333-444455556666", "slug": "zeus", "name": "Zeus", "status": "aktiv",
                  "budget_sek": 500, "created_at": nu()}
            ett = "vnd.pgrst.object" in (req.headers.get("accept") or "")
            return self._json(route, ws if ett else [ws])
        elif tabell == "zeus_projekt_forlopp":
            rader = list(self.forlopp)
        elif tabell == "zeus_projekt_infrastruktur":
            rader = list(self.infra)
        elif tabell == "zeus_felko":
            if self.felko_fel:
                return self._json(route, {"message": "testfel: felkön nekades"}, 500)
            rader = list(self.felko)
        elif tabell == "zeus_agarbeslut":
            rader = list(self.agarbeslut)
        elif tabell == "zeus_arbetslage":
            if self.arbetslage is None:
                return self._json(route, {"message": "testfel: arbetsläget saknas"}, 404)
            rader = list(self.arbetslage)
        elif tabell == "agent_tasks" and "or" in q:
            # Projektsidans läsning: board_project_id.eq.<id>,projekt_id.eq.<id> (båda kopplingarna).
            if self.projekt_uppdrag_fel:
                return self._json(route, {"message": "testfel: uppdragen nekades"}, 500)
            ids = set(re.findall(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", q["or"][0]))
            rader = [t for t in self.projektbyggen if t.get("board_project_id") in ids or t.get("projekt_id") in ids]
        elif tabell == "agent_tasks" and "board_project_id" in q:
            rader = [t for t in self.projektbyggen if t.get("board_project_id")]
        elif tabell == "agent_workers":
            rader = list(self.workers)
        elif tabell == "agent_tasks" and "projekt_id" in q:
            pid = q["projekt_id"][0].removeprefix("eq.")
            rader = [{k: v for k, v in u.items() if not k.startswith("_")} for u in self.projektuppdrag if u["_projekt"] == pid]
        elif tabell == "agent_tasks":
            # Uppdragsvyn läser de 50 senaste utan statusfilter; felkön filtrerar på status.
            rader = [t for t in self.uppgifter if "status" not in q or t["status"] == q["status"][0].removeprefix("eq.")]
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
            channel = os.environ.get("ZEUS_WEBBLASARKANAL", "").strip()
            launch = {"headless": True, **({"channel": channel} if channel else {})}
            cls.browser = cls.pw.chromium.launch(**launch)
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
        # Svar på prompt() i tur och ordning (124); annars godkänns dialogen som förut.
        self.dialogsvar = []
        self.page.on("dialog", lambda d: d.accept(self.dialogsvar.pop(0))
                     if d.type == "prompt" and self.dialogsvar else d.accept())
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
        # Underlaget har inget idékort än men syns och räknas under Analyseras (Tobias 2026-10-30).
        p.wait_for_selector("#ideaList [data-idea-upload-pending]", timeout=15000)
        self.assertIn("Underlag analyseras", p.inner_text("#ideaList"))
        self.assertIn("1", p.inner_text("#ideaTab-analys"))

        # Workern läser underlaget och skapar idékortet; rådet och Styrelsen bedömer.
        self.db.zeus_skapar_ide(self.db.underlag[0]["underlag_id"], "Bokningssida för frisörer")
        p.click("#ideaUploadRefresh")
        self._visa_ide()
        p.wait_for_selector("#ideaDetail [data-idea-status=vantar_godkannande]", timeout=15000)
        self.assertIn("Bokningssida för frisörer", p.inner_text("#ideaDetail"))
        # 126: kortets belägg saknar signaltyp, så det visas som oklassat och saknade typer sägs ut.
        self.assertIn("Oklassat: 1", p.inner_text("#ideaDetail .idea-signaler"))
        self.assertIn("kundproblem och betalningsvilja saknas", p.inner_text("#ideaDetail .idea-signal-saknas"))

        # 127: systembehov före beslut. Kartan ritas när analysen är klar och stoppar inte godkännandet.
        p.wait_for_function("document.querySelector('[data-ide-systemkarta]')?.textContent.includes('Ingen systemkarta')",
                            timeout=15000)
        ide_id = self.db.ideer[0]["ide_id"]
        self.db.idekartor.append({"ide_id": ide_id, "ide": "Bokningssida för frisörer", "ide_status": "vantar_godkannande",
                                  "version": 1, "ritad_at": nu(), "uppdrag_status": "completed", "uppdrag_skapat": nu(),
                                  "karta": {"sammanfattning": "Bokningssida finns; sms saknas.",
                                            "komponenter": [
                                                {"id": "sida", "namn": "Bokningssida", "lager": "gransnitt",
                                                 "status": "finns", "kalla": "plattform.publicering", "utforande": "automatiskt"},
                                                {"id": "sms", "namn": "Sms-påminnelser", "lager": "extern",
                                                 "status": "saknas", "atgard": "Välj sms-leverantör", "utforande": "blockerat"}],
                                            "kanter": []}})
        p.click("#ideaRefresh")
        p.wait_for_selector("[data-ide-systemkarta] svg.systemkarta-svg", timeout=15000)
        self.assertIn("Före beslutet: 1 del saknas", p.inner_text("[data-ide-systemkarta]"))
        self.assertIn("stoppar inte godkännandet", p.inner_text("[data-ide-systemkarta]"))
        # 128: analysens kostnad mot taket visas, och taket kan ändras för idén.
        p.wait_for_selector("[data-ide-kostnad] .ide-kostnad-rad", timeout=15000)
        self.assertIn("av 25", p.inner_text("[data-ide-kostnad]"))
        self.assertIn("Ändra taket för den här idén", p.inner_text("[data-ide-kostnad]"))

        # Ägaren godkänner med budget, mandat och låsta acceptanskriterier (118).
        self._fyll("[data-idea-budget=bygge]", "300")
        for post in ("verktyg", "annonser", "utskick"):
            self._fyll(f"[data-idea-budget={post}]", "0")  # fälten börjar tomma; 0 skrivs aktivt
        self.assertIn("max 300", p.inner_text("[data-idea-action=approve]"))
        p.check("[data-idea-mandat=publicera]")
        # Acceptanskriterierna sätts automatiskt (Tobias 2026-10-31); inget att fylla i.
        self.assertEqual(p.locator("#ideaDetail .idea-kriterier-auto li").count(), 3)
        self._fyll("[data-idea-designref]", "https://example.com/referens.png")
        p.click("[data-idea-action=approve]")
        p.wait_for_selector("#ideaDetail [data-idea-status=godkand]", timeout=15000)
        self.assertIn("Godkännandet är sparat", p.inner_text("#ideaMessage"))
        ide = self.db.ideer[0]
        self.assertEqual((ide["status"], ide["budget_bygge_sek"], ide["mandat"]), ("godkand", 300, ["publicera"]))
        self.assertEqual((ide["acceptanskriterier"], ide["designreferens"]), (AUTO_KRITERIER, "https://example.com/referens.png"))
        p.wait_for_selector("#ideaDetail .idea-criteria", timeout=15000)
        self.assertIn(AUTO_KRITERIER[0], p.inner_text("#ideaDetail .idea-criteria"))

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

    def test_the_cloud_reads_files_without_a_heartbeat(self):
        """Tobias 2026-10-30: datorns köragent är aldrig aktiv; molnet startar vid behov och
        har inget hjärtslag, men aktiverat med filstöd betyder att analysen startar."""
        self.db.workers[:] = [{"name": "tobias-pc-1", "enabled": False, "capabilities": ["ide_underlag"],
                               "last_seen_at": "2026-10-25T18:45:01Z"},
                              {"name": "zeus-cloud", "enabled": True, "capabilities": ["board", "cloud", "ide_underlag"],
                               "last_seen_at": "1970-01-01T00:00:00Z"}]
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_function("document.getElementById('ideaUploadGate').textContent.includes('Molnet analyserar filen')", timeout=15000)
        self.assertNotIn("köragent", p.inner_text("#ideaUploadGate").lower())
        self.assertEqual(self.fel, [])

    def test_an_incomplete_upload_is_completed_by_writing_directly_on_the_page(self):
        """Tobias 2026-10-30: Komplettera öppnar en textruta med de saknade rubrikerna på raden.
        Svaren laddas upp som ett nytt underlag som pekar på det gamla, så att molnet läser om helheten."""
        orig = str(uuid.uuid4())
        self.db.underlag.insert(0, {"underlag_id": orig, "filnamn": "polymorphic_spec.md", "typ": "md", "storlek": 6000,
                                    "status": "ofullstandigt", "saknas": ["malgrupp", "efterfragan"], "ide_id": None,
                                    "utkast": {"malgrupp": "Byråer med 5–20 utvecklare (ANTAGANDE).",
                                               "konkurrenter": "släpps: fältet saknas inte"},
                                    "uppdrag_status": "completed", "lage": "ofullstandigt",
                                    "created_at": "2026-10-30T17:44:23Z", "updated_at": None})
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("#ideaNew", timeout=15000)
        if p.is_hidden("#ideaOwnForm"):
            p.click("#ideaNew")
        p.wait_for_selector("[data-upload-komplettera]", timeout=15000)
        self.assertIn("Saknas: målgrupp, efterfrågan.", p.inner_text("#ideaUploadList"))
        self.assertIn("förslag på 1 av dem", p.inner_text("#ideaUploadList"))
        p.click("[data-upload-komplettera]")
        p.check("[data-komplettera-lage][value=text]")
        mall = p.input_value("[data-komplettera-text]")
        self.assertIn("## Målgrupp – vem köper?", mall)
        self.assertIn("## Efterfrågan", mall)
        self.assertNotIn("Intäktsmodell", mall)
        # 182: Zeus förslag står under rubriken och sägs vara förslag, inte belägg.
        self.assertIn("## Målgrupp – vem köper?\nByråer med 5–20 utvecklare (ANTAGANDE).\n", mall)
        self.assertNotIn("släpps", mall)
        self.assertIn("Zeus förslag, inte belägg", p.inner_text("[data-komplettera-form]"))
        # Den automatiska statuskontrollen ritar inte om raden medan Tobias skriver.
        p.click("#ideaUploadRefresh")
        p.wait_for_load_state("networkidle")
        self.assertEqual(p.input_value("[data-komplettera-text]"), mall)
        p.fill("[data-komplettera-text]", "## Målgrupp – vem köper?\n\n## Efterfrågan\n")
        p.click("[data-komplettera-form] button[type=submit]")
        self.assertIn("Skriv svaren", p.inner_text("#ideaUploadMessage"))
        self.assertEqual(self.db.uppladdat, [])
        p.fill("[data-komplettera-text]", mall.replace("vem köper?\n", "vem köper?\nByråer med 5–20 utvecklare.\n")
               .replace("länk)\n", "länk)\nTre byråer har frågat efter det (mejl 2026-10).\n"))
        p.click("[data-komplettera-form] button[type=submit]")
        p.wait_for_function("document.querySelector('#ideaUploadList').textContent.includes('Kompletterat')", timeout=15000)
        nyckel, data = self.db.uppladdat[-1]
        self.assertTrue(nyckel.endswith("/komplettering-polymorphic_spec.md"))
        self.assertIn("Byråer med 5–20 utvecklare.", data.decode("utf-8"))
        self.assertEqual(self.db.underlag[0]["_anteckning"], "[KOMPLETTERAR:" + orig + "]")
        self.assertEqual(p.locator("[data-upload-komplettera]").count(), 0)  # det gamla raden kan inte kompletteras två gånger
        self.assertEqual(self.fel, [])

    def test_an_incomplete_upload_can_be_completed_with_a_file(self):
        """Tobias 2026-10-31: kompletteringen kan också vara en fil. Den laddas upp med samma markering
        som texten, under ett namn som hör till det gamla underlaget, och får en valfri anteckning."""
        orig = str(uuid.uuid4())
        self.db.underlag.insert(0, {"underlag_id": orig, "filnamn": "polymorphic_spec.md", "typ": "md", "storlek": 6000,
                                    "status": "ofullstandigt", "saknas": ["malgrupp"], "ide_id": None, "utkast": {},
                                    "uppdrag_status": "completed", "lage": "ofullstandigt",
                                    "created_at": "2026-10-30T17:44:23Z", "updated_at": None})
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("#ideaNew", timeout=15000)
        if p.is_hidden("#ideaOwnForm"):
            p.click("#ideaNew")
        p.wait_for_selector("[data-upload-komplettera]", timeout=15000)
        self.assertIn("Kör ändå", p.inner_text("#ideaUploadList"))
        p.click("[data-upload-komplettera]")
        p.check("[data-komplettera-lage][value=fil]")
        p.wait_for_selector("[data-komplettera-fil]", timeout=5000)
        self.assertEqual(p.locator("[data-komplettera-text]").count(), 0)
        self.assertIn("målgrupp", p.inner_text("[data-komplettera-form]"))
        p.click("[data-komplettera-form] button[type=submit]")
        self.assertIn("Välj en", p.inner_text("#ideaUploadMessage"))
        self.assertEqual(self.db.uppladdat, [])
        p.set_input_files("[data-komplettera-fil]", {"name": "Kundintervjuer okt.pdf", "mimeType": "application/pdf",
                                                    "buffer": b"%PDF-1.4 intervjuer"})
        p.fill("[data-komplettera-not]", "Tre intervjuer med byråer.")
        p.click("[data-komplettera-form] button[type=submit]")
        p.wait_for_function("document.querySelector('#ideaUploadList').textContent.includes('Kompletterat')", timeout=15000)
        nyckel, data = self.db.uppladdat[-1]
        self.assertTrue(nyckel.endswith("/komplettering-polymorphic_spec.pdf"), nyckel)
        self.assertIn(b"%PDF-1.4 intervjuer", data)  # en vald fil skickas som formulär, som i vanliga uppladdningen
        self.assertEqual(self.db.underlag[0]["_anteckning"], "[KOMPLETTERAR:" + orig + "] Tre intervjuer med byråer.")
        self.assertEqual(p.locator("[data-upload-komplettera]").count(), 0)
        self.assertEqual(self.fel, [])

    def _ofullstandigt(self, saknas=("malgrupp", "efterfragan"), utkast=None):
        orig = str(uuid.uuid4())
        self.db.underlag.insert(0, {"underlag_id": orig, "filnamn": "polymorphic_spec.md", "typ": "md", "storlek": 6000,
                                    "status": "ofullstandigt", "saknas": list(saknas), "ide_id": None,
                                    "utkast": utkast or {}, "uppdrag_status": "completed", "lage": "ofullstandigt",
                                    "created_at": "2026-10-30T17:44:23Z", "updated_at": None})
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("#ideaNew", timeout=15000)
        if p.is_hidden("#ideaOwnForm"):
            p.click("#ideaNew")
        p.wait_for_selector("[data-upload-komplettera]", timeout=15000)
        return orig, p

    def test_an_incomplete_upload_is_completed_with_standard_answers(self):
        """Tobias 2026-10-31: "ge mig drop down standardsvar istället". En rullgardin per saknat fält;
        alla måste ha ett svar, och Okänt eller Zeus tar fram betyder att Zeus går vidare ([KOR_ANDA])."""
        orig, p = self._ofullstandigt(utkast={"malgrupp": "Byråer med 5–20 utvecklare (ANTAGANDE)."})
        p.click("[data-upload-komplettera]")
        p.wait_for_selector("[data-komplettera-val=malgrupp]", timeout=5000)
        self.assertEqual(p.locator("[data-komplettera-text]").count(), 0, "Välj svar är förvalt")
        val = p.locator("[data-komplettera-val=malgrupp] option").all_inner_texts()
        self.assertEqual(val[1], "Godta Zeus förslag")
        self.assertIn("Okänt – gå vidare ändå", val)
        self.assertNotIn("Godta Zeus förslag", p.locator("[data-komplettera-val=efterfragan] option").all_inner_texts())
        p.select_option("[data-komplettera-val=malgrupp]", "zeus_forslag")
        p.click("[data-komplettera-form] button[type=submit]")
        self.assertIn("Välj ett svar för efterfrågan", p.inner_text("#ideaUploadMessage"))
        self.assertEqual(self.db.uppladdat, [])
        p.select_option("[data-komplettera-val=efterfragan]", "egen")
        p.fill("[data-komplettera-egen=efterfragan]", "Tre byråer har frågat efter det.")
        p.click("[data-komplettera-form] button[type=submit]")
        p.wait_for_function("document.querySelector('#ideaUploadList').textContent.includes('Kompletterat')", timeout=15000)
        nyckel, data = self.db.uppladdat[-1]
        text = data.decode("utf-8")
        self.assertTrue(nyckel.endswith("/komplettering-polymorphic_spec.md"))
        self.assertIn("## Målgrupp – vem köper?\nByråer med 5–20 utvecklare (ANTAGANDE).", text)
        self.assertIn("Tre byråer har frågat efter det.", text)
        self.assertEqual(self.db.underlag[0]["_anteckning"], "[KOMPLETTERAR:" + orig + "]", "egna svar: ingen kör ändå")
        self.assertEqual(self.fel, [])

    def test_unknown_answers_and_go_ahead_anyway_mark_the_completion(self):
        orig, p = self._ofullstandigt()
        p.click("[data-upload-komplettera]")
        p.wait_for_selector("[data-komplettera-val=malgrupp]", timeout=5000)
        p.select_option("[data-komplettera-val=malgrupp]", "std:0")
        p.select_option("[data-komplettera-val=efterfragan]", "okant")
        p.click("[data-komplettera-form] button[type=submit]")
        p.wait_for_function("document.querySelector('#ideaUploadList').textContent.includes('Kompletterat')", timeout=15000)
        self.assertIn("Småföretagare utan kodkunskap", self.db.uppladdat[-1][1].decode("utf-8"))
        self.assertEqual(self.db.underlag[0]["_anteckning"], "[KOMPLETTERAR:" + orig + "] [KOR_ANDA]")
        self.assertEqual(self.fel, [])

    def test_go_ahead_anyway_is_one_click_from_the_row(self):
        """Tobias 2026-10-31: "alternativt forcera att vi kör ändå"."""
        orig, p = self._ofullstandigt(utkast={"malgrupp": "Byråer (ANTAGANDE)."})
        p.click("[data-upload-kor-anda]")
        p.wait_for_function("document.querySelector('#ideaUploadList').textContent.includes('Kompletterat')", timeout=15000)
        text = self.db.uppladdat[-1][1].decode("utf-8")
        self.assertIn("Zeus förslag, ANTAGANDE och inte verifierat: Byråer (ANTAGANDE).", text)
        self.assertIn("## Efterfrågan – belägg för att någon vill ha det (källa eller länk)\nOKÄNT.", text)
        self.assertEqual(self.db.underlag[0]["_anteckning"], "[KOMPLETTERAR:" + orig + "] [KOR_ANDA]")
        self.assertEqual(self.fel, [])

    def test_a_completion_refused_by_the_daily_cap_says_so_in_the_form_and_removes_the_file(self):
        """Tobias 2026-10-31: "när sparade så hackade det till och återkom hit med mina svar". Databasen
        nekade med dygnets tak; formuläret ska säga det vid knappen och den uppladdade filen tas bort igen."""
        orig, p = self._ofullstandigt()
        self.db.underlag_tak = 5
        p.click("[data-upload-komplettera]")
        p.wait_for_selector("[data-komplettera-val=malgrupp]", timeout=5000)
        p.select_option("[data-komplettera-val=malgrupp]", "okant")
        p.select_option("[data-komplettera-val=efterfragan]", "okant")
        p.click("[data-komplettera-form] button[type=submit]")
        p.wait_for_selector("[data-komplettera-form] .idea-komplettera-fel", timeout=15000)
        fel = p.inner_text("[data-komplettera-form] .idea-komplettera-fel")
        self.assertIn("Dygnets tak är nått: högst 5 underlag per dygn", fel)
        self.assertIn("Dina svar ligger kvar", fel)
        self.assertEqual(p.input_value("[data-komplettera-val=efterfragan]"), "okant", "svaren finns kvar")
        self.assertIn("togs bort igen", p.inner_text("#ideaUploadMessage"))
        nyckel = self.db.uppladdat[-1][0].split("/", 1)[1]
        self.assertEqual(self.db.raderade_filer, [nyckel])
        self.assertFalse(any(u.get("_anteckning") for u in self.db.underlag), "inget uppdrag skapades")
        # Avbryt och öppna igen: det gamla felet står inte kvar.
        p.click("[data-komplettera-avbryt]")
        p.click("[data-upload-komplettera]")
        p.wait_for_selector("[data-komplettera-val=malgrupp]", timeout=5000)
        self.assertEqual(p.locator(".idea-komplettera-fel").count(), 0)
        self.assertEqual(self.fel, [])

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
        # Senaste ronden (126:s rond_uppdrag): Domaren klar, Styrelsen misslyckad, inget aktivt.
        # Överstyrningen kräver Domarens klara uppdrag i just den ronden (122:163).
        rond = [{"id": str(uuid.uuid4()), "roll": "domare", "status": "completed", "i_felko": False, "andrad": nu()},
                {"id": tid, "roll": "board", "status": "failed", "i_felko": True, "andrad": nu()}]
        ide = self.db.lagg_till_ide("Fast idé", "analys", board_uppdrag_id=tid,
                                    board_uppdrag_status="failed", board_uppdrag_i_felko=True,
                                    rond_uppdrag=rond)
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
        rond[1].update(status="failed", i_felko=True)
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

    def test_overview_lists_steps_waiting_for_the_owner_and_opens_them(self):
        """Tobias 2026-10-31: "ja, fixa översikten". Leveranssteg med Zeus förslag står under Vad väntar på
        dig med Godkänn steg, som öppnar projektets idé vid leveransstegen."""
        projekt = str(uuid.uuid4())
        self.db.lagg_till_ide("Testprodukt", "godkand", project_id=projekt, budget_bygge_sek=300,
                              budget_verktyg_sek=0, budget_annonser_sek=0, budget_utskick_sek=0,
                              mandat=[], acceptanskriterier=["Sidan säljer"], board_sha=SHA,
                              board_utlatande=UTLATANDE, board_kod="KÖR", board_version=1)
        for titel in ("Frågeguiden skrivs", "Pris beslutas"):
            self.db.lagg_till_steg(projekt, titel, "blockerat", foreslaget_lage="manuellt_godkant", ansvarig="Tobias",
                                   instruktion=["Gör det"], uppskattad_min=10, verifiering="Det syns")
        p = self.page
        self._logga_in()
        p.wait_for_function("document.getElementById('beslutRader')?.textContent.includes('2 leveranssteg väntar')", timeout=20000)
        self.assertIn("Testprodukt", p.inner_text("#beslutRader"))
        p.click("#beslutRader [data-oversikt-steg]")
        p.wait_for_selector("[data-leveranssteg] [data-lev-godkann-alla]", timeout=15000)
        self.assertIn("Godkänn Zeus förslag för alla 2 steg", p.inner_text("[data-leveranssteg]"))
        self.assertEqual(self.fel, [])

    def test_owner_decides_manual_work_and_receipt_unblocks_the_next_step(self):
        """124: Zeus föreslår manuellt arbete; ägaren godkänner det, kvitterar och verifierar,
        och steget som väntade kan utföras. Projektet visas aldrig som självständigt."""
        projekt = str(uuid.uuid4())
        self.db.lagg_till_ide("Testprodukt", "godkand", project_id=projekt, budget_bygge_sek=300,
                              budget_verktyg_sek=0, budget_annonser_sek=0, budget_utskick_sek=0,
                              mandat=["publicera"], acceptanskriterier=["Sidan säljer"], board_sha=SHA,
                              board_utlatande=UTLATANDE, board_kod="KÖR", board_version=1)
        self.db.lagg_till_steg(projekt, "Sidan byggs", "automatiskt", lage_version=2)
        stripe = self.db.lagg_till_steg(projekt, "Stripe-kontot skapas", "blockerat", foreslaget_lage="manuellt_godkant",
                                        forslag_motivering="Kontot kräver ägarens legitimation", ansvarig="Tobias",
                                        instruktion=["Skapa kontot", "Lägg in produkten"], uppskattad_min=15,
                                        verifiering="Kontot syns i Stripe")
        produkt = self.db.lagg_till_steg(projekt, "Produkten läggs upp", "manuellt_godkant", lage_version=2,
                                         ansvarig="Tobias", instruktion=["Lägg upp"], uppskattad_min=5,
                                         verifiering="Produkten syns", vantar_pa=[stripe["steg_id"]], redo=False)
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.click("#ideaTab-godkand", timeout=15000)
        p.click("#ideaList [data-idea-select][data-idea-status=godkand]", timeout=15000)
        p.wait_for_selector("[data-leveranssteg] .lev-lista", timeout=15000)
        text = p.inner_text("[data-leveranssteg]")
        self.assertIn("1 av 3 automatiskt", text)
        self.assertIn("inte självständigt", text)
        self.assertIn("Zeus föreslår: Manuellt godkänt", text)
        produkt_sel = f"[data-lev-steg='{produkt['steg_id']}']"
        self.assertEqual(p.locator(produkt_sel + " [data-lev-kvittera]").count(), 0, "ett steg som väntar kan inte kvitteras")

        # Tobias 2026-10-31: "gör det enklare att godkänna stegen". Zeus förslag godkänns med ett klick;
        # motiveringen sparas automatiskt och de andra lägena ligger under Ändra läge själv.
        self.assertIn("1 steg väntar på ditt godkännande", text)
        self.assertTrue(p.is_hidden(f"[data-lev-besluta='{stripe['steg_id']}'][data-lage=manuellt_godkant]"))
        self.assertIn("Godkänn Zeus förslag: Manuellt godkänt", p.inner_text(f"[data-lev-godkann='{stripe['steg_id']}']"))
        p.click(f"[data-lev-godkann='{stripe['steg_id']}']")
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('1 steg godkända enligt Zeus förslag')", timeout=15000)
        # Listan läses om efter beslutet; vänta på omladdningen i stället för att räkna direkt.
        p.wait_for_selector("[data-lev-godkann-alla]", state="detached", timeout=15000)
        self.assertEqual((stripe["lage"], stripe["lage_version"], stripe["version"]), ("manuellt_godkant", 2, 2))

        # Kvittens och verifiering; steget som väntade kan sedan kvitteras.
        self.dialogsvar = ["12", "Kontot är skapat", "acct_test"]
        p.click(f"[data-lev-kvittera='{stripe['steg_id']}']", timeout=15000)
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('Kvitterat')", timeout=15000)
        self.dialogsvar = ["Kontot syns i Stripe"]
        p.click(f"[data-lev-verifiera='{stripe['steg_id']}'][data-ok='1']", timeout=15000)
        p.wait_for_function("document.getElementById('ideaMessage').textContent.includes('1 steg kan nu utföras')", timeout=15000)
        p.wait_for_selector(produkt_sel + " [data-lev-kvittera]", timeout=15000)
        self.assertIn("inte självständigt", p.inner_text("[data-leveranssteg]"))
        anrop = [a for a in self.db.anrop if "leveranssteg" in a[1]]
        self.assertEqual([a[1].rsplit("/", 1)[1] for a in anrop if a[0] == "POST"],
                         ["zeus_leveranssteg_besluta", "zeus_leveranssteg_kvittera", "zeus_leveranssteg_verifiera"])
        self.assertEqual(self.fel, [])
        self.assertEqual(self.utat, [])

    def test_owner_completes_adopts_links_and_reopens_steps(self):
        """124, efter Codex-granskningen: ett ofullständigt förslag kompletteras i ett synligt
        formulär, Zeus nya förslag efter ägarens beslut antas separat, ett automatiskt steg
        kopplas till ett projektuppdrag och verifieras när det är slutfört, och ett återkommande
        steg öppnas för nästa period."""
        projekt = str(uuid.uuid4())
        self.db.lagg_till_ide("Testprodukt", "godkand", project_id=projekt, budget_bygge_sek=300,
                              budget_verktyg_sek=0, budget_annonser_sek=0, budget_utskick_sek=0,
                              mandat=["publicera"], acceptanskriterier=["Sidan säljer"], board_sha=SHA,
                              board_utlatande=UTLATANDE, board_kod="KÖR", board_version=1)
        sida = self.db.lagg_till_steg(projekt, "Sidan byggs", "automatiskt", lage_version=2, version=3)
        brev = self.db.lagg_till_steg(projekt, "Nyhetsbrevet", "blockerat", foreslaget_lage="manuellt_godkant",
                                      forslag_motivering="Kan skickas för hand")
        rapport = self.db.lagg_till_steg(projekt, "Veckorapporten", "manuellt_godkant", lage_version=2, version=4,
                                         ansvarig="Tobias", instruktion=["Skriv rapporten"], uppskattad_min=10,
                                         aterkommande="veckovis", verifiering="Rapporten finns", status="klar",
                                         forsta_klar_at=nu(), forslag_detaljer={"instruktion": ["Skriv rapporten", "Skicka den"]})
        bygg = str(uuid.uuid4())
        self.db.projektuppdrag += [{"id": bygg, "status": "running", "projekt_typ": "bygg", "created_at": nu(), "_projekt": projekt},
                                   {"id": str(uuid.uuid4()), "status": "pending", "projekt_typ": "bygg", "created_at": nu(),
                                    "_projekt": str(uuid.uuid4())}]
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.click("#ideaTab-godkand", timeout=15000)
        p.click("#ideaList [data-idea-select][data-idea-status=godkand]", timeout=15000)
        p.wait_for_selector("[data-leveranssteg] .lev-lista", timeout=15000)
        msg = "document.getElementById('ideaMessage').textContent.includes('%s')"

        # Komplettera det ofullständiga förslaget och godkänn det manuella arbetet i formuläret.
        brev_sel = f"[data-lev-steg='{brev['steg_id']}']"
        p.click(brev_sel + " .lev-komplettera summary")
        p.fill(brev_sel + " textarea[name=instruktion]", "Skriv brevet\nSkicka till listan")
        p.fill(brev_sel + " input[name=uppskattad_min]", "20")
        p.select_option(brev_sel + " select[name=aterkommande]", "manadsvis")
        p.fill(brev_sel + " input[name=verifiering]", "Brevet syns i utkorgen")
        p.fill(brev_sel + " input[name=motivering]", "Jag skickar brevet själv varje månad")
        p.click(brev_sel + " button[type=submit]")
        p.wait_for_function(msg % "godkänt med ditt underlag", timeout=15000)
        self.assertEqual((brev["lage"], brev["instruktion"], brev["uppskattad_min"], brev["aterkommande"]),
                         ("manuellt_godkant", ["Skriv brevet", "Skicka till listan"], 20, "manadsvis"))

        # Zeus nya förslag gäller först när ägaren antar det, mot aktuell version.
        rap_sel = f"[data-lev-steg='{rapport['steg_id']}']"
        p.wait_for_selector(rap_sel + " .lev-forslag", timeout=15000)
        self.assertEqual(rapport["instruktion"], ["Skriv rapporten"])
        self.dialogsvar = ["Rapporten ska också skickas"]
        p.click(rap_sel + " [data-lev-anta]")
        p.wait_for_function(msg % "förslag är antaget", timeout=15000)
        self.assertEqual((rapport["instruktion"], rapport["forslag_detaljer"]), (["Skriv rapporten", "Skicka den"], None))

        # Återkommande: nästa period öppnas från ett klart steg.
        p.click(rap_sel + " [data-lev-period][data-period='2']", timeout=15000)
        p.wait_for_function(msg % "Period 2 är öppen", timeout=15000)
        self.assertEqual((rapport["period"], rapport["status"]), (2, "oppen"))

        # Automatiskt: bara projektets egna uppdrag kan väljas; verifiering först när det är slutfört.
        sida_sel = f"[data-lev-steg='{sida['steg_id']}']"
        self.assertEqual(p.locator(sida_sel + " select[data-lev-uppdrag] option").count(), 1)
        p.click(sida_sel + " [data-lev-koppla]")
        p.wait_for_function(msg % "Uppdraget är kopplat", timeout=15000)
        self.assertEqual(p.locator(sida_sel + " [data-lev-verifiera]").count(), 0)
        self.db.projektuppdrag[0]["status"] = "completed"
        sida["uppdrag_status"] = "completed"
        p.click("#ideaRefresh")
        p.wait_for_selector(sida_sel + " [data-lev-verifiera][data-ok='1']", timeout=15000)
        self.dialogsvar = ["Sidan är publicerad"]
        p.click(sida_sel + " [data-lev-verifiera][data-ok='1']")
        p.wait_for_function(msg % "Steget är klart", timeout=15000)
        self.assertEqual(sida["status"], "klar")
        posts = [a[1].rsplit("/", 1)[1] for a in self.db.anrop if a[0] == "POST" and "leveranssteg" in a[1]]
        self.assertEqual(posts, ["zeus_leveranssteg_besluta", "zeus_leveranssteg_besluta", "zeus_leveranssteg_ny_period",
                                 "zeus_leveranssteg_koppla_uppdrag", "zeus_leveranssteg_verifiera"])
        self.assertEqual(self.fel, [])
        self.assertEqual(self.utat, [])

    def test_the_owner_can_approve_against_the_boards_verdict(self):
        self.db.lagg_till_ide("Stoppad idé", "vantar_godkannande", board_kod="STOPPA", board_version=1,
                              board_utlatande=UTLATANDE, board_sha=SHA, board_uppdrag_status="completed")
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("[data-idea-action=approve]", timeout=15000)
        self.assertEqual(p.inner_text("[data-idea-action=approve]").strip(), "Godkänn version 1 · max 500,00 kr (mot rekommendationen)")
        self.assertEqual(p.input_value("[data-idea-budget=bygge]"), "500")
        for post in ("verktyg", "annonser", "utskick"):
            self.assertEqual(p.input_value(f"[data-idea-budget={post}]"), "0")
        self._fyll("[data-idea-budget=bygge]", "250")
        self.assertIn("max 250,00 kr", p.inner_text("[data-idea-action=approve]"))
        p.wait_for_timeout(5500)  # normal UI polling, no access to module-private functions
        self.assertEqual(p.input_value("[data-idea-budget=bygge]"), "250")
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

    def test_a_budget_stopped_analysis_raises_the_budget_and_runs_again(self):
        """Tobias 2026-10-31: "bygg knappen". Analysen av sex filer stoppades av uppdragets budget
        på 10 kr; ett vanligt omförsök stoppas igen, så raden erbjuder att höja till 25 kr först."""
        uid, tid = str(uuid.uuid4()), str(uuid.uuid4())
        self.db.underlag.append({"underlag_id": uid, "filnamn": "komplettering-spec.md", "typ": "md", "storlek": 600,
                                 "status": "vantar", "saknas": None, "ide_id": None, "uppdrag_status": "failed",
                                 "lage": "misslyckad", "created_at": nu(), "updated_at": nu(), "_task": tid})
        self.db.uppgifter.append({"id": tid, "status": "failed", "i_felko": True, "budget_sek": "10.00",
                                  "goal": "[TEXTLÄGE] [IDÉUNDERLAG] " + uid + " Tobias har lämnat ett underlag.",
                                  "result": None, "error": "växeln HTTP 402 budget_sparr: budget_spärr: uppdraget har "
                                  "förbrukat 7.2237 av 10.00 kr; anropet skulle kosta upp till 2.7771 kr"})
        p = self.page
        self._logga_in()
        p.goto(HEM + "#ideas")
        p.wait_for_selector("#ideaUploadList [data-upload-budget]", timeout=15000)
        self.assertEqual(p.locator("#ideaUploadList [data-upload-retry]").count(), 0, "samma budget stoppas igen")
        self.assertIn("stoppades av uppdragets budget (10 kr)", p.inner_text("#ideaUploadList"))
        p.click("#ideaUploadList [data-upload-budget]")
        p.wait_for_selector("#ideaUploadList [data-upload-state=analyseras]", timeout=15000)
        self.assertEqual(self.db.uppgifter[0]["budget_sek"], 25)
        self.assertEqual(self.db.uppgifter[0]["status"], "pending")
        anrop = [a for a in self.db.anrop if a[1] in ("/rest/v1/agent_tasks", "/rest/v1/rpc/zeus_felko_atgard") and a[0] not in ("GET", "HEAD")]
        self.assertEqual(anrop, [("PATCH", "/rest/v1/agent_tasks"), ("POST", "/rest/v1/rpc/zeus_felko_atgard")], "budgeten före omkörningen")
        self.assertEqual(self.utat, [])
        self.assertEqual(self.fel, [])

    def test_acceptance_criteria_are_set_automatically(self):
        """Tobias 2026-10-31: "jag tycker inte jag skall behöva ange acceptanskriterier alls". Kriterierna
        visas som en lista ur Styrelsens nästa tester och stoppvillkor och skickas med godkännandet."""
        p = self.page
        self._logga_in()
        self._ladda_upp("En idé med Styrelsens förslag.")
        uid = self.db.underlag[0]["underlag_id"]
        self.db.zeus_skapar_ide(uid, "Idé med förslag")
        ide = self.db.ideer[0]
        ide.update(status="vantar_godkannande", board_kod="VÄNTA", board_version=1, board_sha=SHA,
                   domare_utlatande="VÄNTA: rimligt", board_utlatande=(
                       "VÄNTA. Säkerhet: medel.\nStoppvillkor (ANTAGANDEN): färre än 3 av 10 team känner igen problemet; "
                       "kostnad över 500 kr/mån.\nNästa 3 tester: (1) Tio problemintervjuer med betalande team. "
                       "(2) En betalsignal i form av pilot eller förbeställning. (3) Mätdemo efter separat beslut."))
        p.click("#ideaUploadRefresh")
        self._visa_ide()
        p.wait_for_selector("#ideaDetail .idea-kriterier-auto li", timeout=15000)
        self.assertEqual(p.locator("#ideaDetail .idea-kriterier-auto select, #ideaDetail [data-idea-kriterie-val]").count(), 0, "inga rullgardiner")
        self.assertTrue(p.is_hidden("[data-idea-kriterier]"), "ingen fritextruta")
        punkter = p.locator("#ideaDetail .idea-kriterier-auto li").all_inner_texts()
        self.assertEqual(punkter, ["Tio problemintervjuer med betalande team",
                                   "En betalsignal i form av pilot eller förbeställning",
                                   "Mätdemo efter separat beslut",
                                   "Stoppa om färre än 3 av 10 team känner igen problemet",
                                   "Stoppa om kostnad över 500 kr/mån"])
        self.assertIn("5 st, sätts automatiskt", p.inner_text("[data-idea-summary]"))
        for post in ("bygge", "verktyg", "annonser", "utskick"):
            self._fyll(f"[data-idea-budget={post}]", "0")
        p.click("[data-idea-action=approve]")
        p.wait_for_selector("#ideaDetail [data-idea-status=godkand]", timeout=15000)
        self.assertEqual(self.db.ideer[0]["acceptanskriterier"], punkter)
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
        # Arkivet läses om var femte sekund; en öppen post ska inte fällas ihop av en
        # omläsning som inte ändrat något.
        p.click("#archiveIdeas .archive-entry summary")
        forsta = p.inner_text("#archiveMessage")
        p.wait_for_function("t => document.getElementById('archiveMessage').textContent.includes('uppdaterad')"
                            " && document.getElementById('archiveMessage').textContent !== t", arg=forsta, timeout=15000)
        self.assertTrue(p.evaluate("document.querySelector('#archiveIdeas .archive-entry').open"),
                        "en omläsning utan ändring fällde ihop den öppna posten")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_build_map_is_reachable_from_projects(self):
        """Byggkartan (2026-10-29) nås från fliken Projekt och visar aktiva projekt, inte stoppade."""
        p = self.page
        aktivt, stoppat = str(uuid.uuid4()), str(uuid.uuid4())
        self.db.projekt.append({"id": aktivt, "name": "Bokningssida", "status": "aktiv", "phase": "Idé",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt"})
        self.db.projekt.append({"id": stoppat, "name": "Beslutsaccelerator", "status": "dödad", "phase": "Stoppat",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Stoppat testprojekt"})
        self._logga_in()
        p.goto(HEM + "#projects")
        p.click("#byggkartaLank", timeout=15000)
        p.wait_for_function("location.hash === '#byggkarta'")
        p.wait_for_selector("#view-byggkarta:not([hidden]) [data-byggkarta-lage='byggt']", timeout=15000)
        self.assertTrue(p.is_hidden("#view-projects"))
        self.assertIn("Byggkarta", p.inner_text("#viewTitle"))
        p.wait_for_selector("#byggkartaMessage:has-text('Aktiva projekt: 1')", timeout=15000)
        self.assertNotIn("Beslutsaccelerator", p.inner_text("#view-byggkarta"))

    def test_project_selector_keeps_projects_apart_from_zeus(self):
        """Tobias 2026-10-24: Zeus har en egen vy och affärsprojekten delar en enda väljare.
        Bara valt projekt visas; projekt läggs aldrig till i Zeus flikrad."""
        p = self.page
        nyheter, bokning, stoppat = str(uuid.uuid4()), str(uuid.uuid4()), str(uuid.uuid4())
        for pid, namn in ((nyheter, "Lokala AI-nyhetspoddar"), (bokning, "Bokningssida")):
            self.db.projekt.append({"id": pid, "name": namn, "status": "aktiv", "phase": "Idé",
                                    "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt"})
        self.db.projekt.append({"id": stoppat, "name": "Beslutsaccelerator", "status": "dödad", "phase": "Stoppat",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Stoppat testprojekt"})
        self._logga_in()
        p.goto(HEM + "#projects")
        p.wait_for_selector("#vyFlikar .vy-flik.aktiv a[href='#projects']")
        p.wait_for_selector("#projektFlikar .pj-projektval", timeout=15000)
        zeus_flikar = p.locator("#vyFlikar .vy-flik").count()
        self.assertEqual(p.locator("#projektFlikar .pj-projektval").count(), 1)
        p.click("#projektFlikar .pj-projektval > summary")
        stoppat_val = f"#projektFlikar .pj-projektval a[href='#projekt/{stoppat}']"
        self.assertEqual(p.locator(stoppat_val).count(), 0)
        self.assertNotIn("Beslutsaccelerator", p.inner_text("#projektFlikar .pj-projektval"))
        p.click("#projektFlikar .pj-projektval > summary")

        p.click(f"button[data-proj='{nyheter}']", timeout=15000)
        p.click("#view-projekt .d2p-merbox > summary", timeout=15000)
        p.wait_for_selector("#view-projekt:not([hidden]) #pjPanelRubrik", timeout=15000)
        self.assertEqual(p.evaluate("location.hash"), f"#projekt/{nyheter}")
        self.assertIn("Lokala AI-nyhetspoddar", p.inner_text("#projektFlikar .pj-projektval > summary"))
        self.assertIn("Lokala AI-nyhetspoddar", p.inner_text("#viewTitle"))
        self.assertIn("Inte live-data", p.inner_text("#view-projekt"))
        self.assertTrue(p.is_hidden("#view-projects"))
        self.assertEqual(p.locator("#vyFlikar .vy-flik").count(), zeus_flikar)
        self.assertEqual(p.locator("#vyFlikar a[href^='#projekt']").count(), 0)
        self.assertEqual(p.locator("#vyFlikar .vy-flik.aktiv").count(), 0)
        self.assertEqual(p.locator("#projektFlikar .pj-flik").count(), 0)

        p.click("#projektFlikar .pj-projektval > summary")
        p.click(f"#projektFlikar .pj-projektval a[href='#projekt/{bokning}']")
        p.wait_for_function(f"location.hash === '#projekt/{bokning}'")
        p.wait_for_selector("#projektFlikar .pj-projektval > summary:has-text('Bokningssida')")
        self.assertEqual(p.locator("#projektFlikar .pj-projektval").count(), 1)
        self.assertEqual(p.locator("#view-projekt #pjPanelRubrik").count(), 0)

        p.reload()
        p.wait_for_selector("#app:not(.hidden)", timeout=15000)
        p.wait_for_selector("#projektFlikar .pj-projektval > summary:has-text('Bokningssida')", timeout=15000)
        self.assertEqual(p.locator("#projektFlikar .pj-projektval").count(), 1)
        p.click("#projektFlikar .pj-projektval > summary")
        p.click(f"#projektFlikar .pj-projektval a[href='#projekt/{nyheter}']")
        p.wait_for_function(f"location.hash === '#projekt/{nyheter}'")
        p.wait_for_selector("#projektFlikar .pj-projektval > summary:has-text('Lokala AI-nyhetspoddar')", timeout=15000)
        self.assertIn("Lokala AI-nyhetspoddar", p.inner_text("#projektFlikar .pj-projektval > summary"))

        p.goto(HEM + "#archive")
        p.wait_for_selector("#archiveProjects .archive-entry", timeout=15000)
        self.assertIn("Beslutsaccelerator", p.inner_text("#archiveProjects"))
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")


    def test_project_tab_leads_with_the_state_steps_numbers_and_runs(self):
        """Design v2 (Tobias 2026-10-22): projektfliken börjar med läget. Två misslyckade byggen utan
        produkt-repo ger en felruta, stegen visar Bygge och leverans som blockerat, nyckeltalen och
        körningarna kommer från förloppet och portföljen. Saknat repo leder till inställningen; även med repo
        är omkörning blockerad tills köragenten är online."""
        p = self.page
        pid = str(uuid.uuid4())
        self.db.projekt.append({"id": pid, "name": "Lokala AI-nyhetspoddar", "status": "aktiv", "phase": "Bygg",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt", "budget_sek": 250})
        fel = "ZEUS_PRODUKTER_REPO saknas"
        self.db.forlopp.append({"project_id": pid, "projekt": "Lokala AI-nyhetspoddar", "bygg_status": None, "url": None,
                                "budget_bygge_sek": 250, "hojningar_sek": 0, "forbrukat_bygge_sek": 0, "bygg_uppdrag": 2,
                                "bygg_klara": 0, "bygg_misslyckade": 2, "pagaende": 0, "snitt_per_bygg_sek": None,
                                "senast": nu(), "karta_ritad_at": None, "komponenter_finns": 0, "komponenter_delvis": 0,
                                "komponenter_saknas": 0, "kvar": [], "uppdrag_tak_sek": 25, "utanfor_scope": [],
                                "scope_instruktion": None, "senaste_fel": fel, "stoppad_av_kostnad": False,
                                "uppdrag_kvar_uppskattning": 1, "kostnad_per_uppdrag_uppskattning": 10,
                                "budget_kvar_sek": 250, "trolig_total_sek": 10, "kraver_atgard": None, "kravversion": 1,
                                "levererad_kravversion": None, "tillagg_vantar": 0, "vantar_pa": None})
        uppdrag_ids = []
        for i, namn in enumerate(("Bygge · lokala-ai-nyhetspoddar", "Bygge · lokala-ai-nyhetspoddar-2")):
            uppdrag_ids.append(str(uuid.uuid4()))
            self.db.projektbyggen.append({"id": uppdrag_ids[-1], "goal": namn, "status": "failed", "cost_sek": 0,
                                          "created_at": f"2026-10-2{1 + i}T07:15:00+00:00", "board_project_id": pid,
                                          "source": "projekt"})
        self._logga_in()
        p.goto(HEM + f"#projekt/{pid}")
        p.wait_for_selector("#view-projekt .d2p-larm", timeout=15000)
        larm = p.inner_text("#view-projekt .d2p-larm")
        self.assertIn("De två senaste byggena misslyckades", larm)
        self.assertIn("Inga modellanrop gjordes", larm)
        steg = p.locator("#view-projekt .d2p-steg li")
        self.assertEqual(steg.count(), 5)
        self.assertIn("Blockerad", steg.nth(4).inner_text())
        tal = p.inner_text("#view-projekt .d2p-tal")
        self.assertIn("0 / 2", tal)
        self.assertIn("av 250 kr", tal)
        self.assertIn("ingen försäljning än", tal)
        # Körningslistan läses efter resten av projektfliken; vänta in den innan raderna räknas
        # (count() väntar inte, och i CI hann listan ibland inte ritas: "0 != 2").
        p.wait_for_function("() => document.querySelectorAll('#view-projekt .d2p-korningar li').length >= 2", timeout=15000)
        korningar = p.locator("#view-projekt .d2p-korningar li")
        self.assertEqual(korningar.count(), 2)
        self.assertIn("lokala-ai-nyhetspoddar-2", korningar.nth(0).inner_text())
        self.assertIn("saknar produkt-repo", korningar.nth(0).inner_text())
        self.assertIn("Fastnat", korningar.nth(1).inner_text())
        self.assertEqual(p.locator("#view-projekt [data-d2-kor]").count(), 0)
        self.assertIn("Ange produkt-repo", p.inner_text("#view-projekt .d2p-knappar"))
        # Ett repo räcker inte: en offline-agent får inte ta emot omkörningen.
        self.db.infra.append({"project_id": pid, "repo": "Carneteg/zeus-produkter",
                              "slug": "lokala-ai-nyhetspoddar", "team_id": "team_test", "status": "klar",
                              "retry_at": nu(), "created_at": nu(), "service": "github", "code": None,
                              "repo_id": "1", "repo_sha": None, "vercel_project": None,
                              "checked_at": nu(), "hinder": None, "http_status": None})
        self.db.felko.append({"id": uppdrag_ids[-1], "arbetsyta": "zeus", "kalla": "test",
                              "schedule_id": None, "mal": "Bygge · lokala-ai-nyhetspoddar-2",
                              "forsok": 1, "senaste_fel": fel, "felko_orsak": fel, "cost_sek": 0,
                              "created_at": nu(), "felko_at": nu()})
        self.db.workers[0]["last_seen_at"] = "2020-01-01T00:00:00+00:00"
        p.reload()
        p.wait_for_selector("#view-projekt [data-d2-kor]", timeout=15000)
        self.assertTrue(p.is_disabled("#view-projekt [data-d2-kor]"))
        self.assertIn("aktiverat", p.get_attribute("#view-projekt [data-d2-kor]", "title"))
        # Först när samma preflight visar online blir omkörningen möjlig.
        self.db.workers[0]["last_seen_at"] = nu()
        p.reload()
        # Knappen ritas avstängd medan projektets körningar hämtas; vänta på att läsningen blir klar.
        p.wait_for_function("document.querySelector('#view-projekt [data-d2-kor]')?.disabled===false", timeout=15000)
        self.assertFalse(p.is_disabled("#view-projekt [data-d2-kor]"))
        self.assertIn("Aktivt · väntar på första bygget", p.inner_text("#view-projekt .d2p-namn"))
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_project_page_shows_phase_waiting_now_and_work_per_area(self):
        """Mockup C (Tobias 2026-10-27): sidhuvudet visar fas, mål, vad som väntar på ägaren och vad Zeus gör
        nu; områdesflikarna visar byggt, pågår/ska byggas och backlogg per område. Support är ej igång."""
        p = self.page
        pid = str(uuid.uuid4())
        self.db.projekt.append({"id": pid, "name": "Bokningssida", "status": "aktiv", "phase": "Bygge",
                                "phase_since": "2026-10-12T08:00:00+00:00", "goal_metric": "100 betalande kunder",
                                "goal_deadline": "2026-11-30", "waiting_on_owner": False, "created_at": nu(),
                                "thesis": "Testprojekt", "budget_sek": 300})
        self.db.forlopp.append({"project_id": pid, "projekt": "Bokningssida", "bygg_status": None, "url": None,
                                "budget_bygge_sek": 300, "hojningar_sek": 0, "forbrukat_bygge_sek": 120, "bygg_uppdrag": 3,
                                "bygg_klara": 2, "bygg_misslyckade": 0, "pagaende": 1, "snitt_per_bygg_sek": 40,
                                "senast": nu(), "karta_ritad_at": nu(), "komponenter_finns": 1, "komponenter_delvis": 0,
                                "komponenter_saknas": 1, "kvar": [], "uppdrag_tak_sek": 25, "utanfor_scope": [],
                                "scope_instruktion": None, "senaste_fel": None, "stoppad_av_kostnad": False,
                                "uppdrag_kvar_uppskattning": 3, "kostnad_per_uppdrag_uppskattning": 40,
                                "budget_kvar_sek": 180, "trolig_total_sek": 260, "kraver_atgard": "Godkänn produktkraven",
                                "kravversion": 1, "levererad_kravversion": None, "tillagg_vantar": 0, "vantar_pa": None})
        self.db.projektbyggen += [
            # Projektkedjans uppdrag (081) har bara projekt_id och projekt_typ, inget board_project_id.
            {"id": str(uuid.uuid4()), "goal": "Bygg betalflöde", "status": "running", "cost_sek": 0,
             "created_at": "2026-10-27T10:12:00+00:00", "projekt_id": pid, "source": "projekt", "projekt_typ": "bygg"},
            {"id": str(uuid.uuid4()), "goal": "Misslyckat sms-bygge", "status": "failed", "cost_sek": 0,
             "created_at": "2026-10-25T10:12:00+00:00", "projekt_id": pid, "source": "projekt", "projekt_typ": "bygg"},
            {"id": str(uuid.uuid4()), "goal": "Lanseringsinlägg på LinkedIn", "status": "completed", "cost_sek": 1,
             "created_at": "2026-10-26T09:00:00+00:00", "board_project_id": pid, "source": "projekt", "projekt_typ": "marknad"},
            {"id": str(uuid.uuid4()), "goal": "Styrelsens bedömning", "status": "completed", "cost_sek": 1,
             "created_at": "2026-10-20T09:00:00+00:00", "board_project_id": pid, "source": "board"},
        ]
        self.db.kartor.append({"project_id": pid, "projekt": "Bokningssida", "version": 1, "ritad_at": nu(),
                               "uppdrag_status": "completed", "uppdrag_skapat": nu(),
                               "karta": {"sammanfattning": "Bokningssida; sms saknas.", "kanter": [],
                                         "komponenter": [
                                             {"id": "sida", "namn": "Bokningssida", "lager": "gransnitt",
                                              "status": "finns", "kalla": "plattform.publicering", "utforande": "automatiskt"},
                                             {"id": "sms", "namn": "Sms-påminnelser", "lager": "extern",
                                              "status": "saknas", "atgard": "Välj sms-leverantör", "utforande": "blockerat"}]}})
        self._logga_in()
        p.goto(HEM + f"#projekt/{pid}")
        # Slice 5: fliken Plan är förvald och visar fas, mål och det som väntar på dig; sidhuvudet visar vad Zeus gör nu.
        p.wait_for_function("document.querySelector('#view-projekt .pjo')?.innerText.includes('Väntar på dig · 1')", timeout=15000)
        self.assertEqual([t.split()[0] for t in p.locator("#view-projekt .pjo-flikar [role=tab]").all_inner_texts()],
                         ["Plan", "Bygge", "Marknad", "Försäljning", "Support"])
        plan = p.inner_text("#view-projekt .pjo")
        self.assertIn("Fas: Bygge", plan)
        self.assertIn("Mål: 100 betalande kunder", plan)
        self.assertIn("Trolig total: 260 kr", plan)
        self.assertIn("Godkänn produktkraven", plan)
        p.wait_for_function("document.querySelector('#view-projekt .pjh')?.innerText.includes('Zeus arbetar nu med')", timeout=15000)
        huvud = p.inner_text("#view-projekt .pjh")
        self.assertIn("Bygg betalflöde", huvud)
        p.click("#view-projekt [data-pj-omrade=produkt]")
        p.wait_for_function("document.querySelector('#view-projekt .pjo')?.innerText.includes('Sms-påminnelser')", timeout=15000)
        byggt = p.inner_text("#view-projekt .pjo [data-pj-kolumn=byggt]")
        pagar = p.inner_text("#view-projekt .pjo [data-pj-kolumn=pagar]")
        self.assertIn("Bokningssida", byggt)
        self.assertIn("Sms-påminnelser", pagar)
        self.assertIn("Bygg betalflöde", pagar)
        self.assertNotIn("Styrelsens bedömning", p.inner_text("#view-projekt .pjo"), "styrning är inget område")
        self.assertNotIn("Misslyckat sms-bygge", pagar, "ett misslyckat uppdrag är inte pågående")
        self.assertIn("1 uppdrag i området misslyckades", p.inner_text("#view-projekt .pjo"))
        # Codex efter-merge (#268): Körningar visar projektkedjans uppdrag (bara projekt_id), så hänvisningen stämmer.
        self.assertIn("Misslyckat sms-bygge", p.inner_text("#view-projekt .d2p-korningar"))
        self.assertIn("Bygg betalflöde", p.inner_text("#view-projekt .d2p-korningar"))
        # Tangentbord: pil höger flyttar valet och fokus till nästa flik; End går till sista.
        p.focus("#view-projekt [data-pj-omrade=produkt]")
        p.keyboard.press("ArrowRight")
        p.wait_for_function("document.activeElement?.dataset?.pjOmrade==='marknad' && document.activeElement.getAttribute('aria-selected')==='true'")
        self.assertEqual(p.get_attribute("#view-projekt [data-pj-omrade=produkt]", "tabindex"), "-1")
        p.keyboard.press("End")
        p.wait_for_function("document.activeElement?.dataset?.pjOmrade==='support'")
        p.keyboard.press("Home")
        p.wait_for_function("document.activeElement?.dataset?.pjOmrade==='plan'")
        p.click("#view-projekt [data-pj-omrade=marknad]")
        p.wait_for_function("document.querySelector('#view-projekt [data-pj-omrade=marknad]').getAttribute('aria-selected')==='true'")
        self.assertIn("Lanseringsinlägg på LinkedIn", p.inner_text("#view-projekt .pjo [data-pj-kolumn=byggt]"))
        p.click("#view-projekt [data-pj-omrade=support]")
        p.wait_for_function("document.querySelector('#view-projekt .pjo').innerText.includes('Support är ej igång')")
        self.assertIn("Ingen support är kopplad än", p.inner_text("#view-projekt .pjo"))
        self.assertEqual(p.locator("#view-projekt .pjo [data-pj-kolumn]").count(), 0)
        # Försäljning utan något registrerat förklarar varför, och leder till Kunder.
        p.click("#view-projekt [data-pj-omrade=forsaljning]")
        p.wait_for_function("document.querySelector('#view-projekt .pjo').innerText.includes('Ingen betallänk än')")
        self.assertEqual(p.get_attribute("#view-projekt .pjo-kunder-lank", "href"), "#outreach")
        # Pausa: en bekräftelsemodal; Escape stänger utan att något skickas.
        p.click("#view-projekt [data-pj-paus]")
        p.wait_for_selector("dialog.pj-paus-dialog[open]")
        self.assertIn("Pausa projektet?", p.inner_text("dialog.pj-paus-dialog"))
        p.keyboard.press("Escape")
        p.wait_for_selector("dialog.pj-paus-dialog:not([open])", state="attached")
        self.assertNotIn("zeus_projekt_pausa", [x[1].rsplit("/", 1)[-1] for x in self.db.anrop], "Escape pausar inte")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_project_header_shows_the_measurable_goal_from_stripe(self):
        """171 (Tobias 2026-10-27, börja med Stripe, sedan besöksräknaren): sidhuvudet visar målet som tal med
        aktuellt värde, verifierat via Stripe eller mätt av besöksräknaren; utan källa är värdet okänt, aldrig 0.
        Ägaren väljer källa och ändrar målet i sidhuvudet."""
        p = self.page
        pid, utan = str(uuid.uuid4()), str(uuid.uuid4())
        for i, namn in ((pid, "Bokningssida"), (utan, "Elpris")):
            self.db.projekt.append({"id": i, "name": namn, "status": "aktiv", "phase": "Lansering",
                                    "phase_since": "2026-10-21T08:00:00+00:00", "goal_metric": "100 betalda köp",
                                    "goal_deadline": "2026-11-30", "waiting_on_owner": False, "created_at": nu(),
                                    "thesis": namn, "budget_sek": 300})
        bas = {"mal_text": "100 betalda köp", "deadline": "2026-11-30", "senaste": nu(), "matt_at": nu()}
        self.db.projektmal += [
            {"project_id": pid, "projekt": "Bokningssida", "mal": 100, "enhet": "betalda_kop", "kalla": "stripe",
             "varde": 2, "verifierad": True, "_kop": 2, **bas},
            {"project_id": utan, "projekt": "Elpris", "mal": 100, "enhet": "anvandare", "kalla": None,
             "varde": None, "verifierad": False, "_besok": 37, **bas, "senaste": None}]
        self._logga_in()
        p.goto(HEM + f"#projekt/{pid}")
        p.wait_for_function("document.querySelector('#view-projekt .pjh-meta')?.innerText.includes('2 / 100 betalda köp')", timeout=15000)
        meta = p.inner_text("#view-projekt .pjh-meta")
        self.assertIn("verifierat via Stripe", meta)
        self.assertIn("före 30 nov", meta)
        self.dialogsvar += ["1", "250"]
        p.click("#view-projekt [data-pj-mal]")
        p.wait_for_function("document.querySelector('#view-projekt .pjh-meta')?.innerText.includes('2 / 250 betalda köp')", timeout=15000)
        self.assertIn(("POST", "/rest/v1/rpc/zeus_projektmal_satt"), self.db.anrop)
        self.assertIn("Målet är sparat.", p.inner_text("#view-projekt .pjh-malsvar"))
        p.goto(HEM + f"#projekt/{utan}")
        p.wait_for_function("document.querySelector('#view-projekt .pjh-meta')?.innerText.includes('okänt / 100 användare')", timeout=15000)
        meta = p.inner_text("#view-projekt .pjh-meta")
        self.assertIn("mätvärde saknas", meta)
        self.assertNotIn("0 / 100", meta, "ett mål utan källa visas aldrig som 0")
        # Andra källan: besöksräknaren (091), besök de senaste 30 dagarna.
        self.dialogsvar += ["2", "500"]
        p.click("#view-projekt [data-pj-mal]")
        p.wait_for_function("document.querySelector('#view-projekt .pjh-meta')?.innerText.includes('37 / 500 besök (30 dagar)')", timeout=15000)
        self.assertIn("mätt av besöksräknaren", p.inner_text("#view-projekt .pjh-meta"))
        self.assertEqual(self.db.projektmal[-1]["kalla"], "besok")
        # Ett befintligt mål kan tas bort (0); fritexten finns kvar och inget tal visas.
        self.dialogsvar += ["0"]
        p.click("#view-projekt [data-pj-mal]")
        p.wait_for_function("document.querySelector('#view-projekt .pjh-malsvar')?.innerText.includes('Det mätbara målet är borttaget.')", timeout=15000)
        self.assertIsNone(self.db.projektmal[-1]["mal"])
        self.assertNotIn("/ 500", p.inner_text("#view-projekt .pjh-meta"))
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_portfolio_table_shows_one_row_per_project_and_opens_the_project(self):
        """Mockup B (Tobias 2026-10-27): fliken Projekt visar portföljen som en tabell med fas, status, arbete per
        område, verifierad intäkt och nästa steg. Det som väntar på ägaren står överst; en rad öppnar projektsidan."""
        p = self.page
        pid, pausad = str(uuid.uuid4()), str(uuid.uuid4())
        self.db.projekt += [
            {"id": pid, "name": "Bokningssida", "status": "aktiv", "phase": "Bygge",
             "phase_since": "2026-10-12T08:00:00+00:00", "goal_metric": None, "goal_deadline": None,
             "waiting_on_owner": False, "created_at": nu(), "thesis": "Bokning för frisörer", "budget_sek": 300},
            {"id": pausad, "name": "Elpris", "status": "pausad", "phase": "Pausat",
             "phase_since": "2026-10-20T08:00:00+00:00", "goal_metric": None, "goal_deadline": None,
             "waiting_on_owner": False, "created_at": nu(), "thesis": "Jämförelse", "budget_sek": 100}]
        self.db.forlopp.append({"project_id": pid, "projekt": "Bokningssida", "bygg_status": None, "url": None,
                                "budget_bygge_sek": 300, "hojningar_sek": 0, "forbrukat_bygge_sek": 120, "bygg_uppdrag": 1,
                                "bygg_klara": 0, "bygg_misslyckade": 0, "pagaende": 1, "snitt_per_bygg_sek": 40,
                                "senast": nu(), "karta_ritad_at": nu(), "komponenter_finns": 1, "komponenter_delvis": 0,
                                "komponenter_saknas": 1, "kvar": [], "uppdrag_tak_sek": 25, "utanfor_scope": [],
                                "scope_instruktion": None, "senaste_fel": None, "stoppad_av_kostnad": False,
                                "uppdrag_kvar_uppskattning": 3, "kostnad_per_uppdrag_uppskattning": 40,
                                "budget_kvar_sek": 180, "trolig_total_sek": 260, "kraver_atgard": "Godkänn produktkraven",
                                "kravversion": 1, "levererad_kravversion": None, "tillagg_vantar": 0, "vantar_pa": None})
        # Projektkedjans uppdrag (081) har bara projekt_id; portföljen ska räkna det.
        self.db.projektbyggen.append(
            {"id": str(uuid.uuid4()), "goal": "Lanseringsinlägg", "status": "running", "cost_sek": 0,
             "created_at": nu(), "projekt_id": pid, "source": "projekt", "projekt_typ": "marknad"})
        self.db.kartor.append({"project_id": pid, "projekt": "Bokningssida", "version": 1, "ritad_at": nu(),
                               "uppdrag_status": "completed", "uppdrag_skapat": nu(),
                               "karta": {"sammanfattning": "Bokningssida; sms saknas.", "kanter": [],
                                         "komponenter": [
                                             {"id": "sida", "namn": "Bokningssida", "lager": "gransnitt",
                                              "status": "finns", "kalla": "plattform.publicering", "utforande": "automatiskt"},
                                             {"id": "sms", "namn": "Sms-påminnelser", "lager": "extern",
                                              "status": "saknas", "atgard": "Välj sms-leverantör", "utforande": "blockerat"}]}})
        self._logga_in()
        p.goto(HEM + "#projects")
        p.wait_for_function("document.querySelector('#pfTabell tr[data-pft-projekt] .statuschip')"
                            " && document.querySelector('#pfTabell .pft-dig')", timeout=15000)
        tabell = p.inner_text("#pfTabell")
        self.assertIn("Aktiva · 1", tabell)
        self.assertIn("Pausade · 1", tabell)
        self.assertIn("Väntar på dig · 1", tabell)
        self.assertIn("Bokningssida: Godkänn produktkraven", tabell)
        self.assertNotIn("Elpris", tabell, "standardfiltret visar bara aktiva projekt")
        rad = p.locator(f"#pfTabell tr[data-pft-projekt='{pid}']")
        self.assertIn("Bygge", rad.inner_text())
        self.assertIn("Väntar på dig: Godkänn produktkraven", rad.inner_text())
        # Slice 5: Hälsa och Budget bygge i stället för områdenas tal (de står i projektets flikar).
        # text_content, inte inner_text: versalerna kommer från CSS (th, 10-primitives), och inner_text
        # gav ibland texten utan versaler när tabellen ritades om samtidigt (CI på #302, 2026-10-28).
        self.assertEqual([t.strip().upper() for t in p.locator("#pfTabell thead th").all_text_contents()],
                         ["PROJEKT", "FAS", "HÄLSA", "BUDGET BYGGE", "INTÄKT", "NÄSTA STEG"])
        self.assertEqual(rad.locator(".statuschip").inner_text().strip(), "Behöver dig")
        self.assertRegex(rad.inner_text(), r"120\s*kr av 300\s*kr")
        # Tangentbord: filterknappen behåller fokus efter omritningen.
        p.focus("#pfTabell [data-pft-filter=pausad]")
        p.keyboard.press("Enter")
        p.wait_for_function("document.querySelector('#pfTabell').innerText.includes('Elpris')")
        p.wait_for_function("document.activeElement?.dataset?.pftFilter==='pausad' && document.activeElement.getAttribute('aria-pressed')==='true'")
        p.click("#pfTabell [data-pft-filter=aktiv]")
        p.locator(f"#pfTabell tr[data-pft-projekt='{pid}'] td").nth(1).click()
        p.wait_for_function(f"location.hash==='#projekt/{pid}'", timeout=15000)
        p.wait_for_function("document.querySelector('#view-projekt .pjo')?.innerText.includes('Fas: Bygge')", timeout=15000)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_project_page_with_unreadable_tasks_shows_unknown_not_zero(self):
        """Codex P1 (#268): när projektets uppdrag inte kan läsas säger sidhuvudet okänt, inte "arbetar inte",
        och områdesflikarna visar okänt i stället för exakta nollor."""
        p = self.page
        pid = str(uuid.uuid4())
        self.db.projekt.append({"id": pid, "name": "Felprojekt", "status": "aktiv", "phase": "Bygge",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt", "waiting_on_owner": False})
        self.db.projekt_uppdrag_fel = True
        self._logga_in()
        p.goto(HEM + f"#projekt/{pid}")
        p.wait_for_function("document.querySelector('#view-projekt .pjh')?.innerText.includes('Okänt vad Zeus arbetar med')", timeout=15000)
        self.assertNotIn("arbetar inte med projektet", p.inner_text("#view-projekt .pjh"))
        p.click("#view-projekt [data-pj-omrade=marknad]")
        p.wait_for_function("document.querySelector('#view-projekt [data-pj-omrade=marknad]').getAttribute('aria-selected')==='true'")
        flik = p.inner_text("#view-projekt [data-pj-omrade=marknad]")
        self.assertIn("okänt · okänt", flik)
        self.assertIn("Okänt: underlaget", p.inner_text("#view-projekt .pjo [data-pj-kolumn=pagar]"))
        self.assertIn("kunde inte läsas; pågående och klart arbete är okänt", p.inner_text("#view-projekt .pjo"))
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")

    def test_overview_lists_projects_as_rows_and_folds_the_rest(self):
        """Design v2 (Tobias 2026-10-22): Översikten visar projekten som rader som leder till projektfliken,
        och systemrutan, beställningen, schemat och tidsloggen ligger under "Mer i översikten"."""
        p = self.page
        pid = str(uuid.uuid4())
        self.db.projekt.append({"id": pid, "name": "Bokningssida", "status": "aktiv", "phase": "Bygg",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt"})
        self._logga_in()
        p.goto(HEM + "#overview")
        mer = "#view-overview > details.d2o-mer"
        p.wait_for_selector(mer + f" .d2o-rad[href='#projekt/{pid}']", state="attached", timeout=15000)
        self.assertIn("Bokningssida", p.text_content("#view-overview .d2o-projektlista"))
        self.assertEqual(p.locator(mer + " #timeLog").count(), 1)
        self.assertEqual(p.locator(mer + " .command-status").count(), 1)
        self.assertEqual(p.locator(mer + " #overviewGates").count(), 1)
        self.assertEqual(p.locator(mer + " .d2o-projekt").count(), 1, "projektraderna ligger under Mer i översikten (slice 4)")
        self.assertTrue(p.is_hidden("#timeLog"))
        p.click(mer + " > summary")
        self.assertTrue(p.is_visible("#timeLog"))
        p.click(f"#view-overview .d2o-rad[href='#projekt/{pid}']")
        p.wait_for_function(f"location.hash === '#projekt/{pid}'")
        p.wait_for_selector("#view-projekt .d2p-namn h2:has-text('Bokningssida')", timeout=15000)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_overview_leads_with_decisions_now_and_three_numbers(self):
        """Slice 4 (docs/plan/KOMMANDOBRYGGAN-OVERTAGANDE-2026-10-28.md): Översikten börjar med Vad väntar på dig,
        en rad per beslut med statuschip och en primär åtgärd. Ett godkännande fattas utan att lämna vyn.
        Vad händer nu har högst tre rader, vyn visar exakt tre siffror och inga uppdateringsknappar."""
        p = self.page
        self.db.lagg_till_ide("Bokningsbot för frisörer", "vantar_godkannande", board_kod="KÖR", board_version=1,
                              board_utlatande="KÖR.", board_sha="b" * 64)
        self.db.godkannanden.append({"id": str(uuid.uuid4()), "task_id": None, "status": "pending", "created_at": nu(),
                                     "action": "Skicka mejl till tio kunder", "description": "Utskicket kräver ditt godkännande."})
        self._logga_in()
        p.goto(HEM + "#overview")
        p.wait_for_selector("#vantarPaDig .beslut-rad:has-text('Bokningsbot för frisörer')", timeout=15000)
        self.assertEqual(p.evaluate("document.querySelector('#view-overview').firstElementChild.id"), "vantarPaDig")
        rad = p.locator("#vantarPaDig .beslut-rad:has-text('Bokningsbot för frisörer')")
        self.assertEqual(rad.locator(".statuschip").inner_text().strip(), "Behöver dig")
        self.assertIn("rekommenderar: Kör", rad.inner_text())
        self.assertEqual(rad.locator(".beslut-atgard").get_attribute("href"), "#ideas")
        # Godkännandet fattas på plats, i Översikten.
        p.wait_for_selector("#vantarPaDig [data-approve]", timeout=15000)
        self.assertIn("Skicka mejl till tio kunder", p.inner_text("#vantarPaDig"))
        p.click("#vantarPaDig [data-approve]")
        p.wait_for_function("!document.querySelector('#vantarPaDig [data-approve]')", timeout=15000)
        self.assertEqual(self.db.godkannanden[0]["status"], "approved")
        self.assertEqual(p.evaluate("location.hash"), "#overview", "beslutet fattades utan att lämna vyn")
        # Vad händer nu: tre rader. Tre siffror, okänt aldrig som 0.
        self.assertEqual(p.locator("#handerNu > li").count(), 3)
        self.assertEqual([t.strip() for t in p.locator("#treSiffror h3").all_inner_texts()], ["Kör", "Budget denna månad", "Verifierad intäkt"])
        self.assertEqual(p.locator("#treSiffror strong").nth(1).inner_text().strip(), "Okänt", "budgeten som inte kunde läsas är okänd, inte 0")
        synliga = p.evaluate("""[...document.querySelectorAll('#view-overview strong, #view-overview .command-shortcut')]
            .filter(e => e.checkVisibility() && !e.closest('#vantarPaDig')).map(e => e.closest('[id]').id + ':' + e.textContent.trim().slice(0, 30))""")
        synliga = len(synliga) if len(synliga) == 3 else "; ".join(synliga)
        self.assertEqual(synliga, 3, "Översikten visar högst tre siffror (resten ligger hopfällt)")
        # Inga manuella uppdateringsknappar; vyn säger när den uppdaterades.
        knappar = p.evaluate("""[...document.querySelectorAll('button')].filter(b => b.checkVisibility()
            && /Uppdatera/.test(b.textContent)).map(b => b.textContent.trim())""")
        self.assertEqual(knappar, [], "inga synliga Uppdatera-knappar i Översikten")
        p.wait_for_function("/^Uppdaterad \\d{2}:\\d{2}$/.test(document.getElementById('oversiktUppdaterad').textContent)", timeout=15000)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_overview_rows_lead_to_zeus_bygglogg_and_the_portfolio(self):
        """Placeringsförslaget steg 4 (Tobias 2026-10-27): Översikten har två klickbara rader överst, Zeus och
        Projekt, med pågår och väntar på dig. Talen räknas som i vyerna de leder till."""
        p = self.page
        pid = str(uuid.uuid4())
        self.db.projekt.append({"id": pid, "name": "Bokningssida", "status": "aktiv", "phase": "Bygge",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt", "waiting_on_owner": True})
        def rad(nyckel, lage, sak, ansvarig, ordning):
            return {"nyckel": nyckel, "typ": "steg", "lage": lage, "sak": sak, "ansvarig": ansvarig, "omrade": "Drift",
                    "vantar_pa": None, "nasta": None, "pr": None, "pr_lage": None, "ci": None, "head_sha": None, "lank": None,
                    "ordning": ordning, "kalla": "github", "andrad_at": None, "synkad_at": nu()}
        self.db.arbetslage = [rad("drift", "vantar", "Ja till drift", "tobias", 1), rad("pr", "pagar", "Rättning", "claude", 2),
                              rad("pr2", "pagar", "Bygglogg", "codex", 3)]
        self.db.zeus_yta = True
        self._logga_in()
        p.goto(HEM + "#overview")
        # Slice 4: raderna ligger först under "Mer i översikten"; överst står Vad väntar på dig.
        p.wait_for_function("document.querySelector('#view-overview > .d2o-mer .d2o-lage [data-oversikt-rad=zeus]')?.textContent.includes('2 pågår')"
                            " && document.querySelector('#view-overview > .d2o-mer .d2o-lage [data-oversikt-rad=projekt]')?.textContent.includes('1 aktivt')", timeout=15000)
        zeus = p.text_content("#view-overview [data-oversikt-rad=zeus]")
        projekt = p.text_content("#view-overview [data-oversikt-rad=projekt]")
        self.assertIn("2 pågår · 1 väntar på dig", zeus)
        self.assertIn("1 aktivt · 1 väntar på dig", projekt)
        self.assertEqual(p.evaluate("document.querySelector('#view-overview').firstElementChild.id"), "vantarPaDig",
                         "Vad väntar på dig står överst i Översikten")
        self.assertEqual(p.evaluate("document.querySelector('#view-overview > .d2o-mer > summary').nextElementSibling.className"), "d2o-lage",
                         "raderna står först under Mer i översikten")
        p.click("#view-overview > .d2o-mer > summary")
        p.click("#view-overview [data-oversikt-rad=projekt]")
        p.wait_for_function("location.hash === '#projects'")
        p.goto(HEM + "#overview")
        p.wait_for_selector("#view-overview [data-oversikt-rad=zeus]", state="attached", timeout=15000)
        if not p.evaluate("document.querySelector('#view-overview > .d2o-mer').open"):
            p.click("#view-overview > .d2o-mer > summary")
        p.click("#view-overview [data-oversikt-rad=zeus]")
        p.wait_for_function("location.hash === '#zeus'")
        p.wait_for_selector("#view-zeus:not([hidden]) #zeusDevelopment", timeout=15000)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_the_owner_answers_a_question_in_zeus_instead_of_on_github(self):
        """183 (Tobias 2026-10-30): "här vill jag kunna ta beslut i zeus". En fråga från Claude står överst
        i Vad väntar på dig med vad ja och nej leder till; Ja sparas och frågan visar att den verkställs."""
        p = self.page
        fid = str(uuid.uuid4())
        self.db.agarbeslut = [{"id": fid, "typ": "merge_pr", "rubrik": "Merga beslutskön (#351)",
                               "forklaring": "Beslutskön i Kommandobryggan och workflowet som mergar efter ditt ja.",
                               "vid_ja": "PR:en mergas när CI är grön.", "vid_nej": "PR:en lämnas öppen.",
                               "kostnad_sek": None, "pr_nummer": 351, "migration": None,
                               "lank": "https://github.com/Carneteg/Project-Zeus/pull/351", "fragat_av": "claude",
                               "status": "vantar", "kommentar": None, "resultat": None, "skapad_at": nu(),
                               "besvarad_at": None, "verkstalld_at": None}]
        self.db.arbetslage = []
        self.db.zeus_yta = True
        self._logga_in()
        p.goto(HEM + "#overview")
        p.wait_for_selector("#vantarPaDig #card-beslut [data-beslut-form]", timeout=15000)
        kort = p.inner_text("#card-beslut")
        self.assertIn("Merga beslutskön (#351)", kort)
        self.assertIn("Om du säger ja", kort)
        self.assertIn("PR:en mergas när CI är grön.", kort)
        # 2026-10-31: en omläsning utan ändring ritar inte om kortet (en omritning mitt i ett klick svalde svaret).
        p.evaluate("document.querySelector('[data-beslut-form] button[value=ja]').dataset.sammaKnapp='1'")
        p.click("#beslutRefresh")
        p.wait_for_load_state("networkidle")
        self.assertEqual(p.locator("[data-beslut-form] button[value=ja][data-samma-knapp]").count(), 1)
        p.fill("[data-beslut-form] textarea", "Kör")
        p.click("[data-beslut-form] button[value=ja]")
        p.wait_for_function("document.getElementById('beslutMessage').textContent.includes('Ja är sparat')", timeout=15000)
        self.assertIn(("POST", "/rest/v1/rpc/zeus_agarbeslut_svara"), self.db.anrop)
        self.assertEqual(self.db.agarbeslut[0]["status"], "ja")
        self.assertEqual(self.db.agarbeslut[0]["kommentar"], "Kör")
        p.wait_for_function("document.querySelector('#card-beslut [data-beslut-status=ja]')", timeout=15000)
        self.assertEqual(p.locator("#card-beslut [data-beslut-form]").count(), 0)
        self.assertIn("jobbet har startats", p.inner_text("#beslutMessage"))
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_zeus_bygglogg_shows_built_running_waiting_and_backlog(self):
        """Zeus bygglogg (Tobias 2026-10-27): byggt, pågår, väntar på dig och prioriterad backlogg i en vy.
        Utveckling och AI-arbete är inte egna menyval; gamla länkar landar här. Läsfel är okänt, inte tomt."""
        p = self.page
        def rad(nyckel, lage, sak, ansvarig, ordning, **extra):
            return {"nyckel": nyckel, "typ": "steg", "lage": lage, "sak": sak, "ansvarig": ansvarig, "omrade": extra.pop("omrade", "Drift"),
                    "vantar_pa": extra.pop("vantar_pa", None), "nasta": extra.pop("nasta", None), "pr": None, "pr_lage": None,
                    "ci": None, "head_sha": None, "lank": None, "ordning": ordning, "kalla": "github", "andrad_at": None, "synkad_at": nu(), **extra}
        self.db.arbetslage = [
            rad("drift", "stoppad", "Samlad drift 160–170", "tobias", 1, vantar_pa="Ditt ja"),
            rad("pr-263", "pagar", "Rättning av 167", "claude", 2, omrade="Databas"),
            rad("b2", "ej_paborjad", "Andra i backloggen", "claude", 4, omrade="Kommandobryggan"),
            rad("b1", "ej_paborjad", "Först i backloggen", "claude", 3, omrade="Kommandobryggan"),
            rad("klar", "klar", "Mergad igår", "codex", 5, omrade="Databas", nasta="Mergad",
                andrad_at=time.strftime("%Y-%m-%dT%H:%M:%S+00:00", time.gmtime(time.time() - 86400))),
            rad("utan-tid", "klar", "Klar utan leveranstid", "codex", 7, omrade="Databas"),
            rad("gammal", "klar", "Mergad för tio dagar sedan", "codex", 6, omrade="Databas",
                andrad_at=time.strftime("%Y-%m-%dT%H:%M:%S+00:00", time.gmtime(time.time() - 10 * 86400))),
        ]
        self.db.zeus_yta = True
        self._logga_in()
        p.goto(HEM + "#zeus")
        p.wait_for_function("document.querySelector('#zeusDevelopment .bl-dig')?.innerText.includes('Väntar på dig · 1')", timeout=15000)
        self.assertEqual(p.locator("nav a[data-view-link='utveckling'], nav a[data-view-link='ai-work']").count(), 0)
        # Slice 3: bygglogg hör till menyposten System och har ingen egen menypost.
        self.assertEqual(p.locator("nav a[data-view-link='zeus']").count(), 0)
        self.assertEqual(p.get_attribute("nav a[data-view-link='system']", "aria-current"), "page")
        self.assertEqual(p.inner_text("#viewTitle"), "Zeus bygglogg")
        dig = p.inner_text("#zeusDevelopment .bl-dig")
        self.assertIn("Väntar på dig · 1", dig)
        self.assertIn("Samlad drift 160–170", dig)
        banor = p.locator("#zeusDevelopment .bl-bana")
        self.assertIn("Mergad igår", banor.nth(0).inner_text())
        self.assertIn("Rättning av 167", banor.nth(1).inner_text())
        # Levererat senaste 7 dagarna (mockupens vy A): bara det som byggts inom fönstret.
        levererat = p.inner_text("#zeusDevelopment .bl-levererat")
        self.assertIn("Levererat senaste 7 dagarna · 1", levererat)
        self.assertIn("Mergad igår", levererat)
        self.assertNotIn("Mergad för tio dagar sedan", levererat)
        # Synktiden förnyas varje timme och är ingen leveranstid (Codex P2 på #276).
        self.assertNotIn("Klar utan leveranstid", levererat)
        self.assertIn("1 byggda poster saknar datum", levererat)
        self.assertIn("Mergad för tio dagar sedan", banor.nth(0).inner_text(), "äldre byggt ligger kvar i banan Byggt")
        backlogg = banor.nth(2).inner_text()
        self.assertLess(backlogg.index("Först i backloggen"), backlogg.index("Andra i backloggen"), "backloggen följer prioriteten")
        p.click("#zeusDevelopment [data-bl-omrade='Databas']")
        # Filterraden ritas om vid klick och vid den automatiska uppdateringen; läs färgerna i ett och samma
        # anrop när det valda filtret är på plats, så att ingen knapp hinner bytas ut mellan läsningarna.
        p.wait_for_selector("#zeusDevelopment [data-bl-omrade='Databas'][aria-pressed='true']", timeout=15000)
        farger = p.evaluate("""() => ['Databas', 'alla'].map(o => getComputedStyle(
            document.querySelector(`#zeusDevelopment [data-bl-omrade='${o}']`)).backgroundColor)""")
        self.assertTrue(all(farger), f"båda filterknapparna har en bakgrund: {farger}")
        self.assertNotEqual(farger[0], farger[1], "det valda filtret syns trots temats knappregler")
        self.assertNotIn("Först i backloggen", p.inner_text("#zeusDevelopment .bl-banor"))
        self.assertIn("Rättning av 167", p.inner_text("#zeusDevelopment .bl-banor"))
        for gammal in ("#utveckling", "#ai-work"):
            p.goto(HEM + gammal)
            p.wait_for_function("!document.getElementById('view-zeus').hidden")
        self.assertTrue(p.is_visible("#aiWorkDashboard"), "AI-arbete öppnas i bygglogg från en gammal länk")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_zeus_bygglogg_read_error_is_unknown_not_empty(self):
        p = self.page
        self.db.zeus_yta = True
        self._logga_in()
        p.goto(HEM + "#zeus")
        p.wait_for_selector("#zeusDevelopment .bl-banor", timeout=15000)
        p.wait_for_function("document.querySelector('#zeusDevelopment').innerText.includes('okända, inte tomma')")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")

    def test_zeus_bygglogg_felko_read_error_is_never_a_verified_zero(self):
        """Codex P1 (#267): felköns läsfel visas som okänt i bygglogg och systemhälsa, aldrig som 0."""
        p = self.page
        self.db.zeus_yta = True
        self.db.arbetslage = []
        self.db.felko_fel = True
        self._logga_in()
        p.goto(HEM + "#zeus")
        p.wait_for_function("document.querySelector('#zeusDevelopment').innerText.includes('Fastnade uppdrag kunde inte läsas')", timeout=15000)
        tal = p.inner_text("#zeusDevelopment .bl-c-blockerat")
        self.assertIn("okänt", tal)
        self.assertNotRegex(tal, r"\n0$")
        halsa = p.text_content("#zeusSystemHealth")
        self.assertIn("Status okänd (läsfel)", halsa)
        self.assertNotIn("0 i felkön", halsa)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")

    def test_zeus_bygglogg_fresh_direct_links_land_in_the_right_place(self):
        """Codex P2 (#267): ett bokmärke eller en extern länk till #ai-work eller #utveckling."""
        self.db.zeus_yta = True
        self.db.arbetslage = []
        self._logga_in()
        for gammal, ai_oppen in (("#ai-work", True), ("#utveckling", False)):
            p = self.ctx.new_page()
            p.on("pageerror", lambda e: self.fel.append(str(e)))
            p.goto(HEM + gammal)
            p.wait_for_selector("#app:not(.hidden)", timeout=15000)
            p.wait_for_function("!document.getElementById('view-zeus').hidden", timeout=15000)
            self.assertTrue(p.is_hidden("#view-utveckling"), gammal)
            if ai_oppen:
                self.assertTrue(p.is_visible("#aiWorkDashboard"), "AI-kortet är öppet vid färsk laddning av #ai-work")
            p.close()
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")

    def test_tasks_view_counts_filter_and_folds_the_proposal(self):
        """Design v2 (Tobias 2026-10-22): Uppdrag visar fyra nyckeltal som filtrerar listan, uppdragen som
        rader och förslagsformuläret hopfällt; "Nytt förslag" fäller ut det."""
        p = self.page
        for status, mal in (("running", "Bygge pågår"), ("waiting_approval", "Väntar på beslut"),
                            ("completed", "Klar sammanfattning"), ("failed", "Trasigt bygge")):
            self.db.uppgifter.append({"id": str(uuid.uuid4()), "status": status, "goal": mal, "created_at": nu(),
                                      "cost_sek": 1, "result": None, "error": None, "i_felko": False})
        self._logga_in()
        p.goto(HEM + "#tasks")
        p.wait_for_selector("#view-tasks .d2u-rader li.task-card", timeout=15000)
        self.assertEqual(p.locator("#view-tasks .d2u-rader li.task-card").count(), 4)
        tal = {k: p.inner_text(f"[data-d2u-filter={k}] strong") for k in ("active", "waiting_approval", "completed", "failed")}
        self.assertEqual(tal, {"active": "1", "waiting_approval": "1", "completed": "1", "failed": "1"})
        p.click("[data-d2u-filter=failed]")
        p.wait_for_function("document.querySelectorAll('#view-tasks .d2u-rader li.task-card').length === 1")
        self.assertIn("Trasigt bygge", p.inner_text("#view-tasks .d2u-rader"))
        self.assertEqual(p.input_value("#taskFilter"), "failed")
        p.click("[data-d2u-filter=failed]")
        p.wait_for_function("document.querySelectorAll('#view-tasks .d2u-rader li.task-card').length === 4")
        self.assertTrue(p.is_hidden("#proposalTitle"))
        p.click("#d2uNytt")
        p.wait_for_selector("#proposalTitle", state="visible")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_project_tab_separates_read_errors_from_missing_and_stale_data(self):
        """Codex review av #111 (R1/R2): ett läsfel får aldrig visas som "Projektet finns inte",
        data efter ett senare fel markeras som inaktuell, och statusen följer projektet."""
        p = self.page
        pid = str(uuid.uuid4())
        self.db.projekt_fel = True
        self._logga_in()
        p.goto(HEM + f"#projekt/{pid}")
        # Första läsningen nekas: felet visas, inte att projektet saknas.
        p.wait_for_selector("#view-projekt:not([hidden]) h2:has-text('Kunde inte hämta projektet')", timeout=15000)
        self.assertIn("testfel", p.inner_text("#view-projekt"))
        self.assertNotIn("finns inte", p.inner_text("#view-projekt"))
        # Nästa läsning lyckas men projektet saknas: först nu får det heta borttaget.
        self.db.projekt_fel = False
        p.wait_for_selector("#view-projekt h2:has-text('Projektet finns inte')", timeout=15000)
        # Även efter en lyckad tom läsning är ett nytt läsfel okänt, inte bevis på frånvaro.
        self.db.projekt_fel = True
        p.wait_for_selector("#view-projekt h2:has-text('Kunde inte hämta projektet')", timeout=15000)
        self.assertNotIn("finns inte", p.inner_text("#view-projekt"))
        self.db.projekt_fel = False
        p.wait_for_selector("#view-projekt h2:has-text('Projektet finns inte')", timeout=15000)
        # Projektet dyker upp (pausat): statusen följer projektet, inte hårdkodat "Aktivt".
        self.db.projekt.append({"id": pid, "name": "Bokningssida", "status": "pausad", "phase": "Bygg",
                                "phase_since": nu(), "created_at": nu(), "thesis": "Testprojekt"})
        p.click("#view-projekt .d2p-merbox > summary", timeout=15000)
        p.wait_for_selector("#view-projekt .project-status.status-paused:has-text('Pausat')", timeout=15000)
        self.assertEqual(p.locator("#view-projekt .pj-inaktuell").count(), 0)
        # Ett senare läsfel: datan står kvar men märks som inaktuell; återhämtning tar bort varningen.
        self.db.projekt_fel = True
        p.wait_for_selector("#view-projekt .pj-inaktuell", timeout=15000)
        self.assertIn("Bokningssida", p.inner_text("#view-projekt"))
        self.assertIn("inaktuella", p.inner_text("#view-projekt .pj-inaktuell"))
        self.db.projekt_fel = False
        p.wait_for_function("!document.querySelector('#view-projekt .pj-inaktuell')", timeout=15000)
        self.db.projekt[0]["status"] = "dödad"
        p.wait_for_selector("#view-projekt .project-status.status-dead:has-text('Stoppat')", timeout=15000)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_tabs_and_collapsible_cards_and_tables_survive_a_reload(self):
        """Tobias 2026-10-20: flikar för öppna vyer, minimerbara kort och tabeller.
        Läget ligger bara i webbläsaren och följer med vid omladdning."""
        p = self.page
        self._logga_in()
        p.wait_for_selector("#vyFlikar .vy-flik.aktiv a[href='#overview']")
        p.click("#vyFlikar .vy-flik-meny summary")
        p.click("#vyFlikar .vy-flik-meny a[href='#pengar']")
        p.wait_for_selector("#view-costs:not([hidden])")
        self.assertIn("Pengar", p.inner_text("#vyFlikar .vy-flik.aktiv a"))
        self.assertEqual(p.locator("#vyFlikar .vy-flik").count(), 2)

        # Minimera kortet i Kostnader; reglagen göms men rubriken står kvar.
        kort = "#view-costs > section.card"
        p.click(kort + " > .fall-knapp")
        self.assertEqual(p.get_attribute(kort + " > .fall-knapp", "aria-expanded"), "false")
        self.assertTrue(p.is_hidden("#costMonth"))
        self.assertTrue(p.is_visible(kort + " h2"))

        # En tabell som ritas av live-data får en dölj-rad, och läget sparas.
        p.goto(HEM + "#archive")
        p.wait_for_function("document.getElementById('archiveMessage').textContent.includes('uppdaterad')", timeout=15000)
        p.evaluate("""document.getElementById('archiveIdeas').innerHTML =
            '<div class="table-scroll"><table><tbody><tr><td>a</td></tr><tr><td>b</td></tr></tbody></table></div>'""")
        rad = "#archiveIdeas .tabell-rad"
        p.wait_for_selector(rad)
        self.assertIn("2 rader", p.inner_text(rad))
        p.click(rad + " button")
        self.assertTrue(p.is_hidden("#archiveIdeas .table-scroll"))

        # Omladdning: flikarna och det minimerade kortet finns kvar.
        p.reload()
        p.wait_for_selector("#app:not(.hidden)", timeout=15000)
        self.assertEqual(p.locator("#vyFlikar .vy-flik").count(), 3)
        # Den gamla adressen #costs leder till Pengar, och adressen byts.
        p.goto(HEM + "#costs")
        p.wait_for_function("location.hash === '#pengar'")
        p.wait_for_selector(kort + ".minimerad > .fall-knapp[aria-expanded=false]")
        p.click("#view-costs [data-fall-alla='0']")
        self.assertTrue(p.is_visible("#costMonth"))

        # Stäng den aktiva fliken: grannfliken öppnas. Sista fliken kan inte stängas.
        p.click("#vyFlikar .vy-flik.aktiv .vy-flik-stang")
        p.wait_for_function("location.hash !== '#pengar' && document.querySelectorAll('#vyFlikar .vy-flik').length === 2")
        self.assertFalse(p.locator("#vyFlikar .vy-flik a[href='#pengar']").count())
        self.assertTrue(p.locator(".vy-flik-meny a[href='#pengar']").count(), "stängd vy går att öppna igen via +")
        p.click("#vyFlikar .vy-flik-stang >> nth=0")
        p.wait_for_function("document.querySelectorAll('#vyFlikar .vy-flik').length === 1")
        self.assertEqual(p.locator("#vyFlikar .vy-flik-stang").count(), 0)
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    SANERING_VYER = ["overview", "ideas", "projects", "pengar", "system", "tasks", "outreach", "archive",
                     "operations", "zeus", "flow", "dialog"]
    # Systemets ord som inte ska synas för ägaren (slice 6).
    SYSTEMORD = re.compile(r"\b(Drift|drift|Felkö\w*|felkö\w*|Växel\w*|växel\w*|Exekverare\w*|exekverare\w*|RPC)\b")
    # Små tryckytor: knappar, fält, summary och länkar som inte står i löptext (WCAG 2.5.8 undantar länkar i text).
    SMA_TRYCKYTOR = """() => [...document.querySelectorAll('button,a[href],input:not([type=hidden]):not([type=checkbox]):not([type=radio]),select,textarea,summary')]
        .filter(e => e.checkVisibility() && !(e.tagName === 'A' && getComputedStyle(e).display === 'inline'))
        .map(e => [e, e.getBoundingClientRect()]).filter(([e, r]) => r.width && (r.height < 44 || r.width < 44))
        .map(([e, r]) => (e.id || e.className || e.tagName) + ' ' + Math.round(r.width) + 'x' + Math.round(r.height))"""

    def test_slice6_every_view_fits_320_768_1280_with_44px_targets_and_owner_words(self):
        """Slice 6 (docs/plan/KOMMANDOBRYGGAN-OVERTAGANDE-2026-10-28.md): ingen vy scrollar i sidled på 320, 768
        eller 1280 px. Under 700 px är menyn en fast menyrad med de fem posterna, och på 320 och 768 px är varje
        knapp, fält och fristående länk minst 44 px. Ingen vy visar systemets ord (drift, felkö, växeln)."""
        p = self.page
        self.db.lagg_till_ide("Bokningsbot för frisörer", "vantar_godkannande")
        self.db.lagg_till_ide("Avslagen idé", "rejected")
        self._logga_in()
        for bredd in (320, 768, 1280):
            p.set_viewport_size({"width": bredd, "height": 800})
            for vy in self.SANERING_VYER:
                p.goto(HEM + "#" + vy)
                p.wait_for_function(f"!document.getElementById('view-{vy}')?.hidden || !!document.querySelector('[data-view=\"{vy}\"]:not([hidden])')",
                                    timeout=15000)
                p.wait_for_timeout(300)
                with self.subTest(bredd=bredd, vy=vy):
                    self.assertEqual(p.evaluate("document.documentElement.scrollWidth - innerWidth"), 0, "sidan scrollar i sidled")
                    if bredd < 1000:
                        self.assertEqual(p.evaluate(self.SMA_TRYCKYTOR), [], "tryckytor under 44 px")
                    if bredd == 1280:
                        text = p.evaluate("""() => { document.querySelectorAll('details').forEach(d => d.open = true);
                            return document.body.innerText + '\\n' + [...document.querySelectorAll('[aria-label],[title]')]
                              .filter(e => e.checkVisibility()).map(e => (e.getAttribute('aria-label') || '') + ' ' + (e.getAttribute('title') || '')).join('\\n'); }""")
                        ord_ = sorted({m.group(0) for m in self.SYSTEMORD.finditer(text)})
                        self.assertEqual(ord_, [], "systemets ord syns för ägaren")
            if bredd == 320:
                meny = p.evaluate("""[...document.querySelectorAll('.sidebar nav a[data-view-link]')].map(a => {
                    const r = a.getBoundingClientRect(); return [a.dataset.viewLink, Math.round(r.height), Math.round(innerHeight - r.bottom) <= 8]; })""")
                self.assertEqual([m[0] for m in meny], ["overview", "ideas", "projects", "pengar", "system"])
                self.assertTrue(all(h >= 44 and nere for _, h, nere in meny), f"menyraden ligger längst ned med 44 px poster: {meny}")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")
        self.assertEqual(self.utat, [], "sidan försökte nå något annat än Supabase och esm.sh")

    def test_slice6_keyboard_reaches_the_menu_with_visible_focus_and_motion_can_be_reduced(self):
        """Slice 6: tangentbordet når de fem menyposterna i ordning och fokus syns alltid. Med reduced motion är
        övergångarna avstängda. (Escape i dialogerna prövas i test-keys.cjs och i projektets Pausa ovan.)"""
        p = self.page
        self._logga_in()
        p.goto(HEM + "#overview")
        p.wait_for_selector("#vantarPaDig", timeout=15000)
        p.evaluate("document.activeElement.blur(); window.scrollTo(0, 0)")
        nadda, utan_fokus = [], []
        for _ in range(60):
            p.keyboard.press("Tab")
            info = p.evaluate("""() => { const e = document.activeElement; if (!e || e === document.body) return null;
                const s = getComputedStyle(e);
                const syns = (s.outlineStyle !== 'none' && parseFloat(s.outlineWidth) > 0) || (s.boxShadow && s.boxShadow !== 'none');
                return [e.dataset.viewLink || '', syns, (e.id || e.className || e.tagName) + ''] }""")
            if not info:
                continue
            if info[0] and info[0] not in nadda:
                nadda.append(info[0])
            if not info[1]:
                utan_fokus.append(info[2])
        self.assertEqual(nadda[:5], ["overview", "ideas", "projects", "pengar", "system"], "menyn nås i ordning med Tab")
        self.assertEqual(utan_fokus, [], "element med Tab-fokus utan synlig fokusmarkering")
        # Reduced motion: med inställningen på är övergångarna i praktiken avstängda.
        langd = "parseFloat(getComputedStyle(document.getElementById('signout')).transitionDuration)"
        self.assertGreater(p.evaluate(langd), 0.1, "knappen har en övergång utan reduced motion")
        p.emulate_media(reduced_motion="reduce")
        self.assertLessEqual(p.evaluate(langd), 0.001, "reduced motion stänger av övergångar")
        self.assertEqual(self.fel, [], "JavaScript-fel på sidan")


if __name__ == "__main__":
    unittest.main()
