"""Prov för Qodo-pilotens isolering (cloud/qodo_tester.py, .github/workflows/zeus-qodo-tester.yml).

Fyndet (Qodo, High) och granskningen av #562: kod från PR:en som Qodo kör kunde läsa QODO_API_KEY (miljön, även via
/proc/<pid>/environ) och få ut den, genom artefakten eller över nätet. Nu körs Qodo i en systemd-sandlåda som en egen
användare där bara node och katalogen med delade bibliotek har körrätt (inget skal, ingen python, ingen git), med
--permissions=rw --tools=filesystem, nätet spärrat till Qodos värdnamn, och paketet skrivs först efteråt i en NY
katalog som prövas där. Det är skyddsnät, inte en garanti.

Sudo, systemd och användare är attrapper här. De riktiga proven (nftables, en riktig användare, frikopplade processer,
tar-överföringen) körs bara med ZEUS_ISOLERINGSPROV=1 som root, eftersom de skapar en systemanvändare och lägger
brandväggsregler. Provet av Qodos filverktyg kräver det installerade paketet (cloud/qodo/node_modules eller
ZEUS_QODO_PAKET). systemd-sandlådan går inte att pröva utan systemd som init; där prövas kommandot, och provskriptet
körs utan sandlåda för att visa att det nekar. I GitHub Actions prövas sandlådan på riktigt med
workflowet zeus-qodo-isoleringsprov.yml.
"""
import base64
import io
import json
import os
from pathlib import Path
import re
import shutil
import socket
import ssl
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import unittest
from unittest.mock import patch
import uuid

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud import qodo_tester as qt  # noqa: E402

NYCKEL = "qodo-hemlig-isolering-42"


class Svar:
    def __init__(self, kod=0, ut=b""):
        self.returncode, self.stdout = kod, ut


class FalskSh:
    """Loggar varje kommando. svar(cmd) ger Svar; standard är kod 0, `id -u` ger 1 (användaren finns inte)."""
    def __init__(self, svar=None):
        self.anrop, self.indata, self.svar = [], [], svar or (lambda cmd: None)

    def __call__(self, cmd, **k):
        self.anrop.append(list(cmd))
        self.indata.append(k.get("input"))
        s = self.svar(cmd)
        if s is not None:
            return s
        if cmd[:2] == ["id", "-u"]:
            return Svar(1)
        if cmd[:2] == ["id", "-Gn"]:
            return Svar(0, b"zeus-qodo\n")
        if cmd[0] == "pgrep":
            return Svar(1)
        if "systemd-run" in cmd:
            return Svar(0, (qt.PROV_OK + "når api.ng.command.qodo.ai\n").encode())
        return Svar(0)


class FalskNat:
    def __init__(self):
        self.logg = []
        self.tillatna = {"api.ng.command.qodo.ai": ("203.0.113.7", 443)}

    def starta(self):
        self.logg.append("starta")

    def stoppa(self):
        self.logg.append("stoppa")

    glomt = 0
    nekat = ()

    def glom_nekade(self):
        self.glomt += 1

    def nekade(self):
        return list(self.nekat)

    def antal_nekade(self):
        return len(self.nekat)


_isdir = os.path.isdir


