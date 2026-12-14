// Lika i alla Zeus projektmallar: formulärärlighet, prov-markörer och inga nycklar (regler i arlighet.js).
import { test } from 'node:test';
import { deepEqual } from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { granskaMall, mallfiler } from './arlighet.js';

test('mallen är ärlig: inga låtsade mottagare, alla markörer deklarerade, inga nycklar', () => {
  deepEqual(granskaMall(mallfiler(join(dirname(fileURLToPath(import.meta.url)), '..'))), []);
});
