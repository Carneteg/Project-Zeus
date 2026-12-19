"""Kontrollera endast programtext. Läs inga inställningar och starta ingen betalningsfunktion."""
from pathlib import Path
import unittest

EDGE = Path(__file__).resolve().parents[1] / 'supabase/functions/stripe/index.ts'


class Aktiveringssparr(unittest.TestCase):
    def test_obunden_vag_stoppas_fore_atkomst(self):
        handler = EDGE.read_text().split('Deno.serve(', 1)[1]
        krav = ['rpc("zeus_stripe_lage_for"', 'const verifieradVag: Bindning | null = null;',
                'if (!matchar(l?.projekt_id, l?.aktiveringsbeslut, verifieradVag)) {',
                'return json(403,', 'rpc("zeus_edge_read_secret"', 'await stripe(']
        positioner = [handler.index(x) for x in krav]
        self.assertEqual(positioner, sorted(positioner))
        self.assertNotIn('fetch(', handler[:positioner[3]])
        self.assertNotIn('b.aktiveringsbeslut', handler)

    def test_isolerad_metadata(self):
        # Endast en ren jämförelse av syntetiska identifierare i en egen modul.
        import os
        import subprocess
        modul = EDGE.with_name('aktiveringssparr.ts')
        text = modul.read_text()
        for förbjudet in ('import ', 'fetch(', 'Deno.', 'process.', 'require('):
            self.assertNotIn(förbjudet, text)
        subprocess.run(['node', '--experimental-strip-types', '--input-type=module', '-e', """
            import assert from 'node:assert/strict';
            import {matchar} from './aktiveringssparr.ts';
            const p = '00000000-0000-4000-8000-000000000001';
            const b = {projekt_id:p, konto_id:'acct_ABC', miljo:'sandbox'};
            assert.equal(matchar(p,b,b), true);
            for (const x of [undefined, null, {}, {...b,projekt_id:p.slice(0,-1)+'2'},
                              {...b,konto_id:'acct_DEF'}, {...b,miljo:'live'}]) {
                assert.equal(matchar(p,b,x), false);
                assert.equal(matchar(p,x,b), false);
            }
            for (const x of [{...b,miljo:'okänd'}, {...b,konto_id:''}])
                assert.equal(matchar(p,x,x), false);
        """], cwd=modul.parent, check=True, env={'PATH': os.environ['PATH']})
