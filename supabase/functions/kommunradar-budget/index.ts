import {budgetHandler} from './core.mjs';
// Custom, per-grant capability is validated by PostgreSQL. Supabase service credentials remain server-only.
Deno.serve(budgetHandler({url:Deno.env.get('SUPABASE_URL'),serviceKey:Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}));
