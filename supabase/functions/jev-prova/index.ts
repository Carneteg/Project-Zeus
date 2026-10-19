// Owner-only fixed synthetic trial. Provider pause and database guards remain authoritative.
import { createHandler } from './handler.ts';
Deno.serve(createHandler({ url: Deno.env.get('SUPABASE_URL')!,
  serviceKey: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, anonKey: Deno.env.get('SUPABASE_ANON_KEY')! }));
