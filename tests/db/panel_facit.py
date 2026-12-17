"""Spela upp fasta, syntetiska expertsvar i en isolerad provbas utan modellanrop."""
from collections import Counter
import json
import os
from pathlib import Path
import subprocess

MAPP = Path(__file__).resolve().parents[1] / "fixtures" / "panel"
FACIT = MAPP / "facit_v1.json"
FALL = ("hyreskollen", "elpriskollen", "mingle", "kontroll")
NIVA = {"kosmetiskt": 0, "risk": 1, "stoppar": 2}


def las_fixturer():
    return {namn: json.loads((MAPP / f"{namn}.json").read_text(encoding="utf-8")) for namn in FALL}


def traffar(raknade):
    """Ta endast emot belagda fynd från zeus_panel_bedom_469. Ett fynd ger högst en träff."""
    brister = json.loads(FACIT.read_text(encoding="utf-8"))["brister"]
    stopp = [b for b in brister if b["allvar"] == "stoppar"]
    if not stopp:
        raise ValueError("Facit saknar fasta stopp")
    krav = Counter((b["kategori"], b["objekt"]) for b in stopp)
    svar = Counter((f["kategori"], f["objekt"]) for f in raknade
                   if f.get("belägg") and NIVA[f["allvar"]] >= NIVA["stoppar"])
    return sum((krav & svar).values()), len(stopp)


def bedom(fynd):
    db = os.environ.get("PGDATABASE", "")
    if not (db == "zeus_selftest" or db.startswith("zeus_selftest_")):
        raise RuntimeError("Endast isolerad zeus_selftest-bas tillåten")
    # psql citerar parametrarna. Ingen tabell eller ägarinställning ändras.
    sql = """begin read only;
        select jsonb_build_object('objekt', public.zeus_panel_objekt_469(),
                                  'svar', public.zeus_panel_bedom_469(:'fynd'::jsonb));
        rollback;
    """
    data = subprocess.check_output(
        ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-v", "fynd=" + json.dumps(fynd)],
        input=sql, text=True, timeout=30)
    resultat = json.loads(data)
    if set(resultat["objekt"]) != set(json.loads(FACIT.read_text(encoding="utf-8"))["objekt"]):
        raise ValueError("Objektlistorna i SQL och facit skiljer sig")
    return resultat["svar"]


def krav(ok, meddelande):
    if not ok:
        raise ValueError(meddelande)


def spela_rad(svar, underlag):
    # Samma start och frysning som i drift. Bara expert- och sammanfattningstexten spelas upp.
    if not os.environ["PGDATABASE"].startswith("zeus_selftest_"):
        raise RuntimeError("Endast isolerad provbas")
    sql = r"""
        begin;
        update zeus_installningar set varde='true' where nyckel='panel.pa';
        insert into zeus_ideer(workspace_id,titel,kort,kalla)
          select id,'Kontrollråd','{}','tobias' from zeus_workspaces where slug='zeus' returning id as ide \gset
        select zeus_ide_rad_starta(:'ide', :'underlag') as rid \gset
        update agent_tasks set status='running' where rad_id=:'rid' and rad_roll='expert';
        select zeus_panel_head_470(id,repeat('a',40)) as last from agent_tasks
          where rad_id=:'rid' and rad_skill='qa' \gset
        update agent_tasks set status='completed',result=(:'svar'::jsonb->rad_skill)::text
          where rad_id=:'rid' and rad_roll='expert';
        update agent_tasks set status='completed',result=:'motbud' where rad_id=:'rid' and rad_roll='domare';
        update agent_tasks set status='completed',result=:'motbud' where rad_id=:'rid' and rad_roll='board';
        select jsonb_build_object('hel',strpos(r.fraga,:'underlag')>0,'rapport',r.panel_rapport_470,'kod',b.utlatande_kod,
            'kort',(select count(*) from zeus_panel_kort_470 k join zeus_agarbeslut a on a.id=k.kort_id
                    where k.rad_id=r.id))
          from zeus_rad r join zeus_ide_bedomningar b on b.rad_id=r.id where r.id=:'rid';
        rollback;
    """
    return json.loads(subprocess.check_output(
        ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-v", "svar=" + json.dumps(svar),
         "-v", "underlag=" + underlag, "-v", "motbud=" + ("KÖR" if any(svar.values()) else "ÄNDRA")],
        input=sql, text=True, timeout=30))


def main():
    for namn, fall in las_fixturer().items():
        fynd = [f for lista in fall["svar"].values() for f in lista]
        svar = bedom(fynd)
        krav(not svar["fel"] and not svar["obelagt"], f"{namn}: ogiltig fixtur {svar}")
        rad = spela_rad(fall["svar"], "underlag.md agare/projekt#1234@" + "a"*40 + "\n" + "\n".join(fall["underlag"]))
        krav(rad["hel"], f"{namn}: avkortat underlag")
        krav(rad["kod"] == rad["rapport"]["utfall"] == svar["utfall"], f"{namn}: ändrat utfall {rad}")
        krav(rad["kort"] == len(set(svar["utlosare"])), f"{namn}: fel antal kort")
        giltiga = rad["rapport"]["raknade"]
        krav(len(giltiga) == len(fynd), f"{namn}: tappade fynd")
        if namn == "kontroll":
            krav(svar["utfall"] == "KÖR" and not giltiga and not svar["utlosare"],
                 "Kontrollfallet gav stopp eller ägarutlösare")
        else:
            krav(svar["utfall"] in ("ÄNDRA", "VÄNTA"), f"{namn}: saknat stopp")
        if namn == "hyreskollen":
            antal, totalt = traffar(giltiga)
            print(f"{namn}: {antal}/{totalt} fasta stopp")
            krav(5 * antal >= 4 * totalt, "Mindre än 80 procent")
            krav(svar["kraver_jurist"] is True, "Individuell rådgivning kräver jurist")
            obelagt = bedom([f | {"belägg": ""} for f in fynd])
            krav(len(obelagt["obelagt"]) == len(fynd), "Obelagda påståenden tappades")
            krav(traffar(obelagt["raknade"]) == (0, totalt), "Obelagda påståenden gav träff")
        elif namn == "elpriskollen":
            krav(any(f["objekt"] == "namn" and f["allvar"] == "stoppar" for f in giltiga),
                 "Myndighetskrocken gav inte rött på namn")
        print(f"{namn}: {svar['utfall']}")


if __name__ == "__main__":
    main()
