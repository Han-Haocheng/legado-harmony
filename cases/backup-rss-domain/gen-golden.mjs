#!/usr/bin/env node
/**
 * cases/backup-rss-domain/gen-golden.mjs —— golden 阶段（apk2hap casesDir 相对路径解析）。
 * 真源：上游 RssSource.kt 主构造 45 字段默认值（现场抽取，非本端实现输出）；
 * 输出 cases/backup-rss-domain/golden.json（fields + fixture + expected 三段）。
 * 上游缺失时 exit 3（SKIP），不产假 golden。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const UP_RSS_SOURCE = process.env.LEGADO_UPSTREAM
  ? join(process.env.LEGADO_UPSTREAM, 'app/src/main/java/io/legado/app/data/entities/RssSource.kt')
  : '/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/data/entities/RssSource.kt';
if (!existsSync(UP_RSS_SOURCE)) {
  process.stderr.write('SKIP 上游缺失：' + UP_RSS_SOURCE + '\n');
  process.exit(3);
}

function ktValue(raw) {
  const t = raw.trim();
  if (t === 'null') return null;
  if (t === 'true') return true;
  if (t === 'false') return false;
  if (/^-?\d+$/.test(t)) return Number(t);
  if (t.startsWith('"') && t.endsWith('"')) return t.slice(1, -1);
  if (t.startsWith("'") && t.endsWith("'")) return t.slice(1, -1);
  return { __unparsed: t };
}

const text = readFileSync(UP_RSS_SOURCE, 'utf8');
const fields = {};
const re = /var\s+(\w+):\s*[A-Za-z0-9_<>?]+\s*=\s*([^,\n]+)/g;
let m;
while ((m = re.exec(text)) !== null) fields[m[1]] = ktValue(m[2]);
const fixture = [
  { sourceUrl: 'https://r1.example/feed', sourceName: '源一', sourceGroup: '科技', enabled: false },
  { sourceUrl: 'https://r2.example/feed' },
  { sourceUrl: 'https://r3.example/feed', sourceGroup: null, sortUrl: null },
  { sourceName: '无URL的行' },
  null,
];
const expected = [];
for (const item of fixture) {
  if (item === null || typeof item.sourceUrl !== 'string' || item.sourceUrl.length === 0) continue;
  const row = {};
  for (const name of Object.keys(fields)) row[name] = item[name] === undefined ? fields[name] : item[name];
  expected.push(row);
}
const outDir = join(REPO, 'cases', 'backup-rss-domain');
mkdirSync(outDir, { recursive: true });
const golden = { upstreamCommit: '2e2c63c3a7d2786719919fd0b11a197af9cf29bd', fields, fixture, expected };
writeFileSync(join(outDir, 'golden.json'), JSON.stringify(golden, null, 2) + '\n');
process.stdout.write('golden: fields=' + Object.keys(fields).length + ' expected=' + expected.length + '\n');
