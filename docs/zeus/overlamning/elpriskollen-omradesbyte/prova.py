"""Replay out-of-order price responses against the product's own five static files."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import socket
from urllib.parse import urlsplit

from playwright.sync_api import sync_playwright


SITE = "https://elpriskollen.invalid"
STATIC = {"/": ("index.html", "text/html"), "/app.js": ("app.js", "text/javascript"),
          "/elpris.js": ("elpris.js", "text/javascript"), "/stil.css": ("stil.css", "text/css"),
          "/zeus-besok.js": ("zeus-besok.js", "text/javascript")}
PRICE = re.compile(r"/api/v1/prices/2026/12-(01|02)_(SE[1-4])\.json")
# The barrier runs in a later task than the product's Promise.all continuation.
BARRIER = """() => {
  const fetchPrice = window.fetch.bind(window);
  window.priceResponsesDrained = 0;
  const drained = () => setTimeout(() => { window.priceResponsesDrained++; }, 0);
  window.fetch = async (...args) => {
    const r = await fetchPrice(...args);
    if (r.ok) {
      const read = r.json.bind(r);
      r.json = async () => { try { return await read(); } finally { drained(); } };
    } else { drained(); }
    return r;
  };
}"""


def scenario(browser, root, kind):
    with browser.new_context(locale="sv-SE", timezone_id="Europe/Stockholm",
                             service_workers="block") as context:
        page = context.new_page()
        page.clock.set_fixed_time(datetime(2026, 12, 1, 10, tzinfo=timezone.utc))
        page.add_init_script("(" + BARRIER + ")()")
        pending = []
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))

        def intercept(route):
            req = route.request
            url = urlsplit(req.url)
            match = PRICE.fullmatch(url.path)
            if req.method == "GET" and url.netloc == "elpriskollen.invalid" and url.path in STATIC:
                filename, mime = STATIC[url.path]
                route.fulfill(body=(root / filename).read_bytes(), content_type=mime + "; charset=utf-8")
            elif req.method == "GET" and url.netloc == "www.elprisetjustnu.se" and match:
                pending.append((match[1], match[2], route))
            else:
                route.abort()

        def take(area, *, choose=True):
            if choose:
                page.locator("#omrade").select_option(area)
            # Requests are held locally until both days have been observed.
            for _ in range(80):
                if len(pending) >= 2:
                    break
                page.wait_for_timeout(25)
            batch, pending[:] = list(pending), []
            assert sorted((day, zone) for day, zone, _ in batch) == [("01", area), ("02", area)]
            return batch

        def release(batch, prices):
            total = page.evaluate("window.priceResponsesDrained") + 2
            for day, _, route in batch:
                if prices is None:
                    route.fulfill(status=503, headers={"access-control-allow-origin": SITE})
                else:
                    ore = prices[int(day) - 1]
                    rows = [{"SEK_per_kWh": ore / 100, "time_start": f"2026-12-{day}T{h:02d}:00:00+01:00"}
                            for h in range(24)]
                    route.fulfill(status=200, json=rows, headers={"access-control-allow-origin": SITE})
            page.wait_for_function("n => window.priceResponsesDrained === n", arg=total, timeout=5000)

        def read():
            return page.evaluate("""() => ({
              area: document.querySelector('#omrade').value,
              busy: document.querySelector('#dagar').getAttribute('aria-busy') === 'true',
              days: [...document.querySelectorAll('#dagar .dag')].map(e =>
                [...new Set([...e.querySelectorAll('.ore')].map(p => p.innerText))]),
              range: document.querySelector('#idag-spann .spann-text').innerText
            })""")

        context.route("**/*", intercept)
        context.route_web_socket("**/*", lambda ws: ws.on_message(lambda _: None))
        page.goto(SITE + "/", wait_until="domcontentloaded")
        initial = take("SE3", choose=False)
        if kind == "same_area_again":
            stale = initial
            other = take("SE2")
            latest = take("SE3")
            release(other, (43, 44))
            area = "SE3"
        else:
            release(initial, (31, 32))
            stale = take("SE2")
            latest = take("SE4")
            area = "SE4"
        if kind == "older_error_first":
            release(stale, None)
            during = read()
            release(latest, (17, 21))
        else:
            during = read()
            release(latest, (17, 21))
            release(stale, (92, 93))
        after = read()
        assert not errors, errors
        return {"case": kind, "latest_area": area, "while_loading": during, "settled": after}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("product_root", type=Path)
    parser.add_argument("--expect", choices=("baseline", "fixed"), required=True)
    args = parser.parse_args()
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        raise SystemExit("use a loopback-only network namespace")
    with sync_playwright() as pw:
        with pw.chromium.launch(chromium_sandbox=True) as browser:
            for case in ("older_success_last", "older_error_first", "same_area_again"):
                result = scenario(browser, args.product_root, case)
                print(json.dumps(result, ensure_ascii=False), flush=True)
                during, after = result["while_loading"], result["settled"]
                assert during["area"] == after["area"] == result["latest_area"]
                assert not after["busy"]
                good = [["17 öre"], ["21 öre"]]
                if args.expect == "fixed":
                    assert during["busy"] and during["days"] == [] and during["range"] == "Inga priser än"
                    assert after["days"] == good and "17 öre" in after["range"]
                elif case == "older_error_first":
                    assert not during["busy"] and during["days"] == [[], []] and after["days"] == good
                else:
                    assert after["days"] == [["92 öre"], ["93 öre"]] and "92 öre" in after["range"]


if __name__ == "__main__":
    main()
