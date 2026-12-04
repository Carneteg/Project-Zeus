"""Kör ordinarie K3 på låsta produktfiler och lokala prisfixturer i en nätlös process."""
import argparse
from datetime import date
from hashlib import sha256
import json
from pathlib import Path
import socket
import sys
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[3]))
from cloud import elpriskollen_browser as probe
from scripts.elpriskollen_k1_releaseprov import ASSETS

PROFILE = {
    "zone": "#omrade", "today": "#dagar .dag:first-child", "tomorrow": "#dagar .dag:last-child",
    "row": "li", "hour": ".kl", "price": ".ore", "cheapest": ".billig", "current": ".nu",
    "error": "#dagar .tom", "missing": "#dagar .tom",
}
ORIGIN = "elpriskollen-fixture.vercel.app"
MIME = {".html": "text/html", ".js": "text/javascript", ".css": "text/css"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("product", type=Path)
    args = parser.parse_args()
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        parser.error("Kör i nätverksisolerad miljö med enbart loopback.")
    assets = {}
    manifest = []
    for name, url in ASSETS.items():
        data = (args.product / name).read_bytes()
        assets[url] = data, MIME[Path(name).suffix]
        manifest.append(f"{sha256(data).hexdigest()}  {name}\n")
    fingerprint = sha256("".join(manifest).encode("ascii")).hexdigest()
    variants = {
        "fb6ae0f75020f8d237a9f4b72a906425a829c8f27077f99d041460c7b543b56a": "leveransdygn",
        "e8a03d033f407c2086cecea5ee47d5b3e5d73b818fd331c9eaa14ea6fb343e7e": "före",
        "a7d63082bd5b0d7e81e9d73b8a1762641f988a158016136c1310a59595b6c47e": "efter",
    }
    if fingerprint not in variants:
        parser.error("De fem filerna stämmer inte med något av de låsta manifesten.")

    def get(host, path, _headers, _maximum):
        resource = urlsplit(path).path
        if host == ORIGIN and resource in assets:
            data, mime = assets[resource]
            return 200, data, {"content-type": mime + ";charset=utf-8"}, False
        if host in probe.PRICE_HOSTS:
            match = probe.PRICE_PATH.fullmatch(resource)
            if match:
                year, month, day, area = match.groups()
                values = probe.fixture(date(int(year), int(month), int(day)), area)
                return 200, json.dumps(values).encode(), {"content-type": "application/json",
                                                          "access-control-allow-origin": "*"}, False
        raise ValueError("Oväntad resurs i den nätlösa fixturen.")

    result = probe.probe_browser("https://" + ORIGIN, profile=PROFILE, get=get,
                                 launch=lambda pw: pw.chromium.launch(chromium_sandbox=True))
    receipt = result["felhantering"]
    print(json.dumps({"variant": variants[fingerprint], "manifest": fingerprint,
                      "syntetiska_priser": True, "K3": receipt}, ensure_ascii=False), flush=True)
    return 0 if receipt["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