class Sandladan(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.rot = Path(self.tmp.name) / "arbetsrot"
        self.nat = FalskNat()
        p1 = patch("cloud.qodo_tester.os.path.isdir", side_effect=lambda p: p == "/run/systemd/system" or _isdir(p))
        p2 = patch("cloud.qodo_tester.shutil.which", return_value="/usr/bin/node")
        p1.start(), p2.start()
        self.addCleanup(p1.stop)
        self.addCleanup(p2.stop)

    def iso(self, sh):
        return qt.Isolering(sh=sh, arbetsrot=self.rot, natsparr=self.nat, vanta=0,
                            miljo={"HOME": "/home/runner", "GITHUB_WORKSPACE": "/home/runner/work/z/z",
                                   "RUNNER_TEMP": "/home/runner/work/_temp"})

    def test_forbered_ger_ny_anvandare_utan_grupper_natsparr_och_prov_fore_qodo(self):
        sh = FalskSh()
        arbete, qodo = self.iso(sh).forbered("/w/pr", "/w/zeus/cloud/qodo")
        self.assertEqual((arbete, qodo), (self.rot / "pr", self.rot / "qodo"))
        text = [" ".join(c) for c in sh.anrop]
        useradd = next(c for c in sh.anrop if "useradd" in c)
        self.assertNotIn("-G", useradd)
        self.assertIn(f"sudo -n chown -R --no-dereference root:root -- {self.rot}/qodo", text)
        self.assertEqual(self.nat.logg, ["starta"])
        prov = sh.anrop[-1]
        self.assertIn("systemd-run", prov, "provet körs i samma sandlåda som Qodo")
        self.assertIn(qt.SANDLADEPROV_JS, prov)
        self.assertEqual(prov[-3:-1], ["-e", qt.SANDLADEPROV_JS])
        arg = json.loads(prov[-1])
        for p in ("/home/runner", "/home/runner/work/z/z", "/home/runner/work/_temp"):
            self.assertIn(p, arg["hemligt"], "P2-2: hem, arbetsyta och RUNNER_TEMP prövas")
        self.assertEqual(arg["vardar"], {"api.ng.command.qodo.ai": "203.0.113.7"},
                         "provet slår upp Qodos värd inne i sandlådan och jämför med /etc/hosts")
        self.assertNotIn("QODO_API_KEY", prov[prov.index("systemd-run"):], "provet får aldrig nyckeln")

    def test_utan_systemd_kors_ingenting(self):
        with patch("cloud.qodo_tester.os.path.isdir", side_effect=lambda p: False):
            sh = FalskSh()
            with self.assertRaisesRegex(qt.Stopp, "systemd är inte init"):
                self.iso(sh).forbered("a", "b")
        self.assertEqual(sh.anrop, [])

    def test_ett_prov_som_slapper_igenom_nagot_stoppar_fore_qodo(self):
        sh = FalskSh(lambda c: Svar(3, b"sandl\xc3\xa5dan sl\xc3\xa4pper: kan k\xc3\xb6ra /bin/sh") if "systemd-run" in c else None)
        with self.assertRaisesRegex(qt.Stopp, "kan köra /bin/sh"):
            self.iso(sh).forbered("a", "b")

    def test_provet_spärrar_skal_listning_dns_och_unix_socklar(self):
        js = qt.SANDLADEPROV_JS
        for s in ("readdirSync", "/bin/sh", "/usr/bin/python3", "'127.0.0.53', port: 53", "'1.1.1.1', port: 53",
                  "/run/systemd/resolve/io.systemd.Resolve", "/var/run/docker.sock", "process.exit(3)",
                  "dns.promises.lookup(namn", "setServers(['1.1.1.1'])", "uppslag('example.com')",
                  "servername: namn}, true)", "servername: 'example.com'}, false)", "'2606:4700:4700::1111'",
                  "ingen vitlistad värd att pröva", "console.log('" + qt.PROV_OK + "'"):
            self.assertIn(s, js)

    def test_provet_maste_visa_att_det_holl(self):
        # Kod 0 utan provets egen rad (t.ex. om systemd-run körde något annat) räknas inte som att spärrarna håller.
        for svar in (Svar(0, b""), Svar(0, b"ok\n"), Svar(3, (qt.PROV_OK + "x").encode())):
            sh = FalskSh(lambda c, s=svar: s if "systemd-run" in c else None)
            with self.assertRaisesRegex(qt.Stopp, "visade inte att spärrarna håller"):
                self.iso(sh).forbered("a", "b")

    def test_provlaget_forbereder_provar_och_stadar_utan_nyckel(self):
        # P2-2: provläget (zeus-qodo-isoleringsprov.yml). Samma förberedelse och prov som före Qodo, med tom PR-kopia; sedan dödas allt och nätet stängs.
        sh = FalskSh()
        iso = self.iso(sh)
        ut = qt.sandladeprov(iso, tmp=self.tmp.name)
        self.assertTrue(ut.startswith(qt.PROV_OK))
        self.assertEqual(self.nat.logg, ["starta", "stoppa"])
        text = [" ".join(c) for c in sh.anrop]
        self.assertTrue(any(t.startswith("sudo -n pkill -KILL -u zeus-qodo") for t in text))
        self.assertFalse(any("QODO_API_KEY" in c for c in sh.anrop), "provläget lämnar aldrig ut nyckeln")
        self.assertEqual(sorted(os.listdir(self.tmp.name)), [], "den tomma PR-kopian tas bort")
        # Ett prov som släpper igenom något stannar, och allt städas ändå.
        self.nat.logg.clear()
        sh = FalskSh(lambda c: Svar(3, "sandlådan släpper: når 1.1.1.1:443".encode()) if "systemd-run" in c else None)
        with self.assertRaisesRegex(qt.Stopp, "når 1.1.1.1:443"):
            qt.sandladeprov(self.iso(sh), tmp=self.tmp.name)
        self.assertEqual(self.nat.logg, ["starta", "stoppa"])
        self.assertTrue(any(c[:4] == ["sudo", "-n", "pkill", "-KILL"] for c in sh.anrop))

    @unittest.skipUnless(shutil.which("node"), "kräver node")
    def test_provskriptet_nekar_utan_sandlada(self):
        # Utan sandlåda och utan vitlistad värd ska provet alltid säga nej (exit 3): skriptet är fail-closed.
        r = subprocess.run(["node", "-e", qt.SANDLADEPROV_JS, json.dumps({"hemligt": [str(ROOT)], "vardar": {}})],
                           capture_output=True, text=True, timeout=120)
        self.assertEqual(r.returncode, 3, r.stdout + r.stderr)
        self.assertIn("sandlådan släpper: ", r.stdout)
        self.assertIn("ingen vitlistad värd att pröva", r.stdout)
        self.assertIn("kan lista " + str(ROOT), r.stdout)
        self.assertNotIn(qt.PROV_OK, r.stdout)

    def test_forbered_nekar_befintlig_anvandare_grupper_och_befintlig_arbetsrot(self):
        with self.assertRaisesRegex(qt.Stopp, "finns redan"):
            self.iso(FalskSh(lambda c: Svar(0) if c[:2] == ["id", "-u"] else None)).forbered("a", "b")
        sh = FalskSh(lambda c: Svar(0, b"zeus-qodo sudo docker\n") if c[:2] == ["id", "-Gn"] else None)
        with self.assertRaisesRegex(qt.Stopp, "andra grupper"):
            self.iso(sh).forbered("a", "b")
        self.assertFalse(any("cp" in c for c in sh.anrop))
        self.rot.mkdir()
        with self.assertRaisesRegex(qt.Stopp, "finns redan"):
            self.iso(FalskSh()).forbered("a", "b")

    def test_kommandot_ar_en_strikt_systemd_sandlada_och_nyckeln_bara_i_miljon(self):
        iso = self.iso(FalskSh())
        iso.node = "/usr/bin/node"
        cmd = iso.kommando(qt.qodo_kommando("/usr/bin/node", "/srv/zeus-qodo/qodo/q.js", ["a.py"]))
        self.assertEqual(cmd[:5], ["sudo", "-n", "--preserve-env=QODO_API_KEY", "systemd-run", "--quiet"])
        for f in ("--wait", "--pipe", "--collect", "--uid=zeus-qodo", "--gid=zeus-qodo"):
            self.assertIn(f, cmd)
        self.assertEqual(cmd[cmd.index("QODO_API_KEY") - 1], "-E", "värdet tas ur miljön, aldrig på kommandoraden")
        prop = [cmd[i + 1] for i, x in enumerate(cmd[:cmd.index("--")]) if x == "-p"]
        for krav in ("NoNewPrivileges=yes", "PrivateTmp=yes", "ProtectHome=yes", "ProtectSystem=strict",
                     "RestrictNamespaces=yes", "KillMode=control-group", "NoExecPaths=/",
                     "RestrictAddressFamilies=AF_INET AF_INET6", "RestrictSUIDSGID=yes", "CapabilityBoundingSet="):
            self.assertIn(krav, prop)
        self.assertIn(f"ReadWritePaths={self.rot}/pr {self.rot}/home", prop, "skriv bara under arbetsroten")
        exe = next(p for p in prop if p.startswith("ExecPaths="))
        self.assertTrue(exe.startswith("ExecPaths=/usr/bin/node "), "bara node och delade bibliotek får köras")
        self.assertNotIn("/usr/bin ", exe + " ")
        self.assertNotIn("/usr/lib ", exe + " ", "inte /usr/lib i stort (git-core med flera)")
        self.assertNotIn("/bin ", exe + " ")
        self.assertNotIn(NYCKEL, " ".join(cmd))
        qodo = cmd[cmd.index("--") + 1:]
        self.assertEqual(qodo[2:6], ["--ci", "--yes", "--permissions=rw", "--tools=filesystem"])

    def test_stoppa_tar_bort_cron_laser_kontot_och_proevar_u_och_U(self):
        kvar = iter([0, 1, 1, 0, 1, 1])
        sh = FalskSh(lambda c: Svar(next(kvar)) if c[0] == "pgrep" else None)
        iso = self.iso(sh)
        iso.stoppa()
        self.assertEqual(sh.anrop, [], "ingen användare skapad: ingenting att döda")
        iso.skapad = True
        iso.stoppa()
        text = [" ".join(c) for c in sh.anrop]
        self.assertLess(text.index("sudo -n crontab -r -u zeus-qodo"), text.index("sudo -n pkill -KILL -u zeus-qodo"))
        self.assertLess(text.index("sudo -n usermod -L zeus-qodo"), text.index("sudo -n pkill -KILL -u zeus-qodo"))
        self.assertIn("sudo -n pkill -KILL -U zeus-qodo", text)
        self.assertEqual([t for t in text if t.startswith("pgrep")], ["pgrep -u zeus-qodo", "pgrep -U zeus-qodo"] * 3)

    def test_stoppa_stannar_om_nagot_lever_kvar_eller_pgrep_inte_svarar(self):
        for flagga in ("-u", "-U"):
            for kod in (0, 2):
                iso = self.iso(FalskSh(lambda c, f=flagga, k=kod: Svar(k) if c[:2] == ["pgrep", f] else None))
                iso.skapad = True
                with self.assertRaisesRegex(qt.Stopp, "lever kvar"):
                    iso.stoppa()


class Natsparren(unittest.TestCase):
    def test_oanvand_natspärr_stadas_utan_privilegierade_kommandon(self):
        with patch("subprocess.run", side_effect=AssertionError("ingen nätspärr har startats")) as sh:
            n = qt.Natsparr(sh=sh)
            n.stoppa()
            sh.assert_not_called()

    def test_reglerna_slapper_bara_proxyn(self):
        r = qt.nft_regler("zeus-qodo", 40123)
        self.assertIn('meta skuid "zeus-qodo" tcp dport 443 redirect to :40123', r)
        self.assertIn('meta skuid "zeus-qodo" ip daddr 127.0.0.1 tcp dport 40123 accept', r)
        self.assertIn('meta skuid "zeus-qodo" reject', r)
        self.assertIn("table inet", r, "inet: även IPv6 spärras")
        self.assertEqual(r.count("accept\n"), 1)

    def test_starta_slar_upp_lagger_regler_och_hosts(self):
        sh = FalskSh()
        n = qt.Natsparr(sh=sh, uppslag=lambda namn: ("192.0.2.10", 443))
        port = n.starta()
        self.addCleanup(n.stoppa)
        self.assertEqual(sh.anrop[0], ["sudo", "-n", "nft", "-f", "-"])
        self.assertIn(f"redirect to :{port}", sh.indata[0].decode())
        self.assertEqual(sh.anrop[1], ["sudo", "-n", "tee", "-a", "/etc/hosts"])
        self.assertEqual(sh.indata[1], b"192.0.2.10 api.ng.command.qodo.ai\n")
        self.assertEqual(qt.QODO_VARDAR, ("api.ng.command.qodo.ai",))

    def test_fel_stoppar_och_stadar(self):
        sh = FalskSh(lambda c: Svar(1) if c[:4] == ["sudo", "-n", "nft", "-f"] else None)
        with self.assertRaisesRegex(qt.Stopp, "nftables"):
            qt.Natsparr(sh=sh, uppslag=lambda n: ("192.0.2.1", 443)).starta()
        self.assertIn(["sudo", "-n", "nft", "delete", "table", "inet", "zeus_qodo"], sh.anrop)

        def ingen(namn):
            raise OSError("nej")
        with self.assertRaisesRegex(qt.Stopp, "slå upp"):
            qt.Natsparr(sh=FalskSh(), uppslag=ingen).starta()


def client_hello(namn):
    ctx = ssl.create_default_context()
    inn, ut = ssl.MemoryBIO(), ssl.MemoryBIO()
    s = ctx.wrap_bio(inn, ut, server_hostname=namn)
    try:
        s.do_handshake()
    except ssl.SSLWantReadError:
        pass
    return ut.read()


class SniProxyn(unittest.TestCase):
    def test_sni_lases_ur_en_riktig_client_hello(self):
        self.assertEqual(qt._sni(client_hello("api.ng.command.qodo.ai")), "api.ng.command.qodo.ai")
        self.assertIsNone(qt._sni(b"GET / HTTP/1.1\r\n\r\n"))
        self.assertIsNone(qt._sni(b"\x16\x03\x01\x00"))

    def test_bara_vitlistade_namn_kopplas_vidare(self):
        mottaget = []
        srv = socket.socket()
        srv.bind(("127.0.0.1", 0))
        srv.listen()
        self.addCleanup(srv.close)

        def ta_emot():
            while True:
                try:
                    c, _ = srv.accept()
                except OSError:
                    return
                mottaget.append(c.recv(65536))
                c.sendall(b"svar")
                c.close()
        threading.Thread(target=ta_emot, daemon=True).start()
        proxy = qt.SniProxy({"zeus-prov.test": srv.getsockname()})
        self.addCleanup(proxy.stang)
        for namn, ska in (("zeus-prov.test", True), ("annan.example", False)):
            c = socket.create_connection(("127.0.0.1", proxy.port), timeout=5)
            c.sendall(client_hello(namn))
            svar = c.recv(10)
            c.close()
            self.assertEqual(svar, b"svar" if ska else b"", namn)
        self.assertEqual(len(mottaget), 1)
        self.assertEqual(qt._sni(mottaget[0]), "zeus-prov.test")
        self.assertEqual(proxy.nekade, ["annan.example"])


NYCKEL_SNI = "qodo_sk_ABCDEFGH12345678"


def _anslut(port, namn):
    c = socket.create_connection(("127.0.0.1", port), timeout=5)
    c.sendall(client_hello(namn))
    try:
        c.recv(10)
    except OSError:
        pass
    c.close()


def _vanta_pa(villkor, sekunder=3):
    slut = time.time() + sekunder
    while time.time() < slut and not villkor():
        time.sleep(0.02)


class _IsoMedNat:
    """Kor_qodo med en riktig Natsparr (och SniProxy): stang_natet och nekade går till den."""
    node = "/usr/bin/node"

    def __init__(self, bas, natsparr):
        self.bas, self.natsparr = Path(bas), natsparr

    def forbered(self, rot, qodo_rot):
        shutil.copytree(rot, self.bas / "arbete")
        return self.bas / "arbete", Path("/iso/qodo")

    def kommando(self, cmd):
        return cmd

    def stoppa(self):
        pass

    def stang_natet(self):
        self.natsparr.stoppa()

    def nekade(self):
        return self.natsparr.nekade()

    def antal_nekade(self):
        return self.natsparr.antal_nekade()


class NekadeVardar(unittest.TestCase):
    """Qodo #562 (Medium 1): det som SNI-proxyn nekar syns i loggen. P1 och Medium i granskningarna av 2eecda2 och
    975f6a0: namnen kommer från sandlådan och kan bära nyckeln, även uppdelad på flera namn eller i en kodning som
    inte känns igen. Natsparr skriver därför aldrig ut något, och under en körning med nyckel loggas bara antalet
    nekade anslutningar. Bara provläget, utan nyckel, skriver namnen (rensade, utan dubbletter, begränsade)."""

    def natsparr(self):
        n = qt.Natsparr(sh=FalskSh(), uppslag=lambda namn: ("192.0.2.10", 443))
        n.starta()
        self.addCleanup(n.proxy.stang)
        return n

    def test_natsparren_skriver_aldrig_ut_nagot(self):
        n = self.natsparr()
        _anslut(n.proxy.port, "telemetri.example")
        _vanta_pa(lambda: n.proxy.nekade)
        ut = io.StringIO()
        with patch("sys.stdout", ut), patch("sys.stderr", ut):
            n.stoppa()
        self.assertEqual(ut.getvalue(), "")
        self.assertEqual(n.nekade(), ["telemetri.example"])

    def test_nyckeln_i_sni_syns_aldrig_i_loggen_eller_stoppet(self):
        hexen = NYCKEL_SNI.encode().hex()
        b64 = base64.b64encode(NYCKEL_SNI.encode()).decode()
        url = base64.urlsafe_b64encode(NYCKEL_SNI.encode()).decode().rstrip("=")
        halva = len(hexen) // 2
        # Varje form, och nyckeln uppdelad på två DNS-giltiga namn (hex, halvor) som var för sig inte känns igen.
        former = {"klartext": [NYCKEL_SNI], "hex": [hexen + ".example"], "base64": [b64], "urlsafe": [url + ".example"],
                  "uppdelad": ["a." + hexen[:halva] + ".example", "b." + hexen[halva:] + ".example"]}
        forbjudet = {NYCKEL_SNI, NYCKEL_SNI.lower(), hexen, hexen.upper(), b64, b64.lower(), url, url.lower(),
                     hexen[:halva], hexen[halva:], "telemetri"}
        for namn, sni in former.items():
            with self.subTest(namn), tempfile.TemporaryDirectory() as d:
                n = self.natsparr()
                for v in (*sni, "telemetri.example", *sni):
                    _anslut(n.proxy.port, v)
                antal = 2 * len(sni) + 1
                _vanta_pa(lambda: len(n.proxy.nekade) >= antal)
                for v in sni:
                    self.assertIn(v.lower(), n.proxy.nekade, "proxyn tog emot namnet med nyckeln")
                rot = Path(d) / "pr"
                rot.mkdir()
                qbin = Path(d) / "qodo" / "node_modules" / "@qodo" / "command" / "bin" / "qodo.js"
                qbin.parent.mkdir(parents=True)
                qbin.write_text("//")

                class Proc:
                    returncode = 2

                    def communicate(self, timeout=None):
                        return b"klart", None
                ut = io.StringIO()
                with patch("sys.stdout", ut), self.assertRaises(qt.Stopp) as fel:
                    qt.kor_qodo(rot, ["a.py"], NYCKEL_SNI, run=lambda cmd, **k: Proc(), qodo_bin=qbin,
                                isolering=_IsoMedNat(Path(d) / "iso", n))
                err = io.StringIO()
                with patch("sys.stderr", err), patch("cloud.qodo_tester.kor_qodo", side_effect=fel.exception):
                    qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(rot), "--ut", str(Path(d) / "ut")],
                            env={"QODO_API_KEY": NYCKEL_SNI})
                for text in (ut.getvalue(), str(fel.exception), err.getvalue()):
                    for f in forbjudet:
                        self.assertNotIn(f, text)
                        self.assertNotIn(f.lower(), text.lower())
                    self.assertFalse(qt.innehaller_nyckel(text, NYCKEL_SNI))
                rad = f"nätspärren nekade {antal} anslutningar"
                self.assertEqual([r for r in ut.getvalue().splitlines() if "nätspärren" in r], [rad],
                                 "bara antalet loggas, inga värdnamn")
                self.assertEqual(str(fel.exception), "Qodo avslutade med kod 2; " + rad)
                self.assertNotIn(".example", ut.getvalue() + str(fel.exception) + err.getvalue())

    def test_namnen_rensas_utan_dubbletter_och_begransas(self):
        namn = (["telemetri.example", "telemetri.example", "x\x1b[31m\n::warning::falsk", "a" * 500]
                + [f"v{i}.example" for i in range(40)])
        text = ", ".join(qt.nekade_namn(namn))
        self.assertEqual(text.count("telemetri.example"), 1)
        self.assertNotRegex(text, r"[\x00-\x1f\x7f]")
        self.assertNotIn("::", text)
        self.assertNotIn("a" * (qt.MAX_NEKAT_NAMN + 1), text)
        self.assertNotIn("v39.example", text)
        self.assertIn("(+33 till)", text)
        self.assertIn("(+35 till)", ", ".join(qt.nekade_namn(namn, utelamnade=2)))

    def test_proxyn_sparar_hogst_hundra_namn_och_raknar_resten(self):
        # Qodo #562 (Medium 1, 2eecda2): listan begränsas när namnen kommer in.
        n = self.natsparr()
        for i in range(qt.MAX_SPARADE_NEKADE + 25):
            n.proxy._neka(f"v{i}.example")
        self.assertEqual(len(n.proxy.nekade), qt.MAX_SPARADE_NEKADE)
        self.assertEqual(n.proxy.utelamnade, 25)
        self.assertIn(f"(+{qt.MAX_SPARADE_NEKADE - qt.MAX_NEKADE_NAMN + 25} till)", n.nekade())
        self.assertEqual(n.antal_nekade(), qt.MAX_SPARADE_NEKADE + 25, "antalet räknar även överskottet")
        n.glom_nekade()
        self.assertEqual((n.proxy.nekade, n.proxy.utelamnade, n.nekade(), n.antal_nekade()), ([], 0, [], 0))

    def test_proxyn_stanger_anslutningar_over_taket(self):
        # Qodo #562 (Medium 1, 2eecda2): högst MAX_SAMTIDIGA_ANSLUTNINGAR hanterare åt gången; fler stängs direkt.
        proxy = qt.SniProxy({})
        self.addCleanup(proxy.stang)
        hallna = []
        for _ in range(qt.MAX_SAMTIDIGA_ANSLUTNINGAR):
            c = socket.create_connection(("127.0.0.1", proxy.port), timeout=5)
            hallna.append(c)
        self.addCleanup(lambda: [c.close() for c in hallna])
        _vanta_pa(lambda: proxy._platser._value == 0)
        self.assertEqual(proxy._platser._value, 0)
        extra = socket.create_connection(("127.0.0.1", proxy.port), timeout=5)
        extra.settimeout(5)
        self.assertEqual(extra.recv(10), b"", "anslutningen över taket stängs direkt")
        extra.close()
        _vanta_pa(lambda: "(för många samtidiga anslutningar)" in proxy.nekade)
        self.assertIn("(för många samtidiga anslutningar)", proxy.nekade)
        for c in hallna:
            c.close()
        _vanta_pa(lambda: proxy._platser._value == qt.MAX_SAMTIDIGA_ANSLUTNINGAR, 15)
        self.assertEqual(proxy._platser._value, qt.MAX_SAMTIDIGA_ANSLUTNINGAR, "platserna lämnas tillbaka")

    def test_inget_kvar_nar_provets_nekanden_glooms(self):
        n = self.natsparr()
        n.proxy.nekade.append("example.com")
        n.glom_nekade()
        self.assertEqual(n.nekade(), [])

    def test_provets_nekanden_glooms_forst_nar_provet_hollit(self):
        nat = FalskNat()
        with patch("cloud.qodo_tester.os.path.isdir", side_effect=lambda p: p == "/run/systemd/system" or _isdir(p)), \
                patch("cloud.qodo_tester.shutil.which", return_value="/usr/bin/node"), \
                tempfile.TemporaryDirectory() as d:
            iso = qt.Isolering(sh=FalskSh(), arbetsrot=Path(d) / "rot", natsparr=nat, vanta=0, miljo={})
            iso.forbered("/w/pr", "/w/q")
            self.assertEqual(nat.glomt, 1)
            nat.glomt = 0
            sh = FalskSh(lambda c: Svar(3, b"sandl\xc3\xa5dan sl\xc3\xa4pper: x") if "systemd-run" in c else None)
            iso = qt.Isolering(sh=sh, arbetsrot=Path(d) / "rot2", natsparr=nat, vanta=0, miljo={})
            with self.assertRaises(qt.Stopp):
                iso.forbered("/w/pr", "/w/q")
            self.assertEqual(nat.glomt, 0, "ett prov som inte höll behåller sina nekade namn i loggen")

    def test_provlaget_utan_nyckel_skriver_namnen_direkt(self):
        nat = FalskNat()
        nat.nekat = ("example.com",)
        with patch("cloud.qodo_tester.os.path.isdir", side_effect=lambda p: p == "/run/systemd/system" or _isdir(p)), \
                patch("cloud.qodo_tester.shutil.which", return_value="/usr/bin/node"), \
                tempfile.TemporaryDirectory() as d:
            iso = qt.Isolering(sh=FalskSh(), arbetsrot=Path(d) / "rot", natsparr=nat, vanta=0, miljo={})
            ut = io.StringIO()
            with patch("sys.stdout", ut):
                qt.sandladeprov(iso, tmp=d)
        self.assertEqual(ut.getvalue(), "nätspärren nekade: example.com\n")


