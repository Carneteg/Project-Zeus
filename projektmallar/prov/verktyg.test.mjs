// Prov för mallarnas gemensamma verktyg (byte-lika i alla mallar, se tests/test_projektmallar.py). De ligger här i
// Zeus och inte i mallarna, så att varje projektrepo bara bär sina egna prov (MALL_MAX). Körs av test_projektmallar.
import { test } from 'node:test';
import { deepEqual as eq, ok } from 'node:assert/strict';
import { granska, KATALOG, LANK } from '../../projektmall/tests/vercelignore.js';
import { filerUtanforOrder, lasFarAndras } from '../../projektmall/tests/orderfiler.js';
import { formularFel as ff, granskaMall, latsadAdress, textFel } from '../../projektmall/tests/arlighet.js';

const S = '<link rel="stylesheet" href="s.css"><script src="a.js"></script><a href="https://x.invalid/">x</a><a href="#t">t</a>';
const L = '/*\n!/index.html\n!/s.css\n!/a.js\n';
const g = (extra = {}) => {
  const f = { '.vercelignore': L, 'index.html': S, 's.css': '', 'a.js': '', ...extra };
  const k = Object.keys(f).filter((p) => f[p] !== null);
  return granska({
    las: (p) => (Object.hasOwn(f, p) ? f[p] : k.some((x) => x.startsWith(p + '/')) ? KATALOG : null),
    lista: (d) => [...new Set(k.filter((x) => !d || x.startsWith(d + '/')).map((x) => x.slice(d ? d.length + 1 : 0).split('/')[0]))],
  });
};
const fel = (extra) => g(extra).fel;
const ut = (n) => [`släpper ut ${n}`];

test('grönt: exakt lista, versaler, mappar och en katalog som referens', () => {
  eq(fel(), []);
  eq(fel({ '.vercelignore': L.replace('!/a.js', '!/A.js') }), []);
  eq(fel({ '.vercelignore': L + '!/bilder/', 'index.html': S + '<a href="bilder">b</a>', 'bilder/a.png': '', 'bilder/x/b.png': '' }), []);
});

test('rött: läckor i .vercelignore, också i versaler och bortkommenterade', () => {
  eq(fel({ '.vercelignore': null }), ['.vercelignore saknas']);
  ok(fel({ '.vercelignore': L.slice(3) }).includes('/* står inte först'));
  for (const n of ['AGENTS.md', 'Agents.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'readme.MD', 'Package.json',
    'package-lock.json', 'docs', 'DOCS', 'docs/zeus/BYGGJOURNAL.md', 'tests', '.zeus', '.github/', '.env', '*.md', 'node_modules']) {
    eq(fel({ '.vercelignore': L + '!/' + n }), ut(n.replace(/\/$/, '')), n);
  }
  eq(fel({ '.vercelignore': L + '# !/AGENTS.md' }), ut('AGENTS.md'));
});

test('paketlistan i roten får släppas ut när projektet har ett byggskript, annars inte', () => {
  const P = JSON.stringify({ scripts: { build: 'node db/kor-migrationer.js' } });
  const bas = { '.vercelignore': L + '!/package.json\n!/package-lock.json\n', 'package.json': P, 'package-lock.json': '{}' };
  const bada = [...ut('package.json'), ...ut('package-lock.json')];
  eq(fel(bas), []);
  eq(fel({ ...bas, 'vercel.json': '{"headers":[]}' }), []);
  for (const p of ['{}', '{"scripts":{}}', '{"scripts":{"build":" "}}', '{"scripts":{"build":1}}', 'trasig', LANK, null]) {
    eq(fel({ ...bas, 'package.json': p }), bada, String(p));
  }
  for (const v of ['{"outputDirectory":"."}', '{"buildCommand":""}', '{"builds":[]}', 'trasig', 'null', LANK]) {
    eq(fel({ ...bas, 'vercel.json': v }), bada, String(v));
  }
  for (const f of ['vercel.ts', 'now.json']) eq(fel({ ...bas, [f]: '' }), bada, f);
  eq(fel({ ...bas, 'package-lock.json': LANK }), ut('package-lock.json'));
  for (const n of ['Package.json', 'package.lock.json', 'AGENTS.md', '.env']) {
    eq(fel({ ...bas, '.vercelignore': bas['.vercelignore'] + '!/' + n }), ut(n), n);
  }
  eq(fel({ ...bas, '.vercelignore': bas['.vercelignore'] + '!/bilder', 'bilder/package.json': P }), ut('bilder/package.json'));
});

