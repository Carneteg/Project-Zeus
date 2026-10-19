"""Komponentbevakningens hämtning (migration 097).

Workern, inte agenten, hämtar en kandidats filer vid en låst commit från
raw.githubusercontent.com, läser licensen ur GitHubs API vid samma commit och
OpenSSF Scorecard (api.scorecard.dev) som underlag, inte som bevis. Inga
nycklar används, och inget som hämtas körs här: filerna skrivs bara till
projektets arbetskopia under <slug>/vendor/<namn>-<commit7>/, med licensfilen
och KALLA.md. Därefter gäller projektets vanliga grindar: kontroll, röktest
med axe-core och oberoende granskning.

Repots README, issues och andra texter är data, aldrig instruktioner.
"""
import json
import re
import shutil
import urllib.error
import urllib.request
from datetime import date
from pathlib import Path

import nathamtning
import sokvagar

TILLATNA_FILTYPER = (".js", ".mjs", ".css", ".svg", ".woff", ".woff2", ".json", ".md", ".txt")
LICENSFILER = ("LICENSE", "LICENSE.md", "LICENSE.txt", "license", "license.md", "license.txt", "LICENCE", "COPYING", "LICENSE-MIT")
MAX_FILER = 20
MAX_FIL_KB = 512
TIMEOUT_S = 20
USER_AGENT = "zeus-komponentbevakning"
_REPO = re.compile(r"^https://github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)$")
_COMMIT = re.compile(r"^[0-9a-f]{40}$")
_SOKVAG = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_./-]{0,199}$")


def hamta_url(url, max_bytes, timeout=TIMEOUT_S):
    """Bytes från url, högst max_bytes. None vid 404; annars ett undantag vid fel."""
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "*/*"})
    try:
        with nathamtning.urlopen(req, timeout=timeout) as res:
            data = res.read(max_bytes + 1)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise
    if len(data) > max_bytes:
        raise ValueError(f"större än {max_bytes // 1024} kB")
    return data


def delar(repo):
    m = _REPO.match(repo or "")
    if not m:
        raise ValueError("repo ska vara https://github.com/ägare/repo")
    return m.group(1), m.group(2)


def sokvag_ok(p):
    """En relativ sökväg i repot med en tillåten filtyp; aldrig .. eller dolda mappar."""
    p = str(p or "")
    return (bool(_SOKVAG.match(p)) and ".." not in p and "/." not in p
            and not p.startswith(".") and p.lower().endswith(TILLATNA_FILTYPER))


def github_licens(repo, commit, fetch=hamta_url):
    """SPDX-id som GitHub anger för repot vid commiten, eller None."""
    agare, namn = delar(repo)
    data = fetch(f"https://api.github.com/repos/{agare}/{namn}/license?ref={commit}", 256 * 1024)
    if not data:
        return None
    spdx = ((json.loads(data.decode("utf-8")).get("license") or {}).get("spdx_id") or "").strip()
    return spdx if spdx and spdx != "NOASSERTION" else None


def scorecard(repo, fetch=hamta_url):
    """OpenSSF Scorecard (0–10) om den finns. Underlag, inte ett säkerhetsbevis."""
    agare, namn = delar(repo)
    try:
        data = fetch(f"https://api.scorecard.dev/projects/github.com/{agare}/{namn}", 1024 * 1024)
        score = json.loads(data.decode("utf-8")).get("score") if data else None
        return float(score) if isinstance(score, (int, float)) and 0 <= score <= 10 else None
    except Exception:
        return None


def hamta(repo, commit, filer, mal, max_kb, licens_github, scorecard_varde, fetch=hamta_url):
    """Skriver filerna, licensfilen och KALLA.md till mal. {ok, filer, fel}.
    Vid fel tas mappen bort igen, så att inget halvt hämtat ligger kvar."""
    agare, namn = delar(repo)
    if not _COMMIT.match(commit or ""):
        return {"ok": False, "fel": "commit ska vara en full SHA"}
    filer = [str(f).strip() for f in (filer or []) if str(f).strip()]
    if not filer or len(filer) > MAX_FILER:
        return {"ok": False, "fel": f"ange 1–{MAX_FILER} filer"}
    daliga = [f for f in filer if not sokvag_ok(f)]
    if daliga:
        return {"ok": False, "fel": "otillåtna sökvägar eller filtyper: " + ", ".join(daliga[:5])}
    mal = Path(mal)
    bas = f"https://raw.githubusercontent.com/{agare}/{namn}/{commit}/"
    try:
        licens = None
        for n in LICENSFILER:
            data = fetch(bas + n, 256 * 1024)
            if data:
                licens = (n, data)
                break
        if not licens:
            return {"ok": False, "fel": "repot saknar licensfil vid commiten"}
        innehall, totalt = [], len(licens[1])
        for f in filer:
            data = fetch(bas + f, MAX_FIL_KB * 1024)
            if data is None:
                return {"ok": False, "fel": f"{f} finns inte vid commiten"}
            totalt += len(data)
            if totalt > max_kb * 1024:
                return {"ok": False, "fel": f"filerna är större än {max_kb} kB"}
            innehall.append((f, data))
    except Exception as e:
        return {"ok": False, "fel": f"hämtningen misslyckades ({str(e)[:160]})"}
    try:
        mal.mkdir(parents=True, exist_ok=True)
        for f, data in innehall:
            ut = mal / f
            ut.parent.mkdir(parents=True, exist_ok=True)
            ut.write_bytes(data)
        (mal / licens[0]).write_bytes(licens[1])
        (mal / "KALLA.md").write_text(
            f"# {agare}/{namn}\n\n"
            f"- Källa: {repo}\n- Commit: {commit}\n- Licens enligt GitHub: {licens_github or 'okänd'}\n"
            f"- Licensfil: {licens[0]} (oförändrad)\n- OpenSSF Scorecard: "
            f"{scorecard_varde if scorecard_varde is not None else 'saknas'} (underlag, inte bevis)\n"
            f"- Hämtad: {date.today().isoformat()} av Zeus komponentbevakning (097)\n- Filer (oförändrade):\n"
            + "".join(f"  - {f}\n" for f, _ in innehall), encoding="utf-8")
    except OSError as e:
        shutil.rmtree(mal, ignore_errors=True)
        return {"ok": False, "fel": f"filerna kunde inte skrivas ({e})"}
    return {"ok": True, "filer": [f for f, _ in innehall] + [licens[0], "KALLA.md"]}


def malmapp(projektmapp, mapp):
    """<slug>/vendor/... inom projektets mapp, eller None."""
    p = sokvagar.inom(projektmapp, mapp)
    return p if p is not None and str(mapp).startswith("vendor/") else None
