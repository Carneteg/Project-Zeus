"""Provbänkens bokföring (steg 3 av 3): skriver det rättade utfallet till databasen.

Det här steget har exekverarens nyckel och läser därför bara rättningens resultatfil som data. Det kör ingen
modellkod och anropar en enda funktion, zeus_provbank_registrera, som själv prövar varje rad och tar allt eller
inget. Samma körning kan bokföras igen utan dubbletter.
"""
import argparse
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

ORIGIN = "https://zxxxmxrhvhxpvgqebqhb.supabase.co"
SCHEMA = "zeus-provbank-resultat-v1"
MAX_BYTES = 2_000_000


class OgiltigIndata(ValueError):
    pass


def las_resultat(raw):
    if len(raw) > MAX_BYTES:
        raise OgiltigIndata("resultatfilen är för stor")
    data = json.loads(raw.decode("utf-8"))
    if (not isinstance(data, dict) or data.get("schema") != SCHEMA or not isinstance(data.get("korning"), str)
            or not re.fullmatch(r"[0-9]{1,19}-[0-9]{1,4}", data["korning"])
            or not isinstance(data.get("rader"), list) or not 0 < len(data["rader"]) <= 400):
        raise OgiltigIndata("resultatfilen har fel form")
    return data


def _post(url, key, body):
    req = urllib.request.Request(url, data=json.dumps(body).encode("utf-8"), method="POST", headers={
        "Authorization": "Bearer " + key, "apikey": key, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as res:  # noqa: S310  fast https-adress
        return json.loads(res.read(1_000_000).decode("utf-8"))


def bokfor(data, key, korning, post=_post):
    if data["korning"] != korning:
        raise OgiltigIndata("resultatfilen gäller en annan körning")
    antal = post(ORIGIN + "/rest/v1/rpc/zeus_provbank_registrera", key, {"p": data})
    if not isinstance(antal, int) or isinstance(antal, bool) or antal < 0:
        raise OgiltigIndata("databasen svarade inte med ett antal")
    return antal


def main(argv=None, env=None):
    env = os.environ if env is None else env
    ap = argparse.ArgumentParser(description="Bokför provbänkens rättade utfall.")
    ap.add_argument("--resultat", required=True)
    ap.add_argument("--korning", required=True)
    args = ap.parse_args(argv)
    key = (env.get("SUPABASE_SERVICE_ROLE_KEY") or "").strip()
    if (env.get("SUPABASE_URL") != ORIGIN or not key or env.get("GITHUB_REF") != "refs/heads/main"
            or env.get("GITHUB_EVENT_NAME") != "workflow_dispatch"):
        print("provbank: ogiltig konfiguration; inget bokförs", file=sys.stderr)
        return 2
    data = las_resultat(Path(args.resultat).read_bytes())
    antal = bokfor(data, key, args.korning)
    rader = data["rader"]
    print("provbank: %d nya rader bokförda av %d; %d godkända, %d underkända, %d ej prövade" % (
        antal, len(rader), sum(r.get("utfall") == "godkand" for r in rader),
        sum(r.get("utfall") == "underkand" for r in rader), sum(r.get("utfall") == "fel" for r in rader)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