test('rött: BOM, tabb, blanksteg och \\r', () => {
  ok(fel({ '.vercelignore': '﻿' + L }).includes('BOM först'));
  for (const v of ['\t' + L, L.replace('\n', '\r\n'), L + ' !/x.js', L + '!/a.js ']) {
    ok(fel({ '.vercelignore': v }).some((f) => f.startsWith('blanktecken')), JSON.stringify(v));
  }
});

test('rött: styrfiler, dolda filer och symlänkar i en utsläppt mapp, och utsläppta symlänkar', () => {
  for (const p of ['bilder/ORDER.md', 'bilder/.env', 'bilder/x/Docs', 'bilder/x/tests', 'bilder/l.png']) {
    eq(fel({ '.vercelignore': L + '!/bilder', 'bilder/a.png': '', [p + (p.includes('/x/') ? '/a' : '')]: p.endsWith('g') ? LANK : '' }), ut(p), p);
  }
  eq(fel({ '.vercelignore': L + '!/info.md', 'info.md': LANK }), ut('info.md')); // info.md -> AGENTS.md
  eq(fel({ '.vercelignore': L.replace('!/a.js', '!/A.JS'), 'a.js': LANK }), ut('a.js'));
});

for (const [namn, extra] of Object.entries({
  'fetch med backticks': { 'a.js': 'fetch(`d.json`);' },
  'import()': { 'a.js': 'import(`./d.json`);' },
  'import i inline-skript': { 'index.html': S + '<script type="module">import { x } from "./d.json";</script>' },
  srcset: { 'index.html': S + '<img srcset="d.json 1x, https://x.invalid/b 2x">' },
  'url() i style-attribut': { 'index.html': S + '<p style="background: url(\'d.json\')"></p>' },
  'url() i inline-style': { 'index.html': S + '<style>p { background: url(d.json) }</style>' },
  'new Worker': { 'a.js': 'new Worker("d.json");' },
  'serviceWorker.register': { 'a.js': 'navigator.serviceWorker.register("/d.json");' },
  '.src =': { 'a.js': 'b.src = "d.json";' },
})) {
  test(`rött: ${namn} till en fil som inte släpps ut`, () => eq(fel(extra), ['sidan laddar d.json, som inte släpps ut']));
}

test('grönt: bortkommenterade referenser; varning för det oavgjorda', () => {
  eq(fel({ 'a.js': '// fetch("x")\n/* import("./y") */', 's.css': '/* url(z) */' }), []);
  for (const js of ['fetch(prisUrl(datum, omrade), {});', 'fetch(`${b}/d`);', 'new Worker(n);', 'b.src = v;',
    'el.innerHTML = x;', 'img.setAttribute("src", v);']) {
    const r = g({ 'a.js': js });
    ok(r.fel.length === 0 && r.varningar.length === 1, js);
  }
  eq(g({ 'a.js': 'var u = s.getAttribute("data-url"); fetch(u, {});' }).varningar, []);
});


// ---- arlighet.js: formulärärlighet, markörer och nycklar
const HOST = ['example', 'invalid'].join('.');

test('arlighet rött: låtsade mottagare i action och på platser, också med enkelfnuttar', () => {
  for (const h of [`<form method="post" action="https://${HOST}/k">`, `<form action='https://${HOST}/k'>`,
    `<div id="k-plats" data-url="https://${HOST}/k" data-zeus-prov="k">`, `<div id='k-plats' data-url='https://${HOST}/k' data-zeus-prov='k'>`,
    `<p data-zeus-prov="k" data-url="http://riktig.se/k">`, '<button formaction="https://localhost/x">',
    '<form action="javascript:void(0)">', '<form action="https://127.0.0.1/x">', '<form action="//riktig.se/x">']) {
    ok(ff(h).length, h);
  }
  for (const v of ['http://riktig.se/x', 'https://localhost/x', 'https://x.test/a', 'https://example.com/a', 'javascript:x',
    'https://10.0.0.1/a', '//riktig.se/a']) ok(latsadAdress(v), v);
});

