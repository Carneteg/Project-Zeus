"""Förhandsvisning hos Vercel för Zeus egna grenar zeus/* (alternativ A, Tobias 2026-11-05).

Självbygget och byggena committar som GitHub-appen zeus-byggare, som inte har något konto i Vercel-teamet.
Vercels Git-integration blockerar därför förhandsbygget ("GitHub couldn't verify an account for the commit").
Git-deployen är avstängd för zeus/* i vercel.json under admin/, ship/ och sites-admin/. I stället deployar
.github/workflows/zeus-forhandsvisning.yml PR:ens källa med Vercel CLI och en team-token.

Workflowet (pull_request_target) och skriptet kommer alltid från main, aldrig från PR:en:
  valj    listar filerna PR:en ändrar (git diff bas...head), väljer projekten vars rot berörs, packar exakt
          head-SHA:n med git archive till en egen mapp utan .git och nekar konfigurationsfiler som Vercel CLI
          skulle köra lokalt (vercel.ts och liknande). Ingen token.
  deploy  det enda steget med VERCEL_TOKEN. Först läses varje projekts metadata hos Vercel (aldrig värden):
          en miljövariabel för Preview eller ett saknat skydd för Preview nekar hela steget innan något deployas.
          Sedan en förhandsdeploy per projekt (aldrig produktion): Vercel CLI laddar
          upp källan och Vercel bygger på sin sida. Ingen vercel build, ingen --prebuilt, inga npm-skript.
          Saknas token avslutas steget grönt med en notis.
  status  en commit-status per projekt på exakt head-SHA:n med GITHUB_TOKEN. Samma kontext ersätter den
          förra statusen, så det blir aldrig dubbletter.

Docs: docs/cloud/VERCEL-FORHANDSVISNING.md.
"""
import argparse
import io
import json
import os
import re
import subprocess
import sys
import tarfile
import urllib.error
import urllib.request
from pathlib import Path


TEAM_ID = "team_PuWBYrjpPCi6WVCNAvUazNJY"
# rotmapp -> (Vercel-projekt, projekt-ID). ID:na är inte hemliga.
PROJEKT = {
    "admin": ("project-zeus-admin", "prj_RcrqHKbkYNO6aLwFbikwpsLc7Rnq"),
    "ship": ("project-zeus-ship", "prj_EXlQwaTo2FJUcNgmk2RdgR22TjQg"),
    "sites-admin": ("project-zeus-sites-admin", "prj_1bGqftFADWn2VyXhlhGSPTvPK3HX"),
}
# Vercel CLI kompilerar och kör vercel.ts/.mts/.js/.mjs/.cjs lokalt för att läsa konfigurationen.
# Det vore kod från PR:en på runnern, så sådana filer nekas. now.json är föråldrad och nekas också.
NEKADE_KONFIG = frozenset({
    "vercel.ts", "vercel.mts", "vercel.js", "vercel.mjs", "vercel.cjs", "now.json",
})
# Vercel läser konfigurationen bara i mappen som deployas (repots rot, --cwd) och i projektets rotmapp
# (rootDirectory: admin/, ship/, sites-admin/). En vercel.ts djupare ner, t.ex. supabase/functions/_shared/,
# är vanlig kod som Vercel CLI aldrig kör, så den nekas inte.
# Spärren förutsätter att varje projekts rootDirectory hos Vercel är exakt mappen här. kontrollera_projekt
# läser rootDirectory före varje deploy och nekar om den har ändrats.
KONFIG_MAPPAR = frozenset({"", *PROJEKT})
# Namn som Vercel CLI läser i en konfigurationsmapp. Är något av dem, eller en rotmapp i PROJEKT, en symbolisk
# länk kan PR:en peka om konfigurationen till en mapp som spärren aldrig granskar, så länken nekas.
LASTA_NAMN = NEKADE_KONFIG | {"vercel.json", ".vercelignore", ".vercel"}
SHA = re.compile(r"[0-9a-f]{40}")
# Bara ett led efter zeus/, så att grenen matchar mönstret "zeus/*" i vercel.json (minimatch: * täcker inte /).
GREN = re.compile(r"zeus/[A-Za-z0-9._-]+")
# tarfile.extractall(filter="data") har kända brister före de här patchversionerna (CVE-2025-4517 m.fl.).
TARFILE_SAKER = {(3, 9): 23, (3, 10): 18, (3, 11): 13, (3, 12): 11, (3, 13): 4}
PR_NR = re.compile(r"[1-9][0-9]{0,6}")
URL = re.compile(r"https://[a-z0-9][a-z0-9.-]*\.vercel\.app")
STATUS_KONTEXT = "Vercel-förhandsvisning / {namn}"
VERCEL_API = "https://api.vercel.com"
# deploymentType-värden i ssoProtection/passwordProtection som skyddar förhandsadresserna.
SKYDD_FOR_PREVIEW = frozenset({"preview", "all", "prod_deployment_urls_and_all_previews", "all_except_custom_domains"})
ENV_NAMN = re.compile(r"[A-Za-z_][A-Za-z0-9_]{0,255}")
TIDSGRANS = 900


