import { test } from 'node:test';
import { strict as assert } from 'node:assert';
import { MODEL, sample, validatedDecision, costSek, RESERVATION_SEK, validatedPrice, MAX_TOKENS } from './trial.ts';

test('official Jev choice response is accepted and accounted within the reservation', () => {
  assert.equal(sample.model, MODEL);
  const result = validatedDecision({model:MODEL,answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:318,output_tokens:34}});
  assert.equal(result?.choice,'billing');
  assert.ok(costSek(result.input_tokens, result.output_tokens, {input:0.47,output:0}) <= RESERVATION_SEK);
});

test('an unbounded or malformed provider response never becomes a decision', () => {
  assert.equal(validatedDecision({model:MODEL,answers:{team:{type:'choice',choice:'approved'}},usage:{input_tokens:318,output_tokens:34}}),null);
  assert.equal(validatedDecision({model:MODEL,answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:1000000,output_tokens:34}}),null);
  assert.equal(validatedDecision({model:'unexpected',answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:318,output_tokens:34}}),null);
});



test('database price and token bounds fail closed with upward accounting', () => {
 assert.equal(MAX_TOKENS,21000);
 assert.deepEqual(validatedPrice({aktiv:true,sek_per_mtok_in:'0.4',sek_per_mtok_out:0}),{input:0.4,output:0});
 assert.equal(costSek(1,0,{input:0.47,output:0}),0.0001);
 assert.equal(costSek(21000,0,{input:0.47,output:0}),0.0099);
 for(const row of [{aktiv:false,sek_per_mtok_in:0.47,sek_per_mtok_out:0},{aktiv:true,sek_per_mtok_in:1,sek_per_mtok_out:0},{aktiv:true,sek_per_mtok_in:null,sek_per_mtok_out:0}])assert.equal(validatedPrice(row),null);
 assert.throws(()=>costSek(21001,0,{input:0.47,output:0}));
});
