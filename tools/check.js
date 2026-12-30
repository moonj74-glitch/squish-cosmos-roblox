// Deterministic structural checks for the generated place. Node only; no Lua interpreter is used.
// Usage: node tools/check.js   -> prints each check and a PASS/FAIL summary; exit code 1 on any failure.
// This does NOT execute Luau. Runtime behaviour must be confirmed in Roblox Studio (see README).
'use strict';
const fs = require('fs');
const path = require('path');
const B = require('./build.js');

let pass = 0, fail = 0;
const check = (name, ok, detail) => {
  if (ok) pass++; else fail++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${!ok && detail ? '  -> ' + detail : ''}`);
};

// ---------- minimal XML reader for the subset build.js writes ----------
function parseXml(xml) {
  const root = { tag: '#root', attrs: {}, children: [], text: '' };
  const stack = [root];
  let i = 0;
  while (i < xml.length) {
    if (xml.startsWith('<?', i)) { i = xml.indexOf('?>', i) + 2; continue; }
    if (xml.startsWith('<![CDATA[', i)) {
      const end = xml.indexOf(']]>', i);
      if (end < 0) throw new Error('unterminated CDATA');
      stack[stack.length - 1].text += xml.slice(i + 9, end);
      i = end + 3; continue;
    }
    if (xml[i] === '<') {
      const end = xml.indexOf('>', i);
      const raw = xml.slice(i + 1, end);
      if (raw.startsWith('/')) {
        const name = raw.slice(1).trim();
        const top = stack.pop();
        if (top.tag !== name) throw new Error(`mismatched </${name}> for <${top.tag}>`);
      } else {
        const selfClose = raw.endsWith('/');
        const m = /^([\w:]+)([\s\S]*?)\/?$/.exec(raw);
        const node = { tag: m[1], attrs: {}, children: [], text: '' };
        m[2].replace(/([\w:]+)="([^"]*)"/g, (_, k, v) => { node.attrs[k] = v; });
        stack[stack.length - 1].children.push(node);
        if (!selfClose) stack.push(node);
      }
      i = end + 1; continue;
    }
    const next = xml.indexOf('<', i);
    const t = xml.slice(i, next < 0 ? xml.length : next);
    stack[stack.length - 1].text += t.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
    i = next < 0 ? xml.length : next;
  }
  if (stack.length !== 1) throw new Error('unclosed element ' + stack[stack.length - 1].tag);
  return root;
}

// ---------- Luau structural lint: strings/comments aware block and bracket balance ----------
function luaLint(src) {
  const errors = [];
  const blocks = []; // {kw, line, needDo}
  const brackets = [];
  let i = 0, line = 1;
  const longBracket = (at) => { const m = /^\[(=*)\[/.exec(src.slice(at, at + 20)); return m ? m[1].length : -1; };
  let prevWord = '';
  // after 'then'/'else' an 'if' is a statement unless its own branch ends in the same bracket: only generated code nests these, always in brackets
  const ifx = () => ['return', 'and', 'or', 'not'].includes(prevWord);
  while (i < src.length) {
    const c = src[i];
    if (c === '\n') { line++; i++; continue; }
    if (src.startsWith('--', i)) {
      const lvl = longBracket(i + 2);
      if (lvl >= 0) {
        const close = ']' + '='.repeat(lvl) + ']';
        const end = src.indexOf(close, i);
        if (end < 0) { errors.push(`line ${line}: unterminated long comment`); break; }
        line += (src.slice(i, end).match(/\n/g) || []).length; i = end + close.length;
      } else { const end = src.indexOf('\n', i); i = end < 0 ? src.length : end; }
      continue;
    }
    if (c === '"' || c === "'" || c === '`') {
      let j = i + 1;
      while (j < src.length && src[j] !== c) { if (src[j] === '\\') j++; if (src[j] === '\n' && c !== '`') { errors.push(`line ${line}: newline in string`); break; } j++; }
      i = j + 1; prevWord = ''; continue;
    }
    if (c === '[') {
      const lvl = longBracket(i);
      if (lvl >= 0) {
        const close = ']' + '='.repeat(lvl) + ']';
        const end = src.indexOf(close, i);
        if (end < 0) { errors.push(`line ${line}: unterminated long string`); break; }
        line += (src.slice(i, end).match(/\n/g) || []).length; i = end + close.length; continue;
      }
    }
    if ('([{'.includes(c)) { brackets.push([c, line]); prevWord = c; i++; continue; }
    if (')]}'.includes(c)) {
      prevWord = c;
      const top = brackets.pop();
      if (!top || '([{'.indexOf(top[0]) !== ')]}'.indexOf(c)) errors.push(`line ${line}: unbalanced '${c}'`);
      i++; continue;
    }
    if (src.startsWith('!=', i) || src.startsWith('&&', i) || src.startsWith('||', i)) { errors.push(`line ${line}: non-Lua operator ${src.slice(i, i + 2)}`); i += 2; continue; }
    const w = /^[A-Za-z_][A-Za-z0-9_]*/.exec(src.slice(i, i + 64));
    if (w) {
      const word = w[0];
      const afterDot = i > 0 && (src[i - 1] === '.' || src[i - 1] === ':') && src[i - 2] !== '.';
      if (!afterDot) {
        if (word === 'if' && (/^[=(,{[+*\/<>-]$/.test(prevWord) || prevWord === '..' || ['return', 'and', 'or', 'not', 'then', 'else'].includes(prevWord) && ifx(i))) { /* an if-expression has no 'end' */ }
        else if (word === 'function' || word === 'if') blocks.push({ kw: word, line });
        else if (word === 'for' || word === 'while') blocks.push({ kw: word, line, needDo: true });
        else if (word === 'do') {
          const top = blocks[blocks.length - 1];
          if (top && top.needDo) top.needDo = false; else blocks.push({ kw: 'do', line });
        } else if (word === 'repeat') blocks.push({ kw: 'repeat', line });
        else if (word === 'until') { const top = blocks.pop(); if (!top || top.kw !== 'repeat') errors.push(`line ${line}: 'until' without 'repeat'`); }
        else if (word === 'end') { const top = blocks.pop(); if (!top || top.kw === 'repeat') errors.push(`line ${line}: unexpected 'end'`); }
      }
      prevWord = word; i += word.length; continue;
    }
    if (!/\s/.test(c)) prevWord = c;
    i++;
  }
  for (const b of blocks) errors.push(`line ${b.line}: '${b.kw}' never closed`);
  for (const b of brackets) errors.push(`line ${b[1]}: '${b[0]}' never closed`);
  return errors;
}

// ---------- run ----------
const input = B.readInputs(), g = B.generated(input), lessons = g.lessons;
check(`lesson file SHA256 = ${B.EXPECTED_SHA256}`, input.sha === B.EXPECTED_SHA256);
check(`lab and picture data come from ${B.EXPECTED_COMMIT}`, input.labs && input.pics.commit === B.EXPECTED_COMMIT);

const tasks = lessons.flatMap((l) => l.tasks), questions = lessons.flatMap((l) => l.questions);
check('55 lessons, per orbit 7,8,8,6,6,6,7,7', [1, 2, 3, 4, 5, 6, 7, 8].map((o) => lessons.filter((l) => l.o === o).length).join() === '7,8,8,6,6,6,7,7');
check('474 slides', lessons.reduce((n, l) => n + l.slides.length, 0) === 474);
check('185 lab tasks', tasks.length === 185, tasks.length);
check('409 distinct questions', new Set(questions.map((q) => q.id)).size === 409 && questions.length === 409);
check('every slide and task has a picture', lessons.every((l) => l.slides.every((s) => s.pic)) && tasks.every((t) => t.pic));
check('every graded choice set has exactly one right answer', tasks.filter((t) => t.choices && !t.ungraded).every((t) => t.choices.filter((c) => c.ok).length === 1));
check('every dial task lists every setting', tasks.filter((t) => t.controls).every((t) => { const n = t.controls.reduce((k, c) => k * c.values.length, 1); return t.states.need.length === n && t.states.before.length === n && t.states.after.length === n && t.states.read.length === n; }));
check('every predict and build task can be finished', tasks.filter((t) => t.controls && t.kind !== 'choose').every((t) => t.states.need.includes('1')));
check('every group and order task is complete', tasks.filter((t) => t.items).every((t) => (t.kind === 'order' ? t.order.length === t.items.length && t.orderFb.length === t.items.length : t.items.every((x) => t.bins.includes(x.to)))));

for (const [n, src] of Object.entries(g.files)) { const f = path.join(B.ROOT, B.GEN, n + '.lua'); if (!fs.existsSync(f) || fs.readFileSync(f, 'utf8') !== src) check(`${n} regenerates byte-identical`, false); }
check('all generated modules checked against the inputs', true);
const curLua = Object.entries(g.files).filter(([n]) => n.startsWith('Lessons')).map(([, s]) => s).join('\n');
const texts = [...input.content.lessons.flatMap((l) => l.slides.map((s) => B.onScreen(s.cap))), ...input.content.bank.flatMap((b) => [b.q, b.a, b.ex, ...b.w]), ...input.content.lessons.flatMap((l) => l.checks.flatMap((c) => [c.q, c.a, c.ex, ...c.w, ...Object.values(c.fb)])), ...input.content.lessons.flatMap((l) => l.labs.flatMap((b) => b.tasks)).flatMap((t) => [t.prompt, ...(t.choices || []).map((c) => c.t), ...(t.items || []).map((x) => x.t)])];
const missing = texts.filter((t) => !curLua.includes(B.luaString(t)));
check(`all ${texts.length} approved texts present word for word`, missing.length === 0, missing[0]);

// Place XML
const LAYOUT = B.layout(g);
const xml = fs.readFileSync(B.OUTPUT, 'utf8');
check('place regenerates byte-identical from sources', xml === B.buildPlace(LAYOUT));
let doc;
try { doc = parseXml(xml); check('place XML well-formed', true); } catch (e) { check('place XML well-formed', false, e.message); }
const robloxNode = doc && doc.children.find((n) => n.tag === 'roblox');
check('root <roblox version="4">', robloxNode && robloxNode.attrs.version === '4');
const items = [];
const walk = (node, parentPath) => {
  for (const n of node.children.filter((c) => c.tag === 'Item')) {
    const props = n.children.find((c) => c.tag === 'Properties');
    const nameNode = props.children.find((p) => p.attrs.name === 'Name');
    const srcNode = props.children.find((p) => p.attrs.name === 'Source');
    const p = parentPath ? parentPath + '/' + nameNode.text : nameNode.text;
    items.push({ cls: n.attrs.class, ref: n.attrs.referent, path: p, source: srcNode ? srcNode.text : null });
    walk(n, p);
  }
};
if (robloxNode) walk(robloxNode, '');
check('unique referents', new Set(items.map((x) => x.ref)).size === items.length);
const scripts = [];
const flat = (list, at) => list.forEach((c) => { if (c[2]) scripts.push({ cls: c[0], path: at + '/' + c[1], file: c[2] }); flat(c[3] || [], at + '/' + c[1]); });
LAYOUT.forEach(([svc, ch]) => flat(ch, svc));
check(`all ${scripts.length} scripts are in the place with identical source`, scripts.every((s) => { const it = items.find((x) => x.path === s.path); return it && it.cls === s.cls && it.source === fs.readFileSync(path.join(B.ROOT, s.file), 'utf8'); }));

// Luau structure lint and module references
const sources = Object.fromEntries(scripts.map((s) => [s.path.split('/').pop(), fs.readFileSync(path.join(B.ROOT, s.file), 'utf8')]));
for (const [name, src] of Object.entries(sources)) {
  const errs = luaLint(src);
  if (errs.length || !/^(Lessons|Shared|Pictures)\d/.test(name)) check(`${name}: Luau block/bracket/string structure`, errs.length === 0, errs.slice(0, 5).join('; '));
}
const where = (svc) => new Set(items.filter((x) => x.cls === 'ModuleScript' && x.path.startsWith(svc + '/')).map((x) => x.path.split('/')[1]));
const mods = { ServerStorage: where('ServerStorage'), ReplicatedStorage: where('ReplicatedStorage'), 'script.Parent': where('ReplicatedStorage') };
const badReq = [];
for (const [name, src] of Object.entries(sources)) for (const m of src.matchAll(/require\((ServerStorage|ReplicatedStorage|script\.Parent|script):WaitForChild\("(\w+)"/g)) if (m[1] !== 'script' && !mods[m[1]].has(m[2])) badReq.push(name + ' ' + m[0]);
check('every require() names a module that exists', badReq.length === 0, badReq.join(' '));
const server = sources.OrbitServer, client = sources.OrbitClient, core = sources.OrbitCore;
for (const n of ['OrbitRemotes', 'OrbitRequest', 'OrbitPush', 'OrbitHub', 'Stations', 'HubSun', 'Lab', 'Status', 'BenchSpot', 'LabSun', 'LabPlanet', 'LabEarth', 'LabAxis', 'LabMoonDark', 'LabMoonLit']) {
  const created = new RegExp(`(\\.Name = "${n}"|Name = "${n}"|ball\\("${n}")`).test(server);
  if (!(created && client.includes(`"${n}"`))) check(`client-referenced instance "${n}" is created by OrbitServer`, false);
}
const benchIds = [...sources.OrbitBenchGoals.matchAll(/\nB\["([\w-]+)"\]/g)].map((m) => m[1]);
check('every station has an experiment or a display', lessons.every((l) => benchIds.includes(l.id) || server.includes(`["${l.id}"] = "`)), lessons.filter((l) => !benchIds.includes(l.id) && !server.includes(`["${l.id}"] = "`)).map((l) => l.id).join());
check('46 experiments, all at real stations', benchIds.length === 46 && benchIds.every((id) => lessons.some((l) => l.id === id)));

// Client/server boundary
check('client never references ServerStorage or the lesson data', !/ServerStorage|OrbitCurriculum|OrbitCore|OrbitPictures|OrbitBenchGoals/.test(client));
check('the players\' copy of the experiments has no goals, hints or card answers', !/goals=|hint=|yes=|\bbin=|[,{]why=/.test(sources.OrbitBenches), (/.{30}(goals=|hint=|yes=|\bbin=|why=).{30}/.exec(sources.OrbitBenches) || [])[0]);
const clientActions = new Set([...client.matchAll(/(?:call|send|go)\("(\w+)"/g)].map((m) => m[1]));
const handled = new Set(['state', 'close', 'hub', 'travel', ...[...core.matchAll(/function (?:HANDLERS|BENCH)\.(\w+)/g)].map((m) => m[1])]);
check(`client actions (${[...clientActions].join(', ')}) are all server-handled`, [...clientActions].every((a) => handled.has(a)), [...clientActions].filter((a) => !handled.has(a)).join());
check('every server action is used by the client', [...handled].every((a) => clientActions.has(a)), [...handled].filter((a) => !clientActions.has(a)).join());
check('lessons and experiments open only through the server\'s prompts', !handled.has('open') && !handled.has('openBench') && /prompt\.Triggered/.test(server));
check('server re-checks prompt distance', /Magnitude <= PROMPT_RANGE/.test(server) && /if near\(player, target\)/.test(server));
const all = Object.entries(sources).filter(([n]) => !/^(Lessons|Shared|Pictures)\d/.test(n)).map(([, s]) => s).join('\n');
const forbidden = ['HttpService', 'DataStoreService', 'MarketplaceService', 'TeleportService', 'InsertService', 'MessagingService', 'TextChatService', 'loadstring', 'getfenv', 'setfenv', 'rbxassetid', 'http://', 'https://', 'PromptPurchase', 'GetAsync', 'SetAsync'];
check('no persistence, HTTP, purchases, teleport, chat, dynamic code or external assets in Luau', forbidden.every((f) => !all.includes(f)), forbidden.filter((f) => all.includes(f)).join(','));
check('place XML has no asset/content URLs', !/rbxassetid|<Content|<url>/.test(xml));

console.log(`\n${pass} passed, ${fail} failed (structural checks only; Luau not executed)`);
process.exit(fail ? 1 : 0);
