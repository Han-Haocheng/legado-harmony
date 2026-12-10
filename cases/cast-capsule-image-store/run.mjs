#!/usr/bin/env node
// cases/cast-capsule-image-store —— 朗读胶囊底图 Store 的产品侧用例（数据面 1:1，卡 B）。
//
// 做法：把**产品 .ets**（CastCapsuleStyle.ets + CastCapsuleImageCache.ets + CastCapsuleStyleStore.ets）按
// 「只改 import 后缀与平台 API 替身」转成 .ts 放进 out/cast-capsule-image-store/<variant>/，
// 再用 node 的 type stripping 跑 scenario.ts。证明的是 ETS 语义等价（PIPELINE 硬性规则 8），
// 不是 ArkTS 运行时等价。
//
// 用法：
//   node cases/cast-capsule-image-store/run.mjs --json                 # 基线：38 项断言
//   node cases/cast-capsule-image-store/run.mjs --golden > actual.json # golden 侧 actual（11 场景）
//   node cases/cast-capsule-image-store/run.mjs --json --selftest      # 基线 + 4 个变异，必须全红
//   node cases/cast-capsule-image-store/run.mjs --json --mutate guard
//
// 变异只写 out/ 下的副本，永不改产品源码。
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync, cpSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const CAST_DIR = join(REPO_ROOT, 'entry/src/main/ets/feature/reader/core/cast');
const STYLE_ETS = join(CAST_DIR, 'CastCapsuleStyle.ets');
const CACHE_ETS = join(CAST_DIR, 'CastCapsuleImageCache.ets');
const STORE_ETS = join(CAST_DIR, 'CastCapsuleStyleStore.ets');
const OUT_ROOT = join(REPO_ROOT, 'out/cast-capsule-image-store');

/** 四个变异：每个都必须让基线变红（期望值写在 scenario.ts 里，不 import 产品常量）。 */
const MUTATIONS = {
  sample: [{ file: 'cache', from: 'Math.floor(side / CAPSULE_MAX_SIDE)', to: 'Math.ceil(side / CAPSULE_MAX_SIDE)' }],
  guard: [{ file: 'store', from: 'if (path.substring(0, slash) !== imageDir) {', to: 'if (path.substring(0, slash) === imageDir) {' }],
  prefix: [{ file: 'store', from: "return 'file://' + target;", to: 'return target;' }],
  cachehit: [{ file: 'cache', from: 'CastCapsuleImageCache.touch(uri);\n        return hit;', to: 'return null;' }],
};

function fail(reason) {
  process.stdout.write(JSON.stringify({ pass: false, error: reason }));
  process.exit(1);
}

function replaceOnce(text, from, to, label) {
  const index = text.indexOf(from);
  if (index < 0) throw new Error('变体定位失败（fail-closed）: ' + label);
  if (text.indexOf(from, index + 1) >= 0) throw new Error('变体定位不唯一（fail-closed）: ' + label);
  return text.slice(0, index) + to + text.slice(index + from.length);
}

function toCaseTypeScript(styleSrc, cacheSrc, storeSrc) {
  // CastCapsuleStyle.ets 自包含（无 import）：出现 import 说明上游形态变了，直接失败而不是猜
  if (/^import /m.test(styleSrc)) throw new Error('CastCapsuleStyle.ets 出现 import，run.mjs 需同步更新替身表');

  let cache = cacheSrc;
  cache = replaceOnce(cache, "import { image } from '@kit.ImageKit';", "import { image } from './stub-image.ts';", '@kit.ImageKit');

  let store = storeSrc;
  store = replaceOnce(store, "import { preferences } from '@kit.ArkData';", "import { preferences } from './stub-prefs.ts';", '@kit.ArkData');
  store = replaceOnce(store, "import { common } from '@kit.AbilityKit';", "import type { common } from './stub-kit.ts';", '@kit.AbilityKit');
  store = replaceOnce(store, "import { fileIo as fs } from '@kit.CoreFileKit';", "import { fs } from './stub-fs.ts';", '@kit.CoreFileKit');
  store = replaceOnce(store, "import { Logger } from '../../../../utils/AppLog';", "import { Logger } from './stub-log.ts';", 'AppLog');
  store = replaceOnce(store, "import { FileUtils } from '../../../../utils/FileUtils';", "import { FileUtils } from './stub-fileurl.ts';", 'FileUtils');
  store = replaceOnce(store, "import { CastCapsuleStyle } from './CastCapsuleStyle';", "import { CastCapsuleStyle } from './CastCapsuleStyle.ts';", 'CastCapsuleStyle import');
  store = replaceOnce(store, "import { CastCapsuleImageCache } from './CastCapsuleImageCache';", "import { CastCapsuleImageCache } from './CastCapsuleImageCache.ts';", 'CastCapsuleImageCache import');
  store = replaceOnce(store, "import { ReadSessionState } from '../../../../model/ReadSessionState';", "import { ReadSessionState } from './stub-night.ts';", 'ReadSessionState import');
  return { style: styleSrc, cache, store };
}

