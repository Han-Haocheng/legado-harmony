import { readFileSync, writeFileSync, mkdirSync, rmSync } from 'node:fs';
import { resolve, join } from 'node:path';
const SRC = process.argv[2];
if (!SRC) { console.error('用法: node make-fixtures.mjs <MultiTTS 语音包目录>'); process.exit(2); }
const SRC_FILES = ['engines.yaml', 'config.yaml', 'voice_pool.yaml', 'roles.yaml'];
const OUT = resolve(import.meta.dirname, '..', 'fixtures', 'real-structure');
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
const rd = (p) => readFileSync(join(SRC, p), 'utf8');
const lines = (p) => rd(p).split('\n');
function blocks(ls) {
  const out = []; let cur = null;
  for (const raw of ls) {
    if (/^- /.test(raw)) { if (cur) out.push(cur); cur = { head: [raw], body: [] }; }
    else if (cur) cur.body.push(raw);
  }
  if (cur) out.push(cur);
  return out;
}
function san(text) {
  return text
    .replace(/[0-9a-fA-F]{12,}/g, (m) => 'f'.repeat(m.length))
    .replace(/[0-9]{12,}/g, (m) => '9'.repeat(m.length));
}
function sanitizeValueLines(text) {
  const ls = text.split('\n'); const out = []; let mode = null; let indent = 0;
  for (const raw of ls) {
    const m = /^(\s*)(param|extendUI):(.*)$/.exec(raw);
    if (m) {
      const rest = m[3];
      if (/^\s*[|>][+-]?\s*$/.test(rest)) { mode = 'block'; indent = m[1].length; out.push(raw); continue; }
      mode = null; out.push(m[1] + m[2] + ':' + san(rest)); continue;
    }
    if (mode === 'block') {
      const lead = /^(\s*)/.exec(raw)[1].length;
      if (raw.trim() === '' || lead > indent) { out.push(san(raw)); continue; }
      mode = null;
    }
    out.push(raw);
  }
  return out.join('\n');
}
// engines.yaml：保留 5 个 code 的条目（注释整段丢弃：注释样例 url 需脱敏）
const engLs = lines('engines.yaml');
const KEEP = new Set(['microsoft', 'bdetts', 'mstrans', 'edgetts', 'peiyinya', 'huoshan']);
const out1 = [engLs[0], 'engines:'];
let skip = true;
for (const raw of engLs.slice(2)) {
  const m = /^- code:\s*(\S+)/.exec(raw);
  if (m) skip = !KEEP.has(m[1]);
  if (/^\s*#/.test(raw)) continue;
  if (!skip) out1.push(raw);
}
writeFileSync(join(OUT, 'engines.yaml'), out1.join('\n').replace(/\n{3,}/g, '\n\n').trimEnd() + '\n');
// config.yaml：保留 3 个引擎组；每组取前 4 块 + 含块标量/16hex/locale/pitch 的块，上限 12
const cfgGroups = [];
let g = null;
for (const rawLine of rd('config.yaml').split('\n')) {
  const gm = /^([A-Za-z_][A-Za-z0-9_]*):\s*$/.exec(rawLine);
  if (gm) { g = { code: gm[1], lines: [] }; cfgGroups.push(g); continue; }
  if (g) g.lines.push(rawLine);
}
const KEEP_GROUPS = new Set(['microsoft', 'bdetts', 'peiyinya']);
const cfgOut = [];
for (const grp of cfgGroups) {
  if (!KEEP_GROUPS.has(grp.code)) continue;
  const bs = blocks(grp.lines);
  const chosen = [];
  const interesting = (b) => /\|-$|param: '[0-9a-f]{12,}'|param: [0-9a-f]{12,}|locale:|pitch:/.test(b.head.concat(b.body).join('\n'));
  for (const b of bs) {
    if (chosen.length < 8 || interesting(b)) { if (chosen.length < 16) chosen.push(b); }
  }
  cfgOut.push(grp.code + ':');
  for (const b of chosen) cfgOut.push(...b.head, ...b.body);
  cfgOut.push('');
}
writeFileSync(join(OUT, 'config.yaml'), sanitizeValueLines(cfgOut.join('\n')).replace(/\n{3,}/g, '\n\n').trimEnd() + '\n');
writeFileSync(join(OUT, 'voice_pool.yaml'), rd('voice_pool.yaml'));
const roleLs = lines('roles.yaml');
const rb = blocks(roleLs);
const rOut = ['!!org.nobody.multitts.tts.role.RoleConfig', 'roles:'];
for (const b of rb.slice(0, 3)) rOut.push(...b.head, ...b.body);
writeFileSync(join(OUT, 'roles.yaml'), rOut.join('\n').trimEnd() + '\n');
for (const f of SRC_FILES) {
  const t = readFileSync(join(OUT, f), 'utf8');
  console.log(f, 'bytes=' + Buffer.byteLength(t), 'lines=' + t.split('\n').length, 'hex16=' + (t.match(/[0-9a-f]{16}/g) || []).length, 'digits12=' + (t.match(/[0-9]{12,}/g) || []).length);
}