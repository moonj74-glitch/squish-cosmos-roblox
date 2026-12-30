// Reproducible build: inputs + src -> output/Squish Cosmos - Roblox Eight Orbits.rbxlx
// Usage: node tools/build.js   (Node only, no dependencies, no network)
'use strict';
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = path.resolve(__dirname, '..');
const LESSONS_IN = path.join(ROOT, 'web', 'tools', 'v7-content.json');
const LABS_IN = path.join(ROOT, 'inputs', 'web-labs.json');
const PICS_IN = path.join(ROOT, 'inputs', 'web-pictures.json');
const EXPECTED_SHA256 = 'B039F09C1F037F13907D08B881FFBF6A25A35B43EE5387B59B8104BDB614ED42';
const EXPECTED_COMMIT = 'eec1a385411d0d3f7497f28362b66480a7b89cc8';
const GEN = 'src/ServerStorage/generated';
const OUTPUT = path.join(ROOT, 'output', 'Squish Cosmos - Roblox Eight Orbits.rbxlx');
const MODULE_LIMIT = 150000; // characters; Studio refuses to edit scripts of 200,000 or more

// Orbit names and colours from the web world (04-zones.js ZONES; orbit 1 is its Solar Walk).
const ORBITS = [
  { name: 'Solar Walk', accent: [255, 190, 60], path: [214, 150, 70], floor: [30, 34, 62] },
  { name: 'Stellar Garden', accent: [255, 127, 191], path: [122, 79, 176], floor: [58, 33, 96] },
  { name: 'Light Observatory', accent: [90, 174, 255], path: [63, 111, 168], floor: [29, 53, 87] },
  { name: 'Orbital Lab', accent: [69, 214, 166], path: [47, 128, 121], floor: [23, 63, 68] },
  { name: 'Galaxy Hub', accent: [181, 140, 255], path: [94, 72, 184], floor: [44, 34, 102] },
  { name: 'Cosmic Horizon', accent: [255, 138, 92], path: [138, 74, 51], floor: [69, 38, 31] },
  { name: 'Math and Engineering Lab', accent: [255, 215, 106], path: [134, 117, 44], floor: [60, 53, 24] },
  { name: 'Research Station', accent: [125, 224, 255], path: [47, 112, 153], floor: [21, 52, 74] },
];
// Orbit 1 labs whose first task also moves the 3D model at the station.
const MODELS = { 'o1-sun': 'lightPulse', 'o1-gravity': 'orbitDistance', 'o1-spin': 'tilt', 'o1-moon': 'moonPhase' };
const MODEL_NUMBERS = { 'o1-sun': [1, 1.5, 5.2], 'o1-moon': [0, 90, 180] };

const LUA_KEYWORDS = new Set('and break do else elseif end false for function if in local nil not or repeat return then true until while continue'.split(' '));

function luaString(s) {
  return '"' + s.replace(/[\\"\x00-\x1f\x7f]/g, (c) => {
    if (c === '\\') return '\\\\';
    if (c === '"') return '\\"';
    if (c === '\n') return '\\n';
    if (c === '\r') return '\\r';
    if (c === '\t') return '\\t';
    return '\\' + String(c.charCodeAt(0)).padStart(3, '0');
  }) + '"';
}

function toLua(v) {
  if (v === null || v === undefined) throw new Error('null inside array cannot be represented in a Lua sequence');
  if (typeof v === 'string') return luaString(v);
  if (typeof v === 'number') { if (!Number.isFinite(v)) throw new Error('non-finite number'); return String(v); }
  if (typeof v === 'boolean') return String(v);
  if (Array.isArray(v)) return '{' + v.map(toLua).join(',') + '}';
  return '{' + Object.keys(v).filter((k) => v[k] !== null && v[k] !== undefined && v[k] !== '' && v[k] !== false).map((k) =>
    (/^[A-Za-z_][A-Za-z0-9_]*$/.test(k) && !LUA_KEYWORDS.has(k) ? k : '[' + luaString(k) + ']') + '=' + toLua(v[k])).join(',') + '}';
}

