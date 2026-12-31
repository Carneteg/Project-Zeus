import { provHandler } from './core.mjs';
// Provets egen nyckel prövas av PostgreSQL (531). service_role stannar på servern.
Deno.serve(provHandler({ url: Deno.env.get('SUPABASE_URL'), serviceKey: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') }));