test('arlighet rött: en plats som ser kopplad ut utan mottagare, eller tvärtom, och ett markerat formulär utan action', () => {
  eq(ff('<div id="k-plats" data-url="" data-zeus-prov="k">'), ['index.html: #k-plats har markör k men ingen mottagare']);
  eq(ff("<div id='k-plats' data-url=''  data-zeus-prov='k'>"), ['index.html: #k-plats har markör k men ingen mottagare']);
  eq(ff('<div id="k-plats" data-url="https://f.riktig.se/k">'), ['index.html: #k-plats har mottagare men saknar data-zeus-prov']);
  eq(ff('<form data-zeus-prov="kontakt">'), ['index.html: formuläret kontakt saknar mottagare']);
});

test('arlighet grönt: legitim kod', () => {
  for (const h of ['<div id="k-plats" data-url=""></div>', '<div id="k-plats" data-url="https://f.riktig.se/k" data-zeus-prov="k">',
    '<form id="sok">', '<form onsubmit="return false">', '<form action="/api/kontakt" method="post">', '<form action="skicka.php">',
    '<form action="mailto:hej@riktig.se">', '<div id="priser" data-url="/data/priser.json">', '<div data-url="data/p.json">',
    "<form action='/api/k'>", `<!-- <form action="https://${HOST}/"> -->`,
    '<script src="zeus-besok.js" data-zeus-prov="besok" data-url="https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/besok">']) {
    eq(ff(h), [], h);
  }
});

test('arlighet: nycklar, miljöfiler, service_role och odeklarerade markörer', () => {
  ok(textFel(`fetch("https://${HOST}/x")`, 'a.js').length);
  ok(textFel(`"${['eyJhbGciOiJIUzI1NiJ9', 'eyJyb2xlIjoiYW5vbiJ9', 'x'].join('.')}"`, 'a.js').length);
  ok(textFel('const k = process.env.SUPABASE_SERVICE_ROLE_KEY;', 'app.js').length, 'aldrig i sidans kod');
  ok(textFel('const r = "service_role";', 'api/a.js').length, 'i api/ bara som process.env');
  eq(textFel('const k = process.env.SUPABASE_SERVICE_ROLE_KEY;', 'api/a.js'), []);
  const bas = { '.zeus/mall.json': '{"mall":"x","version":1,"prov":{"sida":"alltid"}}', 'index.html': '<main data-zeus-prov="sida">' };
  eq(granskaMall(bas), []);
  eq(granskaMall({ ...bas, '.env.example': '# namn\nA=\nB=\n' }), []);
  for (const [extra, ord] of [[{ '.env': 'A=1' }, 'miljöfiler'], [{ '.env.example': 'A=x' }, 'inga värden'],
    [{ 'a.js': "f.dataset.zeusProv = 'okand';" }, 'okand'], [{ 'index.html': '<main>' }, 'sida'], [{ '.zeus/mall.json': '{' }, 'trasig']]) {
    ok(granskaMall({ ...bas, ...extra }).some((f) => f.includes(ord)), ord);
  }
});

// ---- supabase-app/tests/rls.js (textgranskningen; det riktiga databasprovet är tests/db/projektmall_rls.sh)
import { rensa, rlsFel } from '../supabase-app/tests/rls.js';

test('rls grönt: rätt policy, citerad roll, ociterat namn, privat schema, vy med security_invoker, trigger', () => {
  const t = 'create table public.x (id int, user_id uuid);\nalter table public.x enable row level security;\n';
  for (const sql of [
    `${t}create policy "a" on public.x for all to authenticated using ((select auth.uid()) = user_id) with check (user_id = auth.uid());`,
    `${t}create policy a on x for select to "authenticated" using (auth.uid() = user_id);`,
    'create table private.y (id int);',
    `${t}create policy "a" on public.x for select to authenticated using (auth.uid() = user_id);\n`
      + 'create view public.v with (security_invoker = true) as select id from public.x;\n'
      + 'grant select on public.v to authenticated;\ncreate trigger t before insert on public.x for each row execute function f();',
  ]) eq(rlsFel(sql), [], sql);
});

