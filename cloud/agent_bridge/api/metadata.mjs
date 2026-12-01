/* OAuth Protected Resource Metadata; intentionally excludes every secret. */
export default { fetch() {
  const env=process.env;
  try {
    const resource=new URL(env.ZEUS_BRIDGE_RESOURCE_URL),issuer=new URL(env.ZEUS_BRIDGE_AUTH_ISSUER),ref=env.ZEUS_BRIDGE_PREVIEW_REF;
    if(env.ZEUS_BRIDGE_MODE!=='isolated-preview'||!/^([a-z]{20})$/.test(ref??'')||ref==='zxxxmxrhvhxpvgqebqhb'||resource.protocol!=='https:'||resource.pathname!=='/api/mcp'||resource.search||resource.hash||issuer.protocol!=='https:'||issuer.hostname!==`${ref}.supabase.co`||issuer.pathname!=='/auth/v1'||issuer.search||issuer.hash)throw new Error('invalid');
    return Response.json({resource:resource.href,authorization_servers:[issuer.href],scopes_supported:['openid']},{headers:{'Cache-Control':'no-store'}});
  } catch { return Response.json({error:'pilot_not_ready'},{status:503}); }
} };
