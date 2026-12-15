#!/usr/bin/env node
// cases/txt-toc-rule-selector/src/prepare.mjs —— stages[0]
// 把被测产品文件按原目录树复制为 .ts（Node 直跑语料），并把三处平台 import 面替换成 case 替身。
// 替身面与理由见 README「证据边界」。fail-closed：任一被测文件或替身缺失 exit 2。
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_ROOT = join(HERE, '..');
const REPO = join(CASE_ROOT, '..', '..');
const TREE = join(CASE_ROOT, '.tmp', 'tree');
const ETS = 'entry/src/main/ets';

const COPY_SET = [
  [ETS + '/data/entities/TxtTocRule.ets', ETS + '/data/entities/TxtTocRule.ts', 'raw'],
  [ETS + '/model/localBook/TxtTocRuleSelector.ets', ETS + '/model/localBook/TxtTocRuleSelector.ts', 'raw'],
  [ETS + '/service/localBook/Utils.ets', ETS + '/service/localBook/Utils.ts', 'raw'],
  [ETS + '/utils/Charsets.ets', ETS + '/utils/Charsets.ts', 'charset'],
  [ETS + '/help/DefaultData.ets', ETS + '/help/DefaultData.ts', 'defaultData'],
  [ETS + '/data/entities/BookSource.ets', ETS + '/data/entities/BookSource.ts', 'bookSource'],
];

const STUBS = [
  ['stubs/defaultDataImports.ts', ETS + '/case-stubs/defaultDataImports.ts'],
  ['stubs/bookSourceImports.ts', ETS + '/case-stubs/bookSourceImports.ts'],
  ['stubs/kitArkTs.ts', ETS + '/case-stubs/kitArkTs.ts'],
];

function fail(message) {
  process.stderr.write('prepare(txt-toc-rule-selector): ' + message + '\n');
  process.exit(2);
}

function swapExt(text) {
  return text
    .replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, p) => pre + q + p + '.ts' + q)
    .replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, p) => pre + q + p + '.ts' + q);
}

function stripImports(text) {
  return text.split('\n').filter((line) => !/^import\s/.test(line)).join('\n');
}

function render(text, mode) {
  if (mode === 'raw') return swapExt(text);
  // Charsets.ets 只依赖 @kit.ArkTS 的 util（utf8Encode 的 TextEncoder 面）；本 case 不跑编码路径，替身即可
  if (mode === 'charset') {
    return "import { util } from '../case-stubs/kitArkTs.ts';\n" + stripImports(text);
  }
  // DefaultData.ets：本 case 只跑 txtTocRules()（纯字面量构造）；其余入口（readConfigs / dictRules / upVersion）不被调用
  if (mode === 'defaultData') {
    return "import { TxtTocRule } from '../data/entities/TxtTocRule.ts';\n"
      + "import { ReadBookConfig, DictRule, DictRuleDao, AppConfigStore, compatDsInt, AppDatabase, DictRuleDaoImpl, TxtTocRuleDao, TxtTocRuleDaoImpl, Logger, common, util } from '../case-stubs/defaultDataImports.ts';\n"
      + stripImports(text);
  }
  // BookSource.ets：本 case 只跑 TocRule.parse；Cache/CacheManager/SourceScope* 等只被 BookSource 实例方法使用
  if (mode === 'bookSource') {
    return "import { ExploreKind, FlexChildStyle, Cache, CacheManager, Logger, exploreKindsKey, extractExploreJsStr, SourceScopeEvaluator } from '../../case-stubs/bookSourceImports.ts';\n"
      + "import type { CacheDao } from '../../case-stubs/bookSourceImports.ts';\n"
      + stripImports(text);
  }
  fail('未知 mode: ' + mode);
}

rmSync(join(CASE_ROOT, '.tmp'), { recursive: true, force: true });
let copied = 0;
for (const entry of COPY_SET) {
  const src = entry[0];
  const dst = entry[1];
  const mode = entry[2];
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  const to = join(TREE, dst);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, render(readFileSync(from, 'utf8'), mode));
  copied++;
}
let stubs = 0;
for (const entry of STUBS) {
  const from = join(HERE, entry[0]);
  if (!existsSync(from)) fail('case 替身缺失: ' + entry[0]);
  const to = join(TREE, entry[1]);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, readFileSync(from, 'utf8'));
  stubs++;
}
process.stdout.write(JSON.stringify({ ok: true, copied, stubs, tree: TREE }) + '\n');
