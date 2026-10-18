import { test } from 'node:test';
import { strict as assert } from 'node:assert';
import { MODEL, sample, validatedDecision, costSek, RESERVATION_SEK } from './trial.ts';

test('official Jev choice response is accepted and accounted within the reservation', () => {
  assert.equal(sample.model, MODEL);
  const result = validatedDecision({model:MODEL,answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:318,output_tokens:34}});
  assert.equal(result?.choice,'billing');
  assert.ok(costSek(result.input_tokens) <= RESERVATION_SEK);
});

test('an unbounded or malformed provider response never becomes a decision', () => {
  assert.equal(validatedDecision({model:MODEL,answers:{team:{type:'choice',choice:'approved'}},usage:{input_tokens:318,output_tokens:34}}),null);
  assert.equal(validatedDecision({model:MODEL,answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:1000000,output_tokens:34}}),null);
  assert.equal(validatedDecision({model:'unexpected',answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:318,output_tokens:34}}),null);
});