function readInputs() {
  const buf = fs.readFileSync(LESSONS_IN);
  const sha = crypto.createHash('sha256').update(buf).digest('hex').toUpperCase();
  if (sha !== EXPECTED_SHA256) throw new Error(`lesson file SHA256 mismatch: ${sha}`);
  const content = JSON.parse(buf.toString('utf8')), labs = JSON.parse(fs.readFileSync(LABS_IN, 'utf8')), pics = JSON.parse(fs.readFileSync(PICS_IN, 'utf8'));
  for (const [n, c] of [['web-labs', labs.commit], ['web-pictures', pics.commit]]) if (c !== EXPECTED_COMMIT) throw new Error(`${n} commit mismatch: ${c}`);
  return { content, labs: labs.labs, pics, sha };
}

// Text list -> index list, 1-based, with repeats stored once.
function table() { const list = [], at = new Map(); return { list, id(s) { if (!at.has(s)) { list.push(s); at.set(s, list.length); } return at.get(s); } }; }
const picId = (i) => (i === undefined || i < 0 ? undefined : i + 1);

function buildTask(lessonId, ti, t, e, pic, wrap) {
  const o = { kind: t.kind === 'predict' && e.pre ? 'match' : e.kind, tag: t.tag, prompt: t.prompt, need: e.need ? e.need[0].toUpperCase() + e.need.slice(1) : undefined, ungraded: e.ungraded || undefined, pre: e.pre || undefined, wrap, right: e.right || undefined, hint: e.hint || undefined, pic: picId(pic.before[0]), after: pic.after && picId(pic.after[0]) };
  if (e.result) o.result = e.result;
  if (t.choices && t.choices.length) o.choices = t.choices.map((c) => ({ t: c.t, ok: c.ok === true, fb: c.fb || undefined, reflect: c.reflect || undefined }));
  if (e.controls && e.controls.length) {
    o.controls = e.controls.map((c) => ({ label: c.label, values: c.values.map((v) => v[1]), start: Math.max(0, c.values.findIndex((v) => String(v[0]) === String(e.start[c.name]))) + 1 }));
    if (ti === 0 && MODELS[lessonId]) o.model = { kind: MODELS[lessonId], numbers: MODEL_NUMBERS[lessonId] || e.controls[0].values.map((v) => v[0]) };
    const texts = table(), n = e.states.length, count = new Map();
    e.states.forEach((s) => new Set(s.text).forEach((x) => count.set(x, (count.get(x) || 0) + 1)));
    const say = (s) => [...new Set(s.text)].filter((x) => count.get(x) < n && !/^[\d.,−-]+$/.test(x) && x.length > 1).join(' · ');
    const st = { need: e.states.map((s) => (s.need ? '1' : '0')).join(''), read: e.states.map((s) => texts.id(say(s))), result: e.states.map((s) => texts.id(s.result || '')), before: pic.before.map(picId), after: pic.after.map(picId), texts: texts.list };
    if (e.states[0].msgs) st.msgs = e.states.map((s) => texts.id(s.msgs.join('\n')));
    o.states = st;
    const start = o.controls.reduce((k, c) => k * c.values.length + c.start - 1, 0);
    o.pic = picId(pic.before[start]); delete o.after;
  }
  if (t.items && t.items.length) {
    o.items = t.items.map((x, i) => ({ t: x.t, to: x.to, fb: e.itemFb ? e.itemFb[i] : undefined }));
    if (o.kind === 'order') { o.order = e.order.map((i) => i + 1); o.orderFb = e.orderFb; }
    else o.bins = e.binList;
  }
  if (e.keypad) { o.steps = e.keypad.map((k) => ({ label: k.label, unit: k.unit || undefined, lo: k.lo, hi: k.hi, shown: k.shown || String(k.answer), patterns: k.patterns.map((q) => ({ lo: q.lo, hi: q.hi === null ? undefined : q.hi, fb: e.fbList[q.fb].text })) })); o.kind = 'keypad'; }
  if (e.estimate) o.estimate = { opts: e.estimate.opts, key: e.estimate.key + 1 };
  return o;
}