def tar_av(poster):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w") as tf:
        for info, data in poster:
            tf.addfile(info, io.BytesIO(data) if data is not None else None)
    buf.seek(0)
    return buf


def post(namn, typ=tarfile.REGTYPE, data=b"", lank=""):
    i = tarfile.TarInfo(namn)
    i.type, i.size, i.linkname = typ, len(data) if typ == tarfile.REGTYPE else 0, lank
    return i, data if typ == tarfile.REGTYPE else None


class TarStrommen(unittest.TestCase):
    def test_vanliga_filer_och_symlankar_lases_utan_uppackning(self):
        strom = tar_av([post("./", tarfile.DIRTYPE), post("./tests/test_n.py", data=b"ny"), post("./a.py", data=b"x"),
                        post("./l", tarfile.SYMTYPE, lank="a.py"), post("./.git/HEAD", data=b"ref")])
        bild, data = qt.las_tar(strom, lambda n: n == "tests/test_n.py")
        self.assertEqual(set(bild), {"tests/test_n.py", "a.py", "l"})
        self.assertEqual(bild["l"], "symlink:a.py")
        self.assertEqual(data, {"tests/test_n.py": b"ny"})

    def test_allt_annat_an_vanliga_filer_stoppar(self):
        for p in (post("./f", tarfile.FIFOTYPE), post("./h", tarfile.LNKTYPE, lank="a.py"),
                  post("./c", tarfile.CHRTYPE), post("/etc/x", data=b"x"), post("../x", data=b"x"),
                  post("./ut", tarfile.SYMTYPE, lank="/proc/self/environ")):
            with self.assertRaises(qt.Stopp, msg=p[0].name):
                qt.las_tar(tar_av([post("./a.py", data=b"x"), p]), lambda n: True)

    def test_for_stora_nya_filer_nekas_innan_innehallet_lases(self):
        # Qodo #562 (Medium 2, 2eecda2): postens angivna storlek prövas innan något av innehållet läses.
        class Raknare(io.RawIOBase):
            def __init__(self, buf):
                self.buf, self.last = buf, 0

            def readable(self):
                return True

            def readinto(self, b):
                d = self.buf.read(len(b))
                self.last += len(d)
                b[:len(d)] = d
                return len(d)
        stor = b"x" * (qt.MAX_BYTE_PER_FIL * 5)
        strom = Raknare(tar_av([post("./tests/test_s.py", data=stor)]))
        with self.assertRaisesRegex(qt.Stopp, "större än"):
            qt.las_tar(strom, lambda n: True)
        self.assertLess(strom.last, qt.MAX_BYTE_PER_FIL, "innehållet lästes inte")
        # En fil som inte ska sparas (befintlig) hashas fortfarande, även om den är stor.
        bild, data = qt.las_tar(tar_av([post("./stor.bin", data=stor)]), lambda n: False)
        self.assertIn("stor.bin", bild)
        self.assertEqual(data, {})

    def test_taken_for_poster_byte_och_sparade_filer(self):
        # Qodo #562 (Medium 2 och Low 4, 2eecda2).
        poster = [post(f"./tests/test_{i}.py", data=b"x") for i in range(qt.MAX_FILER + 1)]
        with self.assertRaisesRegex(qt.Stopp, "för många testfiler"):
            qt.las_tar(tar_av(poster), lambda n: True)
        self.assertEqual(len(qt.las_tar(tar_av(poster), lambda n: False)[0]), qt.MAX_FILER + 1)
        with patch("cloud.qodo_tester.MAX_TAR_POSTER", 3):
            with self.assertRaisesRegex(qt.Stopp, "för stort"):
                qt.las_tar(tar_av(poster[:4]), lambda n: False)
        with patch("cloud.qodo_tester.MAX_TAR_BYTE", 10):
            with self.assertRaisesRegex(qt.Stopp, "för stort"):
                qt.las_tar(tar_av([post("./a.bin", data=b"x" * 11)]), lambda n: False)

    def test_en_tidig_nekning_avslutar_och_vantar_in_tar(self):
        # Qodo #562 (Medium 2, 2eecda2): stoppar läsningen tidigt stängs strömmen, tar avslutas och väntas in.
        logg = []

        class Proc:
            def __init__(self):
                self.stdout = tar_av([post("./tests/test_s.py", data=b"x" * (qt.MAX_BYTE_PER_FIL + 1))])

            def kill(self):
                logg.append("kill")

            def wait(self, timeout=None):
                logg.append("wait")
                return -9
        iso = qt.Isolering(sh=FalskSh(), popen=lambda *a, **k: Proc(), natsparr=FalskNat(), vanta=0, miljo={})
        iso.skapad = True
        with self.assertRaisesRegex(qt.Stopp, "större än"):
            iso.hemta("/x", lambda n: True)
        self.assertEqual(logg, ["kill", "wait"])


