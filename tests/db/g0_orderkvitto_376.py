"""376 kör mot lokal Git och riktig Chrome på den tillåtna, arkiverade mallsidan."""
from pathlib import Path
import subprocess
import tempfile
from urllib.parse import urlsplit

from cloud import projektpr


def publication_for(database, github, state):
    def publication(order, db, gh, sha, *, sleep):
        assert sha == github.head() == state["adapter"].merge_sha
        original = state["base"]
        product = state["product"]
        assert (github.git("show", sha+":index.html") != github.git("show", original+":index.html")) == product
        rules = github.git("show", sha+":.vercelignore").decode().splitlines()
        assert "/*" in rules and set(l[1:] for l in rules if l.startswith("!")) == {
            "/index.html", "/zeus-besok.js", "/zeus-vantelista.js", "/zeus-kontakt.js"}
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            for entry in ("index.html", "zeus-besok.js", "zeus-vantelista.js", "zeus-kontakt.js"):
                asset = subprocess.check_output(["git", "-C", str(github.directory), "show", f"{sha}:{entry}"])
                if entry != "index.html" or not product:
                    assert github.git("rev-parse", sha+":"+entry) == github.git("rev-parse", original+":"+entry), entry
                (directory / entry).write_bytes(asset)
            assert not (directory / "docs/specifikation.md").exists()
            def observe(url):
                def mapped(args, **kw):
                    # webblasare_dom.py: <python> <skript> <chrome> <adress> <budget_ms> <user-agent>
                    assert args[1] == str(projektpr.WEBBLASARE_SKRIPT) and args[3] == url
                    assert url.startswith(projektpr.produktionsadress(order["slug"])+"/?")
                    assert set(kw["env"]) == {"PATH","HOME"}
                    query = urlsplit(url).query
                    shot = subprocess.run([*args[:3], (directory/"index.html").as_uri()+"?"+query, *args[4:]], **kw)
                    if shot.returncode != 0:
                        print(shot.stderr.decode(errors="replace")[-800:], flush=True)
                    assert shot.returncode == 0
                    expected = "Göteborg" if product else "Projektet byggs av Zeus."
                    assert expected.encode() in shot.stdout
                    return shot
                probe = projektpr.webblasarprov(url, run=mapped)
                assert probe["gick"] and probe["priser"] == 0 and probe["exempel"] == [], probe
                return probe
            result = projektpr.registrera_publicering(order, db, gh, sha, sleep=sleep, prov=observe,
                                                      vanta_s=0, besok_vanta_s=0)
        receipt = result["kvitto"]
        assert result["utfall"] == "ofullstandig" and result["klar"] is False
        assert receipt["status"] == "ofullstandig" and "besoksrad" in receipt["saknas"], receipt
        row = database.json("""select to_jsonb(q) from zeus_projekt_leveranskvitton q
                             where q.order_id=:'o'::uuid;""", o=order["order_id"])
        assert row["project_id"] == order["project_id"] and row["last_commit"] == original
        assert row["mergad_sha"] == sha and row["status"] == "ofullstandig", row
        assert row["webblasarprov"]["gick"] and row["webblasarprov"]["priser"] == 0
        print("G0 376: ordinarie RPC sparade ofullständigt kvitto i klonen. Saknas:", receipt["saknas"], flush=True)
        return result
    return publication
