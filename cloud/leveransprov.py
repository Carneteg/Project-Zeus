"""Läs av namngivna funktionselement i Chromes renderade sida."""

import json
import re
import sys


_KRAV_ID = re.compile(r"WEBBPROV: ([a-z][a-z0-9_-]{0,62}) \| ")
MAX_TEXT = 160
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
    """Ett äldre grönt prisbevis får inte tolkas som ett utfört funktionsprov."""
    varden = kvitto.get("varden") or {}
    prov = varden.get("webblasarprov") or {}
    funktion = prov.get("funktion") or {}
    utslag = funktion.get("utslag")
    return (bool(krav) and prov.get("gick") is True
            and funktion.get("version") == 1 and funktion.get("mergad_sha") == sha
            and isinstance(utslag, dict) and utslag.keys() == set(krav)
            and all(varde is True for varde in utslag.values()))


_FUNKTIONSPROV = r"""
({id, maxText}) => {
    const matches = Array.from(document.querySelectorAll('[id]')).filter(element => element.id === id);
    if (matches.length !== 1) return null;

    const ignored = 'head,noscript,script,style,template,canvas,iframe,object,embed,dialog:not([open])';
    const clipping = new Set(['hidden', 'clip']);
    const styles = new WeakMap();
    const styleFor = element => {
        if (!styles.has(element)) styles.set(element, getComputedStyle(element));
        return styles.get(element);
    };
    function textPoints(node) {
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
        return rects.flatMap(rect => [0.2, 0.5, 0.8].map(x => [
            Math.floor(rect.left + rect.width * x), Math.floor(rect.top + rect.height / 2),
        ]));
    }

    const element = matches[0];
    element.scrollIntoView({block: 'center', inline: 'nearest', behavior: 'instant'});
    const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
    const fragments = [], points = [];
    const owners = new Map();
    globalThis.zeusProbeTextOwners = [];
    let length = 0;
    while (walker.nextNode()) {
        const node = walker.currentNode;
        if (node.nodeType === Node.ELEMENT_NODE && node.localName === 'br' && node.getClientRects().length > 0) {
            fragments.push(' ');
            length += 1;
        } else if (node.nodeType === Node.TEXT_NODE) {
            const seen = textPoints(node);
            if (seen === null) continue;
            const owner = node.parentElement;
            if (!owners.has(owner)) {
                owners.set(owner, globalThis.zeusProbeTextOwners.length);
                globalThis.zeusProbeTextOwners.push(owner);
            }
            for (const [x, y] of seen) points.push([owners.get(owner), x, y]);
            fragments.push(node.data);
            length += node.length;
        }
        if (length > 4 * maxText || points.length > 192) return null;
    }
    const value = fragments.join('').replace(/\s+/gu, ' ').trim();
    return value && Array.from(value).length <= maxText ? {value, points} : null;
}
"""


def _chrome_eval(session, context, expression, *, by_value=True):
    reply = session.send('Runtime.evaluate', {
        'contextId': context, 'expression': expression, 'returnByValue': by_value, 'timeout': 8000,
    })
    if 'exceptionDetails' in reply:
        raise ValueError('Chrome lämnade inget funktionsutfall')
    return reply['result']


def _obehindrad_text(session, context, points):
    owners = {}
    for index, x, y in points:
        if index not in owners:
            owner = _chrome_eval(session, context, f'globalThis.zeusProbeTextOwners[{index}]', by_value=False)
            owners[index] = session.send('DOM.describeNode', {'objectId': owner['objectId']})['node']['backendNodeId']
        # CDP checks the actual hit, including painted elements with pointer-events:none.
        hit = session.send('DOM.getNodeForLocation', {'x': x, 'y': y, 'ignorePointerEventsNone': True})
        if hit['backendNodeId'] != owners[index]:
            return False
    return bool(points)


def utslag_i_dom(page, krav):
    """Läs den renderade huvudramen i en miljö med Chromes egna DOM-funktioner."""
    session = page.context.new_cdp_session(page)
    try:
        frame = session.send('Page.getFrameTree')['frameTree']['frame']['id']
        world = session.send('Page.createIsolatedWorld', {'frameId': frame, 'worldName': 'zeus-leveransprov'})
        context = world['executionContextId']
        result = {}
        for namn in krav:
            inputs = json.dumps({'id': namn, 'maxText': MAX_TEXT})
            sample = _chrome_eval(session, context, f'({_FUNKTIONSPROV})({inputs})')['value']
            if sample and _obehindrad_text(session, context, sample['points']):
                result[namn] = sample['value']
        return result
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
                if response is None or not response.ok or page.url != url:
                    return 1
                try:
                    page.wait_for_load_state('networkidle', timeout=10000)
                except TimeoutError:
                    pass  # sajter med pågående nätverk bedöms på sitt nuvarande renderade tillstånd
                observed = utslag_i_dom(page, krav)
                if page.url != url:
                    return 1
        except (Error, KeyError, ValueError):
            return 1
    print(json.dumps(observed, ensure_ascii=True))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
