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
        const utsnitt = rects.map(rect => {
            const x = Math.max(0, Math.floor(rect.left)), y = Math.max(0, Math.floor(rect.top));
            const width = Math.min(innerWidth, Math.ceil(rect.right)) - x;
            const height = Math.min(innerHeight, Math.ceil(rect.bottom)) - y;
            return {x, y, width, height};
        });
        return {range, utsnitt};
    }

    const element = matches[0];
    element.scrollIntoView({block: 'center', inline: 'nearest', behavior: 'instant'});
    const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
    const fragments = [], rects = [];
    const owners = new Map();
    globalThis.zeusProbeTextOwners = [];
    globalThis.zeusProbeTextRanges = [];
    let length = 0;
    while (walker.nextNode()) {
        const node = walker.currentNode;
        if (node.nodeType === Node.ELEMENT_NODE && node.localName === 'br' && node.getClientRects().length > 0) {
            fragments.push(' ');
            length += 1;
        } else if (node.nodeType === Node.TEXT_NODE) {
            const seen = textRects(node);
            if (seen === null) continue;
            const owner = node.parentElement;
            if (!owners.has(owner)) {
                owners.set(owner, globalThis.zeusProbeTextOwners.length);
                globalThis.zeusProbeTextOwners.push(owner);
            }
            globalThis.zeusProbeTextRanges.push(seen.range);
            for (const rect of seen.utsnitt) rects.push([owners.get(owner), rect]);
            fragments.push(node.data);
            length += node.length;
        }
        if (length > 4 * maxText || rects.length > maxRects) return null;
    }
    const value = fragments.join('').replace(/\s+/gu, ' ').trim();
    return value && Array.from(value).length <= maxText ? {value, rects} : null;
}
"""


def _chrome_eval(session, context, expression, *, by_value=True):
    reply = session.send('Runtime.evaluate', {
        'contextId': context, 'expression': expression, 'returnByValue': by_value, 'timeout': 8000,
    })
    if 'exceptionDetails' in reply:
        raise ValueError('Chrome lämnade inget funktionsutfall')
    return reply['result']


def _textutsnitt(session, context, rects):
    """Avgränsa pixelprovet ytterligare där en annan nod fångar träffpunkten."""
    owners = {}
    utsnitt = []
    for index, ruta in rects:
        if index not in owners:
            owner = _chrome_eval(session, context, f'globalThis.zeusProbeTextOwners[{index}]', by_value=False)
            owners[index] = session.send('DOM.describeNode', {'objectId': owner['objectId']})['node']['backendNodeId']
        x, y, width, height = (ruta[key] for key in ('x', 'y', 'width', 'height'))
        if width < 1 or height < 1:
            return []
        targets = (
            session.send('DOM.getNodeForLocation', {
                'x': x + int(width * andel), 'y': y + height // 2, 'ignorePointerEventsNone': True,
            })['backendNodeId']
            for andel in (0.2, 0.5, 0.8)
        )
        if all(target == owners[index] for target in targets):
            utsnitt.append(ruta)
        else:
            borders = [x, x + width // 3, x + width * 2 // 3, x + width]
            utsnitt.extend(dict(ruta, x=left, width=right - left)
                           for left, right in zip(borders, borders[1:]) if right > left)
    if len(utsnitt) > _MAX_UTSNITT or sum(ruta['width'] * ruta['height'] for ruta in utsnitt) > _MAX_PIXLAR:
        return []
    return utsnitt


def _synlig_text(session, context, namn, sample):
    utsnitt = _textutsnitt(session, context, sample['rects'])
    if not utsnitt:
        return False
    viewport = session.send('Page.getLayoutMetrics')['cssVisualViewport']

    def bild(ruta):
        clip = dict(ruta, x=ruta['x'] + viewport['pageX'], y=ruta['y'] + viewport['pageY'], scale=1)
        return session.send('Page.captureScreenshot', {'clip': clip, 'captureBeyondViewport': False})['data']

    ursprungliga = [bild(ruta) for ruta in utsnitt]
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
        if not gomt or any(bild(ruta) == ursprunglig for ruta, ursprunglig in zip(utsnitt, ursprungliga)):
            return False
    finally:
        _chrome_eval(session, context, f'CSS.highlights.delete({namn})')
    return all(bild(ruta) == ursprunglig for ruta, ursprunglig in zip(utsnitt, ursprungliga))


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
