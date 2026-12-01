import { publicConfig } from '../config.mjs';
import { consentConfig } from '../consent-model.mjs';
export default { fetch(request) {
 try {
   const {ref,resource}=publicConfig(process.env), config=consentConfig(process.env,ref,resource.origin);
   const incoming=new URL(request.url);if(request.method!=='GET'||incoming.origin!==resource.origin)return new Response('Not found',{status:404});
   const data=JSON.stringify(config).replaceAll('<','\\u003c');
   return new Response(`<!doctype html><html lang="sv"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Zeus #1238 — testbehörighet</title><body><main><h1>Zeus #1238 – isolerat kommunikationsprov</h1><p>Logga endast in med det separata testkontot. Ingen produktionsåtkomst eller annan behörighet begärs.</p><form id="login"><label>E-post för testkontot <input id="email" type="email" required autocomplete="username"></label><br><label>Lösenord <input id="password" type="password" required autocomplete="current-password"></label><br><button type="submit">Logga in</button></form><section id="details" hidden><h2>Godkänn anslutning</h2><p id="client"></p><p id="scope"></p><p id="redirect"></p><button id="approve" type="button">Godkänn teståtkomst</button> <button id="deny" type="button">Neka</button></section><p id="message" role="status"></p></main><script id="config" type="application/json">${data}</script><script src="/oauth-client.js" defer></script></body></html>`,{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Content-Security-Policy':`default-src 'none'; script-src 'self'; connect-src ${config.supabaseUrl}; form-action 'none'; frame-ancestors 'none'; base-uri 'none'`,'Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff'}});
 }catch{return new Response('Pilot not configured',{status:503,headers:{'Cache-Control':'no-store'}});}
}};
