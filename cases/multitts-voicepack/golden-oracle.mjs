#!/usr/bin/env node
// MultiTTS 语音包解析 golden 生成：用 SnakeYAML（MultiTTS 1.8.3 自己用的解析器）+ harness POJO 跑参照实现。
// 产物：cases/multitts-voicepack/golden.json（契约 [{scenario, results:[{case, value}]}]）。
// 前置：javac/java（JDK 17+）与 snakeyaml jar（MULTITTS_SNAKEYAML_JAR 可覆盖；否则按常见位置找）。
// 只读输入：cases/multitts-voicepack/{fixtures,harness}；写：out/multitts-voicepack/oracle/**。
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const CASE = resolve(import.meta.dirname);
const REPO = resolve(CASE, '..', '..');
const FIX = join(REPO, 'out', 'case', 'multitts-voicepack', 'fixtures');   // 物化后的 fixture（源头带 .fixture 后缀，见 fixtures.mjs）
const ZIP_FIX = join(CASE, 'fixtures', 'zip');
const HARNESS = join(CASE, 'harness');
const OUT = join(REPO, 'out', 'multitts-voicepack', 'oracle');
const JSON_OUT = process.argv.includes('--json');

function findJar() {
  const home = process.env.HOME ?? '';
  const candidates = [
    process.env.MULTITTS_SNAKEYAML_JAR,
    join(home, '.m2/repository/org/yaml/snakeyaml/2.6/snakeyaml-2.6.jar'),
    '/usr/share/java/gradle/lib/plugins/snakeyaml-2.6.jar',
    '/opt/deveco-sdk/cmdline-tools/appanalyzer/lib/snakeyaml-2.4.jar',
  ].filter((p) => typeof p === 'string' && p.length > 0);
  for (const p of candidates) {
    if (existsSync(p)) return p;
  }
  console.error('找不到 snakeyaml jar（golden 参照实现的解析器）。设置 MULTITTS_SNAKEYAML_JAR 指向 snakeyaml-2.6.jar 后重试。');
  console.error('候选：' + candidates.join(' , '));
  process.exit(2);
}

function findSources() {
  const out = [];
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith('.java')) out.push(full);
    }
  };
  walk(HARNESS);
  out.sort();
  return out;
}

const jar = findJar();
if (!existsSync(FIX)) {
  console.error('未物化 fixture：' + FIX + '（先跑 node cases/multitts-voicepack/prepare.mjs）');
  process.exit(2);
}
rmSync(OUT, { recursive: true, force: true });
mkdirSync(join(OUT, 'classes'), { recursive: true });
const sources = findSources();
execFileSync('javac', ['-encoding', 'UTF-8', '-cp', jar, '-d', join(OUT, 'classes'), ...sources], { stdio: 'inherit' });

const scenarios = [
  ['dir-real-structure', 'pack:' + join(FIX, 'real-structure')],
  ['dir-synthetic', 'pack:' + join(FIX, 'synthetic')],
  ['archive-nested', 'archive:' + join(ZIP_FIX, 'nested.entries.txt')],
  ['archive-missing-roles', 'archive:' + join(ZIP_FIX, 'missing-roles.entries.txt')],
  ['err-missing-engines', 'error:' + join(FIX, 'bad-missing-engines')],
  ['err-unknown-tag', 'error:' + join(FIX, 'bad-unknown-tag')],
  ['err-unknown-engine', 'error:' + join(FIX, 'bad-unknown-engine')],
  ['err-empty-engines', 'error:' + join(FIX, 'bad-empty-engines')],
];
const args = [jar, ...scenarios.flat()];
const run = () => execFileSync('java', ['-cp', join(OUT, 'classes') + ':' + jar, 'Oracle', FIX, ...scenarios.flat()], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const first = run();
const second = run();
if (first !== second) {
  console.error('golden 不稳定：两次运行输出不同');
  process.exit(1);
}
const parsed = JSON.parse(first);
writeFileSync(join(CASE, 'golden.json'), JSON.stringify(parsed));
const total = parsed.reduce((sum, s) => sum + s.results.length, 0);
if (JSON_OUT) {
  process.stdout.write(JSON.stringify({ pass: true, jar, scenarios: parsed.length, items: total, out: 'cases/multitts-voicepack/golden.json' }) + '\n');
} else {
  process.stdout.write('golden: scenarios=' + parsed.length + ' items=' + total + ' -> cases/multitts-voicepack/golden.json\n');
}
