"""Read-only Chromium observations for Elpriskollen's five frozen owner requirements."""
from collections import defaultdict
from datetime import datetime, time, timedelta
import json
import re
import shutil
from urllib.parse import urlsplit
from zoneinfo import ZoneInfo

from cloud.preview_http import bounded_browser_get

STOCKHOLM = ZoneInfo("Europe/Stockholm")
CLOCK = datetime(2026, 2, 11, 10, 17, tzinfo=STOCKHOLM)
ENDPOINT = "https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/besok"
PRICE_HOSTS = {"elprisetjustnu.se", "www.elprisetjustnu.se"}
AREAS = ("SE1", "SE2", "SE3", "SE4")
KEYS = ("dagens_priser", "priser_och_markeringar", "felhantering", "beacon_och_kalla", "mobil_och_resurser")
# Standardprofilen kan ersättas med en granskad uppsättning CSS-selektorer för den aktuella sidan.
PROFILE = {
    "zone": "select", "today": "#idag", "tomorrow": "#imorgon", "row": "tbody tr",
    "hour": ".timme", "price": ".pris", "cheapest": ".billigast",
    "window": ".billigaste-fonster", "current": ".aktuell",
    "error": "[role=alert]", "missing": "[role=status]", "footer": "footer",
}
PRICE_PATH = re.compile(r"/api/v1/prices/(\d{4})/(\d\d)-(\d\d)_(SE[1-4])\.json")
PRICE_UNIT = re.compile(r"öre\s*/\s*kWh", re.I)
ERROR_TEXT = re.compile(r"kunde inte|kan inte|gick inte|går inte|försök|inte hämta|problem|otillgänglig|misslyckades", re.I)
MISSING_TEXT = re.compile(r"(morgon|priser).{0,180}(efter|från).{0,28}\b13\b", re.I | re.S)


def outcome(status, detail):
    return {"status": status, "detail": detail}


def unknown(detail):
    return {key: outcome("unknown", detail) for key in KEYS}


def fixture(day, area):
    # The cheapest three hours are separated; their union is not the cheapest window.
    base = {1: -10, 6: -5, 15: -7, 18: 8, 19: 9, 20: 10}
    start = datetime.combine(day, time(), tzinfo=STOCKHOLM)
    records = []
    for hour in range(24):
        day_offset = (day - CLOCK.date()).days
        shift = (AREAS.index(area) + day_offset) % 4
        mean = base.get((hour + shift) % 24, 60 + hour) + 10 * AREAS.index(area) + 3 * day_offset
        for quarter, offset in enumerate((-3, -1, 1, 3)):
            begin = start + timedelta(hours=hour, minutes=quarter * 15)
            records.append({"SEK_per_kWh": (mean + offset) / 100, "EUR_per_kWh": (mean + offset) / 1000,
                            "EXR": 10, "time_start": begin.isoformat(),
                            "time_end": (begin + timedelta(minutes=15)).isoformat()})
    return records


def means(records, day):
    by_hour = defaultdict(list)
    for record in records:
        when = datetime.fromisoformat(record["time_start"]).astimezone(STOCKHOLM)
        if when.date() != day or not isinstance(record["SEK_per_kWh"], (float, int)):
            raise ValueError("unexpected price data")
        by_hour[when.hour].append(record["SEK_per_kWh"] * 100)
    # The UI's hour labels are insufficient to disambiguate fall DST. Fail closed on those days.
    if len(records) not in (24, 96) or set(by_hour) != set(range(24)) or len({len(v) for v in by_hour.values()}) != 1:
        raise ValueError("incomplete or ambiguous hourly prices")
    return {hour: sum(values) / len(values) for hour, values in by_hour.items()}


def origin(url):
    if not isinstance(url, str) or not re.fullmatch(r"https://[a-z0-9][a-z0-9-]*\.vercel\.app/?", url):
        raise ValueError("immutable release URL required")
    if urlsplit(url).hostname == "zeus-elpriskollen.vercel.app":
        raise ValueError("immutable release URL required")
    return url.rstrip("/")


def read_profile(profile):
    profile = profile or {}
    if not isinstance(profile, dict) or set(profile) - PROFILE.keys() or any(
        not isinstance(v, str) or not v.strip() or len(v) > 400 for v in profile.values()
    ):
        raise ValueError("invalid CSS selector profile")
    return PROFILE | profile