test('rls rött: varje hål som gav falskt grönt', () => {
  const t = 'create table public.x (id int, user_id uuid);\nalter table public.x enable row level security;\n';
  const p = (rest) => `${t}create policy "a" on public.x ${rest};`;
  const ratt = p('for select to authenticated using (auth.uid() = user_id)');
  for (const [sql, ord] of [
    ['create table public.x (id int);', 'enable row'], [t, 'saknar policy'],
    ['create unlogged table public.x (id int);', 'enable row'], ['create temp table x (id int);', 'enable row'],
    [p('for select to authenticated using (true)'), 'using'],
    [p('for select to authenticated, anon using (auth.uid() is not null)'), 'exakt authenticated'],
    [p('for select to authenticated using (auth.uid() is not null)'), 'using'],
    [p('for select using (auth.uid() = user_id)'), 'exakt authenticated'],
    [p('for update to authenticated using (auth.uid() = user_id)'), 'with check'],
    [p('for insert to authenticated with check (auth.uid() = user_id or true)'), 'with check'],
    [`${t}create policy a on public.x for select to authenticated, anon using (auth.uid() = user_id);`, 'exakt authenticated'],
    [`${t}create policy "a" on private.x for select to authenticated using (auth.uid() = user_id);`, 'saknar policy'],
    [`${ratt}\nalter policy "a" on public.x using (true);`, 'alter policy'],
    [`${ratt}\ncreate view public.v as select * from public.x;`, 'security_invoker'],
    [`${ratt}\ncreate or replace view v with (security_barrier) as select 1;`, 'security_invoker'],
    [`${ratt}\ncreate function f() returns int language sql security definer as 'select 1';`, 'security definer'],
    [`${ratt}\ndo $$ begin execute 'create policy b on public.x using (true)'; end $$;`, 'do-block'],
    [`${ratt}\ndo $$ begin perform 1; end $$;`, 'do-block'],
    [`${ratt}\nselect 1; execute p;`, 'execute'],
    [`${ratt}\ngrant select on public.x to anon;`, 'anon'],
    [`${ratt}\ngrant select on public.x to authenticated, anon;`, 'anon'],
    [`${ratt}\ngrant select on public.x to authenticated, "public";`, 'anon/public'],
    [`${ratt}\nalter table public.x disable row level security;`, 'stänger av'],
    [`create table public.x (id int, user_id uuid);\n/* alter table public.x enable row level security; */\n`
      + 'create policy a on public.x for select to authenticated using (auth.uid() = user_id);', 'enable row'],
    ["create table public.x (id int, user_id uuid);\nselect 'alter table public.x enable row level security';\n"
      + 'create policy a on public.x for select to authenticated using (auth.uid() = user_id);', 'enable row'],
    [`${ratt}\ncreate materialized view public.m as select * from public.x;`, 'materialiserad'],
    [`${ratt}\ncreate view public.v /* with (security_invoker = true) */ as select 1;`, 'security_invoker'],
    [`${ratt}\ncreate view public.v -- with (security_invoker = true)\nas select 1;`, 'security_invoker'],
    [`${ratt}\ndo language plpgsql $$ begin perform 1; end $$;`, 'do-block'],
    [`${ratt}\ndo language plpgsql 'begin perform 1; end';`, 'do-block'],
  ]) ok(rlsFel(sql).some((f) => f.includes(ord)), `${ord}: ${sql}`);
});

test('rls: kommentarer och strängar granskas inte som kod', () => {
  const ratt = 'create table public.x (id int, user_id uuid);\nalter table public.x enable row level security;\n'
    + 'create policy a on public.x for select to authenticated using (auth.uid() = user_id);\n';
  for (const sql of [`${ratt}comment on table public.x is 'execute later';`, `${ratt}comment on table public.x is 'it''s security definer';`,
    `${ratt}/* grant select on public.x to anon; do $$ $$ */`, `${ratt}-- create materialized view m as select 1;`]) {
    eq(rlsFel(sql), [], sql);
  }
  eq(rensa("a 'b''c' /* d */ e -- f\ng"), "a '' e g");
});

test('rls rött: granskarens sex sätt att lura rensa() (och ett sjunde)', () => {
  const t = 'create table public.x (id int, user_id uuid);\n';
  const p = '\ncreate policy a on public.x for select to authenticated using (auth.uid() = user_id);';
  const rls = 'alter table public.x enable row level security;';
  for (const [sql, ord] of [
    [`${t}select $$ ${rls} $$;${p}`, 'enable row'],
    [`${t}select $q$ ${rls} $q$;${p}`, 'dollar-sträng utanför'],
    [`${t}select e'\\' ; ${rls} --';${p}`, 'E-sträng'],
    [`${t}/* /* */ ${rls} */${p}`, 'enable row'],
    [`${t}select 1 as "a--b";\n${rls}${p}`, 'citerat namn'],
    [`${t}select 1 as "a'b";\n${rls}${p}`, 'citerat namn'],
    [`${t}select 1 as "a/*b";\n${rls}${p}`, 'citerat namn'],
  ]) ok(rlsFel(sql).some((f) => f.includes(ord)), `${ord}: ${sql}`);
});

