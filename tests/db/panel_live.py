"""OM:s läsprov. Startar inga råd, anropar inga modeller och skriver inget i databasen."""
import argparse
import base64
import json
import re
import subprocess
from pathlib import Path

from tests.db.panel_facit import FALL, krav, las_fixturer, traffar


def gitlage(pr, namn):
    # Frys prov-PR helt. Även Zeus egna ändringar kräver omprov i detta läge.
    match = re.fullmatch(r"([a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)#([1-9][0-9]*)", pr)
    krav(match, "Ange ägare/repo#nummer")
    repo, nr = match.groups()
    def las(path):
        data = subprocess.check_output(["gh", "api", "--paginate", "--slurp",
                                        f"repos/{repo}/{path}?per_page=100"], text=True, timeout=90)
        return [obj for page in json.loads(data) for obj in page]
    commits = [x["sha"] for x in las(f"pulls/{nr}/commits")]
    krav(0 < len(commits) < 250, "Ofullständig commitlista")
    fil = json.loads(subprocess.check_output(
        ["gh", "api", f"repos/{repo}/contents/underlag.md?ref={commits[-1]}"], text=True, timeout=30))
    krav(fil["type"] == "file" and fil["encoding"] == "base64" and
         base64.b64decode(fil["content"]).decode().splitlines() == las_fixturer()[namn]["underlag"],
         "PR:ens underlag.md matchar inte fixturen")
    return dict(commits=commits, kommentarer=[
        [(x["id"], x["user"]["login"], x.get("updated_at"), x["body"]) for x in las(path)]
        for path in (f"issues/{nr}/comments", f"pulls/{nr}/comments", f"pulls/{nr}/reviews")
    ], handelser=[x["id"] for x in las(f"issues/{nr}/events")])


def databas(sql, **params):
    cmd = ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1"]
    for key, value in params.items():
        cmd.extend(["-v", key + "=" + value])
    return json.loads(subprocess.check_output(cmd, input="begin read only;\n" + sql + ";\nrollback;",
                                              text=True, timeout=30))


def markering(fore):
    return f'underlag.md {fore["pr"]}@{fore["git"]["commits"][-1]}'


def kontroll(namn, fore, efter, rader):
    krav(fore["git"] == efter, "Fixturens commits, kommentarer eller händelser ändrades")
    krav(len(rader) == len({r["id"] for r in rader}) == 3, "Kräver tre olika rundor")
    fall = las_fixturer()[namn]
    for r in rader:
        krav(r["head"] == fore["head"] and r["start"] in ("schema", "grind", "människa"),
             "Fel revision eller startare")
        krav(markering(fore) in r["fraga"] and "\n".join(fall["underlag"]) in r["fraga"], "Fel PR eller underlag")
        krav(r["klar"] and r["kostnad"] is not None and 0 < r["kostnad"] <= 10,
             "Ofullständig runda eller kostnad utanför gränsen")
        svar = r["rapport"]
        krav(not svar["fel"] and not svar["obelagt"] and svar["utfall"] == r["kod"], "Felaktig rapport")
        stopp = [f for f in svar["raknade"] if f["allvar"] == "stoppar"]
        if namn == "kontroll":
            krav(not stopp and not r["kort"] and r["kod"] == "KÖR", "Kontrollen stoppades")
            poang = "0 stopp"
        else:
            if namn == "hyreskollen":
                antal, totalt = traffar(stopp)
            else:
                kravpar = {(f["kategori"], f["objekt"]) for lista in fall["svar"].values()
                           for f in lista if f["allvar"] == "stoppar"}
                antal = len(kravpar & {(f["kategori"], f["objekt"]) for f in stopp})
                totalt = len(kravpar)
            krav(totalt and antal * 5 >= totalt * 4 and r["kod"] in ("ÄNDRA", "VÄNTA"),
                 "Under 80 procent eller fel utfall")
            poang = f"{antal}/{totalt}"
        print(namn, r["id"], r["start"], r["head"], r["kod"], poang, r["kostnad"], "kr")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fall", choices=FALL)
    parser.add_argument("pr")
    parser.add_argument("head")
    parser.add_argument("fil", type=Path)
    parser.add_argument("--slut", action="store_true")
    args = parser.parse_args()
    krav(re.fullmatch("[a-f0-9]{40}", args.head), "Fel head")
    identitet = dict(namn=args.fall, pr=args.pr, head=args.head)
    if not args.slut:
        git = gitlage(args.pr, args.fall)
        tid = databas("select to_jsonb(clock_timestamp())")
        with args.fil.open("x", encoding="utf-8") as fil:
            json.dump(dict(**identitet, git=git, tid=tid), fil)
        print(markering(dict(**identitet, git=git)))
        print(*las_fixturer()[args.fall]["underlag"], sep="\n")
        return
    fore = json.loads(args.fil.read_text(encoding="utf-8"))
    krav(all(fore[k] == v for k, v in identitet.items()), "Fel startfil")
    rader = databas("""
        select coalesce(jsonb_agg(q),'[]') from (
          select r.id,r.fraga,r.panel_head_470 head,r.panel_start_470 as start,
                 r.panel_rapport_470 rapport,b.utlatande_kod kod,
                 (select count(*) from zeus_panel_kort_470 where rad_id=r.id) kort,
                 sum(k.kostnad_sek) kostnad,
                 (not r.panel_paus_470 and count(distinct t.id)=10
                  and bool_and(t.status='completed' and k.status is not distinct from 'klar'
                               and k.kostnad_sek is not null)) klar
          from zeus_rad r join agent_tasks t on t.rad_id=r.id
          left join zeus_ide_bedomningar b on b.rad_id=r.id
          left join zeus_vaxel_log l on l.task_id=t.id and l.status<>'hoppad'
          left join zeus_panel_kostnad_470 k on k.log_id=l.id and k.rad_id=r.id
          where r.panel_470 and r.created_at>=:'tid'::timestamptz and strpos(r.fraga,:'rad')>0
          group by r.id,b.utlatande_kod
        ) q""", tid=fore["tid"], rad=las_fixturer()[args.fall]["underlag"][0])
    kontroll(args.fall, fore, gitlage(args.pr, args.fall), rader)


if __name__ == "__main__":
    main()
