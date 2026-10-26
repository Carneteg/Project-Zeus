// Offline capability report. Does not read secrets, query production or call models.
import { readFileSync } from 'node:fs';
import { providerAvailability } from '../supabase/functions/vaxel/availability.ts';
const catalog = JSON.parse(readFileSync(new URL('../contracts/providers.json', import.meta.url)));
console.log(JSON.stringify({policy: catalog.availability_policy, providers: [
  ...catalog.leverantorer.map(({id, namn}) => ({id, name: namn, ...providerAvailability(id)})),
  ...['kain', 'openclaw'].map(id => ({id, ...providerAvailability(id)})),
]}, null, 2));
