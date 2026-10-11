"""Steg 3: bygg sajten lokalt från out/facts.json. Publicerar inget.

    python build_site.py              # med AI-text om ANTHROPIC_API_KEY finns
    python build_site.py --utan-ai    # bara kodens egna meningar

Sidorna hamnar i out/site/ (öppna index.html i webbläsaren). Varje sidas
granskning står i out/granskning.json. Om en sida inte klarar kontrollen
skrivs ingenting och förra bygget ligger kvar.
"""
import argparse
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import sidbyggare  # noqa: E402


def load_env():
    """Läs ANTHROPIC_API_KEY ur repo-rotens .env om den inte redan är satt.
    Skriver aldrig ut värdet."""
    if os.environ.get("ANTHROPIC_API_KEY"):
        return
    env = HERE.parents[1] / ".env"
    if not env.exists():
        return
    for line in env.read_text(encoding="utf-8").splitlines():
        if line.strip().startswith("ANTHROPIC_API_KEY="):
            os.environ["ANTHROPIC_API_KEY"] = line.split("=", 1)[1].strip().strip('"')


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--facts", default=str(HERE / "out" / "facts.json"))
    ap.add_argument("--out", default=str(HERE / "out" / "site"))
    ap.add_argument("--utan-ai", action="store_true")
    a = ap.parse_args(argv)

    facts = json.loads(Path(a.facts).read_text(encoding="utf-8"))
    client = None
    if not a.utan_ai:
        load_env()
        if os.environ.get("ANTHROPIC_API_KEY"):
            import anthropic
            client = anthropic.Anthropic()
        else:
            print("Ingen ANTHROPIC_API_KEY: bygger med kodens egna meningar.")
    try:
        report = sidbyggare.build(facts, a.out, client)
    except RuntimeError as e:
        print("STOPP, sajten byggdes inte:", e)
        return 2
    for r in report:
        line = f"  {r['zone']}: {'AI-text' if r['text'] == 'ai' else 'kodens text'}"
        if r["tokens"]:
            line += f", {r['tokens']} tokens"
        print(line)
        for p in r["problem"]:
            print("     underkänt:", p)
    print(f"Klart: {a.out}/index.html")
    return 0


if __name__ == "__main__":
    sys.exit(main())
