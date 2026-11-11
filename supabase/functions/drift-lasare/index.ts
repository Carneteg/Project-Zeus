import { makeHandler } from './handler.ts';
Deno.serve(makeHandler({enabled:Deno.env.get('ZEUS_READBACK_ENABLED')==='1',
  key:Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')??'',url:Deno.env.get('SUPABASE_URL')??''}));
