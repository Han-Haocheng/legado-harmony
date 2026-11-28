'use strict';
/**
 * ui-assert.mjs -- 把 UI 点检机械化的最小工具（HarmonyOS 设备/模拟器）
 *
 * 每页三步：直达（能直达就 0 taps，否则用最少的按文本定位点击）-> uitest dumpLayout 取树做断言
 *          -> screenCap 存图（--baseline 时与基线比尺寸与像素差）。
 *
 * 用法：
 *   node scripts/ui-assert.mjs                     # 全部页面，人读输出
 *   node scripts/ui-assert.mjs --only home         # 单页
 *   node scripts/ui-assert.mjs --json --report .tmp-work/ui-report.json
 *   node scripts/ui-assert.mjs --baseline          # 基线比对模式（无基线则先落基线）
 *
 * 约定：每次页面检查前 force-stop + start 做冷启动（0 taps），因此每页的 taps 只统计该页的导航点击。
 */
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..');

function parseArgs(argv) {
  const out = { device: '127.0.0.1:5555', bundle: 'io.legato.kazusa', ability: 'EntryAbility', only: null, baseline: false, json: false, report: null, config: path.join(HERE, 'ui-assert.json') };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--device') out.device = argv[++i];
    else if (a === '--bundle') out.bundle = argv[++i];
    else if (a === '--ability') out.ability = argv[++i];
    else if (a === '--only') out.only = argv[++i];
    else if (a === '--baseline') out.baseline = true;
    else if (a === '--json') out.json = true;
    else if (a === '--report') out.report = argv[++i];
    else if (a === '--config') out.config = argv[++i];
    else if (a === '-h' || a === '--help') { console.log(fs.readFileSync(__filename, 'utf8').split('*/')[0]); process.exit(0); }
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
const cfg = JSON.parse(fs.readFileSync(args.config, 'utf8'));
const HDC = cfg.hdc || 'hdc';

function sh(bin, argv, opts) {
  return execFileSync(bin, argv, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: (opts && opts.timeout) || 120000 });
}
function hdc(argv) { return sh(HDC, ['-t', args.device].concat(argv)); }
function sleep(ms) { return new Promise(r => setTimeout(r, ms)); }

function ensureConnected() {
  try { sh(HDC, ['kill']); } catch (e) {}
  try { sh(HDC, ['start']); } catch (e) {}
  try { sh(HDC, ['tconn', args.device]); } catch (e) {}
  const targets = sh(HDC, ['list', 'targets']);
  if (targets.indexOf(args.device) < 0) throw new Error('设备未连接: ' + args.device + ' / targets=' + targets.trim().replace(/\n/g, ','));
}

function coldStart(launchArgs) {
  try { hdc(['shell', 'aa', 'force-stop', args.bundle]); } catch (e) {}
  const out = hdc(['shell', 'aa', 'start', '-a', args.ability, '-b', args.bundle].concat(launchArgs || []));
  if (out.indexOf('start ability successfully') < 0) throw new Error('冷启动失败: ' + out.trim());
}

function dumpTree() {
  hdc(['shell', 'uitest', 'dumpLayout', '-p', '/data/local/tmp/ui-assert.json']);
  const local = path.join(ROOT, '.tmp-work', 'ui-shots', '_last-layout.json');
  fs.mkdirSync(path.dirname(local), { recursive: true });
  hdc(['file', 'recv', '/data/local/tmp/ui-assert.json', local]);
  return JSON.parse(fs.readFileSync(local, 'utf8'));
}

function flatten(root) {
  const rows = [];
  (function walk(n) {
    const a = n.attributes || {};
    const text = (a.text || '').trim();
    rows.push({ text: text, id: a.id || '', key: a.key || '', type: a.type || '', bounds: a.bounds || '', clickable: a.clickable === 'true' });
    (n.children || []).forEach(walk);
  })(root);
  return rows;
}

function center(bounds) {
  const m = /^\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]$/.exec(bounds);
  if (!m) return null;
  const x1 = +m[1], y1 = +m[2], x2 = +m[3], y2 = +m[4];
  return { x: Math.round((x1 + x2) / 2), y: Math.round((y1 + y2) / 2) };
}

function tapByText(label) {
  const rows = flatten(dumpTree()).filter(r => r.text === label && r.bounds);
  if (!rows.length) return { ok: false, reason: '点击目标找不到: ' + label };
  const best = rows.find(r => r.clickable) || rows[0];
  const c = center(best.bounds);
  if (!c) return { ok: false, reason: 'bounds 解析失败: ' + best.bounds };
  hdc(['shell', 'uitest', 'uiInput', 'click', String(c.x), String(c.y)]);
  return { ok: true, at: c, bounds: best.bounds };
}

function screenCap(dest) {
  const dev = '/data/local/tmp/ui-assert.jpeg';
  hdc(['shell', 'snapshot_display', '-f', dev]);
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  hdc(['file', 'recv', dev, dest]);
  return fs.statSync(dest).size;
}

function jpegSize(file) {
  const b = fs.readFileSync(file);
  for (let i = 2; i < b.length - 9; i++) {
    if (b[i] !== 0xFF) continue;
    const m = b[i + 1];
    if (m >= 0xC0 && m <= 0xCF && m !== 0xC4 && m !== 0xC8 && m !== 0xCC) {
      return { w: b.readUInt16BE(i + 7), h: b.readUInt16BE(i + 5) };
    }
  }
  return null;
}

