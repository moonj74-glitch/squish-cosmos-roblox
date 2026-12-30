// Records the web lessons' own pictures (slides and lab views) as plain shapes: inputs/web-pictures.json
// Usage: node tools/record-pictures.js   (needs web/ at the source commit, inputs/web-labs.json and Playwright)
// Shapes, '\n' between them, '|' between fields, viewBox units:
//   #n = shape n of the shared list (shapes used in many pictures)
//   c|cx|cy|r|color|alpha                 filled circle        o|cx|cy|r|color|alpha|width   circle outline
//   r|x|y|w|h|rot|radius|color|alpha      rectangle            p|width|color|alpha|x,y;x,y;...  joined lines
//   s|y|rowHeight|color|alpha|x0,x1/x0,x1;x0,x1...  filled rows (n*row = the same row n times)  t|x|y|w|h|color|alpha|bold|text   text in its measured box
'use strict';
const fs = require('fs'), path = require('path'), http = require('http');
const { chromium } = require('C:/Users/jason/Claude-Plugin-Test/node_modules/playwright');
const ROOT = path.resolve(__dirname, '..'), WEB = path.join(ROOT, 'web'), SITE = path.join(WEB, 'squish-cosmos-site', 'play');
const LABS_IN = JSON.parse(fs.readFileSync(path.join(ROOT, 'inputs/web-labs.json'), 'utf8'));
(async () => {
  const srv = http.createServer((q, r) => { const f = path.join(SITE, q.url === '/' ? 'index.html' : path.basename(q.url.split('?')[0])); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { 'content-type': f.endsWith('.js') ? 'text/javascript' : 'text/html' }); if (f.endsWith('index.html')) b = Buffer.from(b.toString('utf8').replace('/* ================= BOOT ================= */', 'Object.assign(window,{LABS,LESSON,renderScene,getAlt:()=>SCN_ALT,clrAlt:()=>{SCN_ALT=null}});')); r.end(b); }); }).listen(0);
  await new Promise((r) => srv.once('listening', r));
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 900, height: 700 } });
  await p.emulateMedia({ reducedMotion: 'reduce' });
  p.on('pageerror', (e) => console.error('page error', e.message));
  await p.goto(`http://localhost:${srv.address().port}/`);
  const lessons = JSON.parse(fs.readFileSync(path.join(WEB, 'tools', 'v7-content.json'), 'utf8')).lessons.map((l) => ({ id: l.id, caps: l.slides.map((s) => s.cap), labs: l.labs.map((x) => x.id) }));
  const out = await p.evaluate(({ lessons, labsIn }) => {
    const host = document.createElement('div'); host.className = 'lp-stage'; host.style.cssText = 'position:fixed;left:0;top:0;width:640px;height:auto;max-height:none;opacity:1;z-index:99999'; document.body.appendChild(host);
    const f1 = (v) => String(+v.toFixed(1)), bad = new Set(), notes = {};
    const parse = (c) => { const m = /rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)/.exec(c); return m ? [+m[1], +m[2], +m[3], m[4] === undefined ? 1 : +m[4]] : null; };
    const hex = (c) => c.slice(0, 3).map((v) => Math.round(v).toString(16).padStart(2, '0')).join('');
    const al = (a) => String(Math.min(100, Math.max(0, Math.round(a * 100))));
    function record(svgText, coarse) { const tol = coarse ? 1 : .5, rowH = coarse ? 3 : 2;
      host.innerHTML = svgText; const svg = host.querySelector('svg'); if (!svg) return null;
      try { svg.pauseAnimations(); svg.setCurrentTime(1.2); } catch (e) {}
      const vb = svg.viewBox.baseVal, W = vb.width || 320, H = vb.height || 200;
      const base = svg.getScreenCTM().inverse(), prims = [];
      const gradOf = (v) => { const m = /url\(["']?#([^"')]+)["']?\)/.exec(v); const g = m && svg.querySelector('#' + CSS.escape(m[1])); if (!g || !/Gradient$/i.test(g.tagName)) return null; let src = g; const href = g.getAttribute('href') || g.getAttribute('xlink:href'); if (!g.querySelector('stop') && href) src = svg.querySelector(href) || g; const stops = [...src.querySelectorAll('stop')].map((s) => { const cs = getComputedStyle(s), c = parse(cs.stopColor) || [0, 0, 0, 1], o = s.getAttribute('offset') || '0'; return [o.endsWith('%') ? parseFloat(o) / 100 : +o, c[0], c[1], c[2], c[3] * (+cs.stopOpacity)]; }); return stops.length ? { g, stops, radial: /^radial/i.test(g.tagName) } : null; };
      const at = (st, t) => { if (t <= st[0][0]) return st[0].slice(1); for (let i = 1; i < st.length; i++) if (t <= st[i][0]) { const a = st[i - 1], q = st[i], k = (t - a[0]) / Math.max(1e-6, q[0] - a[0]); return [1, 2, 3, 4].map((j) => a[j] + (q[j] - a[j]) * k); } return st[st.length - 1].slice(1); };
      const xy = (m, x, y) => [m.a * x + m.c * y + m.e, m.b * x + m.d * y + m.f];
      const rowsOf = (polys, y0, y1, dh) => { const rows = []; for (let y = y0; y < y1 - 1e-6; y += dh) { const yc = y + dh / 2, xs = []; for (const P of polys) for (let i = 0; i < P.length; i++) { const a = P[i], q = P[(i + 1) % P.length]; if ((a[1] <= yc) !== (q[1] <= yc)) xs.push(a[0] + (yc - a[1]) / (q[1] - a[1]) * (q[0] - a[0])); } xs.sort((a, q) => a - q); const iv = []; for (let i = 0; i + 1 < xs.length; i += 2) iv.push([xs[i], xs[i + 1]]); rows.push(iv); } return rows; };
      const flatten = (el, m) => { // polygons (one per sub-path) in viewBox units, with closed flags
        const L = el.getTotalLength(); if (!(L > 0) || !isFinite(L)) return []; const n = Math.min(400, Math.max(8, Math.ceil(L / 1.5))), step = L / n, polys = []; let cur = [], prev = null;
        for (let i = 0; i <= n; i++) { const q = el.getPointAtLength(Math.min(L, i * step)); if (prev && Math.hypot(q.x - prev.x, q.y - prev.y) > step * 1.6 + 1e-3) { polys.push(cur); cur = []; } cur.push(xy(m, q.x, q.y)); prev = q; }
        polys.push(cur); return polys.filter((q) => q.length > 1); };
      const simplify = (P, tol) => { if (P.length < 3) return P; const keep = new Uint8Array(P.length); keep[0] = keep[P.length - 1] = 1; const go = (a, q) => { let d = 0, k = -1; const [x1, y1] = P[a], [x2, y2] = P[q], l = Math.hypot(x2 - x1, y2 - y1); for (let i = a + 1; i < q; i++) { const e = l < 1e-6 ? Math.hypot(P[i][0] - x1, P[i][1] - y1) : Math.abs((x2 - x1) * (y1 - P[i][1]) - (x1 - P[i][0]) * (y2 - y1)) / l; if (e > d) { d = e; k = i; } } if (d > tol) { keep[k] = 1; go(a, k); go(k, q); } }; go(0, P.length - 1); return P.filter((_, i) => keep[i]); };
      const clipsFor = (el) => { const cl = []; for (let e = el; e && e !== svg; e = e.parentElement) { const c = getComputedStyle(e).clipPath, m = /url\(["']?#([^"')]+)/.exec(c || ''); if (m) { const cp = svg.querySelector('#' + CSS.escape(m[1])); if (cp) { const cm = base.multiply(e.getScreenCTM()); cl.push([...cp.children].filter((x) => x.getTotalLength).flatMap((x) => { let mm = cm; const t = x.transform && x.transform.baseVal.consolidate(); if (t) mm = mm.multiply(t.matrix); return flatten(x, mm); })); } } } return cl; };
      const rle = (a) => { const r = []; for (let i = 0; i < a.length;) { let j = i; while (j < a.length && a[j] === a[i]) j++; r.push(j - i > 1 ? (j - i) + '*' + a[i] : a[i]); i = j; } return r.join(';'); };
      const inter = (a, q) => { const r = []; for (const x of a) for (const y of q) { const l = Math.max(x[0], y[0]), h = Math.min(x[1], y[1]); if (h > l) r.push([l, h]); } return r; };
      const inside = (polys, x, y) => { let c = false; for (const P of polys) for (let i = 0; i < P.length; i++) { const a = P[i], q = P[(i + 1) % P.length]; if ((a[1] <= y) !== (q[1] <= y) && x < a[0] + (y - a[1]) / (q[1] - a[1]) * (q[0] - a[0])) c = !c; } return c; };
      const fillPolys = (polys, paint, op, clips) => { let y0 = 1e9, y1 = -1e9, x0 = 1e9, x1 = -1e9; polys.flat().forEach(([x, y]) => { y0 = Math.min(y0, y); y1 = Math.max(y1, y); x0 = Math.min(x0, x); x1 = Math.max(x1, x); }); const by0 = y0, bh = Math.max(1e-6, y1 - y0); y0 = Math.max(0, y0); y1 = Math.min(H, y1); if (y1 - y0 < .15) return; const n = Math.max(1, Math.min(60, Math.ceil((y1 - y0) / (y1 - y0 < 16 ? rowH / 2 : rowH)))), dh = (y1 - y0) / n; let rows = rowsOf(polys, y0, y1, dh); for (const c of clips) { const cr = rowsOf(c, y0, y1, dh); rows = rows.map((r, i) => inter(r, cr[i])); }
        rows = rows.map((r) => r.map(([a, q]) => [Math.max(0, a), Math.min(W, q)]).filter(([a, q]) => q - a > .15)); if (!rows.some((r) => r.length)) return;
        const put = (from, to, c, a) => { if (a * 100 < .5) return; let s = from, e = to; while (s < e && !rows[s].length) s++; while (e > s && !rows[e - 1].length) e--; if (s < e) prims.push(['s', f1(y0 + s * dh), dh.toFixed(3), hex(c), al(a), rle(rows.slice(s, e).map((r) => r.map(([a2, q]) => f1(a2) + ',' + f1(q)).join('/')))].join('|')); };
        if (paint.stops) { const bands = Math.min(8, n); for (let k = 0; k < bands; k++) { const s = Math.floor(k * n / bands), e = Math.floor((k + 1) * n / bands), yy = (y0 + (s + e) / 2 * dh - by0) / bh; const c = at(paint.stops, paint.radial ? Math.min(1, Math.abs(yy - .5) * 1.6) : paint.horiz ? .5 : yy); put(s, e, c, c[3] * op); } } else put(0, n, paint.c, paint.c[3] * op); };
      let nth = 0; const all = svg.querySelectorAll('rect,circle,ellipse,line,path,polygon,polyline,text');
      for (const el of all) {
        if (el.closest('defs,clipPath,mask,pattern,symbol')) continue; nth++;
        const cs = getComputedStyle(el); if (cs.display === 'none' || cs.visibility === 'hidden') continue;
        let op = 1, hid = false; for (let e = el; e && e !== svg; e = e.parentElement) { const s = getComputedStyle(e); op *= +s.opacity; if (s.display === 'none') hid = true; } if (hid || op < .01) continue;
        const m = base.multiply(el.getScreenCTM()), sc = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c)), tag = el.tagName.toLowerCase();
        if (tag === 'text') { const tx = el.textContent.replace(/\s+/g, ' ').trim(); if (!tx) continue; const c = parse(cs.fill); if (!c) { bad.add('text fill ' + cs.fill); continue; } const bb = el.getBBox(), a = xy(m, bb.x, bb.y), q = xy(m, bb.x + bb.width, bb.y + bb.height); const rot = Math.atan2(m.b, m.a) * 180 / Math.PI, w = bb.width * sc, h = bb.height * sc, cx = (a[0] + q[0]) / 2, cy = (a[1] + q[1]) / 2; prims.push(['t', f1(cx - w / 2), f1(cy - h / 2), f1(w), f1(h), hex(c), al(c[3] * op * (+cs.fillOpacity)), (+cs.fontWeight || 400) >= 600 ? 1 : 0, f1(rot), tx.replace(/\|/g, '¦')].join('|')); continue; }
        const clips = clipsFor(el), uni = Math.abs(Math.hypot(m.a, m.b) - Math.hypot(m.c, m.d)) < .02 * sc && Math.abs(m.a * m.c + m.b * m.d) < .02 * sc * sc, rot = Math.atan2(m.b, m.a) * 180 / Math.PI;
        const isC = uni && (tag === 'circle' || (tag === 'ellipse' && Math.abs(el.rx.baseVal.value - el.ry.baseVal.value) < .1)), cr = isC ? (tag === 'circle' ? el.r.baseVal.value : el.rx.baseVal.value) * sc : 0, cc = isC ? xy(m, el.cx.baseVal.value, el.cy.baseVal.value) : null;
        if (cs.fill !== 'none' && tag !== 'line' && tag !== 'polyline') { const fo = op * (+cs.fillOpacity), g = gradOf(cs.fill), c = g ? null : parse(cs.fill);
          if (!g && !c) bad.add('fill ' + cs.fill); else {
            const paint = g ? { stops: g.stops, radial: g.radial, horiz: !g.radial && Math.abs((g.g.x2.baseVal.valueInSpecifiedUnits || 0) - (g.g.x1.baseVal.valueInSpecifiedUnits || 0)) > Math.abs((g.g.y2.baseVal.valueInSpecifiedUnits || 0) - (g.g.y1.baseVal.valueInSpecifiedUnits || 0)) } : { c };
            if (isC && !clips.length && cr > .05) { // rings of colour from the outside in; see-through rings add up to the gradient's own opacity
              if (paint.radial) { const ts = [.92, .7, .48, .25]; let had = 0; ts.forEach((t, i) => { const q = at(paint.stops, t), want = q[3] * fo, a = had >= .999 ? 1 : want >= .97 ? 1 : 1 - (1 - Math.max(want, had)) / (1 - had); had = Math.max(had, want); if (a > .01) prims.push(['c', f1(cc[0]), f1(cc[1]), f1(cr * [1, .8, .58, .34][i]), hex(q), al(a)].join('|')); }); }
              else { const q = paint.stops ? at(paint.stops, .5) : c; if (q[3] * fo > .005) prims.push(['c', f1(cc[0]), f1(cc[1]), f1(cr), hex(q), al(q[3] * fo)].join('|')); } }
            else if (g && nth < 14 && tag !== 'rect' && paint.stops.some((q) => q[4] < .05)) { /* soft colour wash behind the picture: left out */ }
            else if (tag === 'rect' && g && uni && !clips.length && Math.abs(rot) < .1) { const w = el.width.baseVal.value * sc, h = el.height.baseVal.value * sc, q = xy(m, el.x.baseVal.value, el.y.baseVal.value), k = 8; for (let i = 0; i < k; i++) { const v = at(paint.stops, (i + .5) / k), a = v[3] * fo; if (a > .005) prims.push(['r', f1(q[0] + (paint.horiz ? w * i / k : 0)), f1(q[1] + (paint.horiz ? 0 : h * i / k)), f1(paint.horiz ? w / k : w), f1(paint.horiz ? h : h / k), 0, 0, hex(v), al(a)].join('|')); } }
            else if (tag === 'rect' && uni && !clips.length && !paint.stops) { const w = el.width.baseVal.value * sc, h = el.height.baseVal.value * sc, q = xy(m, el.x.baseVal.value + el.width.baseVal.value / 2, el.y.baseVal.value + el.height.baseVal.value / 2); if (w > .05 && h > .05 && c[3] * fo > .005) prims.push(['r', f1(q[0] - w / 2), f1(q[1] - h / 2), f1(w), f1(h), f1(rot), f1(Math.min((el.rx.baseVal.value || el.ry.baseVal.value || 0) * sc, w / 2, h / 2)), hex(c), al(c[3] * fo)].join('|')); }
            else fillPolys(tag === 'rect' ? [[[0, 0], [1, 0], [1, 1], [0, 1]].map(([i, j]) => xy(m, el.x.baseVal.value + i * el.width.baseVal.value, el.y.baseVal.value + j * el.height.baseVal.value))] : flatten(el, m), paint, fo, clips); } }
        const sw = parseFloat(cs.strokeWidth) * sc; if (cs.stroke !== 'none' && sw > .02) { const g = gradOf(cs.stroke), c = g ? at(g.stops, .5) : parse(cs.stroke); if (!c) { bad.add('stroke ' + cs.stroke); continue; } const a = c[3] * op * (+cs.strokeOpacity); if (a < .01) continue; const dash = cs.strokeDasharray && cs.strokeDasharray !== 'none' ? cs.strokeDasharray.split(/[ ,]+/).map((v) => parseFloat(v)) : null;
          if (isC && !dash && !clips.length) { prims.push(['o', f1(cc[0]), f1(cc[1]), f1(cr), hex(c), al(a), sw.toFixed(2)].join('|')); continue; }
          const poly = (q) => { if (q.length > 1) prims.push(['p', String(+sw.toFixed(2)), hex(c), al(a), q.map(([x, y]) => f1(x) + ',' + f1(y)).join(';')].join('|')); }, seg = (x1, y1, x2, y2) => { if (Math.hypot(x2 - x1, y2 - y1) > .05) poly([[x1, y1], [x2, y2]]); };
          if (dash && dash.some((v) => v > 0)) { const L = el.getTotalLength(), per = dash.length % 2 ? dash.concat(dash) : dash, sum = per.reduce((x, y) => x + y, 0), k = Math.max(1, L / sum / 48); for (let s = 0; s < L; s += sum * k) { const e = Math.min(L, s + per[0] * k), p1 = el.getPointAtLength(s), p2 = el.getPointAtLength(e), a1 = xy(m, p1.x, p1.y), a2 = xy(m, p2.x, p2.y), mid = [(a1[0] + a2[0]) / 2, (a1[1] + a2[1]) / 2]; if (clips.every((cl) => inside(cl, mid[0], mid[1]))) seg(a1[0], a1[1], a2[0], a2[1]); } }
          else if (tag === 'line' && !clips.length) { const a1 = xy(m, el.x1.baseVal.value, el.y1.baseVal.value), a2 = xy(m, el.x2.baseVal.value, el.y2.baseVal.value); seg(a1[0], a1[1], a2[0], a2[1]); }
          else for (const P of flatten(el, m)) { let run = []; const flush = () => { if (run.length > 1) poly(simplify(run, tol)); run = []; }; for (const q of P) { if (clips.every((cl) => inside(cl, q[0], q[1]))) run.push(q); else flush(); } flush(); } }
      }
      return { w: W, h: H, s: prims.join('\n'), n: prims.length };
    }
    const frames = (t) => t.split('\n').reduce((n, q) => { const f = q.split('|'); return n + (q[0] === 's' ? f[5].split(';').reduce((a, r) => a + r.split('/').length, 0) : q[0] === 'p' ? f[4].split(';').length - 1 : 1); }, 0);
    const pics = [], index = new Map(), alts = [];
    const add = (svgText) => { const alt = getAlt() || ''; clrAlt(); let r = record(svgText); if (r && frames(r.s) > 900) r = record(svgText, true); if (!r || !r.n) return -1; const key = r.w + 'x' + r.h + '\n' + r.s; if (!index.has(key)) { index.set(key, pics.length); pics.push(key); alts.push(alt); } return index.get(key); };
    const res = { slides: {}, labs: {} }, miss = [];
    for (const d of lessons) {
      const L = LESSON[d.id]; const plain = L.slides.filter((s) => !(s[3] && s[3].lab));
      res.slides[d.id] = d.caps.map((cap) => { const s = L.slides.find((x) => x[2] === cap); if (!s) { miss.push(d.id + ': ' + cap.slice(0, 50)); return -1; } if (s[0] === 'probe' || (s[3] && s[3].lab)) return -1; const tr = s[3] && s[3].k ? s[3] : null, q = Object.assign({}, s[1]); if (tr) q[tr.k] = tr.v; clrAlt(); return add(renderScene(s[0], q)); });
      if (labsIn[d.id]) { let gi = 0; res.labs[d.id] = d.labs.flatMap((lid) => { const lab = LABS[lid]; return lab.tasks.map((t, ti) => {
        const e = labsIn[d.id][gi++], view = t.view || lab.view, ok = (t.choices || []).findIndex((c) => c.ok), ls = (m, pick) => ({ measured: m, pick, t: ti, tries: 0, k: null, st: {} }), names = t.controls || [];
        const draw = (st, m, pick) => { clrAlt(); try { return add(view(st, ls(m, pick), t)); } catch (x) { notes[d.id + ' ' + ti] = x.message; return -1; } };
        const s0 = Object.assign({}, lab.start, t.reset || {});
        if (names.length) return { before: e.states.map((x) => draw(Object.assign({}, s0, Object.fromEntries(names.map((n, i) => [n, x.st[i]]))), false, null)), after: e.states.map((x) => draw(Object.assign({}, s0, Object.fromEntries(names.map((n, i) => [n, x.st[i]]))), true, ok)) };
        const q = { before: [draw(s0, false, null)] }; if (['predict', 'choose'].includes(t.kind)) q.after = [draw(s0, true, ok)]; return q; }); }); }
    }
    host.remove();
    return { pics, alts, res, miss, bad: [...bad], notes };
  }, { lessons, labsIn: LABS_IN.labs });
  await b.close(); srv.close();
  const frames = (t) => t.split('\n').slice(1).reduce((n, q) => { const f = q.split('|'); return n + (q[0] === 's' ? f[5].split(';').reduce((a, r) => a + r.split('/').length, 0) : q[0] === 'p' ? f[4].split(';').length - 1 : 1); }, 0);
  const fr = out.pics.map(frames), fs2 = [...fr].sort((a, q) => a - q);
  const uses = new Map(); for (const x of out.pics) for (const l of x.split('\n').slice(1)) uses.set(l, (uses.get(l) || 0) + 1);
  const shared = [...uses].filter(([l, n]) => n > 1 && l.length > 8).map(([l]) => l), at = new Map(shared.map((l, i) => [l, i + 1]));
  const pics = out.pics.map((x) => x.split('\n').map((l, i) => (i && at.has(l) ? '#' + at.get(l) : l)).join('\n'));
  fs.writeFileSync(path.join(ROOT, 'inputs', 'web-pictures.json'), JSON.stringify({ commit: LABS_IN.commit, shared, pics, alts: out.alts, slides: out.res.slides, labs: out.res.labs }));
  console.log('pictures', pics.length, 'bytes', pics.join('').length, '+ shared', shared.join('').length, '| shapes on screen: median', fs2[fs2.length >> 1], '95%', fs2[Math.floor(fs2.length * .95)], 'max', fs2.at(-1), '| over 1200:', fr.filter((n) => n > 1200).length);
  console.log('slides without a picture', Object.entries(out.res.slides).flatMap(([k, v]) => v.map((x, i) => x < 0 ? k + '#' + (i + 1) : 0).filter(Boolean)).join(' '), '\nnot found', out.miss, '\nbad', out.bad, '\nnotes', out.notes);
})();
