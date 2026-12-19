// Sidans skript. Visar att funktionen i api/ svarar och bygger kontaktformuläret BARA när /api/konfig säger att
// en mottagare är konfigurerad. Annars visas inget formulär alls.
const el = (document, tag, egen = {}, barn = []) => {
  const e = Object.assign(document.createElement(tag), egen);
  barn.forEach((b) => e.appendChild(b));
  return e;
};

async function json(svar) {
  try { return svar && svar.ok ? await svar.json() : null; } catch { return null; }
}

export async function starta({ document, fetch }) {
  const status = document.getElementById('api-status');
  const halsa = await json(await fetch('/api/halsa').catch(() => null));
  if (status) status.textContent = halsa && halsa.ok ? 'Funktionen svarar.' : 'Funktionen svarar inte.';

  const konfig = await json(await fetch('/api/konfig').catch(() => null));
  const plats = document.getElementById('kontakt-plats');
  if (!plats || !konfig || konfig.kontakt !== true) return { kontakt: false };

  const email = el(document, 'input', { id: 'kontakt-email', name: 'email', type: 'email', required: true, autocomplete: 'email' });
  const meddelande = el(document, 'textarea', { id: 'kontakt-meddelande', name: 'meddelande', required: true, rows: 4, maxLength: 4000 });
  const falla = el(document, 'input', { name: 'webbplats', type: 'text', tabIndex: -1, autocomplete: 'off', hidden: true });
  const besked = el(document, 'p', { id: 'kontakt-status', role: 'status' });
  const form = el(document, 'form', { id: 'kontakt', method: 'post', action: '/api/kontakt', noValidate: true }, [
    ...(konfig.svar ? [el(document, 'p', {}, [el(document, 'label', { htmlFor: 'kontakt-email', textContent: 'E-post' }), email])] : []),
    el(document, 'p', {}, [el(document, 'label', { htmlFor: 'kontakt-meddelande', textContent: 'Meddelande' }), meddelande]),
    falla,
    el(document, 'button', { type: 'submit', textContent: 'Skicka meddelande' }),
  ]);
  form.dataset.zeusProv = 'kontakt';
  plats.appendChild(el(document, 'section', { id: 'kontakt-sektion' }, [
    el(document, 'h2', { textContent: 'Kontakta oss' }), form, besked,
  ]));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    besked.textContent = 'Skickar …';
    const svar = await fetch('/api/kontakt', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      credentials: 'omit',
      body: JSON.stringify({ ...(konfig.svar ? {email: email.value} : {}), meddelande: meddelande.value, webbplats: falla.value }),
    }).catch(() => null);
    const data = svar ? await svar.json().catch(() => null) : null;
    besked.textContent = svar?.ok && data?.ok ? 'Meddelandet är skickat.' : data?.fel || 'Det gick inte att skicka. Försök igen.';
  });
  return { kontakt: true };
}

if (typeof window !== 'undefined' && window.document) starta({ document: window.document, fetch: window.fetch.bind(window) });
