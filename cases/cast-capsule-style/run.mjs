#!/usr/bin/env node
// cases/cast-capsule-style —— 朗读胶囊样式 Store 的产品侧用例（数据面 1:1）。
//
// 做法：把**产品 .ets**（feature/reader/core/cast/CastCapsuleStyle.ets + CastCapsuleStyleStore.ets）按
// 「只改 import 后缀与平台 API 替身」的方式转成 .ts 放进 out/cast-capsule-style/<variant>/，再用 node 的
// type stripping 跑 replay.ts。这证明的是 ETS 语义等价（PIPELINE 硬性规则 8），不是 ArkTS 运行时等价。
//
// 用法：
//   node cases/cast-capsule-style/run.mjs --json                 # 基线：44 项断言，pass=true
//   node cases/cast-capsule-style/run.mjs --golden > actual.json # golden 侧 actual（8 场景，供 verify-fidelity）
//   node cases/cast-capsule-style/run.mjs --json --selftest      # 基线 + 4 个变异，必须全红（变异验证）
//   node cases/cast-capsule-style/run.mjs --json --mutate defaults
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
const STORE_ETS = join(CAST_DIR, 'CastCapsuleStyleStore.ets');
const OUT_ROOT = join(REPO_ROOT, 'out/cast-capsule-style');

/** 四个变异：每个都必须让基线变红（期望值写在 replay.ts 里，不 import 产品常量）。 */
const MUTATIONS = {
  defaults: [{ file: 'style', from: 'cornerRadius: number = 100,', to: 'cornerRadius: number = 50,' }],
  keys: [{ file: 'store', from: "return 'capsuleStyle_' + type;", to: "return 'capsule_style_' + type;" }],
  signature: [{ file: 'store', from: 'CastCapsuleStyleStore.signatureValue++;', to: 'CastCapsuleStyleStore.signatureValue += 0;' }],
  nightfallback: [{
    file: 'style',
    from: 'return this.bgColorNight !== 0 ? this.bgColorNight : this.bgColor;',
    to: 'return this.bgColorNight;',
  }],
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

function toCaseTypeScript(styleSrc, storeSrc) {
  // CastCapsuleStyle.ets 自包含（无 import）：出现 import 说明上游形态变了，直接失败而不是猜
  if (/^import /m.test(styleSrc)) throw new Error('CastCapsuleStyle.ets 出现 import，run.mjs 需同步更新替身表');

  let store = storeSrc;
  store = replaceOnce(store, "import { preferences } from '@kit.ArkData';", "import { preferences } from './stub-prefs.ts';", '@kit.ArkData');
  store = replaceOnce(store, "import { common } from '@kit.AbilityKit';", "import type { common } from './stub-kit.ts';", '@kit.AbilityKit');
  store = replaceOnce(store, "import { Logger } from '../../../../utils/AppLog';", "import { Logger } from './stub-log.ts';", 'AppLog');
  store = replaceOnce(store, "import { FileUtils } from '../../../../utils/FileUtils';", "import { FileUtils } from './stub-fileurl.ts';", 'FileUtils');
  store = replaceOnce(store, "import { fileIo as fs } from '@kit.CoreFileKit';", "import { fs } from './stub-fs.ts';", '@kit.CoreFileKit');
  store = replaceOnce(store, "import { CastCapsuleStyle } from './CastCapsuleStyle';", "import { CastCapsuleStyle } from './CastCapsuleStyle.ts';", 'CastCapsuleStyle import');
  store = replaceOnce(store, "import { CastCapsuleImageCache } from './CastCapsuleImageCache';", "import { CastCapsuleImageCache } from './stub-cache.ts';", 'CastCapsuleImageCache import');
  store = replaceOnce(store, "import { ReadSessionState } from '../../../../model/ReadSessionState';", "import { ReadSessionState } from './stub-night.ts';", 'ReadSessionState import');
  return { style: styleSrc, store };
}

function build(variantName, mutations) {
  const dir = join(OUT_ROOT, variantName);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });

  const converted = toCaseTypeScript(readFileSync(STYLE_ETS, 'utf8'), readFileSync(STORE_ETS, 'utf8'));
  const out = { style: converted.style, store: converted.store };

  for (const mutation of mutations) {
    out[mutation.file] = replaceOnce(out[mutation.file], mutation.from, mutation.to, variantName + ':' + mutation.from);
  }

  writeFileSync(join(dir, 'CastCapsuleStyle.ts'), out.style);
  writeFileSync(join(dir, 'CastCapsuleStyleStore.ts'), out.store);
  cpSync(join(CASE_DIR, 'stubs/prefs.ts'), join(dir, 'stub-prefs.ts'));
  cpSync(join(CASE_DIR, 'stubs/log.ts'), join(dir, 'stub-log.ts'));
  cpSync(join(CASE_DIR, 'stubs/kit.ts'), join(dir, 'stub-kit.ts'));
  cpSync(join(CASE_DIR, 'stubs/fileurl.ts'), join(dir, 'stub-fileurl.ts'));
  cpSync(join(CASE_DIR, 'stubs/cache.ts'), join(dir, 'stub-cache.ts'));
  cpSync(join(CASE_DIR, 'stubs/night.ts'), join(dir, 'stub-night.ts'));
  cpSync(join(CASE_DIR, 'stubs/fs.ts'), join(dir, 'stub-fs.ts'));
  cpSync(join(CASE_DIR, 'replay.ts'), join(dir, 'replay.ts'));
  return dir;
}

