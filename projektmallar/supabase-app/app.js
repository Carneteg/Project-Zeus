// Inloggning (e-postlänk) och användarens egna rader (RLS). Adress och publik nyckel från /api/konfig
// (miljövariabler i Vercel); utan dem visas ingen inloggning och inga data.
export async function starta({ document, fetch, skapaKlient, location }) {
  const el = (tag, egen = {}, barn = []) => {
    const e = Object.assign(document.createElement(tag), egen);
    barn.forEach((b) => e.appendChild(b));
    return e;
  };
  const [status, login, data] = ['status', 'inloggning-plats', 'data-plats'].map((id) => document.getElementById(id));
  const svar = await fetch('/api/konfig').catch(() => null);
  const k = svar && svar.ok ? await svar.json().catch(() => null) : null;
  if (!k || !k.supabaseUrl || !k.supabaseAnonKey) {
    status.textContent = 'Inloggningen är inte konfigurerad ännu.';
    return null;
  }
  const sb = await skapaKlient(k.supabaseUrl, k.supabaseAnonKey);

  function visaInloggning() {
    data.replaceChildren();
    const email = el('input', { id: 'login-email', name: 'email', type: 'email', required: true, autocomplete: 'email' });
    const form = el('form', { id: 'inloggning', noValidate: true }, [
      el('label', { htmlFor: 'login-email', textContent: 'E-post' }), email,
      el('button', { type: 'submit', textContent: 'Skicka inloggningslänk' }),
    ]);
    form.dataset.zeusProv = 'inloggning';
    form.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const adress = String(email.value || '').trim();
      if (adress.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(adress)) {
        status.textContent = 'Ange en giltig e-postadress.';
        return;
      }
      const { error } = await sb.auth.signInWithOtp({ email: adress, options: { emailRedirectTo: location.origin } });
      status.textContent = error ? 'Det gick inte att skicka länken.' : 'Kolla din e-post.';
    });
    login.replaceChildren(form);
  }

  async function visaData() {
    login.replaceChildren();
    const { data: rader, error } = await sb.from('anteckningar').select('id, text, skapad').order('skapad', { ascending: false });
    const lista = el('ul', {}, (rader || []).map((r) => el('li', { textContent: r.text })));
    lista.dataset.zeusProv = 'data';
    const text = el('input', { id: 'ny-text', name: 'text', required: true, maxLength: 2000 });
    const ny = el('form', { id: 'ny-anteckning', noValidate: true }, [text, el('button', { type: 'submit', textContent: 'Spara' })]);
    ny.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const t = String(text.value || '').trim();
      const { error: fel } = t ? await sb.from('anteckningar').insert({ text: t }) : {};
      if (fel) status.textContent = 'Det gick inte att spara.';
      else if (t) await visaData();
    });
    const ut = el('button', { type: 'button', textContent: 'Logga ut', onclick: () => sb.auth.signOut() });
    data.replaceChildren(el('section', {}, [lista, ny, ut]));
    status.textContent = error ? 'Kunde inte läsa raderna.' : '';
  }

  const { data: s } = await sb.auth.getSession();
  await (s && s.session ? visaData() : visaInloggning());
  sb.auth.onAuthStateChange((_h, session) => (session ? visaData() : visaInloggning()));
  return sb;
}

if (typeof window !== 'undefined' && window.document) {
  starta({
    document: window.document,
    fetch: window.fetch.bind(window),
    location: window.location,
    skapaKlient: async (url, nyckel) => (await import('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/+esm')).createClient(url, nyckel),
  });
}