class Nekad(Exception):
    """PR:ens källa eller indata går inte att förhandsvisa säkert."""


def _sha(value, namn):
    if not SHA.fullmatch(value or ""):
        raise Nekad(f"{namn} är inte en hel SHA")
    return value


def _gren(value):
    if not GREN.fullmatch(value or ""):
        raise Nekad("bara grenar zeus/<namn> utan fler snedstreck förhandsvisas")
    return value


def tarfile_sakert(version=None):
    """Sant om Pythons tarfile-filter har säkerhetsrättelserna från juni 2025."""
    major, minor, micro = (version or sys.version_info)[:3]
    if (major, minor) in TARFILE_SAKER:
        return micro >= TARFILE_SAKER[(major, minor)]
    return (major, minor) > max(TARFILE_SAKER)


def berorda_rotar(filer):
    """Rotmapparna (i PROJEKT) som någon av filerna ligger under, eller som själva ändras (t.ex. blir en länk)."""
    return sorted({rot for rot in PROJEKT for f in filer if f == rot or f.startswith(rot + "/")})


def andrade_filer(repo, bas, head):
    ut = subprocess.run(
        ["git", "-C", str(repo), "diff", "--name-only", "-z", f"{_sha(bas, 'bas')}...{_sha(head, 'head')}"],
        check=True, capture_output=True,
    ).stdout
    return [p for p in ut.decode("utf-8", "surrogateescape").split("\0") if p]


def exportera(repo, head, ut):
    """Exakt head-SHA:ns filer i en tom mapp, utan .git (ingen git-metadata följer med till Vercel)."""
    if not tarfile_sakert():
        raise Nekad(f"Python {sys.version.split()[0]} har inte tarfile-rättelserna")
    ut = Path(ut)
    ut.mkdir(parents=True, exist_ok=False)
    tar = subprocess.run(
        ["git", "-C", str(repo), "archive", "--format=tar", _sha(head, "head")],
        check=True, capture_output=True,
    ).stdout
    try:
        with tarfile.open(fileobj=io.BytesIO(tar)) as arkiv:
            arkiv.extractall(ut, filter="data")
    except (tarfile.AbsoluteLinkError, tarfile.FilterError) as fel:
        raise Nekad(f"källan har en länk eller sökväg som inte får packas upp: {fel}") from fel
    return ut