function runReplay(dir) {
  let child = spawnSync(process.execPath, ['--experimental-strip-types', '--no-warnings', join(dir, 'replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
  if (child.status !== 0 && /bad option|not supported/i.test(String(child.stderr))) {
    child = spawnSync(process.execPath, ['--no-warnings', join(dir, 'replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
  }
  const stdout = String(child.stdout || '').trim();
  const stderr = String(child.stderr || '').trim();
  if (stdout === '') {
    return { pass: false, total: 0, failed: 1, checks: [], error: 'replay 无输出: ' + (stderr || ('exit ' + child.status)) };
  }
  try {
    return JSON.parse(stdout);
  } catch (error) {
    return { pass: false, total: 0, failed: 1, checks: [], error: 'replay 输出不是 JSON: ' + stdout.slice(0, 400) };
  }
}

function summarize(result) {
  const failed = (result.checks || []).filter((check) => !check.pass);
  return {
    pass: result.pass === true,
    total: result.total,
    failed: failed.length,
    failedChecks: failed.map((check) => check.name + ' expected=' + check.expected + ' actual=' + check.actual),
    error: result.error,
  };
}

function main() {
  const argv = process.argv.slice(2);
  const json = argv.includes('--json');
  const selftest = argv.includes('--selftest');
  const golden = argv.includes('--golden');
  const mutateAt = argv.indexOf('--mutate');
  const mutateId = mutateAt >= 0 ? argv[mutateAt + 1] : null;

  if (!existsSync(STYLE_ETS) || !existsSync(STORE_ETS)) {
    fail('产品文件缺失: ' + CAST_DIR);
  }
  if (mutateId !== null && MUTATIONS[mutateId] === undefined) {
    fail('未知变异: ' + mutateId + '（可用: ' + Object.keys(MUTATIONS).join(', ') + '）');
  }

  if (golden) {
    // golden 侧 actual：同一批场景（s1-s8）跑产品 .ets 转出的 .ts，输出 [{scenario,pages:[{text}]}]
    const dir = build('golden', []);
    cpSync(join(CASE_DIR, 'golden-replay.ts'), join(dir, 'golden-replay.ts'));
    const child = spawnSync(process.execPath, ['--experimental-strip-types', '--no-warnings', join(dir, 'golden-replay.ts')], { cwd: REPO_ROOT, encoding: 'utf8' });
    const stdout = String(child.stdout || '').trim();
    if (child.status !== 0 || stdout === '') {
      process.stderr.write('golden replay 失败: ' + String(child.stderr || '').slice(0, 600) + '\n');
      process.exitCode = 1;
      return;
    }
    process.stdout.write(stdout + '\n');
    return;
  }

  const baseline = summarize(runReplay(build('baseline', [])));
  const report = { case: 'cast-capsule-style', baseline };

  if (mutateId !== null) {
    const mutated = summarize(runReplay(build('mutation-' + mutateId, MUTATIONS[mutateId])));
    report.mutation = { id: mutateId, ...mutated, turnedRed: mutated.pass === false };
    report.pass = baseline.pass && mutated.pass === false;
  } else if (selftest) {
    report.mutations = [];
    let allRed = true;
    for (const id of Object.keys(MUTATIONS)) {
      const mutated = summarize(runReplay(build('mutation-' + id, MUTATIONS[id])));
      const turnedRed = mutated.pass === false;
      allRed = allRed && turnedRed;
      report.mutations.push({ id, pass: mutated.pass, failed: mutated.failed, turnedRed });
    }
    report.pass = baseline.pass && allRed;
  } else {
    report.pass = baseline.pass;
  }

  if (!json && report.pass) {
    process.stdout.write('cast-capsule-style: PASS (' + baseline.total + ' checks)\n');
    return;
  }
  process.stdout.write(JSON.stringify(report) + '\n');
  if (!report.pass) process.exitCode = 1;
}

main();
