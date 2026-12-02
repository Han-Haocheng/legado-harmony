#!/usr/bin/env node
// cases/cast-syntax —— 多角色标记语法 Store 的产品侧用例（数据面 1:1）。
//
// 做法：把**产品 .ets**（feature/reader/core/cast/CastMarkers.ets + CastSyntaxStore.ets）按「只改 import 后缀与
// 平台 API 替身」的方式转成 .ts 放进 out/cast-syntax/<variant>/，再用 node 的 type stripping 跑 replay.ts。
// 这证明的是 ETS 语义等价（PIPELINE 硬性规则 8），不是 ArkTS 运行时等价。
//
// 用法：
//   node cases/cast-syntax/run.mjs --json                 # 基线：9+ 项断言，pass=true
//   node cases/cast-syntax/run.mjs --json --selftest      # 基线 + 3 个变异，必须全红（变异验证）
//   node cases/cast-syntax/run.mjs --json --mutate defaults
//
// 变异只写 out/ 下的副本，永不改产品源码。
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync, cpSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(CASE_DIR, '../..');
const CAST_DIR = join(REPO_ROOT, 'entry/src/main/ets/feature/reader/core/cast');
const MARKERS_ETS = join(CAST_DIR, 'CastMarkers.ets');
const STORE_ETS = join(CAST_DIR, 'CastSyntaxStore.ets');
const OUT_ROOT = join(REPO_ROOT, 'out/cast-syntax');

/** 三个变异：每个都必须让基线变红（期望值写在 replay.ts 里，不 import 产品常量）。 */
const MUTATIONS = {
  defaults: [{ file: 'markers', from: 'DEFAULT_MARK_START: string = "<<"', to: 'DEFAULT_MARK_START: string = "[["' }],
  maxchars: [{ file: 'store', from: 'MAX_SYMBOL_CHARS: number = 4', to: 'MAX_SYMBOL_CHARS: number = 1' }],
  writeguard: [{ file: 'store', from: 'if (error !== ValidationError.NONE) {', to: 'if (error !== ValidationError.NONE && false) {' }],
};

function fail(reason) {
  const out = { pass: false, error: reason };
  process.stdout.write(JSON.stringify(out));
  process.exit(1);
}

function replaceOnce(text, from, to, label) {
  const index = text.indexOf(from);
  if (index < 0) throw new Error('变体定位失败（fail-closed）: ' + label);
  if (text.indexOf(from, index + 1) >= 0) throw new Error('变体定位不唯一（fail-closed）: ' + label);
  return text.slice(0, index) + to + text.slice(index + from.length);
}

function toCaseTypeScript(markersSrc, storeSrc) {
  // CastMarkers.ets 自包含（无 import）：出现 import 说明上游形态变了，直接失败而不是猜
  if (/^import /m.test(markersSrc)) throw new Error('CastMarkers.ets 出现 import，run.mjs 需同步更新替身表');

  let store = storeSrc;
  store = replaceOnce(store, "import { preferences } from '@kit.ArkData';", "import { preferences } from './stub-prefs.ts';", '@kit.ArkData');
  store = replaceOnce(store, "import { common } from '@kit.AbilityKit';", "import type { common } from './stub-kit.ts';", '@kit.AbilityKit');
  store = replaceOnce(store, "import { Logger } from '../../../../utils/AppLog';", "import { Logger } from './stub-log.ts';", 'AppLog');
  store = replaceOnce(store, "} from './CastMarkers';", "} from './CastMarkers.ts';", 'CastMarkers import');
  // ArkTS enum 在 node type stripping 下不可执行（enum 不是可擦除语法）→ 等价 const 对象
  store = store.replace(/export enum ValidationError \{[\s\S]*?\n\}/, `export const ValidationError = { NONE: 'NONE', EMPTY: 'EMPTY', TOO_LONG: 'TOO_LONG', DUPLICATED: 'DUPLICATED' };`);
  if (!store.includes('const ValidationError = { NONE:')) throw new Error('枚举替换失败（fail-closed）');
  return { markers: markersSrc.replace(/\.ets'\)/, ".ts')"), store };
}

function build(variantName, mutations) {
  const dir = join(OUT_ROOT, variantName);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });

  const raw = {
    markers: { text: readFileSync(MARKERS_ETS, 'utf8') },
    store: { text: readFileSync(STORE_ETS, 'utf8') },
  };
  const converted = toCaseTypeScript(raw.markers.text, raw.store.text);
  const out = { markers: converted.markers, store: converted.store };

  for (const mutation of mutations) {
    out[mutation.file] = replaceOnce(out[mutation.file], mutation.from, mutation.to, variantName + ':' + mutation.from);
  }

  writeFileSync(join(dir, 'CastMarkers.ts'), out.markers);
  writeFileSync(join(dir, 'CastSyntaxStore.ts'), out.store);
  cpSync(join(CASE_DIR, 'stubs/prefs.ts'), join(dir, 'stub-prefs.ts'));
  cpSync(join(CASE_DIR, 'stubs/log.ts'), join(dir, 'stub-log.ts'));
  cpSync(join(CASE_DIR, 'stubs/kit.ts'), join(dir, 'stub-kit.ts'));
  cpSync(join(CASE_DIR, 'replay.ts'), join(dir, 'replay.ts'));
  return dir;
}

function runReplay(dir) {
  const argv = ['--experimental-strip-types', '--no-warnings', join(dir, 'replay.ts')];
  let child = spawnSync(process.execPath, argv, { cwd: REPO_ROOT, encoding: 'utf8' });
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
  const mutateAt = argv.indexOf('--mutate');
  const mutateId = mutateAt >= 0 ? argv[mutateAt + 1] : null;

  if (!existsSync(MARKERS_ETS) || !existsSync(STORE_ETS)) {
    fail('产品文件缺失: ' + CAST_DIR);
  }
  if (mutateId !== null && MUTATIONS[mutateId] === undefined) {
    fail('未知变异: ' + mutateId + '（可用: ' + Object.keys(MUTATIONS).join(', ') + '）');
  }

  const baseline = summarize(runReplay(build('baseline', [])));
  const report = { case: 'cast-syntax', baseline };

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
    process.stdout.write('cast-syntax: PASS (' + baseline.total + ' checks)\n');
    return;
  }
  process.stdout.write(JSON.stringify(report) + '\n');
  if (!report.pass) process.exitCode = 1;
}

main();