function diffAgainstBaseline(baseFile, shotFile, maxDiffRatio) {
  const a = jpegSize(baseFile), b = jpegSize(shotFile);
  if (!a || !b) return { ok: false, reason: '无法读取 JPEG 尺寸' };
  if (a.w !== b.w || a.h !== b.h) return { ok: false, reason: '尺寸不同 baseline=' + a.w + 'x' + a.h + ' shot=' + b.w + 'x' + b.h };
  let diffPixels = null;
  try {
    execFileSync('magick', ['compare', '-metric', 'AE', baseFile, shotFile, 'null:'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
    diffPixels = 0;
  } catch (e) {
    const msg = String((e.stderr || '') + (e.stdout || ''));
    const m = /(\d+(?:\.\d+)?)/.exec(msg);
    if (m) diffPixels = Number(m[1]);
  }
  if (diffPixels === null) return { ok: false, reason: '像素比对公司失败（需要 ImageMagick）' };
  const ratio = diffPixels / (a.w * a.h);
  return { ok: ratio <= maxDiffRatio, diffPixels: diffPixels, ratio: Number(ratio.toFixed(4)), threshold: maxDiffRatio };
}

async function runPage(page) {
  const res = { id: page.id, name: page.name, verdict: 'FAIL', taps: 0, reasons: [], nodes: 0, shots: {} };
  try {
    coldStart(page.launchArgs);
  } catch (e) {
    res.reasons.push('coldStart: ' + e.message);
    return res;
  }
  await sleep(cfg.settleMs || 3000);
  for (const step of (page.nav || [])) {
    if (step.tap) {
      const t = tapByText(step.tap);
      if (!t.ok) { res.reasons.push(t.reason); return res; }
      res.taps++;
      await sleep(step.waitMs || 2500);
    } else if (step.x !== undefined) {
      hdc(['shell', 'uitest', 'uiInput', 'click', String(step.x), String(step.y)]);
      res.taps++;
      await sleep(step.waitMs || 2500);
    }
  }
  const rows = flatten(dumpTree());
  const texts = rows.map(r => r.text).filter(Boolean);
  res.nodes = texts.length;
  for (const want of (page.expectTexts || [])) {
    if (texts.indexOf(want) < 0 && !texts.some(t => t.indexOf(want) >= 0)) res.reasons.push('缺文本: ' + want);
  }
  for (const ban of (page.expectAbsent || [])) {
    if (texts.some(t => t.indexOf(ban) >= 0)) res.reasons.push('出现禁止文本: ' + ban);
  }
  if (page.expectId) {
    if (!rows.some(r => r.id === page.expectId || r.key === page.expectId)) res.reasons.push('缺 id/node: ' + page.expectId);
  }
  if (page.minNodes && res.nodes < page.minNodes) res.reasons.push('节点数不足: ' + res.nodes + ' < ' + page.minNodes);
  const shot = path.join(ROOT, cfg.shotsDir || '.tmp-work/ui-shots', page.id + '.jpeg');
  res.shots.current = shot;
  try { res.shots.bytes = screenCap(shot); } catch (e) { res.reasons.push('截图失败: ' + e.message); }
  if (args.baseline) {
    const base = path.join(ROOT, cfg.baselineDir || '.tmp-work/ui-baseline', page.id + '.jpeg');
    if (!fs.existsSync(base)) {
      fs.mkdirSync(path.dirname(base), { recursive: true });
      fs.copyFileSync(shot, base);
      res.baseline = { mode: 'created', file: base };
    } else {
      const d = diffAgainstBaseline(base, shot, (cfg.baseline && cfg.baseline.maxDiffRatio) || 0.02);
      res.baseline = { mode: 'compare', file: base, ok: d.ok, diffPixels: d.diffPixels, ratio: d.ratio, threshold: d.threshold, reason: d.reason };
      if (!d.ok) res.reasons.push('基线不一致: ' + (d.reason || ('ratio=' + d.ratio + ' > ' + d.threshold)));
    }
  }
  if (!res.reasons.length) res.verdict = 'PASS';
  return res;
}

(async () => {
  const started = Date.now();
  let pages = cfg.pages;
  if (args.only) pages = pages.filter(p => p.id === args.only);
  if (!pages.length) { console.error('没有匹配的页面: ' + args.only); process.exit(2); }
  const report = { device: args.device, bundle: args.bundle, startedAt: new Date().toISOString(), tapsTotal: 0, pages: [] };
  try { ensureConnected(); } catch (e) { console.error('设备连接失败: ' + e.message); process.exit(2); }
  for (const p of pages) {
    const r = await runPage(p);
    report.tapsTotal += r.taps;
    report.pages.push(r);
    if (!args.json) {
      console.log('  ' + (r.verdict === 'PASS' ? 'PASS' : 'FAIL') + '  ' + r.id.padEnd(12) + ' taps=' + r.taps + ' nodes=' + r.nodes + (r.reasons.length ? '  <- ' + r.reasons.join(' | ') : ''));
    }
  }
  report.durationMs = Date.now() - started;
  report.verdict = report.pages.every(p => p.verdict === 'PASS') ? 'PASS' : 'FAIL';
  if (args.report) {
    fs.mkdirSync(path.dirname(path.resolve(ROOT, args.report)), { recursive: true });
    fs.writeFileSync(path.resolve(ROOT, args.report), JSON.stringify(report, null, 2));
  }
  if (args.json) console.log(JSON.stringify(report, null, 2));
  else {
    console.log('');
    console.log('总计: ' + report.verdict + '  pages=' + report.pages.length + '  tapsTotal=' + report.tapsTotal + '  ' + report.durationMs + 'ms');
  }
  process.exit(report.verdict === 'PASS' ? 0 : 1);
})().catch(e => { console.error('ui-assert 异常: ' + (e && e.stack || e)); process.exit(2); });
