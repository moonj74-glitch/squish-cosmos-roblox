// Translates the web world's bench code (web/prototype/world/benches.js) to Luau: src/ReplicatedStorage/OrbitBenches.lua
// Usage: node --expose-internals tools/benches-to-luau.js
// Conventions: arrays stay 0-based with field n; every member call passes its object first (obj:method(...)).
'use strict';
const fs = require('fs'), path = require('path'), acorn = require('internal/deps/acorn/acorn/dist/acorn');
const ROOT = path.resolve(__dirname, '..');
let src = fs.readFileSync(path.join(ROOT, 'web/prototype/world/benches.js'), 'utf8');
// The one per-pixel picture (microwave sky): work in 12-pixel cells.
const px = src;
src = src.replace('for (let y = 0; y < h; y++) for (let x = 0; x < w; x++)', 'for (let y = 0; y < h; y += 12) for (let x = 0; x < w; x += 12)');
if (src === px) throw new Error('sky map loop not found');

const KW = new Set('and break do else elseif end false for function if in local nil not or repeat return then true until while continue self'.split(' '));
const ARR = new Set(['forEach', 'map', 'filter', 'every', 'findIndex', 'includes', 'join', 'push', 'pop', 'concat']);
const VAL = new Set(['toFixed', 'toLocaleString', 'toExponential', 'replace']);
// The player's copy has no goal rules or answers; the server's copy has no drawing code. 'solve' is a web test helper.
const VARIANTS = { 'src/ReplicatedStorage/OrbitBenches.lua': ['solve', 'goals', 'done', 'bin', 'ask', 'yes', 'why'], 'src/ServerStorage/OrbitBenchGoals.lua': ['solve', 'build', 'view', 'anim', 'strip'] };
let DROP;
let tmp = 0;
const id = (n) => (KW.has(n) ? n + '_' : n);
const str = (s) => '"' + s.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n').replace(/\r/g, '') + '"';
const isBool = (n) => (n.type === 'BinaryExpression' && ['===', '!==', '<', '<=', '>', '>='].includes(n.operator)) || (n.type === 'UnaryExpression' && n.operator === '!') || (n.type === 'Literal' && typeof n.value === 'boolean') || (n.type === 'LogicalExpression' && isBool(n.left) && isBool(n.right)) || (n.type === 'CallExpression' && n.callee.type === 'MemberExpression' && ['every', 'includes', 'isInteger'].includes(n.callee.property.name));
const isNum = (n) => (n.type === 'Literal' && typeof n.value === 'number') || (n.type === 'BinaryExpression' && ['-', '*', '/', '%', '**'].includes(n.operator)) || (n.type === 'UnaryExpression' && ['-', '+'].includes(n.operator)) || (n.type === 'BinaryExpression' && n.operator === '+' && isNum(n.left) && isNum(n.right)) || (n.type === 'CallExpression' && n.callee.type === 'MemberExpression' && n.callee.object.name === 'Math');
const bad = (n, why) => { throw new Error(`${why || 'unsupported'} ${n.type} ${src.slice(n.start, n.start + 120)}`); };