def kontrollera_kalla(kalla):
    """Nekar filer som Vercel CLI skulle köra eller läsa som länk lokalt."""
    kalla = Path(kalla)
    fel = []
    for rot in sorted(PROJEKT):
        if (kalla / rot).is_symlink():
            fel.append(f"{rot}: en projektrot får inte vara en symbolisk länk")
    for sokvag in sorted(kalla.rglob("*")):
        rel = sokvag.relative_to(kalla).as_posix()
        mapp = sokvag.parent.relative_to(kalla).as_posix()
        mapp = "" if mapp == "." else mapp
        # Skiftläget jämförs inte, så att VERCEL.TS i en rotmapp också nekas.
        if mapp in KONFIG_MAPPAR and sokvag.is_symlink() and sokvag.name.lower() in LASTA_NAMN:
            fel.append(f"{rel}: en konfigurationsfil får inte vara en symbolisk länk")
        elif mapp in KONFIG_MAPPAR and sokvag.name.lower() in NEKADE_KONFIG:
            fel.append(f"{rel}: Vercel CLI skulle köra eller läsa den lokalt")
        elif sokvag.name == ".vercel":
            fel.append(f"{rel}: en .vercel-mapp hör inte hemma i repot")
    if fel:
        raise Nekad("; ".join(fel))


def deploy_kommando(cli, kalla, head, pr):
    kommando = [
        str(cli), "deploy", "--yes", "--environment=preview", "--archive=tgz", "--cwd", str(kalla),
        "--meta", f"zeusHeadSha={_sha(head, 'head')}", "--meta", f"zeusPr={pr}",
    ]
    return aldrig_produktion(kommando)


def aldrig_produktion(kommando):
    """Aldrig produktion. Spärren ligger i skriptet också, inte bara i proven."""
    if any(a == "--prod" or a.startswith("--prod=") or "production" in a for a in kommando):
        raise Nekad("en förhandsvisning får aldrig vara en produktionsdeploy")
    return kommando


def _hamta_json(url, token):
    """GET mot Vercels API. Allt utom HTTP 200 med ett JSON-objekt blir Nekad, så kontrollen aldrig blir grön av misstag."""
    begaran = urllib.request.Request(url, method="GET", headers={"Accept": "application/json"})
    # Token följer aldrig med vid en omdirigering.
    begaran.add_unredirected_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(begaran, timeout=30) as svar:
            if svar.status != 200:
                raise Nekad(f"Vercels API gav HTTP {svar.status}")
            data = json.loads(svar.read().decode("utf-8"))
    except urllib.error.HTTPError as fel:
        raise Nekad(f"Vercels API gav HTTP {fel.code}") from None
    except (urllib.error.URLError, OSError, ValueError) as fel:
        raise Nekad(f"Vercels API svarade inte: {type(fel).__name__}") from None
    if not isinstance(data, dict):
        raise Nekad("Vercels API gav ett oväntat svar")
    return data


def env_url(projekt_id):
    # Bara metadata: ingen decrypt-parameter, och fältet value läses aldrig.
    return f"{VERCEL_API}/v10/projects/{projekt_id}/env?teamId={TEAM_ID}"


def projekt_url(projekt_id):
    return f"{VERCEL_API}/v9/projects/{projekt_id}?teamId={TEAM_ID}"


def _env_namn(env):
    namn = env.get("key") if isinstance(env, dict) else None
    return namn if isinstance(namn, str) and ENV_NAMN.fullmatch(namn) else "<namn som inte kan visas>"


def preview_variabler(envs):
    """Namnen på variabler som når Preview: target preview, eller bundna till en egen miljö (custom environment).

    En egen miljö kan vara av preview-typ. Typen syns inte i env-listan, så varje bindning nekas (stängt läge).
    """
    trafade = []
    for env in envs:
        if not isinstance(env, dict):
            raise Nekad("Vercels env-lista har en oväntad post")
        target = env.get("target")
        if isinstance(target, str):
            target = [target]
        if target is None:
            target = []
        if not isinstance(target, list):
            raise Nekad(f"{_env_namn(env)}: oväntat target")
        egna = env.get("customEnvironmentIds") or []
        if "preview" in target or egna:
            trafade.append(_env_namn(env))
    return trafade


def preview_skyddat(projekt):
    """Sant om Vercel Authentication (ssoProtection) eller lösenordsskydd täcker förhandsadresserna."""
    for falt in ("ssoProtection", "passwordProtection"):
        skydd = projekt.get(falt)
        if isinstance(skydd, dict) and skydd.get("deploymentType") in SKYDD_FOR_PREVIEW:
            return True
    return False


