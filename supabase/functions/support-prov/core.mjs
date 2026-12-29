// Smal ingång för det privata supportprovet (531). service_role lämnar aldrig funktionen, och PostgreSQL prövar provets nyckel.
const metoder = {
  lamna: { rpc: 'zeus_support_prov_lamna_531', falt: ['p_ref'] },
  las: { rpc: 'zeus_support_prov_svar_531', falt: ['p_ref'] },
  kvittera: { rpc: 'zeus_support_prov_kvittera_531', falt: ['p_ref', 'p_handelse'] },
};
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const json = (data, status = 200) => Response.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

async function lasText(strom, tak) {
  if (!strom) return '';
  const lasare = strom.getReader();
  const avkodare = new TextDecoder();
  let storlek = 0, text = '';
  for (;;) {
    const { done, value } = await lasare.read();
    if (done) return text + avkodare.decode();
    storlek += value.byteLength;
    if (storlek > tak) {
      await lasare.cancel();
      throw new Error('for stor');
    }
    text += avkodare.decode(value, { stream: true });
  }
}

const arObjekt = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);

export function provHandler({ url, serviceKey, fetcher = fetch }) {
  return async (request) => {
    if (request.method !== 'POST') return json({ fel: 'Bara POST' }, 405);
    const auth = request.headers.get('authorization') || '';
    if (!auth.startsWith('Bearer ') || auth.length < 39 || auth.length > 519) return json({ fel: 'Nyckel saknas' }, 401);
    if (!url || !serviceKey) return json({ fel: 'Tjänsten är inte inställd' }, 503);
    let kropp;
    try {
      kropp = JSON.parse(await lasText(request.body, 2048));
    } catch {
      return json({ fel: 'Ogiltigt anrop' }, 400);
    }
    const metod = arObjekt(kropp) && Object.hasOwn(metoder, kropp.metod) ? metoder[kropp.metod] : null;
    const args = kropp?.args;
    if (!metod || !arObjekt(args) || typeof kropp.provId !== 'string' || !UUID.test(kropp.provId) || !UUID.test(args.p_ref)
        || Object.keys(kropp).some((k) => !['provId', 'metod', 'args'].includes(k))
        || Object.keys(args).length !== metod.falt.length || !metod.falt.every((f) => typeof args[f] === 'string')) {
      return json({ fel: 'Ogiltigt anrop' }, 400);
    }
    try {
      const svar = await fetcher(`${url}/rest/v1/rpc/${metod.rpc}`, {
        method: 'POST',
        headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_id: kropp.provId, p_nyckel: auth.slice(7), ...args }),
        redirect: 'manual',
        signal: AbortSignal.timeout(10000),
      });
      if (!svar.ok) {
        await svar.body?.cancel();
        // 400 är databasens egen spärr. Allt annat (även 401 och 404) är Zeus fel, och då får produkten försöka igen.
        return svar.status === 400 ? json({ fel: 'Nekat' }, 403) : json({ fel: 'Zeus svarar inte' }, 503);
      }
      const data = JSON.parse(await lasText(svar.body, 8192));
      return arObjekt(data) ? json(data) : json({ fel: 'Zeus svarar inte' }, 503);
    } catch {
      return json({ fel: 'Zeus svarar inte' }, 503);
    }
  };
}