class Sokvagar(unittest.TestCase):
    def test_kontroll_och_bidi_tecken_nekas(self):
        for namn in ("tests/test_a\n.py", "tests/test_a.py\n", "tests/test_‮a.py", "tests/test_​a.py",
                     "tests/test_\x00.py", "tests/db/x\n_test.py", "tests/test_ .py"):
            self.assertFalse(qt.tillaten_testfil(namn), repr(namn))
        self.assertTrue(qt.tillaten_testfil("tests/test_å.py"))

    def test_monstren_ar_forankrade_med_Z(self):
        self.assertIn(r"\Z", qt.TESTFIL.pattern)
        self.assertIn(r"\Z", qt.NEKADE.pattern)
        self.assertIsNone(qt.TESTFIL.fullmatch("tests/test_a.py\n"))


class Loggen(unittest.TestCase):
    def test_utdata_ger_aldrig_workflow_kommandon(self):
        with patch("builtins.print") as p:
            qt.skriv_logg("::set-output name=x::y\n::add-mask::z")
        rader = [c.args[0] for c in p.call_args_list]
        token = re.fullmatch(r"::stop-commands::([0-9a-f]{32})", rader[0]).group(1)
        self.assertEqual(rader[-1], f"::{token}::")
        self.assertNotIn(token, rader[1])


