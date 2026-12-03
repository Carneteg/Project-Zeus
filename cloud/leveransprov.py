"""Läs av namngivna funktionselement i Chromes renderade sida."""

import json
import re
import secrets
import sys


_KRAV_ID = re.compile(r"WEBBPROV: ([a-z][a-z0-9_-]{0,62}) \| ")
MAX_TEXT = 160
_MAX_UTSNITT = 24
_MAX_PIXLAR = 262144
_YTTER_BLANKTECKEN = " \t\r\n\f\v"


def krav_id(klart_nar):
    """None för prisprovet, en tuple av godkända id:n för ett funktionsprov."""
    rader = [rad.strip(_YTTER_BLANKTECKEN) for rad in klart_nar if isinstance(rad, str)
             and rad.strip(_YTTER_BLANKTECKEN).startswith("WEBBPROV:")]
    if not rader:
        return None
    if len(rader) > 5:
        return ()
    matchningar = [_KRAV_ID.match(rad) for rad in rader]
    if not all(matchningar):
        return ()
    namn = tuple(match.group(1) for match in matchningar)
    return namn if len(set(namn)) == len(namn) else ()


def har_funktionsbevis(kvitto, sha, krav):
    """Godta bara sparade funktionsprov med en verifierad, fast driftsättning."""
    varden = kvitto.get("varden")
    prov = varden.get("webblasarprov") if isinstance(varden, dict) else None
    funktion = prov.get("funktion") if isinstance(prov, dict) else None
    release = funktion.get("release") if isinstance(funktion, dict) else None
    if not isinstance(release, dict):
        return False
    utslag = funktion.get("utslag")
    deployment = release.get("deployment_id")
    return (bool(krav) and prov.get("gick") is True
            and funktion.get("version") == 2 and funktion.get("mergad_sha") == sha
            and release.get("sha") == sha and isinstance(deployment, str)
            and re.fullmatch(r"dpl_[A-Za-z0-9]{1,120}", deployment) is not None
            and release.get("alias_revision_source") == "updatedAt"
            and isinstance(utslag, dict) and utslag.keys() == set(krav)
            and all(varde is True for varde in utslag.values()))