function buildLessons({ content, labs, pics }) {
  const bank = new Map(content.bank.map((b) => [b.id, b]));
  return content.lessons.map((l) => {
    const tasksIn = l.labs.flatMap((b) => b.tasks), e = labs[l.id] || [], lp = pics.labs[l.id] || [];
    if (tasksIn.length !== e.length) throw new Error('task count mismatch in ' + l.id);
    const tasks = tasksIn.map((t, i) => { if (t.prompt !== e[i].prompt) throw new Error(`prompt mismatch ${l.id} ${i}`); return buildTask(l.id, i, t, e[i], lp[i], i === tasksIn.length - 1 ? e[i].wrap || undefined : undefined); });
    const labPic = tasks[0] && tasks[0].pic;
    return {
      id: l.id, o: l.o, n: l.n, title: l.title, objective: l.objective, refresher: typeof l.refresher === 'string' ? l.refresher : l.refresher.text, terms: l.terms,
      slides: l.slides.map((s, i) => ({ cap: onScreen(s.cap), pic: picId(pics.slides[l.id][i]) || labPic || picId(pics.slides[l.id][i - 1]) })),
      tasks,
      questions: [
        ...l.qs.map((id) => { const b = bank.get(id); return { id, q: b.q, a: b.a, w: b.w, ex: b.ex, slides: ((l.teaches || {})[id] || {}).slides || [] }; }),
        ...l.checks.map((c) => ({ id: c.id, q: c.q, a: c.a, w: c.w, ex: c.ex, fb: c.fb, slides: c.teaches || [] })),
      ],
      testout: l.testout, limits: l.limits, sources: l.sources.map((s) => s.t),
    };
  });
}

const HEAD = '-- GENERATED by tools/build.js. Do not edit by hand. Server-only: holds answers.\n';
const longString = (s) => { if (/\]==\]|\]\]>/.test(s)) throw new Error('text cannot sit in a long string'); return `return [==[\n${s}]==]\n`; };
function chunks(list, sep, limit) { const out = []; let cur = []; let n = 0; for (const x of list) { if (n + x.length + sep.length > limit && cur.length) { out.push(cur.join(sep)); cur = []; n = 0; } cur.push(x); n += x.length + sep.length; } if (cur.length) out.push(cur.join(sep)); return out; }

// name -> source text of every generated module
function generated(input) {
  const files = {}, lessons = buildLessons(input), orbits = {};
  for (const l of lessons) (orbits[l.o] = orbits[l.o] || []).push(l);
  const parts = [];
  for (const o of Object.keys(orbits)) chunks(orbits[o].map(toLua), ',\n', MODULE_LIMIT).forEach((c) => { parts.push(c); files['Lessons' + parts.length] = HEAD + 'return {\n' + c + '\n}\n'; });
  files.OrbitCurriculum = HEAD + `-- Lesson file SHA256 ${input.sha}; web source commit ${EXPECTED_COMMIT}.\n` +
    `local C = { orbits = ${toLua(ORBITS)}, lessons = {} }\nfor i = 1, ${parts.length} do\n\tfor _, l in ipairs(require(script:WaitForChild("Lessons" .. i))) do\n\t\ttable.insert(C.lessons, l)\n\tend\nend\nreturn C\n`;
  const shared = chunks(input.pics.shared, '\n', MODULE_LIMIT), pictures = chunks(input.pics.pics, '\n\n', MODULE_LIMIT);
  shared.forEach((s, i) => { files['Shared' + (i + 1)] = longString(s); });
  pictures.forEach((s, i) => { files['Pictures' + (i + 1)] = longString(s); });
  files.OrbitPictures = HEAD + `-- Lesson pictures as plain shapes (format: tools/record-pictures.js). get(i) returns picture i as text.\nlocal shared, pictures = {}, {}\nfor i = 1, ${shared.length} do\n\tfor _, s in ipairs(string.split(require(script:WaitForChild("Shared" .. i)), "\\n")) do\n\t\ttable.insert(shared, s)\n\tend\nend\nfor i = 1, ${pictures.length} do\n\tfor _, s in ipairs(string.split(require(script:WaitForChild("Pictures" .. i)), "\\n\\n")) do\n\t\ttable.insert(pictures, s)\n\tend\nend\nlocal P = { count = #pictures }\nfunction P.get(i)\n\tlocal s = pictures[i]\n\treturn s and (string.gsub(s, "#(%d+)", function(n)\n\t\treturn shared[tonumber(n)]\n\tend))\nend\nreturn P\n`;
  files.OrbitBenchCheck = benchCheck();
  return { files, lessons, nLessons: parts.length, nShared: shared.length, nPictures: pictures.length };
}

