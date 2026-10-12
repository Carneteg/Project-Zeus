"""Provuppgifter för elprisflödets modeller (spec 0.4).

Två klasser används i flödet: skriva (skribenten, writer.py) och granska
(AI-domaren, review.judge). Uppgifterna och facit ligger i prov/<klass>.json.

    python prov.py --klass skriva --modell claude-sonnet-5-5
    python prov.py --klass granska --modell claude-haiku-5-5 --spara

Provet kör samma funktioner som produktionen, så ett godkänt prov betyder
att modellen klarar just det flödet. Med --spara skrivs utfallet till
zeus_modell_godkannande (service_role), som valregeln (0.9) och vyn Växeln
läser. Utan --spara skrivs ingenting.

Provet ska köras igen när en prompt eller routningen ändras: promptversion
(ett avtryck av systemprompten och uppgifterna) sparas med utfallet, så att
det syns när ett godkännande gäller en gammal prompt.
"""
import argparse
import hashlib
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import review  # noqa: E402
import writer  # noqa: E402

PROV = HERE / "prov"
KLASSER = ("skriva", "granska")


def ladda(klass):
    return json.loads((PROV / f"{klass}.json").read_text(encoding="utf-8"))


def promptversion(klass):
    """Avtryck av systemprompten och uppgifterna: ändras någon av dem ska
    provet köras igen."""
    system = writer.SYSTEM if klass == "skriva" else review.JUDGE_SYSTEM
    raw = system + (PROV / f"{klass}.json").read_text(encoding="utf-8")
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()[:12]


def bedom_skriva(uppgift, sections):
    """Facit för skribenten: kodvalidatorn godkänner, och de viktigaste
    platshållarna används. Returnerar en lista med problem (tom = klarad)."""
    if sections is None:
        return ["inget svar"]
    problem = review.check_sections(sections, set(uppgift["fakta"]))
    text = " ".join(str(v) for v in sections.values()) if isinstance(sections, dict) else ""
    for key in uppgift["facit"]["maste_anvanda"]:
        if "{" + key + "}" not in text:
            problem.append(f"saknar {{{key}}}")
    return problem


def kor_skriva(client, modell, data):
    resultat = []
    for u in data["uppgifter"]:
        sections, fel, _ = writer.write(client, u["zon"], u["etikett"], u["fakta"], model=modell)
        problem = [fel] if fel else bedom_skriva(u, sections)
        resultat.append({"id": u["id"], "klarad": not problem, "problem": problem})
    return resultat


def kor_granska(client, modell, data):
    resultat = []
    for u in data["uppgifter"]:
        godkand, problem, _ = review.judge(client, modell, u["fakta"], u["text"])
        ratt = godkand == u["facit"]["godkand"]
        resultat.append({"id": u["id"], "klarad": ratt, "dom": godkand,
                         "facit": u["facit"]["godkand"], "problem": [] if ratt else problem})
    return resultat


def sammanfatta(klass, data, resultat):
    """Godkänd när kraven i prov/<klass>.json är uppfyllda."""
    krav = data["krav"]
    klarade = sum(r["klarad"] for r in resultat)
    falska_ja = sum(1 for r in resultat if r.get("dom") is True and r.get("facit") is False)
    godkand = klarade >= krav["min_klarade"]
    if "max_falska_ja" in krav:
        godkand = godkand and falska_ja <= krav["max_falska_ja"]
    return {"klass": klass, "klarade": klarade, "totalt": len(resultat),
            "falska_ja": falska_ja, "godkand": godkand, "promptversion": promptversion(klass)}


def kor(client, klass, modell):
    data = ladda(klass)
    resultat = (kor_skriva if klass == "skriva" else kor_granska)(client, modell, data)
    return sammanfatta(klass, data, resultat), resultat


def spara(sammanfattning, provider, modell):
    """Skriv utfallet till zeus_modell_godkannande. Kräver service_role i
    miljön (som workern), och att modellen finns i priskatalogen."""
    from supabase import create_client
    db = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    db.table("zeus_modell_godkannande").upsert({
        "klass": sammanfattning["klass"], "provider": provider, "model": modell,
        "godkand": sammanfattning["godkand"], "klarade": sammanfattning["klarade"],
        "totalt": sammanfattning["totalt"], "promptversion": sammanfattning["promptversion"],
        "kontrollerad_at": datetime.now(timezone.utc).isoformat(),
    }, on_conflict="klass,provider,model").execute()


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--klass", choices=KLASSER, required=True)
    ap.add_argument("--modell", required=True)
    ap.add_argument("--provider", default="anthropic")
    ap.add_argument("--spara", action="store_true", help="skriv utfallet till zeus_modell_godkannande")
    args = ap.parse_args(argv)

    import anthropic
    sammanfattning, resultat = kor(anthropic.Anthropic(), args.klass, args.modell)
    for r in resultat:
        print(("klarad  " if r["klarad"] else "EJ      ") + r["id"] + ("" if r["klarad"] else "  " + "; ".join(r["problem"])[:200]))
    print(json.dumps(sammanfattning, ensure_ascii=False))
    if args.spara:
        spara(sammanfattning, args.provider, args.modell)
        print("sparat i zeus_modell_godkannande")
    return 0 if sammanfattning["godkand"] else 1


if __name__ == "__main__":
    sys.exit(main())