_FUNKTIONSPROV = r"""
({id, maxText, maxRects}) => {
    const matches = Array.from(document.querySelectorAll('[id]')).filter(element => element.id === id);
    if (matches.length !== 1) return null;

    const ignored = 'head,noscript,script,style,template,canvas,iframe,object,embed,dialog:not([open])';
    const clipping = new Set(['hidden', 'clip']);
    const styles = new WeakMap();
    const graphemes = new Intl.Segmenter('sv', {granularity: 'grapheme'});
    const styleFor = element => {
        if (!styles.has(element)) styles.set(element, getComputedStyle(element));
        return styles.get(element);
    };
    function textRects(node) {
        const textStyle = styleFor(node.parentElement);
        if (parseFloat(textStyle.fontSize) === 0 ||
            /^rgba\([^)]*,\s*0(?:\.0+)?\)$/.test(textStyle.webkitTextFillColor)) return null;
        let left = 0, top = 0, right = innerWidth, bottom = innerHeight;
        let child = null;
        for (let element = node.parentElement; element; child = element, element = element.parentElement) {
            if (element.matches(ignored + ',[hidden],[inert],[aria-hidden="true"]')) return null;
            if (element.localName === 'details' && !element.open &&
                child !== Array.from(element.children).find(e => e.localName === 'summary')) return null;
            const style = styleFor(element);
            if (style.display === 'none' || ['hidden', 'collapse'].includes(style.visibility) ||
                style.contentVisibility === 'hidden' || Number(style.opacity) === 0 ||
                /\bopacity\(0(?:%|\.0+)?\)/.test(style.filter) ||
                style.clip !== 'auto' || style.clipPath !== 'none' || style.maskImage !== 'none') return null;
            if (element !== document.documentElement && element !== document.body &&
                (clipping.has(style.overflowX) || clipping.has(style.overflowY))) {
                const clip = element.getBoundingClientRect();
                if (clipping.has(style.overflowX)) {
                    left = Math.max(left, clip.left + element.clientLeft);
                    right = Math.min(right, clip.left + element.clientLeft + element.clientWidth);
                }
                if (clipping.has(style.overflowY)) {
                    top = Math.max(top, clip.top + element.clientTop);
                    bottom = Math.min(bottom, clip.top + element.clientTop + element.clientHeight);
                }
            }
        }
        const range = document.createRange();
        range.selectNodeContents(node);
        const rects = Array.from(range.getClientRects()).filter(rect => rect.width > 0 && rect.height > 0);
        if (rects.length === 0 || rects.some(rect => rect.left < left - 0.5 || rect.top < top - 0.5 ||
            rect.right > right + 0.5 || rect.bottom > bottom + 0.5)) return null;
        return {range, lines: rects.length};
    }

    const element = matches[0];
    element.scrollIntoView({block: 'center', inline: 'nearest', behavior: 'instant'});
    const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
    const fragments = [], cells = [];
    globalThis.zeusProbeTextRanges = [];
    let length = 0, lines = 0;
    while (walker.nextNode()) {
        const node = walker.currentNode;
        if (node.nodeType === Node.ELEMENT_NODE && node.localName === 'br' && node.getClientRects().length > 0) {
            fragments.push(' ');
            length += 1;
        } else if (node.nodeType === Node.TEXT_NODE) {
            const seen = textRects(node);
            if (seen === null) continue;
            length += node.length;
            lines += seen.lines;
            if (length > 4 * maxText || lines > maxRects) return null;
            const glyph = document.createRange();
            for (const {segment, index} of graphemes.segment(node.data)) {
                if (!segment.trim()) continue;
                glyph.setStart(node, index);
                glyph.setEnd(node, index + segment.length);
                const rect = glyph.getBoundingClientRect();
                const left = Math.max(0, Math.ceil(rect.left - 0.5));
                const top = Math.max(0, Math.ceil(rect.top - 0.5));
                const right = Math.min(innerWidth, Math.ceil(rect.right - 0.5));
                const bottom = Math.min(innerHeight, Math.ceil(rect.bottom - 0.5));
                if (right <= left || bottom <= top || cells.length >= maxText) return null;
                // Chromium can round neighbouring ranges onto one shared boundary pixel.
                if (cells.some(([a, b, c, d]) => Math.min(right, c) - Math.max(left, a) > 1 &&
                    Math.min(bottom, d) - Math.max(top, b) > 1)) return null;
                cells.push([left, top, right, bottom]);
            }
            globalThis.zeusProbeTextRanges.push(seen.range);
            fragments.push(node.data);
        }
    }
    const value = fragments.join('').replace(/\s+/gu, ' ').trim();
    return value && cells.length && Array.from(value).length <= maxText ? {value, cells} : null;
}
"""


_PIXELPROV = r"""
async ({before, hidden, x, y, width, height, cells}) => {
    async function pixels(png) {
        const bytes = Uint8Array.from(atob(png), char => char.charCodeAt(0));
        const bitmap = await createImageBitmap(new Blob([bytes], {type: 'image/png'}));
        try {
            if (bitmap.width !== width || bitmap.height !== height) return null;
            const context = new OffscreenCanvas(width, height).getContext('2d');
            context.drawImage(bitmap, 0, 0);
            return context.getImageData(0, 0, width, height).data;
        } finally {
            bitmap.close();
        }
    }
    const shown = await pixels(before), removed = await pixels(hidden);
    if (!shown || !removed) return false;
    const coverage = new Uint8Array(width * height);
    for (const [left, top, right, bottom] of cells) {
        for (let row = top - y; row < bottom - y; row++) {
            for (let col = left - x; col < right - x; col++) coverage[row * width + col]++;
        }
    }
    return cells.every(([left, top, right, bottom]) => {
        for (let row = top - y; row < bottom - y; row++) {
            for (let col = left - x; col < right - x; col++) {
                const pixel = row * width + col;
                if (coverage[pixel] !== 1) continue;
                const i = 4 * pixel;
                if (shown[i] !== removed[i] || shown[i + 1] !== removed[i + 1] ||
                    shown[i + 2] !== removed[i + 2] || shown[i + 3] !== removed[i + 3]) return true;
            }
        }
        return false;
    });
}
"""