test('rls grönt: funktion med dollar-kropp, kapslad kommentar och vanliga citerade namn', () => {
  const ratt = 'create table public."X" (id int, user_id uuid);\nalter table public."X" enable row level security;\n'
    + 'create policy "egna rader" on public."X" for select to authenticated using (auth.uid() = user_id);\n';
  for (const sql of [`${ratt}create or replace function public.f() returns int language sql as $$ select 'x' $$;`,
    `${ratt}create function g() returns int as $body$ select 1 $body$ language sql;`, `${ratt}/* a /* b */ c */`, ratt]) {
    eq(rlsFel(sql), [], sql);
  }
  eq(rensa('a /* x /* y */ z */ b'), 'a b');
});

// ---- orderfiler.js (verktyget ligger i varje mall; provet här)
test('ändring utanför ORDER.md fälls; tillåtna sökvägar går igenom', () => {
  const order = '# Byggorder\n\n## Får ändras\n\n- `index.html`\n- `src/`\n- `tests/*.test.js`\n\nAllt annat nekas.\n';
  eq(lasFarAndras(order), ['index.html', 'src/', 'tests/*.test.js']);
  eq(filerUtanforOrder(order, ['index.html', 'src/app.js', 'tests/mall.test.js']), []);
  eq(filerUtanforOrder(order, ['secret.env', 'index.html']), ['secret.env']);
  eq(filerUtanforOrder(order, ['.github/workflows/ci.yml']), ['.github/workflows/ci.yml']);
});

test('rls rött: N1–N4 (DDL i funktionskropp, anrop på toppnivå, citerat namn som text, U&-strängar)', () => {
  const ratt = 'create table public.x (id int, user_id uuid);\nalter table public.x enable row level security;\n'
    + 'create policy a on public.x for select to authenticated using (auth.uid() = user_id);\n';
  const fn = (kropp) => `${ratt}create function public.f() returns void language plpgsql as $$ begin ${kropp} end $$;`;
  for (const [sql, ord] of [
    [fn('alter table public.x disable row level security;'), 'funktionskropp'], // N1
    [fn("execute 'drop policy a on public.x';"), 'funktionskropp'],
    [fn('create policy b on public.x using (true);'), 'funktionskropp'],
    [fn('grant select on public.x to anon;'), 'funktionskropp'],
    [fn('revoke all on public.x from authenticated;'), 'funktionskropp'],
    [fn('set role postgres;'), 'funktionskropp'],
    [`${fn('perform 1;')}\nselect public.f();`, 'toppnivå'], // N2
    [`${ratt}perform public.f();`, 'toppnivå'],
    [`${ratt}call public.p();`, 'toppnivå'],
    ['create table public.x (id int, user_id uuid);\nselect 1 as "alter table public.x enable row level security";\n'
      + 'create policy a on public.x for select to authenticated using (auth.uid() = user_id);', 'enable row'], // N3
    [`create table public.x (id int);\ncreate view public.v with (x = "security_invoker = true") as select 1;`, 'security_invoker'],
    [`${ratt}select U&'\\0027';`, 'U&'], // N4
    [`${ratt}select 1 as U&"a\\0022b";`, 'U&'],
  ]) ok(rlsFel(sql).some((f) => f.includes(ord)), `${ord}: ${sql}`);
});

test('rls grönt: triggerfunktion som bara sätter new.user_id := auth.uid()', () => {
  const sql = 'create table public.x (id int, user_id uuid);\nalter table public.x enable row level security;\n'
    + 'create policy a on public.x for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);\n'
    + 'create or replace function public.satt_agare() returns trigger language plpgsql as $$\n'
    + 'begin\n  new.user_id := auth.uid();\n  return new;\nend $$;\n'
    + 'create trigger satt_agare before insert on public.x for each row execute function public.satt_agare();';
  eq(rlsFel(sql), []);
});
