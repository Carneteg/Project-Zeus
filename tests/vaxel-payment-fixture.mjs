// Compatibility adapter for the existing HTTP scenarios. It only supplies a
// synthetic RPC/RETURNING database; transaction/replay rules are tested in PG.
export function paymentFixtureHandler(handler) {
  return async request => {
    const fixtureFetch=globalThis.fetch;
    globalThis.fetch=async (url,init={}) => {
      const u=new URL(url);
      if(u.origin==='https://db.invalid' && u.pathname.endsWith('/rpc/zeus_vaxel_reservera_324')) {
        const p=JSON.parse(init.body);
        const response=await fixtureFetch('https://db.invalid/rest/v1/zeus_vaxel_log',{
          ...init,body:JSON.stringify(p.p_rad)});
        if(!response.ok)return response;
        const rows=await response.json();
        const rad=Array.isArray(rows)&&rows.length===1&&rows[0]&&typeof rows[0]==='object'
          ? {...p.p_rad,status:'reserverad',...rows[0]}:null;
        // Keep malformed receipt tests malformed, including multiple rows.
        return Response.json(Array.isArray(rows)&&rows.length===1 ? {
          duplicate:false,v5:false,request_key:p.p_request_key,request_sha256:p.p_request_sha256,
          forsok:p.p_forsok,http_id:p.p_http_id,ordinal:p.p_forsok,rad,
        } : rows);
      }
      const response=await fixtureFetch(url,init);
      if(u.origin==='https://db.invalid' && u.pathname.endsWith('/zeus_vaxel_log') &&
          init.method==='PATCH' && response.status===204) {
        return Response.json([{id:u.searchParams.get('id').slice(3),...JSON.parse(init.body)}]);
      }
      return response;
    };
    try{return await handler(request);}finally{globalThis.fetch=fixtureFetch;}
  };
}