// Expected words of every 3D model in every dial position, worked out by the web code itself, as short checksums.
function hash(s) { let h = 7; for (const b of Buffer.from(s, 'utf8')) h = (h * 31 + b) % 2147483648; return h; }
function benchStates(D, Bfresh, visit) {
  if (D.ctrls.some((c) => !c.v)) { const Bn = Bfresh(); for (let k = 0; k < 60; k++) { const i = (k * k + (k >> 2)) % D.ctrls.length, c = D.ctrls[i]; Bn.msg = ''; if (c.v) Bn.st[i] = (Bn.st[i] + 1) % c.v.length; else c.act(Bn); visit(Bn); } return; }
  const walk = (i, st) => { if (i === D.ctrls.length) { const Bn = Bfresh(); Bn.st = st; visit(Bn); return; } D.ctrls[i].v.forEach((_, v) => walk(i + 1, [...st, v])); }; walk(0, []);
}
function benchDefs() {
  const any = () => new Proxy(function () {}, { get: (_, k) => (k === Symbol.toPrimitive ? () => 0 : k === 'length' ? 0 : any()), set: () => true, apply: () => any() });
  const g = {}; new Function('window', fs.readFileSync(path.join(ROOT, 'web/prototype/world/benches.js'), 'utf8'))(g);
  const K = new Proxy({ PI: Math.PI, TAU: Math.PI * 2, T: { BackSide: 1 }, lerp: (a, b, t) => a + (b - a) * t, clamp: (v, a, b) => Math.max(a, Math.min(b, v)) }, { get: (o, k) => (k in o ? o[k] : () => any()) });
  return { defs: g.SQC_BENCHES(K), K, any };
}
function benchText(D, K, any, Bn) {
  const goals = D.goals.map((G) => { const ok = !!G.ok(Bn.st, Bn); return ok ? 'yes' : 'no ' + (G.hint ? G.hint(Bn.st, Bn) : ''); }); // before view(): the server never draws
  const labels = D.ctrls.map((c) => (c.label ? c.label(Bn) : c.n)), R = D.build(K, any(), Bn) || {}, v = D.view(Bn.st, R, Bn) || ['', ''];
  return [v[0], v[1] || '', ...labels, Bn.msg || '', ...goals].join('\n');
}
function benchCheck() {
  const { defs, K, any } = benchDefs(), out = {};
  for (const [id, D] of Object.entries(defs)) { out[id] = []; benchStates(D, () => { const Bn = { st: D.ctrls.map((c) => (c.v ? c.start || 0 : 0)), data: {}, goal: 0, msg: '' }; if (D.init) D.init(Bn); return Bn; }, (Bn) => out[id].push(hash(benchText(D, K, any, Bn)))); }
  return '-- GENERATED by tools/build.js. Checksums of each 3D model\'s words in every dial position, from the web code. Used only by the Studio self-test.\nreturn {\n' + Object.entries(out).map(([id, h]) => `["${id}"]={${h.join(',')}},`).join('\n') + '\n}\n';
}

