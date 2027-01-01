#!/usr/bin/env node
// cases/domain-b1/src/prepare.mjs —— domain 批 1 的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = 显式 12 文件（8 目标 + 4 直接依赖），从 UPSTREAM.lock 的 pin commit 用 git show 读 blob，
//      就位到 ${refs}/domain-b1/closure（不跑 extract-closure：文件之间无跨模块内部依赖）；
//   3) 把产品 .ets 按原目录树转成 .ts 放进 cases/domain-b1/.tmp/tree（只改 import 后缀与接口的类型导入），
//      供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(domain-b1): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/domain/usecase/AppStartupMaintenanceUseCase.ets', 'f968ec95f26a7762033fec579107c8ce745d3c4559a1dde04f5c8d4c4d112196'],
    ['entry/src/main/ets/domain/usecase/BackupRestoreUseCase.ets', 'dafa4a43542168581cb062aec76724eec2436bed3acbdbf798a3ec3c7ce53f73'],
    ['entry/src/main/ets/domain/usecase/BookSourceCheckUseCases.ets', '2534b445d88713a07d22b69cc243f8b284980628c1a7a42a47f890aaf1afbc6a'],
    ['entry/src/main/ets/domain/usecase/RemoveBookGroupAssignmentUseCase.ets', '6f950be3f7c34ec07df876fadcb7f008188e4f16be41fb4b3335015342643c29'],
    ['entry/src/main/ets/domain/usecase/SaveSearchBooksUseCase.ets', 'eb28b5b2d0b9a563ad82f289e9f67620ad983baf1a9ff8f08433c64bc06bc4bc'],
    ['entry/src/main/ets/domain/usecase/ShrinkDatabaseUseCase.ets', '5ce3318dab1631ff3f76d359c95f345dd460c2a4b33c93c50b2d57180a0262a5'],
    ['entry/src/main/ets/domain/usecase/UpdateBooksGroupUseCase.ets', '7288f2fc1c1c8e5274b415980cfe243a5e8d73739ec4080b467a2104e7ceb09e'],
    ['entry/src/main/ets/domain/gateway/OtherConfigAuxiliaryGateways.ets', '3bb31ecb70d1c45598d4e2ab369ac24dc07da6bea49463df1d00f37ceac4465a'],
    ['entry/src/main/ets/domain/model/BookGroupAssignment.ets', '5535540da9347f442b0d8a1b2c83a3741f7835f50156aacc2c6532cbe4fbd301'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：12 文件，全部按 pin commit 的 git blob 读取（与上游工作副本 HEAD 解耦）。
const ENTRIES = [
  'app/src/main/java/io/legado/app/domain/usecase/AppStartupMaintenanceUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/BackupRestoreUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/BookSourceCheckUseCases.kt',
  'app/src/main/java/io/legado/app/domain/usecase/RemoveBookGroupAssignmentUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/SaveSearchBooksUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/ShrinkDatabaseUseCase.kt',
  'app/src/main/java/io/legado/app/domain/usecase/UpdateBooksGroupUseCase.kt',
  'app/src/main/java/io/legado/app/domain/gateway/OtherConfigAuxiliaryGateways.kt',
  'app/src/main/java/io/legado/app/domain/gateway/AppStartupGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/BackupRestoreGateway.kt',
  'app/src/main/java/io/legado/app/domain/gateway/DatabaseMaintenanceGateway.kt',
  'app/src/main/java/io/legado/app/domain/model/BookGroupAssignment.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'domain-b1/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/domain-b1/closure')) {
  fail('闭包路径不在 refs 下或不含 domain-b1/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/domain-b1/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/domain/usecase/AppStartupMaintenanceUseCase.ets',
  'entry/src/main/ets/domain/usecase/BackupRestoreUseCase.ets',
  'entry/src/main/ets/domain/usecase/BookSourceCheckUseCases.ets',
  'entry/src/main/ets/domain/usecase/RemoveBookGroupAssignmentUseCase.ets',
  'entry/src/main/ets/domain/usecase/SaveSearchBooksUseCase.ets',
  'entry/src/main/ets/domain/usecase/ShrinkDatabaseUseCase.ets',
  'entry/src/main/ets/domain/usecase/UpdateBooksGroupUseCase.ets',
  'entry/src/main/ets/domain/gateway/OtherConfigAuxiliaryGateways.ets',
  'entry/src/main/ets/domain/model/BookGroupAssignment.ets',
];
const TYPE_ONLY = new Set([
  'AppStartupGateway', 'BackupRestoreGateway', 'BookSourceCheckGateway', 'DatabaseMaintenanceGateway',
  'SearchRepository', 'SearchBook', 'BookDomainRepository',
]);
function toRunnable(text) {
  return text.replace(/^import \{ ([^}]+) \} from '([^']+)';$/gm, (line, names, spec) => {
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const onlyTypes = list.every((n) => TYPE_ONLY.has(n));
    const next = spec.endsWith('.ets') ? spec.replace(/\.ets$/, '.ts') : (spec.startsWith('.') ? spec + '.ts' : spec);
    if (onlyTypes) return "import type { " + list.join(', ') + " } from '" + next + "';";
    return "import { " + list.join(', ') + " } from '" + next + "';";
  });
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
  written.push(to);
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 9,
  tree,
  treeFiles: written.length,
}) + '\n');