def kontrollera_projekt(rot, token, hamta=_hamta_json):
    """Nekar ett projekt som har miljövariabler för Preview eller saknar Deployment Protection för Preview."""
    namn, projekt_id = PROJEKT[rot]
    lista = hamta(env_url(projekt_id), token)
    envs = lista.get("envs")
    if not isinstance(envs, list):
        raise Nekad(f"{namn}: Vercels env-lista saknas i svaret")
    if (lista.get("pagination") or {}).get("next") is not None:
        raise Nekad(f"{namn}: env-listan har fler sidor än en, så den kan inte kontrolleras helt")
    trafade = preview_variabler(envs)
    if trafade:
        raise Nekad(f"{namn}: miljövariabler når Preview: {', '.join(sorted(trafade))}. "
                    "Se docs/cloud/VERCEL-FORHANDSVISNING.md")
    projekt = hamta(projekt_url(projekt_id), token)
    if projekt.get("id") != projekt_id:
        raise Nekad(f"{namn}: Vercel svarade med ett annat projekt")
    if projekt.get("rootDirectory") != rot:
        raise Nekad(f"{namn}: rootDirectory hos Vercel är inte {rot}, så spärren mot vercel.ts gäller inte. "
                    "Se docs/cloud/VERCEL-FORHANDSVISNING.md")
    if not preview_skyddat(projekt):
        raise Nekad(f"{namn}: Deployment Protection saknas för Preview. Se docs/cloud/VERCEL-FORHANDSVISNING.md")


def _skriv_utdata(namn, varde):
    fil = os.environ.get("GITHUB_OUTPUT")
    if fil:
        with open(fil, "a", encoding="utf-8") as f:
            f.write(f"{namn}={varde}\n")


def _sammanfattning(text):
    fil = os.environ.get("GITHUB_STEP_SUMMARY")
    if fil:
        with open(fil, "a", encoding="utf-8") as f:
            f.write(text + "\n")


def valj(args):
    _gren(args.gren)
    rotar = berorda_rotar(andrade_filer(args.repo, args.bas, args.head))
    if not rotar:
        print("::notice::PR:en rör varken admin/, ship/ eller sites-admin/. Ingen förhandsvisning behövs.")
        _skriv_utdata("projekt", "")
        return 0
    kalla = exportera(args.repo, args.head, args.ut)
    kontrollera_kalla(kalla)
    print(f"Förhandsvisning för: {', '.join(rotar)}")
    _skriv_utdata("projekt", ",".join(rotar))
    return 0


def _projektlista(text):
    rotar = [r for r in (text or "").split(",") if r]
    if not rotar or len(set(rotar)) != len(rotar) or any(r not in PROJEKT for r in rotar):
        raise Nekad(f"okänd projektlista: {text!r}")
    return rotar