class Network:
    def __init__(self, base, mode, today, get):
        self.base, self.mode, self.today, self.get = base, mode, today, get
        self.prices = {}
        self.attempted = set()
        self.beacons = []
        self.external_assets = set()
        self.unavailable = False
        self.page_available = False
        self.page_visits = 0
        self.requests = 0
        self.server_cookie = False

    def route(self, route):
        request = route.request
        url = urlsplit(request.url)
        path = url.path + ("?" + url.query if url.query else "")
        self.requests += 1
        if self.requests > 250:
            self.unavailable = True
            return route.abort()
        try:
            if request.url == ENDPOINT and request.method == "POST":
                try:
                    body = json.loads(request.post_data or "")
                    expected_url = body.get("url")
                    clean = (isinstance(expected_url, str) and expected_url.rstrip("/") == self.base
                             and body.get("projekt") == "elpriskollen" and body.get("typ") == "sidvisning"
                             and body.get("referrer", "") == "" and body.get("utm", {}) == {}
                             and body.get("klick_id") is None
                             and set(body) <= {"projekt", "typ", "url", "referrer", "utm", "klick_id"}
                             and not request.headers.get("cookie") and request.resource_type == "ping")
                except (TypeError, ValueError, AttributeError):
                    clean = False
                self.beacons.append(clean)
                return route.fulfill(status=204, headers={"access-control-allow-origin": "*"})
            if request.method != "GET":
                return route.abort()
            if url.scheme == "https" and url.netloc == urlsplit(self.base).netloc:
                if request.resource_type == "document":
                    if url.path not in ("", "/"):
                        self.unavailable = True
                        return route.abort()
                    self.page_visits += 1
                elif request.resource_type not in ("script", "stylesheet", "image", "font", "manifest"):
                    return route.abort()
                status, body, headers, cookie = self.get(url.hostname, path, {}, 2_000_000)
                self.server_cookie |= cookie
                if request.resource_type == "document":
                    self.page_available = status == 200
                if status < 200 or status >= 300:
                    self.unavailable = True
                    return route.abort()
                return route.fulfill(status=status, body=body, headers=headers)
            match = PRICE_PATH.fullmatch(url.path)
            if (url.scheme == "https" and url.netloc in PRICE_HOSTS and not url.query and match and
                    request.resource_type in ("fetch", "xhr")):
                year, month, day, area = match.groups()
                date = datetime.strptime(year + month + day, "%Y%m%d").date()
                if date not in (self.today, self.today + timedelta(days=1)):
                    return route.abort()
                self.attempted.add((date, area))
                status = 200
                headers = {"access-control-allow-origin": "*", "content-type": "application/json"}
                if self.mode == "live":
                    status, payload, headers, cookie = self.get(url.hostname, url.path, {"Origin": self.base}, 128_000)
                    self.server_cookie |= cookie
                    if status == 200 and headers.get("access-control-allow-origin") not in ("*", self.base):
                        # Playwright's synthetic fulfillment can bypass native CORS. Enforce the
                        # original provider's permission before exposing its body to product code.
                        return route.abort("accessdenied")
                    if status == 200:
                        self.prices[date, area] = means(json.loads(payload), date)
                    elif date == self.today or status != 404:
                        self.unavailable = True
                elif self.mode == "network":
                    return route.abort("connectionfailed")
                elif self.mode == "invalid":
                    payload = b"invalid json"
                elif self.mode == "http" or (self.mode == "missing" and date != self.today):
                    status, payload = (503 if self.mode == "http" else 404), b""
                else:
                    records = fixture(date, area)
                    self.prices[date, area] = means(records, date)
                    payload = json.dumps(records)
                return route.fulfill(status=status, body=payload, headers=headers)
            if request.resource_type in ("script", "stylesheet", "font", "worker"):
                self.external_assets.add(request.resource_type)
            return route.abort()
        except Exception:
            self.unavailable = True
            return route.abort()


def visible_text(page, css):
    return " ".join(page.locator(css).evaluate_all("(els) => els.filter(e=>e.getClientRects().length).map(e=>e.innerText)"))


# Read the selected visible rows. A marker must produce a visible child or a computed appearance
# different from at least one ordinary row. A CSS class with no rendered effect is insufficient.
DOM = """(rows,p) => {
  const visible = e => !!e && e.checkVisibility({opacityProperty:true,visibilityProperty:true});
  const style = e => {const s=getComputedStyle(e); return [s.color,s.backgroundColor,s.fontWeight,s.fontStyle,
    s.textDecorationLine,s.outlineStyle,s.borderLeftColor,s.borderLeftWidth,s.boxShadow].join('|');};
  const cell = (r,s) => {const e=r.querySelector(s); return visible(e) ? e.innerText.trim() : '';};
  return rows.filter(visible).map(r => {
    const marked = s => {if(r.matches(s)) return [true, false]; const child=r.querySelector(s);
      return [visible(child),!!visible(child) && !!child.innerText.trim()];};
    return {hour:cell(r,p.hour), price:cell(r,p.price), style:[r,...r.children].map(style).join('/'),
            cheapest:marked(p.cheapest),window:marked(p.window),current:marked(p.current)};
  }); }"""


