// Kör Vercel-funktionens vanliga ingång med kontrollerade svar från de två Supabase-läsningarna.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import kundprov from '../sites-admin/api/kundprov.mjs';

const elpris = '34892b56-244f-4bb0-b2f0-b39827af8644';
const other = '00000000-0000-4000-8000-000000000021';
const auth = 'Bearer session-fixture';
async function run(id, {token=auth, admin=true, adminStatus=200, project=[{id,slug:'elpriskollen'}], projectStatus=200}={}) {
  const calls = [];
  globalThis.fetch = async (url, options) => {
    assert.equal(options.headers.Authorization, auth);
    assert.equal(options.redirect, 'error');
    assert.match(options.headers.apikey, /^sb_publishable_/);
    const target = new URL(url);
    assert.equal(target.origin, 'https://zxxxmxrhvhxpvgqebqhb.supabase.co');
    calls.push(target.pathname);
    if (target.pathname.endsWith('/is_admin')) return Response.json(admin,{status:adminStatus});
    assert.equal(target.pathname, '/rest/v1/board_projects');
    assert.equal(target.searchParams.get('id'), 'eq.'+id);
    return Response.json(project,{status:projectStatus});
  };
  const res = {headers:{},setHeader(k,v){this.headers[k]=v;},status(n){this.code=n;return this;},
    json(d){this.body=d;}, end(){}};
  await kundprov({method:'GET',url:'/api/kundprov?projekt='+id,headers:{authorization:token}},res);
  assert.equal(res.headers['Cache-Control'],'private, no-store');
  assert.equal(res.headers.Vary,'Authorization');
  return {res,calls};
}
const authorized = await run(elpris);
assert.equal(authorized.res.code,200);
const panel = authorized.res.body.prov;
assert.equal(panel.slug,'elpriskollen');
assert.match(panel.fynd.kalla,/\/pull\/1253#issuecomment-/);
assert.match(panel.rapport,/\/blob\/[a-f0-9]{40}\/docs\/prov\/kundpanel\//);
for (const [options,code,callCount] of [
  [{token:null},401,0],[{admin:false},403,1],[{adminStatus:401},401,1],[{adminStatus:500},503,1],
  [{project:[]},404,2],[{project:[{id:other,slug:'elpriskollen'}]},404,2],[{projectStatus:503},503,2]
]) {
  const {res,calls}=await run(elpris,options);
  assert.equal(res.code,code); assert.equal(calls.length,callCount); assert.equal(res.body,undefined);
}
assert.equal((await run(other)).res.body.prov,null);
assert.equal((await run(elpris,{project:[{id:elpris,slug:'annat-projekt'}]})).res.body.prov,null);
const html = readFileSync(new URL('../sites-admin/v3/index.html',import.meta.url),'utf8');
for (const privateValue of [elpris, panel.provtid, panel.sammanfattning, panel.rapport, panel.fynd.rubrik,panel.fynd.kalla]) {
  assert(!html.includes(privateValue),'Privat provtext i den publika klienten');
}
if(process.argv.includes('--json'))console.log(JSON.stringify(authorized.res.body));