function build(variantName, mutations) {
  const dir = join(OUT_ROOT, variantName);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });

  const converted = toCaseTypeScript(
    readFileSync(STYLE_ETS, 'utf8'),
    readFileSync(CACHE_ETS, 'utf8'),
    readFileSync(STORE_ETS, 'utf8'),
  );
  const out = { style: converted.style, cache: converted.cache, store: converted.store };

  for (const mutation of mutations) {
    out[mutation.file] = replaceOnce(out[mutation.file], mutation.from, mutation.to, variantName + ':' + mutation.from);
  }

  writeFileSync(join(dir, 'CastCapsuleStyle.ts'), out.style);
  writeFileSync(join(dir, 'CastCapsuleImageCache.ts'), out.cache);
  writeFileSync(join(dir, 'CastCapsuleStyleStore.ts'), out.store);
  for (const stub of ['fs', 'image', 'prefs', 'kit', 'log', 'night', 'fileurl']) {
    cpSync(join(CASE_DIR, 'stubs/stub-' + stub + '.ts'), join(dir, 'stub-' + stub + '.ts'));
  }
  cpSync(join(CASE_DIR, 'scenario.ts'), join(dir, 'scenario.ts'));
  return dir;
}

function runReplay(dir, script) {
  let child = spawnSync(process.execPath, ['--experimental-strip-types', '--no-warnings', join(dir, script)], { cwd: REPO_ROOT, encoding: 'utf8' });
  if (child.status !== 0 && /bad option|not supported/i.test(String(child.stderr))) {
    child = spawnSync(process.execPath, ['--no-warnings', join(dir, script)], { cwd: REPO_ROOT, encoding: 'utf8' });
  }
  return { status: child.status, stdout: String(child.stdout || '').trim(), stderr: String(child.stderr || '').trim() };
}

function summarize(result) {
  if (result.stdout === '') {
    return { pass: false, total: 0, failed: 1, checks: [], error: 'replay 无输出: ' + (result.stderr || ('exit ' + result.status)) };
  }
  try {
    return JSON.parse(result.stdout);
  } catch (error) {
    return { pass: false, total: 0, failed: 1, checks: [], error: 'replay 输出不是 JSON: ' + result.stdout.slice(0, 400) };
  }
}

function main() {
  const argv = process.argv.slice(2);
  const json = argv.includes('--json');
  const selftest = argv.includes('--selftest');
  const golden = argv.includes('--golden');
  const mutateAt = argv.indexOf('--mutate');
  const mutateId = mutateAt >= 0 ? argv[mutateAt + 1] : null;

  if (!existsSync(STYLE_ETS) || !existsSync(CACHE_ETS) || !existsSync(STORE_ETS)) {
    fail('产品文件缺失: ' + CAST_DIR);
  }
  if (mutateId !== null && MUTATIONS[mutateId] === undefined) {
    fail('未知变异: ' + mutateId + '（可用: ' + Object.keys(MUTATIONS).join(', ') + '）');
  }

  if (golden) {
    const dir = build('golden', []);
    cpSync(join(CASE_DIR, 'golden-replay.ts'), join(dir, 'golden-replay.ts'));
    const result = runReplay(dir, 'golden-replay.ts');
    if (result.status !== 0 || result.stdout === '') {
      process.stderr.write('golden replay 失败: ' + result.stderr.slice(0, 600) + '\n');
      process.exitCode = 1;
      return;
    }
    process.stdout.write(result.stdout + '\n');
    return;
  }

  const baselineDir = build('baseline', []);
  cpSync(join(CASE_DIR, 'replay.ts'), join(baselineDir, 'replay.ts'));
  const baseline = summarize(runReplay(baselineDir, 'replay.ts'));
  const report = { case: 'cast-capsule-image-store', baseline: {
    pass: baseline.pass === true,
    total: baseline.total,
    failed: (baseline.checks || []).filter((check) => !check.pass).length,
    failedChecks: (baseline.checks || []).filter((check) => !check.pass).map((check) => check.name + ' expected=' + check.expected + ' actual=' + check.actual),
    error: baseline.error,
  } };

  if (mutateId !== null) {
    const dir = build('mutation-' + mutateId, MUTATIONS[mutateId]);
    cpSync(join(CASE_DIR, 'replay.ts'), join(dir, 'replay.ts'));
    const mutated = summarize(runReplay(dir, 'replay.ts'));
    report.mutation = {
      id: mutateId,
      pass: mutated.pass,
      failed: (mutated.checks || []).filter((check) => !check.pass).length,
      turnedRed: mutated.pass === false,
    };
    report.pass = report.baseline.pass && mutated.pass === false;
  } else if (selftest) {
    report.mutations = [];
    let allRed = true;
    for (const id of Object.keys(MUTATIONS)) {
      const dir = build('mutation-' + id, MUTATIONS[id]);
      cpSync(join(CASE_DIR, 'replay.ts'), join(dir, 'replay.ts'));
      const mutated = summarize(runReplay(dir, 'replay.ts'));
      const turnedRed = mutated.pass === false;
      allRed = allRed && turnedRed;
      report.mutations.push({ id, pass: mutated.pass, failed: (mutated.checks || []).filter((check) => !check.pass).length, turnedRed });
    }
    report.pass = report.baseline.pass && allRed;
  } else {
    report.pass = report.baseline.pass;
  }

  if (!json && report.pass) {
    process.stdout.write('cast-capsule-image-store: PASS (' + report.baseline.total + ' checks)\n');
    return;
  }
  process.stdout.write(JSON.stringify(report) + '\n');
  if (!report.pass) process.exitCode = 1;
}

main();
