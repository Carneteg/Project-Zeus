/* OAuth Protected Resource Metadata; intentionally excludes every secret. */
import { publicConfig } from '../config.mjs';
export default { fetch() {
  const env=process.env;
  try {
    const {resource,issuer}=publicConfig(env);
    return Response.json({resource:resource.href,authorization_servers:[issuer.href],scopes_supported:['openid']},{headers:{'Cache-Control':'no-store'}});
  } catch { return Response.json({error:'pilot_not_ready'},{status:503}); }
} };
