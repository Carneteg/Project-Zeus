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
({ids, maxText}) => {
    const candidates = new Map(ids.map(id => [id, []]));
    for (const element of document.querySelectorAll('[id]')) {
        const matches = candidates.get(element.id);
        if (matches && matches.length < 2) matches.push(element);
    }

    const ignored = 'head,noscript,script,style,template,canvas,iframe,object,embed,dialog:not([open])';
    const clipping = new Set(['hidden', 'clip']);
    const styles = new WeakMap();
    const styleFor = element => {
        if (!styles.has(element)) styles.set(element, getComputedStyle(element));
        return styles.get(element);
    };
    function visibleText(node) {
        const textStyle = styleFor(node.parentElement);
        if (parseFloat(textStyle.fontSize) === 0 ||
            /^rgba\([^)]*,\s*0(?:\.0+)?\)$/.test(textStyle.webkitTextFillColor)) return false;
        let left = 0, top = 0, right = innerWidth, bottom = innerHeight;
        let child = null;
        for (let element = node.parentElement; element; child = element, element = element.parentElement) {
            if (element.matches(ignored + ',[hidden],[inert],[aria-hidden="true"]')) return false;
            if (element.localName === 'details' && !element.open &&
                child !== Array.from(element.children).find(e => e.localName === 'summary')) return false;
            const style = styleFor(element);
            if (style.display === 'none' || ['hidden', 'collapse'].includes(style.visibility) ||
                style.contentVisibility === 'hidden' || Number(style.opacity) === 0 ||
                /\bopacity\(0(?:%|\.0+)?\)/.test(style.filter) ||
                style.clip !== 'auto' || style.clipPath !== 'none' || style.maskImage !== 'none') return false;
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
        const owner = node.parentElement;
        return rects.length > 0 && rects.every(rect => {
            if (rect.left < left - 0.5 || rect.top < top - 0.5 || rect.right > right + 0.5 ||
                rect.bottom > bottom + 0.5) return false;
            // Text in a fixed loading layer's shadow still has layout boxes.
            // Chromium's hit testing can detect coverage at points on the text.
            return [0.2, 0.5, 0.8].every(x =>
                document.elementFromPoint(rect.left + rect.width * x, rect.top + rect.height / 2) === owner);
        });
    }

    const results = Object.create(null);
    for (const [id, elements] of candidates) {
        if (elements.length !== 1) continue;
        const element = elements[0];
        element.scrollIntoView({block: 'center', inline: 'nearest', behavior: 'instant'});
        const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
        const fragments = [];
        let length = 0;
        while (walker.nextNode()) {
            const node = walker.currentNode;
            if (node.nodeType === Node.ELEMENT_NODE && node.localName === 'br' && node.getClientRects().length > 0) {
                fragments.push(' ');
                length += 1;
            } else if (node.nodeType === Node.TEXT_NODE && visibleText(node)) {
                fragments.push(node.data);
                length += node.length;
            }
            if (length > 4 * maxText) break;
        }
        if (length > 4 * maxText) continue;
        const value = fragments.join('').replace(/\s+/gu, ' ').trim();
        if (value && Array.from(value).length <= maxText) results[id] = value;
    }
    return results;
}
"""


def utslag_i_dom(page, krav):
    """Läs den renderade huvudramen i en miljö med Chromes egna DOM-funktioner."""
    session = page.context.new_cdp_session(page)
    try:
        frame = session.send('Page.getFrameTree')['frameTree']['frame']['id']
        world = session.send('Page.createIsolatedWorld', {'frameId': frame, 'worldName': 'zeus-leveransprov'})
        inputs = json.dumps({'ids': krav, 'maxText': MAX_TEXT})
        reply = session.send('Runtime.evaluate', {
            'contextId': world['executionContextId'], 'expression': f'({_FUNKTIONSPROV})({inputs})',
            'returnByValue': True, 'timeout': 8000,
        })
        result = reply.get('result', {}).get('value')
        if 'exceptionDetails' in reply or not isinstance(result, dict):
            raise ValueError('Chrome lämnade inget funktionsutfall')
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