def table(page, parent, p):
    rows = page.locator(parent).locator(p["row"]).evaluate_all(DOM, p)
    result = {}
    for row in rows:
        h = re.match(r"^(?:kl\.?\s*)?([01]?\d|2[0-3])(?=[:.\s–—-]|$)", row["hour"], re.I)
        price = re.fullmatch(r"\s*([−+-]?\d+(?:[,.]\d+)?)\s*(?:öre(?:\s*/\s*kWh)?)?\s*", row["price"], re.I)
        if not h or not price or int(h[1]) in result:
            return {}
        result[int(h[1])] = (float(price[1].replace(",", ".").replace("−", "-")), row)
    return result


def same_prices(rows, expected):
    return rows.keys() == expected.keys() and all(abs(rows[h][0] - value) <= 0.051 for h, value in expected.items())


def highlighted(rows, flag, expected):
    marked = {h for h, (_, row) in rows.items() if row[flag][0]}
    if marked != expected:
        return False
    ordinary = {row["style"] for _, row in rows.values() if not any(row[k][0] for k in ("current", "cheapest", "window"))}
    return bool(ordinary) and all(rows[h][1][flag][1] or rows[h][1]["style"] not in ordinary for h in expected)


def settle(page):
    # Static app only. Waiting for networkidle includes fetch, its promise handlers and rendering.
    page.wait_for_load_state("networkidle", timeout=5500)


def mobile(page, p):
    return page.evaluate("""p => {
      const controls=[...document.querySelectorAll(p.zone)];
      const cells=[...document.querySelectorAll(p.today+' '+p.row+' '+p.price)];
      return controls.length===1 && cells.length===24 && innerWidth===360 && document.documentElement.scrollWidth<=360
        && [...controls,...cells].every(e=>{ const r=e.getBoundingClientRect(); return r.width>0 && r.left>=0
          && r.right<=360 && e.checkVisibility({opacityProperty:true, visibilityProperty:true}); });
    }""", p)