function cond(n) {
  if (n.type === 'LogicalExpression') return `(${cond(n.left)} ${n.operator === '&&' ? 'and' : 'or'} ${cond(n.right)})`;
  if (n.type === 'UnaryExpression' && n.operator === '!') return `not ${cond(n.argument)}`;
  if (isBool(n)) return `(${ex(n)})`;
  return `J.t(${ex(n)})`;
}
function pat(p, from) { // destructuring -> extra local lines
  if (p.type === 'ArrayPattern') return p.elements.map((e, i) => (e ? `local ${id(e.name)}=${from}[${i}];` : '')).join('');
  if (p.type === 'ObjectPattern') return p.properties.map((q) => `local ${id(q.value.name)}=${from}.${q.key.name};`).join('');
  bad(p);
}
function fn(n, selfName) {
  let pre = '';
  const ps = n.params.map((p) => {
    if (p.type === 'Identifier') return id(p.name);
    if (p.type === 'AssignmentPattern') { pre += `if ${id(p.left.name)}==nil then ${id(p.left.name)}=${ex(p.right)} end;`; return id(p.left.name); }
    const t = `_p${++tmp}`; pre += pat(p, t); return t;
  });
  if (selfName) ps.unshift(selfName);
  const body = n.body.type === 'BlockStatement' ? n.body.body.map(st).join('\n') : ['AssignmentExpression', 'UpdateExpression'].includes(n.body.type) ? stex(n.body) : `return ${ex(n.body)};`;
  return `function(${ps.join(',')}) ${pre}${body} end`;
}
function key(p) { const k = p.key.type === 'Identifier' ? p.key.name : p.key.value; return /^[A-Za-z_]\w*$/.test(k) && !KW.has(k) ? k : `[${str(String(k))}]`; }
function mem(n) {
  if (n.computed && n.object.type === 'Literal' && typeof n.object.value === 'string') return `string.sub(${ex(n.object)},${ex(n.property)}+1,${ex(n.property)}+1)`; // "ABC"[i]
  const o = ['Identifier', 'MemberExpression', 'ThisExpression', 'CallExpression'].includes(n.object.type) ? ex(n.object) : `(${ex(n.object)})`;
  if (n.computed) return `${o}[${ex(n.property)}]`;
  if (n.property.name === 'length') return `J.len(${ex(n.object)})`;
  return KW.has(n.property.name) ? `${o}[${str(n.property.name)}]` : `${o}.${n.property.name}`;
}
function call(n) {
  const c = n.callee, a = n.arguments.map(ex);
  if (c.type !== 'MemberExpression') return `${ex(c)}(${a.join(',')})`;
  const o = c.object, m = c.property.name;
  if (c.computed) bad(n);
  if (o.type === 'Identifier' && o.name === 'Math') return `J.${m}(${a.join(',')})`;
  if (o.type === 'Identifier' && o.name === 'Number') return `J.${m}(${a.join(',')})`;
  if (o.type === 'Identifier' && o.name === 'Object') return `J.assign(${a.join(',')})`;
  if (ARR.has(m) || VAL.has(m)) return `J.${m}(${[ex(o), ...a].join(',')})`;
  return `${o.type === 'Identifier' || o.type === 'MemberExpression' || o.type === 'ThisExpression' ? ex(o) : `(${ex(o)})`}:${m}(${a.join(',')})`;
}
function ex(n) {
  switch (n.type) {
    case 'Literal': return n.value === null ? 'nil' : typeof n.value === 'string' ? str(n.value) : String(n.value);
    case 'TemplateLiteral': { const out = []; n.quasis.forEach((q, i) => { if (q.value.cooked) out.push(str(q.value.cooked)); if (n.expressions[i]) out.push(`J.str(${ex(n.expressions[i])})`); }); return out.length ? `(${out.join('..')})` : '""'; }
    case 'Identifier': return n.name === 'undefined' ? 'nil' : id(n.name);
    case 'ThisExpression': return 'self';
    case 'MemberExpression': return mem(n);
    case 'CallExpression': return call(n);
    case 'ArrayExpression': return n.elements.length ? `{n=${n.elements.length},[0]=${n.elements.map(ex).join(',')}}` : '{n=0}';
    case 'ObjectExpression': return `{${n.properties.filter((p) => !DROP.has(p.key.name)).map((p) => `${key(p)}=${p.method ? fn(p.value, 'self') : p.value.type === 'ArrowFunctionExpression' ? fn(p.value, '_') : ex(p.value)}`).join(',')}}`;
    case 'ArrowFunctionExpression': return fn(n);
    case 'FunctionExpression': return fn(n, 'self');
    case 'ConditionalExpression': return `(if ${cond(n.test)} then ${ex(n.consequent)} else ${ex(n.alternate)})`;
    case 'UnaryExpression': return n.operator === '!' ? `(not ${cond(n.argument)})` : n.operator === '-' ? `(-${ex(n.argument)})` : n.operator === '+' ? `J.num(${ex(n.argument)})` : bad(n);
    case 'LogicalExpression': {
      if (isBool(n)) return cond(n);
      return n.operator === '&&' ? `(if ${cond(n.left)} then ${ex(n.right)} else ${isBool(n.left) ? 'false' : ex(n.left)})` : `(if ${cond(n.left)} then ${isBool(n.left) ? 'true' : ex(n.left)} else ${ex(n.right)})`;
    }
    case 'BinaryExpression': {
      const a = ex(n.left), b = ex(n.right);
      switch (n.operator) {
        case '===': return `(${a}==${b})`; case '!==': return `(${a}~=${b})`;
        case '<': case '<=': case '>': case '>=': case '-': case '*': case '/': return `(${a}${n.operator}${b})`;
        case '+': return isNum(n) ? `(${a}+${b})` : `J.add(${a},${b})`;
        case '%': return `math.fmod(${a},${b})`; case '**': return `(${a}^${b})`;
        case '|': return n.right.value === 0 ? `math.floor(${a})` : `bit32.bor(${a},${b})`;
        case '>>': return `bit32.rshift(${a},${b})`; case '&': return `bit32.band(${a},${b})`;
        default: bad(n);
      }
    }
    // eslint-disable-next-line no-fallthrough
    case 'AssignmentExpression': return `(function() ${stex(n)} return ${ex(n.left)} end)()`;
    default: bad(n);
  }
}
function stex(n) { // an expression used as a statement
  if (n.type === 'AssignmentExpression') {
    if (n.operator === '+=') return `${ex(n.left)}=${isNum(n.right) ? `${ex(n.left)}+${ex(n.right)}` : `J.add(${ex(n.left)},${ex(n.right)})`};`;
    if (n.operator !== '=') bad(n);
    if (n.right.type === 'AssignmentExpression') { const t = `_v${++tmp}`; const targets = [n.left]; let r = n.right; while (r.type === 'AssignmentExpression') { targets.push(r.left); r = r.right; } return `do local ${t}=${ex(r)};${targets.map((x) => `${ex(x)}=${t};`).join('')}end;`; }
    return `${ex(n.left)}=${ex(n.right)};`;
  }
  if (n.type === 'UpdateExpression') return `${ex(n.argument)}=${ex(n.argument)}${n.operator === '++' ? '+' : '-'}1;`;
  if (n.type === 'ConditionalExpression') return `if ${cond(n.test)} then ${stex(n.consequent)} else ${stex(n.alternate)} end;`;
  if (n.type === 'LogicalExpression') return `if ${n.operator === '&&' ? '' : 'not '}${cond(n.left)} then ${stex(n.right)} end;`;
  if (n.type === 'CallExpression') return `${call(n)};`;
  if (n.type === 'Literal') return ''; // 'use strict'
  bad(n);
}
function st(n) {
  switch (n.type) {
    case 'ExpressionStatement': return stex(n.expression);
    case 'VariableDeclaration': return n.declarations.map((d) => {
      if (d.id.type !== 'Identifier') { const t = `_d${++tmp}`; return `local ${t}=${ex(d.init)};${pat(d.id, t)}`; }
      if (d.init && ['ArrowFunctionExpression'].includes(d.init.type)) return `local ${id(d.id.name)};${id(d.id.name)}=${ex(d.init)};`;
      return `local ${id(d.id.name)}${d.init ? '=' + ex(d.init) : ''};`;
    }).join('');
    case 'FunctionDeclaration': return `local ${id(n.id.name)};${id(n.id.name)}=${fn(n)};`;
    case 'ReturnStatement': return `do return ${n.argument ? ex(n.argument) : ''} end;`;
    case 'IfStatement': return `if ${cond(n.test)} then ${st(n.consequent)}${n.alternate ? ` else ${st(n.alternate)}` : ''} end;`;
    case 'BlockStatement': return `do ${n.body.map(st).join('\n')} end;`;
    case 'BreakStatement': return 'break;';
    case 'ForStatement': return `do ${n.init ? st(n.init) : ''}while ${n.test ? cond(n.test) : 'true'} do ${st(n.body)}${n.update ? stex(n.update) : ''} end end;`;
    case 'WhileStatement': return `while ${cond(n.test)} do ${st(n.body)} end;`;
    case 'ForOfStatement': { const v = n.left.declarations[0].id, t = `_a${++tmp}`, i = `_i${tmp}`; return `local ${t}=${ex(n.right)};for ${i}=0,J.len(${t})-1 do ${v.type === 'Identifier' ? `local ${id(v.name)}=${t}[${i}];` : pat(v, `${t}[${i}]`)}${st(n.body)} end;`; }
    default: bad(n);
  }
}
const ast = acorn.parse(src, { ecmaVersion: 2023 });
const outer = ast.body.map((s) => s.expression).find((e) => e && e.type === 'AssignmentExpression' && e.right.type === 'FunctionExpression').right;
for (const [file, drop] of Object.entries(VARIANTS)) {
  DROP = new Set(drop); tmp = 0;
  const code = `-- GENERATED by tools/benches-to-luau.js from the web world's benches.js. Do not edit by hand.\n-- J is the small helper library and K the model-building kit, both from OrbitBenchKit.\nreturn function(K, J)\n${outer.body.body.map(st).filter(Boolean).join('\n').replace(/do return (B) end;\s*$/, 'return $1')}\nend\n`;
  fs.mkdirSync(path.dirname(path.join(ROOT, file)), { recursive: true });
  fs.writeFileSync(path.join(ROOT, file), code);
  console.log('wrote', file, code.length, 'chars; benches', (code.match(/\nB\["o/g) || []).length);
}