def deploy(args, kor=subprocess.run, hamta=None):
    rotar = _projektlista(args.projekt)
    if not PR_NR.fullmatch(args.pr or ""):
        raise Nekad("ogiltigt PR-nummer")
    token = os.environ.get("VERCEL_TOKEN", "")
    if not token.strip():
        text = ("VERCEL_TOKEN saknas i miljön zeus-forhandsvisning, så ingen förhandsvisning gjordes. "
                "Se docs/cloud/VERCEL-FORHANDSVISNING.md.")
        print(f"::notice title=Förhandsvisning hoppades över::{text}")
        _sammanfattning(text)
        Path(args.ut).write_text(json.dumps({"token_saknas": True, "resultat": []}), encoding="utf-8")
        return 0
    kalla = Path(args.kalla)
    kontrollera_kalla(kalla)
    # Alla projekt kontrolleras innan något deployas.
    for rot in rotar:
        kontrollera_projekt(rot, token, hamta or _hamta_json)
    resultat = []
    for rot in rotar:
        namn, projekt_id = PROJEKT[rot]
        miljo = dict(os.environ, VERCEL_ORG_ID=TEAM_ID, VERCEL_PROJECT_ID=projekt_id,
                     VERCEL_TELEMETRY_DISABLED="1")
        try:
            svar = kor(deploy_kommando(args.cli, kalla, args.head, args.pr), cwd=str(kalla.parent), env=miljo,
                       capture_output=True, text=True, timeout=TIDSGRANS)
            rader = [r.strip() for r in svar.stdout.splitlines() if r.strip()]
            url = rader[-1] if rader and URL.fullmatch(rader[-1]) else None
            ok = svar.returncode == 0 and url is not None
            fel = "" if ok else (svar.stderr or "").strip().splitlines()[-1:] or ["ingen förhandsadress"]
        except subprocess.TimeoutExpired:
            ok, url, fel = False, None, ["Vercel svarade inte i tid"]
        if not ok:
            print(f"::error::{namn}: {fel[0][:300]}")
        resultat.append({"rot": rot, "projekt": namn, "ok": ok, "url": url,
                         "fel": "" if ok else fel[0][:120]})
        print(f"{namn}: {url if ok else 'misslyckades'}")
    Path(args.ut).write_text(json.dumps({"token_saknas": False, "resultat": resultat}), encoding="utf-8")
    return 0


def status_poster(resultat):
    poster = []
    for r in resultat:
        if r["rot"] not in PROJEKT or PROJEKT[r["rot"]][0] != r["projekt"]:
            raise Nekad("resultatet nämner ett okänt projekt")
        post = {"context": STATUS_KONTEXT.format(namn=r["projekt"])}
        if r["ok"] and URL.fullmatch(r["url"] or ""):
            post.update(state="success", target_url=r["url"], description="Förhandsvisningen är klar")
        else:
            post.update(state="failure", description=("Förhandsvisningen misslyckades: " + r.get("fel", ""))[:139])
        poster.append(post)
    return poster


def _skicka(repo, sha, post, token):
    begaran = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/statuses/{sha}", method="POST",
        data=json.dumps(post).encode(), headers={
            "Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28", "Content-Type": "application/json",
        })
    with urllib.request.urlopen(begaran, timeout=30) as svar:
        if svar.status != 201:
            raise RuntimeError(f"commit-status gav HTTP {svar.status}")


def status(args, skicka=_skicka):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.repo or ""):
        raise Nekad("ogiltigt repo")
    sha = _sha(args.head, "head")
    data = json.loads(Path(args.resultat).read_text(encoding="utf-8"))
    if data.get("token_saknas"):
        print("::notice::Ingen token, så ingen commit-status skrivs.")
        return 0
    poster = status_poster(data["resultat"])
    token = os.environ["GITHUB_TOKEN"]
    for post in poster:
        skicka(args.repo, sha, post, token)
        _sammanfattning(f"- {post['context']}: {post.get('target_url', post['description'])}")
    return 1 if any(p["state"] != "success" for p in poster) else 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="kommando", required=True)
    p = sub.add_parser("valj")
    p.add_argument("--repo", required=True)
    p.add_argument("--gren", required=True)
    p.add_argument("--bas", required=True)
    p.add_argument("--head", required=True)
    p.add_argument("--ut", required=True)
    p.set_defaults(gor=valj)
    p = sub.add_parser("deploy")
    p.add_argument("--projekt", required=True)
    p.add_argument("--kalla", required=True)
    p.add_argument("--cli", required=True)
    p.add_argument("--head", required=True)
    p.add_argument("--pr", required=True)
    p.add_argument("--ut", required=True)
    p.set_defaults(gor=deploy)
    p = sub.add_parser("status")
    p.add_argument("--repo", required=True)
    p.add_argument("--head", required=True)
    p.add_argument("--resultat", required=True)
    p.set_defaults(gor=status)
    args = parser.parse_args(argv)
    try:
        return args.gor(args)
    except Nekad as fel:
        print(f"::error::Nekad: {fel}")
        return 2


if __name__ == "__main__":
    sys.exit(main())