def _chrome_eval(session, context, expression, *, await_promise=False):
    reply = session.send('Runtime.evaluate', {
        'contextId': context, 'expression': expression, 'returnByValue': True,
        'awaitPromise': await_promise, 'timeout': 8000,
    })
    if 'exceptionDetails' in reply:
        raise ValueError('Chrome lämnade inget funktionsutfall')
    return reply['result']


def _synlig_text(session, context, namn, sample):
    cells = sample['cells']
    x = min(cell[0] for cell in cells)
    y = min(cell[1] for cell in cells)
    width = max(cell[2] for cell in cells) - x
    height = max(cell[3] for cell in cells) - y
    if width * height > _MAX_PIXLAR:
        return False
    viewport = session.send('Page.getLayoutMetrics')['cssVisualViewport']
    clip = {'x': x + viewport['pageX'], 'y': y + viewport['pageY'], 'width': width, 'height': height, 'scale': 1}

    def bild():
        return session.send('Page.captureScreenshot', {'clip': clip, 'captureBeyondViewport': False})['data']

    ursprunglig = bild()
    try:
        # A custom highlight changes only the sampled text ranges.
        gomt = _chrome_eval(session, context, f"""
            (() => {{
                const marker = new Highlight(...globalThis.zeusProbeTextRanges);
                marker.priority = 2147483647;
                CSS.highlights.set({namn}, marker);
                return CSS.highlights.get({namn}) === marker;
            }})()
        """)['value']
        if not gomt:
            return False
        dold = bild()
    finally:
        _chrome_eval(session, context, f'CSS.highlights.delete({namn})')
    if dold == ursprunglig or bild() != ursprunglig:
        return False
    inputs = json.dumps({'before': ursprunglig, 'hidden': dold, 'x': x, 'y': y,
                         'width': width, 'height': height, 'cells': cells})
    return _chrome_eval(session, context, f'({_PIXELPROV})({inputs})', await_promise=True)['value'] is True


def utslag_i_dom(page, krav):
    """Läs den renderade huvudramen i en miljö med Chromes egna DOM-funktioner."""
    session = page.context.new_cdp_session(page)
    try:
        frame = session.send('Page.getFrameTree')['frameTree']['frame']['id']
        world = session.send('Page.createIsolatedWorld', {'frameId': frame, 'worldName': 'zeus-leveransprov'})
        context = world['executionContextId']
        session.send('DOM.enable')
        session.send('CSS.enable')
        sheet = session.send('CSS.createStyleSheet', {'frameId': frame})['styleSheetId']
        prov_namn = 'zeus-prov-' + secrets.token_hex(8)
        stil = f'::highlight({prov_namn}) {{ color: transparent !important; }}'
        session.send('CSS.setStyleSheetText', {'styleSheetId': sheet, 'text': stil})
        try:
            markering = json.dumps(prov_namn)
            result = {}
            for namn in krav:
                inputs = json.dumps({'id': namn, 'maxText': MAX_TEXT, 'maxRects': _MAX_UTSNITT})
                sample = _chrome_eval(session, context, f'({_FUNKTIONSPROV})({inputs})')['value']
                if sample and _synlig_text(session, context, markering, sample):
                    result[namn] = sample['value']
            return result
        finally:
            session.send('CSS.setStyleSheetText', {'styleSheetId': sheet, 'text': ''})
    finally:
        session.detach()


def main(argv):
    """Körs från projektpr i en separat tidsbegränsad process med tom miljö."""
    from playwright.sync_api import Error, TimeoutError, sync_playwright

    if len(argv) < 4:
        return 2
    binar, url, user_agent, *krav = argv
    with sync_playwright() as pw:
        try:
            with pw.chromium.launch(executable_path=binar, chromium_sandbox=True, timeout=10000) as browser:
                page = browser.new_page(user_agent=user_agent)
                response = page.goto(url, wait_until='load', timeout=25000)
                if (response is None or not response.ok or response.url != url or page.url != url
                        or response.request.redirected_from is not None):
                    return 1
                try:
                    page.wait_for_load_state('networkidle', timeout=10000)
                except TimeoutError:
                    pass  # sajter med pågående nätverk bedöms på sitt nuvarande renderade tillstånd
                observed = utslag_i_dom(page, krav) if krav else {}
                if page.url != url:
                    return 1
        except (Error, KeyError, ValueError):
            return 1
    print(json.dumps(observed, ensure_ascii=True))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