function layout(g) {
  const kids = (prefix, n) => Array.from({ length: n }, (_, i) => ['ModuleScript', prefix + (i + 1), `${GEN}/${prefix}${i + 1}.lua`]);
  return [
    ['Workspace', [], '<bool name="StreamingEnabled">false</bool>'],
    ['Lighting', [], '<token name="Technology">3</token>'],
    ['ReplicatedStorage', [
      ['ModuleScript', 'OrbitBenchKit', 'src/ReplicatedStorage/OrbitBenchKit.lua'],
      ['ModuleScript', 'OrbitBenches', 'src/ReplicatedStorage/OrbitBenches.lua'],
      ['ModuleScript', 'OrbitPicture', 'src/ReplicatedStorage/OrbitPicture.lua'],
    ]],
    ['ServerStorage', [
      ['ModuleScript', 'OrbitCurriculum', `${GEN}/OrbitCurriculum.lua`, kids('Lessons', g.nLessons)],
      ['ModuleScript', 'OrbitPictures', `${GEN}/OrbitPictures.lua`, [...kids('Shared', g.nShared), ...kids('Pictures', g.nPictures)]],
      ['ModuleScript', 'OrbitCore', 'src/ServerStorage/OrbitCore.lua'],
      ['ModuleScript', 'OrbitBenchGoals', 'src/ServerStorage/OrbitBenchGoals.lua'],
      ['ModuleScript', 'OrbitBenchCheck', `${GEN}/OrbitBenchCheck.lua`],
    ]],
    ['ServerScriptService', [
      ['Script', 'OrbitServer', 'src/ServerScriptService/OrbitServer.server.lua'],
      ['Script', 'OrbitCoreTests', 'src/ServerScriptService/OrbitCoreTests.server.lua'],
    ]],
    ['StarterPlayer', [
      ['StarterPlayerScripts', 'StarterPlayerScripts', null, [
        ['LocalScript', 'OrbitClient', 'src/StarterPlayerScripts/OrbitClient.client.lua'],
      ]],
    ]],
  ];
}

// The web text spells a few short forms out for its read-aloud voice; on screen they read better joined.
function onScreen(s) { return s.replace(/\bA U\b/g, 'AU').replace(/\bH R diagram/g, 'H-R diagram'); }
function xmlEscape(s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }

function buildPlace(LAYOUT) {
  let ref = 0;
  const out = ['<?xml version="1.0" encoding="utf-8"?>', '<roblox version="4">', '\t<External>null</External>', '\t<External>nil</External>'];
  const emit = (cls, name, sourceFile, children, depth, props) => {
    const pad = '\t'.repeat(depth);
    out.push(`${pad}<Item class="${cls}" referent="RBX${String(++ref).padStart(4, '0')}">`, `${pad}\t<Properties>`, `${pad}\t\t<string name="Name">${xmlEscape(name)}</string>`);
    if (props) out.push(`${pad}\t\t${props}`);
    if (sourceFile) {
      const src = fs.readFileSync(path.join(ROOT, sourceFile), 'utf8');
      if (src.includes(']]>')) throw new Error(`${sourceFile} contains ]]> and cannot sit in CDATA`);
      if (src.length >= 199000) throw new Error(`${sourceFile} is too long for one script: ${src.length}`);
      out.push(`${pad}\t\t<ProtectedString name="Source"><![CDATA[${src}]]></ProtectedString>`);
    }
    out.push(`${pad}\t</Properties>`);
    for (const c of children || []) emit(c[0], c[1], c[2], c[3], depth + 1);
    out.push(`${pad}</Item>`);
  };
  for (const [service, children, props] of LAYOUT) emit(service, service, null, children, 1, props);
  out.push('</roblox>', '');
  return out.join('\n');
}

function main() {
  const input = readInputs(), g = generated(input);
  fs.mkdirSync(path.join(ROOT, GEN), { recursive: true });
  for (const f of fs.readdirSync(path.join(ROOT, GEN))) if (!g.files[f.replace(/\.lua$/, '')]) fs.unlinkSync(path.join(ROOT, GEN, f));
  for (const [n, s] of Object.entries(g.files)) fs.writeFileSync(path.join(ROOT, GEN, n + '.lua'), s);
  const xml = buildPlace(layout(g));
  fs.mkdirSync(path.dirname(OUTPUT), { recursive: true });
  fs.writeFileSync(OUTPUT, xml);
  console.log(`lessons SHA256 ${input.sha} OK; ${g.nLessons} lesson, ${g.nShared} shared and ${g.nPictures} picture modules; wrote ${path.relative(ROOT, OUTPUT)} (${Buffer.byteLength(xml)} bytes)`);
}

module.exports = { ROOT, GEN, OUTPUT, EXPECTED_SHA256, EXPECTED_COMMIT, readInputs, generated, layout, luaString, buildPlace, onScreen };
if (require.main === module) main();
