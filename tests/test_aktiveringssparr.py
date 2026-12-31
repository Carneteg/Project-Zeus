"""Kontrollera endast programtext. Läs inga inställningar och starta ingen betalningsfunktion."""
from pathlib import Path
import unittest

EDGE = Path(__file__).resolve().parents[1] / 'supabase/functions/stripe/index.ts'


class Aktiveringssparr(unittest.TestCase):
    def test_obunden_vag_stoppas_fore_atkomst(self):
        handler = EDGE.read_text().split('Deno.serve(', 1)[1]
        # 2026-12-23: ägarens Ja för testläge prövas före nyckeln; nyckeln måste vara en
        # testnyckel och Stripe-kontot bekräftas innan något skapas.
        krav = ['arExekveraren(', 'rpc("zeus_stripe_lage_for"', 'await testlage(l?.projekt_id)',
                'return json(403,', 'rpc("zeus_edge_read_secret"', 'miljoForNyckel(key)',
                'if (miljo !== "sandbox") return json(403,', 'await stripeKonto(key)',
                'if (!matchar(l.projekt_id, beslut, verifieradVag)) {', 'await stripe(']
        positioner = [handler.index(x) for x in krav]
        self.assertEqual(positioner, sorted(positioner))
        self.assertNotIn('fetch(', handler[:positioner[3]])
        self.assertNotIn('callerRole', EDGE.read_text())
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
            import {matchar, testlageBeslut, miljoForNyckel} from './aktiveringssparr.ts';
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
            const kort = {project_id:p, status:'ja', svar:'ja', svar_av:'agare@example.com', detaljer:JSON.stringify({konto_id:'acct_ABC', miljo:'sandbox'})};
            const konto = {account_id:'acct_ABC', mode:'sandbox', active:true, sales_paused:false};
            assert.deepEqual(testlageBeslut(p,kort,konto), b);
            for (const [k,c] of [[{...kort,status:'vantar'},konto], [{...kort,svar:null},konto], [{...kort,svar_av:null},konto],
                                 [{...kort,svar_av:'agarkort_408:x'},konto], [{...kort,status:'nej',svar:'nej'},konto], [{...kort,project_id:p.slice(0,-1)+'2'},konto],
                                 [{...kort,detaljer:JSON.stringify({konto_id:'acct_ABC', miljo:'live'})},konto],
                                 [{...kort,detaljer:'{'},konto], [kort,{...konto,account_id:'acct_DEF'}],
                                 [kort,{...konto,mode:'live'}], [kort,{...konto,active:false}],
                                 [kort,{...konto,sales_paused:true}], [null,konto], [kort,null]])
                assert.equal(testlageBeslut(p,k,c), null);
            assert.equal(miljoForNyckel('sk_test_x'), 'sandbox');
            assert.equal(miljoForNyckel('rk_test_x'), 'sandbox');
            assert.equal(miljoForNyckel('sk_live_x'), 'live');
            assert.equal(miljoForNyckel('pk_test_x'), null);
            assert.equal(miljoForNyckel(''), null);
        """], cwd=modul.parent, check=True, env={'PATH': os.environ['PATH']})
