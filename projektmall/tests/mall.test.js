// Mallens prov: repot har det som byggflödet förutsätter. Byggaren lägger sina egna prov här.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

test('package.json har ett testskript', () => {
  const pkg = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8'));
  assert.equal(typeof pkg.scripts.test, 'string');
});

test('ORDER.md finns', () => {
  assert.ok(readFileSync(new URL('../ORDER.md', import.meta.url), 'utf8').length > 0);
});
