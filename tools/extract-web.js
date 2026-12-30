// Reads the live web game's own lesson, lab and bench code and writes inputs/web-extract.json.
// Usage: node tools/extract-web.js   (needs web/ = squish-cosmos-private at SOURCE_COMMIT, and Playwright)
'use strict';
const fs = require('fs'), path = require('path'), http = require('http'), { execSync } = require('child_process');
const { chromium } = require('C:/Users/jason/Claude-Plugin-Test/node_modules/playwright');
const ROOT = path.resolve(__dirname, '..'), WEB = path.join(ROOT, 'web');
const SITE = path.join(WEB, 'squish-cosmos-site', 'play');
(async () => {
  const commit = execSync('git rev-parse HEAD', { cwd: WEB }).toString().trim();
  const srv = http.createServer((q, r) => { const f = path.join(SITE, q.url === '/' ? 'index.html' : path.basename(q.url.split('?')[0])); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); if (f.endsWith('index.html')) b = Buffer.from(b.toString('utf8').replace('/* ================= BOOT ================= */', 'Object.assign(window,{V7DATA,LABS,k7fbFor,k7bins,k7fbList});')); r.end(b); }); }).listen(0);
  await new Promise((r) => srv.once('listening', r));
  const b = await chromium.launch(), p = await b.newPage();
  p.on('pageerror', (e) => console.error('page error', e.message));
  await p.goto(`http://localhost:${srv.address().port}/`);
  const lessons = JSON.parse(fs.readFileSync(path.join(WEB, 'tools', 'v7-content.json'), 'utf8')).lessons.map((l) => ({ id: l.id, labs: l.labs.map((x) => ({ id: x.id, n: x.tasks.length })) }));
  const labs = await p.evaluate((lessons) => {
    const out = {}, plain = (s) => { const d = document.createElement('div'); d.innerHTML = s; return d; };
    const texts = (svg) => [...plain(svg).querySelectorAll('text')].map((t) => t.textContent.replace(/\s+/g, ' ').trim()).filter(Boolean);
    const edge = (f, s, dir) => { let near = s, far = s, step = Math.max(Math.abs(s) * 1e-3, 1e-4); for (let i = 0; i < 60; i++) { far = near + dir * step; if (!f(far)) break; near = far; step *= 2; } if (f(far)) return null; for (let i = 0; i < 60; i++) { const m = (near + far) / 2; if (f(m)) near = m; else far = m; } return near; };
    for (const d of lessons) for (const lb of d.labs) {
      const L = LABS[lb.id];
      if (!L || L.tasks.length !== lb.n) throw new Error('lab mismatch ' + d.id + ' ' + lb.id);
      out[d.id] = L.tasks.map((t, ti) => {
        const o = { kind: t.kind, need: t.need_text, result: null, ungraded: t.ungraded };
        const ls = (m, pick) => ({ measured: m, pick, t: ti, tries: 0, k: null, st: {} });
        const ok = (t.choices || []).findIndex((c) => c.ok);
        const names = t.controls || [];
        const need = t.kind === 'build' ? (s) => t.check(s).ok : t.need ? (s) => !!t.need(s) : () => true;
        o.right = t.right || ''; o.panel = t.panel ? plain(t.panel).textContent.replace(/\s+/g, ' ').trim() : ''; o.wrap = L.wrap || '';
        const result = (s) => { const r = t.result ? t.result(s) : ''; return r ? String(r) : ''; };
        if (names.length) {
          o.start = Object.assign({}, L.start, t.reset || {});
          const all = names.map((n) => { const c = L.controls[n]; if (c.type !== 'range') return c.opts.map((x) => [x[0], String(x[1])]); const v = [], count = Math.round((c.max - c.min) / c.step); for (let i = 0; i <= count; i++) { const x = +(c.min + i * c.step).toFixed(6); v.push([x, c.fmt ? String(c.fmt(x)) : String(x)]); } return v; });
          // long sliders: keep about nine even stops, the start, and both sides of every place the answer changes
          o.controls = names.map((n, i) => { let v = all[i]; if (v.length > 12) { const keep = new Set(); for (let k = 0; k <= 8; k++) keep.add(Math.round(k * (v.length - 1) / 8)); v.forEach((x, k) => { if (String(x[0]) === String(o.start[n])) keep.add(k); if (k && need(Object.assign({}, o.start, { [n]: x[0] })) !== need(Object.assign({}, o.start, { [n]: v[k - 1][0] }))) { keep.add(k); keep.add(k - 1); } }); v = v.filter((_, k) => keep.has(k)); } return { name: n, label: L.controls[n].label, range: L.controls[n].type === 'range', stops: all[i].length, values: v }; });
          o.states = [];
          const walk = (i, st) => {
            if (i < names.length) { for (const [v] of o.controls[i].values) walk(i + 1, Object.assign({}, st, { [names[i]]: v })); return; }
            const s = Object.assign({}, o.start, st), view = t.view || L.view, e = { st: names.map((n) => s[n]), need: need(s), result: result(s) };
            e.text = texts(view(s, ls(true, ok), t)); e.before = texts(view(s, ls(false, null), t));
            if (t.kind === 'build') e.msgs = t.check(s).msgs;
            o.states.push(e);
          };
          walk(0, {});
        } else { o.result = result(Object.assign({}, L.start, t.reset || {})); try { o.text = texts((t.view || L.view)(Object.assign({}, L.start, t.reset || {}), ls(true, ok), t)); } catch (e) { o.text = []; } }
        if (t.keypad) o.keypad = t.keypad.map((k) => ({ label: k.label, unit: k.unit, answer: k.answer, shown: k.shown, lo: k.lo, hi: k.hi, acceptOk: k.accept(k.answer) && k.accept(k.lo) && k.accept(k.hi) && !k.accept(k.hi + Math.max(1e-6, Math.abs(k.hi) * 1e-3) + (k.lo === k.hi ? 1e-3 : 0)), patterns: (k.patterns || []).map((x) => ({ fb: x.fb, sample: x.sample, sampleOk: x.test(x.sample), lo: edge(x.test, x.sample, -1), hi: edge(x.test, x.sample, 1), src: String(x.test) })) }));
        if (t.estimate) o.estimate = t.estimate;
        for (const k of ['order', 'bins', 'fbmap', 'pre']) if (t[k] !== undefined) o[k] = t[k];
        o.prompt = t.prompt; o.choiceTexts = (t.choices || []).map((c) => c.t);
        if (t.kind === 'order') { // message for "item w sits where item c belongs", same rules as k7check
          const it = t.items, L2 = k7fbList(t), key = (x) => String(x || '').toLowerCase(), correct = t.order || it.map((_, i) => i);
          const pick = (idx) => { const f = L2.find((x) => x.key && (key(it[idx].t).includes(key(x.key)) || key(x.key).includes(key(it[idx].t).split(' (')[0]))); return f && f.text; };
          o.order = correct;
          o.orderFb = it.map((_, w) => it.map((_, c) => (w === c ? '' : (t.orderFb ? t.orderFb(w, c, correct.indexOf(c)) : '') || pick(w) || pick(c) || `"${it[w].t}" is not in the right place.`)));
        }
        o.hint = t.hint || '';
        if (t.kind === 'sort' || t.kind === 'match') { o.itemFb = t.items.map((_, i) => k7fbFor(t, i)); o.binList = k7bins(t); }
        o.fbList = k7fbList(t);
        o.extra = Object.keys(t);
        return o;
      });
    }
    return out;
  }, lessons);
  await b.close(); srv.close();
  // bench data: every dial state of the 3D world's own benches
  fs.writeFileSync(path.join(ROOT, 'inputs', 'web-labs.json'), JSON.stringify({ commit, labs }, null, 1));
  console.log('labs', Object.keys(labs).length, 'tasks', Object.values(labs).flat().length);
})();