class Paketet(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.bas = Path(self.tmp.name)
        os.chmod(self.bas, 0o700)
        self.ut = self.bas / "qodo-paket"
        self.paket = [("tests/test_q.py", b"def test(): pass\n"), ("cloud/test_r.py", b"x = 1\n")]

    def test_paketet_skrivs_i_en_ny_privat_katalog_och_provas_dar(self):
        with patch("cloud.qodo_tester.prova_paket", wraps=qt.prova_paket) as prov:
            qt.skriv_paket(self.ut, self.paket, NYCKEL)
        prov.assert_called_once_with(self.ut, self.paket, NYCKEL)
        self.assertEqual(oct(self.ut.stat().st_mode & 0o777), oct(0o700))
        self.assertEqual(json.loads((self.ut / "resultat.json").read_text()), ["tests/test_q.py", "cloud/test_r.py"])

    def test_en_katalog_som_redan_finns_paketeras_aldrig(self):
        self.ut.mkdir()
        (self.ut / "lacka.txt").write_text(NYCKEL)
        with self.assertRaisesRegex(qt.Stopp, "finns redan"):
            qt.skriv_paket(self.ut, self.paket, NYCKEL)
        self.assertFalse((self.ut / "resultat.json").exists())

    def test_katalogen_ovanfor_maste_vara_runnerns_och_inte_skrivbar_for_andra(self):
        os.chmod(self.bas, 0o777)
        with self.assertRaisesRegex(qt.Stopp, "skrivbar för andra"):
            qt.skriv_paket(self.ut, self.paket, NYCKEL)
        self.assertFalse(self.ut.exists())

    def test_nyckeln_i_namn_eller_innehall_paketeras_aldrig(self):
        for paket in ([("tests/test_q.py", ("k = '" + NYCKEL + "'").encode())], [(f"tests/test_{NYCKEL}.py", b"x")]):
            with self.assertRaisesRegex(qt.Stopp, "innehåller Qodo-nyckeln"):
                qt.skriv_paket(self.ut, paket, NYCKEL)
            self.assertFalse(self.ut.exists())

    def test_provet_pa_nya_katalogen_nekar_allt_annat_an_paketet(self):
        qt.skriv_paket(self.ut, self.paket, NYCKEL)
        qt.prova_paket(self.ut, self.paket, NYCKEL)
        (self.ut / "filer" / "extra.txt").write_text("x")
        with self.assertRaisesRegex(qt.Stopp, "annat än paketet"):
            qt.prova_paket(self.ut, self.paket, NYCKEL)
        (self.ut / "filer" / "extra.txt").unlink()
        (self.ut / "filer" / "tests" / "test_q.py").write_bytes(b"annat")
        with self.assertRaisesRegex(qt.Stopp, "annat än paketet"):
            qt.prova_paket(self.ut, self.paket, NYCKEL)
        (self.ut / "filer" / "tests" / "test_q.py").unlink()
        (self.ut / "filer" / "tests" / "test_q.py").symlink_to("/etc/hostname")
        with self.assertRaisesRegex(qt.Stopp, "inte är en vanlig fil"):
            qt.prova_paket(self.ut, self.paket, NYCKEL)


class Ordningen(unittest.TestCase):
    """main kor: utkatalogen finns inte medan Qodo körs; den skapas efter att kor_qodo (med stoppa) är klar."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = Path(self.tmp.name)
        os.chmod(self.d, 0o700)
        self.ut = self.d / "qodo-paket"

    def kor(self, sidoeffekt):
        with patch("cloud.qodo_tester.kor_qodo", side_effect=sidoeffekt), patch("sys.stderr"):
            return qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(self.d / "pr"), "--ut", str(self.ut)],
                           env={"QODO_API_KEY": NYCKEL})

    def test_paketet_skapas_efter_qodo(self):
        def qodo(rot, andrade, nyckel, **k):
            self.assertFalse(self.ut.exists(), "utkatalogen finns inte medan Qodo körs")
            self.assertNotIn("isolering", k, "huvudprogrammet kör alltid med den riktiga isoleringen")
            return ["tests/test_q.py"], [("tests/test_q.py", b"q")]
        with patch("cloud.qodo_tester.skriv_paket", wraps=qt.skriv_paket) as skriv:
            self.assertEqual(self.kor(qodo), 0)
        skriv.assert_called_once_with(str(self.ut), [("tests/test_q.py", b"q")], NYCKEL)
        self.assertEqual((self.ut / "filer" / "tests" / "test_q.py").read_text(), "q")

    def test_en_process_som_skriver_i_utkatalogen_under_korningen_ger_ingen_uppladdning(self):
        def qodo(rot, andrade, nyckel, **k):
            self.ut.mkdir()
            (self.ut / "nyckel.txt").write_text(NYCKEL)
            return ["tests/test_q.py"], [("tests/test_q.py", b"q")]
        self.assertEqual(self.kor(qodo), 1)
        self.assertEqual(sorted(p.name for p in self.ut.iterdir()), ["nyckel.txt"])

    def test_kor_qodo_stoppar_och_stanger_natet_innan_nagot_hamtas(self):
        src = Path(qt.__file__).read_text(encoding="utf-8")
        kropp = src[src.index("def kor_qodo("):src.index("def skriv_logg(")]
        self.assertLess(kropp.index("iso.stoppa()"), kropp.index("iso.hemta("))
        self.assertLess(kropp.index("iso.stang_natet()"), kropp.index("iso.hemta("))
        self.assertRegex(kropp, r"finally:\n\s+#[^\n]*\n\s+try:\n\s+iso\.stoppa\(\)\n\s+finally:\n\s+iso\.stang_natet\(\)")
        self.assertNotIn("killpg", src)
        self.assertNotIn('"cp", "-a", "--", str(arbete)', src, "resultatet kopieras aldrig av root")


class Arbetsflodet(unittest.TestCase):
    text = (ROOT / ".github" / "workflows" / "zeus-qodo-tester.yml").read_text(encoding="utf-8")

    def steg(self):
        testa = re.split(r"\n  (?:plats|testa|publicera|slapp):\n", self.text)[2]
        return re.split(r"\n      - ", testa)[1:]

    def test_bara_den_nya_paketkatalogen_laddas_upp_direkt_efter_qodo_steget(self):
        steg = self.steg()
        kor = [i for i, s in enumerate(steg) if "qodo_tester.py kor" in s]
        upp = [i for i, s in enumerate(steg) if "actions/upload-artifact@" in s]
        self.assertEqual(len(kor), 1)
        self.assertEqual(upp, [kor[0] + 1])
        ut = re.search(r'--ut "\$RUNNER_TEMP/([^"]+)"', steg[kor[0]]).group(1)
        self.assertEqual(ut, "qodo-paket")
        self.assertIn("path: ${{ runner.temp }}/" + ut + "\n", steg[upp[0]] + "\n")
        kod = "\n".join(r for r in self.text.splitlines() if not r.lstrip().startswith("#"))
        self.assertEqual(kod.count(ut), 2)

    def test_runnern_ar_last_och_actions_pa_sha(self):
        self.assertEqual(re.findall(r"runs-on: (\S+)", self.text), ["ubuntu-24.04"] * 4)
        for u in re.findall(r"uses: (\S+)", self.text):
            self.assertRegex(u, r"@[0-9a-f]{40}$")

    def test_dokumentationen_lovar_aldrig_att_nyckeln_inte_kan_komma_ut(self):
        for fil in (".github/workflows/zeus-qodo-tester.yml", "cloud/qodo_tester.py", "docs/specs/MODELLROLLER.md"):
            text = (ROOT / fil).read_text(encoding="utf-8").lower()
            self.assertNotRegex(text, r"kan (inte|aldrig) (få|skicka|läsa|nå) ut nyckeln|kan inte få ut nyckeln", fil)
        self.assertIn("skyddsnät", self.text)


def _paket():
    for p in (os.environ.get("ZEUS_QODO_PAKET"), ROOT / "cloud" / "qodo" / "node_modules" / "@qodo" / "command"):
        if p and (Path(p) / "dist" / "mcp" / "builtinTools" / "filesystemServerEnhanced.js").is_file():
            return Path(p)
    return None


@unittest.skipUnless(_paket() and shutil.which("node"), "Qodos filverktyg: kräver det installerade paketet och node")
class QodosFilverktyg(unittest.TestCase):
    """Qodo Command 0.36 (dist/mcp/builtinTools/filesystemServerEnhanced.js): verktyget godtar bara sökvägar inom
    arbetskatalogen, efter att symlänkar lösts upp. Obs: bin/qodo.js kör det paketerade dist/cli.js; provet gäller
    källmodulen i samma paket."""

    def test_proc_och_symlank_utanfor_nekas(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "inne.txt").write_text("ok")
            (Path(d) / "lank").symlink_to("/proc/self/environ")
            js = (f"import {{ FilesystemServerEnhanced }} from {json.dumps(str(_paket() / 'dist/mcp/builtinTools/filesystemServerEnhanced.js'))};\n"
                  "const fs = new FilesystemServerEnhanced([process.cwd()]);\n"
                  "const ut = {};\n"
                  "for (const p of ['/proc/self/environ', 'lank', '../x', '/etc/passwd', 'inne.txt']) {\n"
                  "  try { fs.validatePath(p); ut[p] = 'tillåten'; } catch (e) { ut[p] = 'nekad'; }\n"
                  "}\n"
                  "console.log(JSON.stringify(ut));\n")
            r = subprocess.run(["node", "--input-type=module", "-e", js], cwd=d, capture_output=True, text=True, timeout=60)
            self.assertEqual(r.returncode, 0, r.stderr[-2000:])
            ut = json.loads(r.stdout.strip().splitlines()[-1])
        self.assertEqual(ut, {"/proc/self/environ": "nekad", "lank": "nekad", "../x": "nekad", "/etc/passwd": "nekad",
                              "inne.txt": "tillåten"})

    def test_tools_filesystem_ar_klientens_kod_och_skalservern_finns_kvar(self):
        """Hur --tools=filesystem kopplas i klientens egen kod (available_tools, ServerRegistry, MCPManager). Flaggorna
        är ingen spärr: de styr bara vad klienten annonserar och skickar till Qodos server, och skal-servern är
        fortfarande registrerad (id "shell"). NoExecPaths begränsar OS-exekvering; tillåten Node kan fortfarande tolka PR-JavaScript (se Isolering)."""
        d = _paket() / "dist"
        init = (d / "core" / "initialization.js").read_text(encoding="utf-8")
        self.assertIn("command.permissions = permissionsFlag", init)
        self.assertIn("command.available_tools = authorizedTools", init)
        ctx = (d / "utils" / "sessionContext.js").read_text(encoding="utf-8")
        self.assertIn("this.availableTools = command.available_tools", ctx)
        reg = (d / "mcp" / "serversRegistry.js").read_text(encoding="utf-8")
        alla = reg[reg.index("    getAllServers() {"):]
        alla = alla[:alla.index("\n    getServer(id)")]
        self.assertIn("availableServers = sessionAvailableTools.map((tool) => tool.split('.')[0])", alla)
        self.assertIn("return availableServers.includes(server.id);", alla)
        self.assertIn('id: "shell"', (d / "mcp" / "builtinServers.js").read_text(encoding="utf-8"))
        mcp = (d / "mcp" / "MCPManager.js").read_text(encoding="utf-8")
        start = mcp[mcp.index("async initializeServers()"):][:300]
        self.assertIn("this.serverRegistry.getAllServers()", start)
        call = mcp[mcp.index("async callTool(clientId, name, args)"):]
        call = call[:call.index("\n    }\n")]
        self.assertIn("this.getTool(clientId, name)", call)
        self.assertIn("return this.getAllTools()", mcp[mcp.index("getTool(clientId, toolName)"):][:200])
        self.assertIn("this.tools.set(config.id, toolsResult.tools)", mcp, "verktyg finns bara för startade servrar")


@unittest.skipUnless(os.environ.get("ZEUS_ISOLERINGSPROV") == "1" and hasattr(os, "geteuid") and os.geteuid() == 0
                     and all(shutil.which(b) for b in ("useradd", "sudo", "pgrep", "pkill", "nft", "tar")),
                     "riktigt isoleringsprov: kräver ZEUS_ISOLERINGSPROV=1, root, useradd, sudo, pgrep, nft och tar")
class RiktigIsolering(unittest.TestCase):
    def setUp(self):
        self.anvandare = "zq" + uuid.uuid4().hex[:8]
        subprocess.run(["useradd", "--system", "--user-group", "--no-create-home", "--shell", "/usr/sbin/nologin",
                        self.anvandare], check=True)
        self.addCleanup(subprocess.run, ["userdel", self.anvandare], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.bas = Path(tmp.name)
        os.chmod(self.bas, 0o755)

    def som(self, kod, *argv, **kw):
        return subprocess.run(["sudo", "-n", "-u", self.anvandare, "--", sys.executable, "-c", kod, *argv],
                              capture_output=True, text=True, timeout=60, **kw)

    def test_natsparren_slapper_bara_vitlistade_namn(self):
        mottaget = []
        srv = socket.socket()
        srv.bind(("127.0.0.1", 0))
        srv.listen()
        self.addCleanup(srv.close)

        def ta_emot():
            while True:
                try:
                    c, _ = srv.accept()
                except OSError:
                    return
                mottaget.append(qt._sni(c.recv(65536)))
                c.close()
        threading.Thread(target=ta_emot, daemon=True).start()
        hosts = self.bas / "hosts"
        hosts.write_text("")
        n = qt.Natsparr(anvandare=self.anvandare, vardar=("zeus-prov.test",), uppslag=lambda namn: srv.getsockname(),
                        tabell="zq_" + self.anvandare, hosts=str(hosts))
        n.starta()
        self.addCleanup(n.stoppa)
        self.assertIn("zeus-prov.test", hosts.read_text())
        kod = r"""
import socket, ssl, sys, json
ut = {}
def tls(namn):
    try:
        s = socket.create_connection(('203.0.113.7', 443), timeout=4)
        ctx = ssl.create_default_context()
        try:
            ctx.wrap_socket(s, server_hostname=namn).close()
        except (ssl.SSLError, OSError):
            pass
        return 'ansluten'
    except OSError as e:
        return 'nekad'
ut['tls_tillaten'] = tls('zeus-prov.test')
ut['tls_annan'] = tls('annan.example')
for namn, adr in (('tcp53', ('1.1.1.1', 53)), ('tcp53_lokal', ('127.0.0.53', 53)), ('tcp80', ('1.1.1.1', 80)),
                  ('tcp_lokal', ('127.0.0.1', 22))):
    try:
        socket.create_connection(adr, timeout=4); ut[namn] = 'öppen'
    except OSError:
        ut[namn] = 'nekad'
for namn, adr in (('udp53', ('127.0.0.53', 53)), ('udp53_ute', ('8.8.8.8', 53))):
    try:
        u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.sendto(b'x', adr); ut[namn] = 'skickad'
    except OSError:
        ut[namn] = 'nekad'
try:
    v = socket.socket(socket.AF_INET6, socket.SOCK_STREAM); v.settimeout(4); v.connect(('2606:4700:4700::1111', 443)); ut['v6'] = 'öppen'
except OSError:
    ut['v6'] = 'nekad'
print(json.dumps(ut))
"""
        r = self.som(kod)
        ut = json.loads(r.stdout.strip().splitlines()[-1])
        for k in ("tcp53", "tcp53_lokal", "tcp80", "tcp_lokal", "udp53", "udp53_ute", "v6"):
            self.assertEqual(ut[k], "nekad", k)
        time.sleep(0.3)
        self.assertEqual(mottaget, ["zeus-prov.test"], "bara det vitlistade namnet når fram")
        self.assertIn("annan.example", n.proxy.nekade)

    def test_frikopplad_process_dodas_och_resultatet_hamtas_som_tar(self):
        arbete = self.bas / "pr"
        (arbete / "tests").mkdir(parents=True)
        (arbete / "tests" / "test_finns.py").write_text("x")
        subprocess.run(["chown", "-R", f"{self.anvandare}:{self.anvandare}", str(arbete)], check=True)
        privat = self.bas / "privat"
        privat.mkdir(mode=0o700)
        mal = privat / "qodo-paket"
        skript = ("import os, time, sys\n"
                  "if os.fork(): sys.exit(0)\n"
                  "os.setsid()\n"
                  "if os.fork(): sys.exit(0)\n"
                  "open('tests/test_ny.py', 'w').write('def test(): pass\\n')\n"
                  "while True:\n"
                  "    try:\n"
                  "        os.makedirs(sys.argv[1])\n"
                  "    except OSError:\n"
                  "        pass\n"
                  "    time.sleep(0.05)\n")
        r = subprocess.run(["sudo", "-n", "-u", self.anvandare, "--", sys.executable, "-c", skript, str(mal)], cwd=arbete,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
        self.assertEqual(r.returncode, 0)
        time.sleep(0.5)
        self.assertEqual(subprocess.run(["pgrep", "-u", self.anvandare], stdout=subprocess.DEVNULL).returncode, 0)
        iso = qt.Isolering(anvandare=self.anvandare, arbetsrot=self.bas / "arbetsrot", vanta=0.1, natsparr=FalskNat())
        iso.skapad = True
        iso.stoppa()
        for f in ("-u", "-U"):
            self.assertEqual(subprocess.run(["pgrep", f, self.anvandare], stdout=subprocess.DEVNULL).returncode, 1)
        self.assertFalse(mal.exists(), "användaren kan inte skriva i runnerns kataloger")
        bild, data = iso.hemta(arbete, lambda n: n == "tests/test_ny.py")
        self.assertEqual(set(bild), {"tests/test_finns.py", "tests/test_ny.py"})
        self.assertEqual(data, {"tests/test_ny.py": b"def test(): pass\n"})
        os.mkfifo(arbete / "tests" / "test_fifo.py")
        subprocess.run(["chown", self.anvandare, str(arbete / "tests" / "test_fifo.py")], check=True)
        with self.assertRaisesRegex(qt.Stopp, "otillåten post|inte är en vanlig fil"):
            iso.hemta(arbete, lambda n: True)
        qt.skriv_paket(mal, qt.prova_testfiler([("tests/test_ny.py", data["tests/test_ny.py"])]), NYCKEL)
        qt.prova_paket(mal, [("tests/test_ny.py", b"def test(): pass\n")], NYCKEL)


if __name__ == "__main__":
    unittest.main()
