// Minsta DOM för proven: element med barn, egenskaper, dataset och händelser. Inget nätverk.
export function skapaDokument(platser = {}) {
  const alla = [];
  const element = (tag) => {
    const el = {
      tagName: String(tag).toUpperCase(), children: [], dataset: {}, textContent: '', lyssnare: {},
      appendChild(b) { el.children.push(b); return b; },
      replaceChildren(...b) { el.children = b; },
      addEventListener(typ, fn) { el.lyssnare[typ] = fn; },
      getAttribute(n) {
        const k = n.slice(5).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
        return n.startsWith('data-') && Object.hasOwn(el.dataset, k) ? el.dataset[k] : null;
      },
    };
    alla.push(el);
    return el;
  };
  const doc = { createElement: element, getElementById: (id) => alla.find((e) => e.id === id) || null };
  for (const [id, data] of Object.entries(platser)) Object.assign(element('div'), { id }).dataset = { ...data };
  return doc;
}

export const under = (el) => [el, ...el.children.flatMap(under)];
export const hitta = (el, pred) => under(el).find(pred) || null;
export const markorer = (el) => under(el).map((e) => e.dataset.zeusProv).filter(Boolean);
