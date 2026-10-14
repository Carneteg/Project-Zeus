"""The agent's web browser (Playwright, sync API).

B12: Playwright's sync API refuses to start in a thread with a running
asyncio loop ("Sync API inside the asyncio loop"), and its objects may only
be used from the thread that created them. Every Playwright call therefore
runs in one dedicated thread that never has an event loop, whichever thread
the agent calls from. Every failure, including a browser that cannot start,
comes back as {"success": False, ...} so it never fails the whole task; the
browser is reset and the next call starts a fresh one.
"""
import concurrent.futures
import os
from pathlib import Path
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright


PROFILE_DIR = Path("browser-profile").resolve()

_playwright = None
_context = None
_page = None


def _safe_result(success, **kwargs):
    return {
        "success": success,
        **kwargs
    }


def _start_browser():
    global _playwright, _context, _page

    if _context is not None:
        return _safe_result(
            True,
            message="Browser already running.",
            url=_page.url if _page else None
        )

    try:
        _playwright = sync_playwright().start()

        _context = _playwright.chromium.launch_persistent_context(
            user_data_dir=str(PROFILE_DIR),
            headless=os.environ.get("ZEUS_BROWSER_HEADLESS", "") == "1",
            viewport={
                "width": 1400,
                "height": 900
            }
        )

        if _context.pages:
            _page = _context.pages[0]
        else:
            _page = _context.new_page()

        return _safe_result(
            True,
            message="Browser started."
        )

    except Exception as e:
        return _safe_result(
            False,
            error=str(e)
        )


def _stop_browser():
    global _playwright, _context, _page

    try:
        if _context:
            _context.close()

        if _playwright:
            _playwright.stop()

    finally:
        _page = None
        _context = None
        _playwright = None

    return _safe_result(
        True,
        message="Browser stopped."
    )


def get_page():
    global _page

    if _context is None:
        result = _start_browser()

        if not result["success"]:
            raise RuntimeError(
                result.get("error", "Browser failed to start.")
            )

    if _page is None or _page.is_closed():

        if _context.pages:
            _page = _context.pages[-1]
        else:
            _page = _context.new_page()

    return _page


def _browser_open(url):
    page = get_page()

    if not url.startswith(
        ("http://", "https://")
    ):
        url = "https://" + url

    try:
        page.goto(
            url,
            wait_until="domcontentloaded",
            timeout=30000
        )

        return _safe_result(
            True,
            title=page.title(),
            url=page.url
        )

    except Exception as e:
        return _safe_result(
            False,
            url=page.url,
            error=str(e)
        )


def _browser_state():
    page = get_page()

    try:
        body = page.locator("body")

        text = body.inner_text(
            timeout=5000
        )

        return _safe_result(
            True,
            title=page.title(),
            url=page.url,
            text=text[:12000]
        )

    except Exception as e:
        return _safe_result(
            False,
            url=page.url,
            error=str(e)
        )


def _browser_links():
    page = get_page()

    results = []

    try:
        links = page.locator("a:visible")
        count = min(
            links.count(),
            100
        )

        for i in range(count):

            link = links.nth(i)

            try:
                text = (
                    link.inner_text(
                        timeout=1000
                    )
                    .strip()
                )

                href = link.get_attribute(
                    "href"
                )

                if not text and not href:
                    continue

                results.append({
                    "index": i,
                    "text": text[:300],
                    "href": href
                })

            except Exception:
                continue

        return _safe_result(
            True,
            url=page.url,
            links=results
        )

    except Exception as e:
        return _safe_result(
            False,
            error=str(e)
        )


def _browser_click(text):
    page = get_page()

    try:
        locator = page.get_by_text(
            text,
            exact=True
        )

        if locator.count() == 0:
            locator = page.get_by_text(
                text,
                exact=False
            )

        count = locator.count()

        if count == 0:
            return _safe_result(
                False,
                message=f"No visible text matching '{text}'."
            )

        locator.first.click(
            timeout=5000
        )

        page.wait_for_timeout(750)

        return _safe_result(
            True,
            message=f"Clicked '{text}'.",
            title=page.title(),
            url=page.url
        )

    except Exception as e:
        return _safe_result(
            False,
            error=str(e)
        )


def _browser_fill(label, text):
    page = get_page()

    candidates = [
        lambda: page.get_by_label(
            label,
            exact=False
        ),
        lambda: page.get_by_placeholder(
            label,
            exact=False
        ),
        lambda: page.get_by_role(
            "textbox",
            name=label,
            exact=False
        )
    ]

    for candidate in candidates:

        try:
            locator = candidate()

            if locator.count() > 0:
                locator.first.fill(
                    text,
                    timeout=5000
                )

                return _safe_result(
                    True,
                    message=(
                        f"Filled '{label}' "
                        f"with {len(text)} characters."
                    )
                )

        except Exception:
            continue

    return _safe_result(
        False,
        message=(
            f"Could not find input "
            f"matching '{label}'."
        )
    )


def _browser_press(key):
    page = get_page()

    allowed = {
        "Enter",
        "Tab",
        "Escape",
        "ArrowUp",
        "ArrowDown",
        "ArrowLeft",
        "ArrowRight"
    }

    if key not in allowed:
        return _safe_result(
            False,
            message="Key blocked."
        )

    try:
        page.keyboard.press(key)

        page.wait_for_timeout(500)

        return _safe_result(
            True,
            message=f"Pressed {key}."
        )

    except Exception as e:
        return _safe_result(
            False,
            error=str(e)
        )


def _browser_back():
    page = get_page()

    try:
        page.go_back(
            wait_until="domcontentloaded",
            timeout=15000
        )

        return _safe_result(
            True,
            title=page.title(),
            url=page.url
        )

    except Exception as e:
        return _safe_result(
            False,
            error=str(e)
        )


# ============================================================ the browser thread

CALL_TIMEOUT_S = 60
_executor = concurrent.futures.ThreadPoolExecutor(max_workers=1, thread_name_prefix="zeus-browser")
_ASYNC_HINT = ("Webbläsaren kunde inte startas här (Playwright Sync API/asyncio). "
               "Använd fetch_url för att läsa sidan som text.")


def _reset():
    try:
        _stop_browser()
    except Exception:
        pass


def _guarded(fn, *args):
    try:
        return fn(*args)
    except Exception as e:
        _reset()
        msg = str(e)
        if "asyncio" in msg or "Sync API" in msg:
            msg = _ASYNC_HINT
        return _safe_result(False, error=msg[:500])


def _run(fn, *args):
    future = _executor.submit(_guarded, fn, *args)
    try:
        return future.result(timeout=CALL_TIMEOUT_S)
    except concurrent.futures.TimeoutError:
        _executor.submit(_reset)
        return _safe_result(False, error=f"Webbläsaren svarade inte inom {CALL_TIMEOUT_S} s; den startas om.")


def start_browser():
    return _run(_start_browser)


def stop_browser():
    return _run(_stop_browser)


def browser_open(url):
    return _run(_browser_open, url)


def browser_state():
    return _run(_browser_state)


def browser_links():
    return _run(_browser_links)


def browser_click(text):
    return _run(_browser_click, text)


def browser_fill(label, text):
    return _run(_browser_fill, label, text)


def browser_press(key):
    return _run(_browser_press, key)


def browser_back():
    return _run(_browser_back)
