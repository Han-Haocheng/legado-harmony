#!/usr/bin/env node
// cases/txt-toc-rule-selector/src/prepare.mjs —— stages[0]
// 把被测产品文件按原目录树复制为 .ts（Node 直跑语料），并把三处平台 import 面替换成 case 替身。
// 替身面与理由见 README「证据边界」。fail-closed：任一被测文件或替身缺失 exit 2。
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_ROOT = join(HERE, '..');
const REPO = join(CASE_ROOT, '..', '..');
const TREE = join(CASE_ROOT, '.tmp', 'tree');
const ETS = 'entry/src/main/ets';

const PINS = [
  ['entry/src/main/ets/data/entities/TxtTocRule.ets', 'b0958b5af9ddd00165534d9b023158f202d740b217b538747af77c920a1d00fc'],
  ['entry/src/main/ets/model/localBook/TxtTocRuleSelector.ets', '82b5e56ccbb9fd112570cd497d6b2b3cfaad4df4c20c5db8d13669697f20c839'],
  ['entry/src/main/ets/service/localBook/Utils.ets', '093fcdde9b38273a12424e4a8014cf1c7980ce412bdf77a7ae5802c6cbede8b8'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/help/DefaultData.ets', 'db85b1f71fa5a090b05520fb0eedf779c05883bd595029a1992cec9e93f78f7b'],
  ['entry/src/main/ets/data/entities/rule/TocRule.ets', 'cb68bf443cea9cb552353bf9bcf7d3ae69dfd176f92a4d7bc1bc4966390dcae2'],
  ['entry/src/main/ets/data/entities/rule/RuleJson.ets', '69a65a224b6eee5eb68a805dd589abb4dadbbd9302f365510f0bc12b22259b73'],
];

const COPY_SET = [
  [ETS + '/data/entities/TxtTocRule.ets', ETS + '/data/entities/TxtTocRule.ts', 'raw'],
  [ETS + '/model/localBook/TxtTocRuleSelector.ets', ETS + '/model/localBook/TxtTocRuleSelector.ts', 'raw'],
  [ETS + '/service/localBook/Utils.ets', ETS + '/service/localBook/Utils.ts', 'raw'],
  [ETS + '/utils/Charsets.ets', ETS + '/utils/Charsets.ts', 'charset'],
  [ETS + '/help/DefaultData.ets', ETS + '/help/DefaultData.ts', 'defaultData'],
  [ETS + '/data/entities/rule/TocRule.ets', ETS + '/data/entities/rule/TocRule.ts', 'raw'],
  [ETS + '/data/entities/rule/RuleJson.ets', ETS + '/data/entities/rule/RuleJson.ts', 'raw'],
];

const STUBS = [
  ['stubs/defaultDataImports.ts', ETS + '/case-stubs/defaultDataImports.ts'],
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
  fail('未知 mode: ' + mode);
}

assertProductPins({ selfRoot: REPO, caseDir: CASE_ROOT, fail, pins: PINS });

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
