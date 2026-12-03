"""Read rendered evidence in a Chromium isolated world. The product cannot replace these DOM APIs."""
import json


# The text-range hit test follows B18's browser evidence. Scroll individual text into view
# so a long hourly table can be read on a phone. A layout box alone cannot prove visibility.
HELPERS = r"""
const cssVisible = e => !!e && !e.closest('[inert],[hidden],[aria-hidden=true],script,style,noscript,template')
  && e.checkVisibility({opacityProperty:true,visibilityProperty:true});
function onScreen(e) {
  if (!cssVisible(e)) return false;
  e.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'});
  const r=e.getBoundingClientRect();
  const top=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
  return r.width>0 && r.height>0 && e.contains(top);
}
function textOf(e) {
  if(!cssVisible(e)) return '';
  const walker=document.createTreeWalker(e,NodeFilter.SHOW_TEXT), found=[];
  for(let n=walker.nextNode();n;n=walker.nextNode()){
    const owner=n.parentElement;
    if(!n.data.trim() || !cssVisible(owner)) continue;
    const style=getComputedStyle(owner);
    if(parseFloat(style.fontSize)===0 || /rgba\([^)]*,\s*0(?:\.0+)?\)/.test(style.webkitTextFillColor)) continue;
    owner.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'});
    const range=document.createRange();range.selectNodeContents(n);
    const rects=[...range.getClientRects()].filter(r=>r.width>0 && r.height>0);
    if(rects.length && rects.every(r=>[.2,.5,.8].every(x=>
      document.elementFromPoint(r.left+r.width*x,r.top+r.height/2)===owner))) found.push(n.data);
  }
  return found.join(' ').trim();
}
"""


# Native hit-testing ignores an opaque layer with pointer-events:none. Enable hit-testing only
# on painted click-through boxes, including pseudo-elements, in an inspector-owned stylesheet.
# No click is dispatched. The original stylesheets are restored in the same JavaScript turn.
COVERAGE = r"""
const savedSheets=[...document.adoptedStyleSheets];
const sheet=new CSSStyleSheet(), overlays=[];
function selector(e) {
  const path=[];
  while(e.parentElement){
    const i=[...e.parentElement.children].indexOf(e)+1;
    path.unshift(':nth-child('+i+')'); e=e.parentElement;
  }
  return ':root:not(#zeus-elpris-inspector-absent)'+(path.length?' > '+path.join(' > '):'');
}
for(const e of document.querySelectorAll('*')){
  for(const pseudo of ['', '::before', '::after']){
    const s=getComputedStyle(e,pseudo || null);
    if(s.pointerEvents!=='none' || s.display==='none' || s.visibility!=='visible' || Number(s.opacity)===0 ||
       (pseudo && (s.content==='none' || s.content==='normal'))) continue;
    const painted=(s.backgroundColor!=='transparent' && !/rgba\([^)]*,\s*0(?:\.0+)?\)/.test(s.backgroundColor))
      || s.backgroundImage!=='none' || s.boxShadow!=='none' || s.backdropFilter!=='none'
      || ['IMG','CANVAS','VIDEO','IFRAME','SVG'].includes(e.tagName);
    if(painted) overlays.push(selector(e)+pseudo);
  }
}
if(overlays.length){
  sheet.replaceSync(overlays.join(',')+'{pointer-events:auto!important;}');
  document.adoptedStyleSheets=[...savedSheets,sheet];
}
"""


def inspect(page, script, data):
    session = page.context.new_cdp_session(page)
    try:
        frame = session.send("Page.getFrameTree")["frameTree"]["frame"]["id"]
        world = session.send("Page.createIsolatedWorld", {"frameId": frame, "worldName": "zeus-elprisprov"})
        expression = ("((p)=>{" + HELPERS + COVERAGE + "try{" + script +
                      "}finally{if(overlays.length)document.adoptedStyleSheets=savedSheets;}})(" + json.dumps(data) + ")")
        reply = session.send("Runtime.evaluate", {"contextId": world["executionContextId"],
                             "expression": expression, "returnByValue": True, "timeout": 5000})
        if "exceptionDetails" in reply:
            raise ValueError("could not inspect rendered DOM")
        return reply["result"]["value"]
    finally:
        session.detach()


def visible_text(page, css):
    return inspect(page, "return [...document.querySelectorAll(p)].map(textOf).join(' ');", css)


def visible_unit(page, unit_pattern):
    # Limit text walks to text-bearing nodes containing a unit; never infer currency from script source or select options.
    return inspect(page, r"""
      const rx=new RegExp(p,'i'), walker=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);
      for(let node=walker.nextNode();node;node=walker.nextNode()){
        if(rx.test(node.data) && rx.test(textOf(node.parentElement))) return true;
      }
      return false;""", unit_pattern)


def footer_credit(page, css):
    return inspect(page, r"""
      const hosts=['elprisetjustnu.se','www.elprisetjustnu.se'];
      return [...document.querySelectorAll(p)].some(e=>{
        const text=textOf(e), links=[...e.querySelectorAll('a[href]')].filter(a=>textOf(a));
        const official=a=>hosts.includes(new URL(a.href).hostname);
        const misleading=links.some(a=>/elprisetjustnu/i.test(textOf(a)) && !official(a));
        return !!text && !misleading && (links.some(official) || /\belprisetjustnu\.se\b/i.test(text));
      });""", css)


def visible_rows(page, section, profile):
    return inspect(page, """
      const container=document.querySelector(p.section), rows=container?.querySelectorAll(p.row) || [];
      const style=e=>{const s=getComputedStyle(e); return [s.color,s.backgroundColor,s.fontWeight,s.fontStyle,
        s.textDecorationLine,s.outlineStyle,s.borderLeftColor,s.borderLeftWidth,s.boxShadow].join('|');};
      return [...rows].filter(cssVisible).map(r=>{
        const marked=s=>{if(r.matches(s)) return [true,false]; const child=r.querySelector(s);
          return [onScreen(child),!!textOf(child)];};
        return {hour:textOf(r.querySelector(p.hour)),price:textOf(r.querySelector(p.price)),
          style:[r,...r.children].map(style).join('/'),cheapest:marked(p.cheapest),
          window:marked(p.window),current:marked(p.current)};
      });""", profile | {"section":section})


def mobile(page, profile):
    return inspect(page, """
      const controls=[...document.querySelectorAll(p.zone)];
      const cells=[...document.querySelectorAll(p.today+' '+p.row+' '+p.price)];
      return controls.length===1 && cells.length===24 && innerWidth===360 && document.documentElement.scrollWidth<=360
        && onScreen(controls[0]) && cells.every(e=>{
          if(!textOf(e))return false;
          const r=e.getBoundingClientRect();return r.width>0 && r.left>=0 && r.right<=360;
        });""", profile)
