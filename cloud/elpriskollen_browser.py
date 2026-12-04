"""Read-only Chromium observations for Elpriskollen's five frozen owner requirements."""
from collections import defaultdict
from datetime import datetime, time, timedelta, timezone
import json
import math
import re
import shutil
from urllib.parse import unquote, urlsplit
from zoneinfo import ZoneInfo

from cloud.elpriskollen_dom import footer_credit, mobile, visible_rows, visible_text, visible_unit
from cloud.preview_http import bounded_browser_get

STOCKHOLM = ZoneInfo("Europe/Stockholm")
CLOCK = datetime(2026, 2, 11, 10, 17, tzinfo=STOCKHOLM)
ENDPOINT = "https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/besok"
PRICE_HOSTS = {"elprisetjustnu.se", "www.elprisetjustnu.se"}
AREAS = ("SE1", "SE2", "SE3", "SE4")
TOMORROW_ERRORS = ("tomorrow_http", "tomorrow_network", "tomorrow_invalid", "tomorrow_wrong_day")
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


def unique_fields(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate beacon field")
        result[key] = value
    return result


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
    midnight = datetime.combine(day, time(), tzinfo=STOCKHOLM).astimezone(timezone.utc)
    tomorrow = datetime.combine(day + timedelta(days=1), time(), tzinfo=STOCKHOLM).astimezone(timezone.utc)
    hours = (tomorrow - midnight) // timedelta(hours=1)
    if len(records) not in (hours, 4 * hours):
        raise ValueError("incomplete daily prices")
    interval = timedelta(hours=1) if len(records) == hours else timedelta(minutes=15)
    pending = {midnight + idx * interval for idx in range(len(records))}
    by_hour = defaultdict(list)
    for record in records:
        when = datetime.fromisoformat(record["time_start"])
        end = datetime.fromisoformat(record["time_end"])
        value = record["SEK_per_kWh"]
        if (when.tzinfo is None or end.tzinfo is None or when not in pending or end - when != interval
                or type(value) not in (float, int) or not math.isfinite(value)):
            raise ValueError("invalid or duplicate price interval")
        pending.remove(when)
        local = when.astimezone(STOCKHOLM)
        key = (local.hour, 1) if local.fold else local.hour
        by_hour[key].append(value * 100)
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
        self.missing = set()
        self.cors_denied = set()
        self.beacons = []
        self.external_assets = set()
        self.unavailable = False
        self.page_available = False
        self.page_visits = 0
        self.requests = 0
        self.server_cookie = False
        self.private_request = False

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
                    raw = request.post_data or ""
                    if len(raw.encode("utf-8")) > 4096:
                        raise ValueError("oversized beacon")
                    body = json.loads(raw, object_pairs_hook=unique_fields)
                    expected_url = body.get("url")
                    clean = (isinstance(expected_url, str) and expected_url.rstrip("/") in (self.base, "https://zeus-elpriskollen.vercel.app")
                             and body.get("projekt") == "elpriskollen" and body.get("typ") == "sidvisning"
                             and body.get("referrer") in (None, "") and body.get("utm", {}) == {}
                             and body.get("klick_id") is None
                             and set(body) <= {"projekt", "typ", "url", "referrer", "utm", "klick_id"}
                             and not request.headers.get("cookie") and request.resource_type == "ping")
                except (TypeError, ValueError, AttributeError):
                    clean = False
                self.beacons.append(clean)
                return route.fulfill(status=204, headers={"access-control-allow-origin": "*"})
            if request.method != "GET" or request.resource_type == "ping":
                self.private_request = True
                return route.abort()
            if "zeus-probe@example.invalid" in unquote(request.url) and request.resource_type != "document":
                self.private_request = True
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
                mode = self.mode
                if mode in TOMORROW_ERRORS:
                    # SE4 has valid prices for both days, to test recovery on a new selection.
                    mode = mode.removeprefix("tomorrow_") if date != self.today and area == "SE3" else "fixture"
                if mode == "live":
                    status, payload, headers, cookie = self.get(url.hostname, url.path, {"Origin": self.base}, 128_000)
                    self.server_cookie |= cookie
                    if status in (200, 404) and headers.get("access-control-allow-origin") not in ("*", self.base):
                        # Playwright's synthetic fulfillment can bypass native CORS. Enforce the
                        # original provider's permission before exposing its body to product code.
                        self.cors_denied.add((date, area))
                        return route.abort("accessdenied")
                    if status == 200:
                        self.prices[date, area] = means(json.loads(payload), date)
                    elif status == 404 and date != self.today:
                        self.missing.add((date, area))
                    else:
                        self.unavailable = True
                elif mode == "wrong_day":
                    payload = json.dumps(fixture(self.today, area))
                elif mode == "network":
                    return route.abort("connectionfailed")
                elif mode == "invalid":
                    payload = b"invalid json"
                elif mode == "http" or (mode == "missing" and date != self.today):
                    status, payload = (503 if mode == "http" else 404), b""
                else:
                    records = fixture(date, area)
                    self.prices[date, area] = means(records, date)
                    payload = json.dumps(records)
                result = route.fulfill(status=status, body=payload, headers=headers)
                if self.mode == "missing" and status == 404:
                    self.missing.add((date, area))
                return result
            if request.resource_type in ("script", "stylesheet", "font", "worker"):
                self.external_assets.add(request.resource_type)
            return route.abort()
        except Exception:
            self.unavailable = True
            return route.abort()


def table(page, parent, p):
    rows = visible_rows(page, parent, p)
    result = {}
    for row in rows:
        h = re.match(r"^(?:kl\.?\s*)?([01]?\d|2[0-3])(?=[:.\s–—-]|$)", row["hour"], re.I)
        price = re.fullmatch(r"\s*([−+-]?\d+(?:[,.]\d+)?)\s*(?:öre(?:\s*/\s*kWh)?)?\s*", row["price"], re.I)
        if not h or not price:
            return {}
        hour = int(h[1])
        key = (hour, 1) if hour in result else hour
        if key in result:
            return {}
        result[key] = (float(price[1].replace(",", ".").replace("−", "-")), row)
    return result


def same_prices(rows, expected):
    return rows.keys() == expected.keys() and all(abs(rows[h][0] - value) <= 0.051 for h, value in expected.items())


def check_tomorrow_error(page, net, profile, today):
    from playwright.sync_api import TimeoutError as BrowserTimeout

    tomorrow = today + timedelta(days=1)
    error = visible_text(page, profile["error"])
    missing = visible_text(page, profile["missing"])
    failed_day = (
        (tomorrow, "SE3") in net.attempted and (today, "SE3") in net.prices
        and same_prices(table(page, profile["today"], profile), means(fixture(today, "SE3"), today))
        and not visible_rows(page, profile["tomorrow"], profile)
        and ERROR_TEXT.search(error) and not MISSING_TEXT.search(error + " " + missing)
    )
    page.locator(profile["zone"]).select_option("SE4")
    try:
        page.wait_for_function("""p => document.querySelector(p.tomorrow)?.querySelectorAll(p.row).length === 24""",
                               arg=profile, timeout=2500)
    except BrowserTimeout:
        return False
    recovered = all(
        (day, "SE4") in net.prices
        and same_prices(table(page, profile[section], profile), means(fixture(day, "SE4"), day))
        for day, section in ((today, "today"), (tomorrow, "tomorrow"))
    )
    return bool(failed_day and recovered and not ERROR_TEXT.search(visible_text(page, profile["error"]))
                and not MISSING_TEXT.search(visible_text(page, profile["missing"])))


def highlighted(rows, flag, expected):
    marked = {h for h, (_, row) in rows.items() if row[flag][0]}
    if marked != expected:
        return False
    ordinary = {row["style"] for _, row in rows.values() if not any(row[k][0] for k in ("current", "cheapest", "window"))}
    return bool(ordinary) and all(rows[h][1][flag][1] or rows[h][1]["style"] not in ordinary for h in expected)


def settle(page):
    # Static app only. Waiting for networkidle includes fetch, its promise handlers and rendering.
    page.wait_for_load_state("networkidle", timeout=5500)


def launch_browser(pw):
    return pw.chromium.launch(executable_path=shutil.which("chromium"), chromium_sandbox=True,
                              env={"LANG":"sv_SE.UTF-8"}, args=["--disable-background-networking",
                              "--host-resolver-rules=MAP * ~NOTFOUND",
                              "--force-webrtc-ip-handling-policy=disable_non_proxied_udp"])


def probe_browser(deployment_url, profile=None, *, get=bounded_browser_get, launch=launch_browser):
    """Use a public immutable deployment and block all writes, including the observed visit beacon."""
    output = unknown("Webbläsarprovet kunde inte genomföras.")
    try:
        from playwright.sync_api import sync_playwright, TimeoutError as BrowserTimeout
        p, base = read_profile(profile), origin(deployment_url)
        with sync_playwright() as pw:
            browser = launch(pw)
            client = []
            prices, marking, errors, mobile_out = [], [], [], []
            resources = set()
            price_failures, marking_failures, error_failures = [], [], []
            for mode in ("fixture", "live", "missing", "http", "network", "invalid", *TOMORROW_ERRORS):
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
                    page.clock.set_fixed_time(CLOCK.replace(hour=16) if mode in TOMORROW_ERRORS else CLOCK)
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
                                prices.append(visible_unit(page, PRICE_UNIT.pattern))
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
                        for day, parent in ((today, p["today"]), (today + timedelta(days=1), p["tomorrow"])):
                            observed = net.prices.get((day, "SE3"))
                            if observed:
                                prices.append(same_prices(table(page, parent, p), observed))
                            elif (day, "SE3") in net.missing:
                                errors.append(bool(MISSING_TEXT.search(visible_text(page, p["missing"]))))
                            elif (day, "SE3") in net.cors_denied or (day, "SE3") not in net.attempted or not net.unavailable:
                                prices.append(False)
                        if net.unavailable:
                            output["dagens_priser"] = outcome("unknown", "Livepriserna kunde inte läsas och jämföras.")
                    elif mode in TOMORROW_ERRORS:
                        errors.append(check_tomorrow_error(page, net, p, today))
                    elif mode == "missing":
                        errors.append((today + timedelta(days=1), "SE3") in net.attempted
                                      and same_prices(table(page, p["today"], p), means(fixture(today,"SE3"),today))
                                      and not visible_rows(page, p["tomorrow"], p)
                                      and bool(MISSING_TEXT.search(visible_text(page, p["missing"]))))
                    else:
                        errors.append((today, "SE3") in net.attempted and bool(ERROR_TEXT.search(visible_text(page,p["error"]))))
                    if mode in ("missing","http","invalid","network", *TOMORROW_ERRORS) and not errors[-1]:
                        error_failures.append(mode)
                    if mode == "fixture":
                        client.append(footer_credit(page, p["footer"]))
                    client.append(net.page_visits > 0 and len(net.beacons) == net.page_visits and all(net.beacons)
                                  and not net.server_cookie and not net.private_request and not context.cookies() and not page.evaluate("document.cookie"))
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
            ("felhantering", errors,"404 för morgondagen, 503, nätverksfel och trasig JSON. Fel leveransdatum för morgondagen, dagens priser och återhämtning vid områdesbyte samt JS- och promise-fel." + ((" Uteblivet felbesked: " + ", ".join(error_failures)) if error_failures else "")),
            ("beacon_och_kalla", client,"Native sendBeacon per sidvisning, payload, integritetsmarkör, klientcookies och synlig källänk. Alla POST fångades lokalt."),
            ("mobil_och_resurser", mobile_out + [not resources],"360 px, områdesbyte, horisontell bredd samt förfrågningar om externa skript, stilmallar och typsnitt."),
        ):
            output[key] = outcome("pass" if checks and all(checks) else "fail", detail)
    except Exception:
        return unknown("Chromium, produktprofilen eller den låsta releaseadressen är otillgänglig.")
    return output