def probe_browser(deployment_url, profile=None, *, get=bounded_browser_get):
    """Use a public immutable deployment and block all writes, including the observed visit beacon."""
    output = unknown("Webbläsarprovet kunde inte genomföras.")
    try:
        from playwright.sync_api import sync_playwright, TimeoutError as BrowserTimeout
        p, base = read_profile(profile), origin(deployment_url)
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=shutil.which("chromium"), env={"LANG": "sv_SE.UTF-8"},
                args=["--disable-background-networking", "--host-resolver-rules=MAP * ~NOTFOUND",
                      "--force-webrtc-ip-handling-policy=disable_non_proxied_udp"])
            client = []
            prices, marking, errors, mobile_out = [], [], [], []
            resources = set()
            price_failures, marking_failures, error_failures = [], [], []
            for mode in ("fixture", "live", "missing", "http", "network", "invalid"):
                context = browser.new_context(viewport={"width": 360, "height": 780}, timezone_id="Europe/Stockholm",
                                              locale="sv-SE", service_workers="block")
                context.route_web_socket("**/*", lambda ws: ws.close())
                today = datetime.now(STOCKHOLM).date() if mode == "live" else CLOCK.date()
                net = Network(base, mode, today, get)
                context.route("**/*", net.route)
                page = context.new_page()
                page.set_default_timeout(1200)
                bad = []
                page.on("pageerror", lambda _: bad.append(True))
                page.add_init_script("window.addEventListener('unhandledrejection',()=>{window.__zeusRejection=true})")
                if mode != "live":
                    page.clock.set_fixed_time(CLOCK)
                def navigate():
                    page.goto(base + "/?qa-check=zeus-probe%40example.invalid", wait_until="domcontentloaded", timeout=10000)
                    settle(page)
                    client.append(len(net.beacons) == net.page_visits and all(net.beacons))

                try:
                    navigate()
                    if not net.page_available:
                        return unknown("Releaseinnehållet kunde inte läsas i Chromium.")
                    zone = page.locator(p["zone"])
                    if mode == "fixture":
                        prices.append(zone.input_value() == "SE3")
                        for area in ("SE3", "SE1", "SE2", "SE4"):
                            if area != "SE3":
                                try:
                                    with page.expect_response(lambda r: r.url.endswith("_" + area + ".json"),
                                                              timeout=2500):
                                        zone.select_option(area)
                                    page.wait_for_function("""p => [p.today,p.tomorrow].every(s=>
                                        document.querySelector(s)?.querySelectorAll(p.row).length === 24)""",
                                                           arg=p, timeout=2500)
                                except BrowserTimeout:
                                    pass
                            for parent, day in [(p["today"], today), (p["tomorrow"], today + timedelta(days=1))]:
                                rows = table(page, parent, p)
                                expected = means(fixture(day, area), day)
                                prices.append((day, area) in net.attempted and same_prices(rows, expected))
                                if not prices[-1]:
                                    price_failures.append(f"{day}/{area}")
                                prices.append(bool(PRICE_UNIT.search(visible_text(page, parent) + " " + visible_text(page, "body"))))
                                cheapest = set(sorted(expected, key=expected.get)[:3])
                                start = min(range(22), key=lambda h: sum(expected[i] for i in range(h,h+3)))
                                marking.append(same_prices(rows, expected) and highlighted(rows,"cheapest",cheapest) and
                                               highlighted(rows,"window",set(range(start,start+3))))
                                if parent == p["today"]:
                                    marking.append(highlighted(rows,"current",{10}))
                                else:
                                    marking.append(not any(row["current"][0] for _,row in rows.values()))
                                if not all(marking[-2:]):
                                    marking_failures.append(f"{day}/{area}")
                            mobile_out.append(mobile(page, p))
                        navigate()
                        prices.append(zone.input_value() == "SE4" and (today, "SE4") in net.prices
                                      and same_prices(table(page, p["today"], p), means(fixture(today, "SE4"), today)))
                        mobile_out.append(mobile(page, p))
                    elif mode == "live":
                        observed = net.prices.get((today, "SE3"))
                        if observed:
                            prices.append(same_prices(table(page, p["today"], p), observed))
                        elif not net.unavailable:
                            prices.append(False)
                        if net.unavailable:
                            output["dagens_priser"] = outcome("unknown", "Livepriserna kunde inte läsas och jämföras.")
                    elif mode == "missing":
                        errors.append((today + timedelta(days=1), "SE3") in net.attempted
                                      and same_prices(table(page, p["today"], p), means(fixture(today,"SE3"),today))
                                      and bool(MISSING_TEXT.search(visible_text(page, p["missing"]))))
                    else:
                        errors.append((today, "SE3") in net.attempted and bool(ERROR_TEXT.search(visible_text(page,p["error"]))))
                    if mode in ("missing","http","invalid","network") and not errors[-1]:
                        error_failures.append(mode)
                    if mode == "fixture":
                        footer = page.locator(p["footer"]).locator("a[href]")
                        linked = footer.evaluate_all("""as=>as.some(a=>a.getClientRects().length && /elprisetjustnu/i.test(a.innerText) &&
                          ['elprisetjustnu.se','www.elprisetjustnu.se'].includes(new URL(a.href).hostname))""")
                        client.append(linked)
                    client.append(net.page_visits > 0 and len(net.beacons) == net.page_visits and all(net.beacons)
                                  and not net.server_cookie and not context.cookies() and not page.evaluate("document.cookie"))
                    errors.append(not bad and not page.evaluate("!!window.__zeusRejection"))
                    resources.update(net.external_assets)
                except Exception:
                    # Changes to selectors, incomplete assets or timeouts preserve unobserved evidence as unknown.
                    return unknown("En sida, DOM-selektor eller nätverksobservation kunde inte läsas fullständigt.")
                finally:
                    context.close()
            browser.close()
        live_unknown = output["dagens_priser"]["detail"].startswith("Livepriserna")
        if not all(prices) or not live_unknown:
            output["dagens_priser"] = outcome("pass" if all(prices) else "fail", "SE1–SE4, båda dygn, timpriser, enhet, sparat val och jämförelse med dagens API-svar." + ((" Avvikande priser: " + ", ".join(price_failures)) if price_failures else ""))
        for key, checks, detail in (
            ("priser_och_markeringar", marking,"96 kvartsvärden per dygn, tre skilda lågpristimmar, ett separat 3-timmarsfönster och aktuell timme 10. Facit varierar mellan datum och elområden." + ((" Fel markering: " + ", ".join(marking_failures)) if marking_failures else "")),
            ("felhantering", errors,"404 för morgondagen, HTTP 503, nätverksfel, trasig JSON samt JS- och promise-fel." + ((" Uteblivet felbesked: " + ", ".join(error_failures)) if error_failures else "")),
            ("beacon_och_kalla", client,"Native sendBeacon per sidvisning, payload, integritetsmarkör, klientcookies och synlig källänk. Alla POST fångades lokalt."),
            ("mobil_och_resurser", mobile_out + [not resources],"360 px, områdesbyte, horisontell bredd samt förfrågningar om externa skript, stilmallar och typsnitt."),
        ):
            output[key] = outcome("pass" if checks and all(checks) else "fail", detail)
    except Exception:
        return unknown("Chromium, produktprofilen eller den låsta releaseadressen är otillgänglig.")
    return output
