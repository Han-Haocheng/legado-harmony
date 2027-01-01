import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { caseRefs } from '../../scripts/case-refs.mjs';
import { assertProductPins } from '../../scripts/case-product-pin.mjs';

const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, '.');
const selfRoot = resolve(caseDir, '../..');
const closure = resolve(refs, 'b2/read-bookmark-delegate/closure-min');

function fail(message) {
  process.stderr.write('prepare(read-bookmark-delegate): ' + message + '\n');
  process.exit(2);
}

// model 批 M-4（#651）：ReaderBookmarkState 已落产品 canonical .ets，重放改用产品真身（不再保留 case 内 TS 副本）。
assertProductPins({
  selfRoot: selfRoot,
  caseDir: caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/model/ReaderBookmarkState.ets', 'db5467a78f6ec9d76b7434381ee7f32bbf661f6a21b746070c01e533479a3e33'],
  ],
});

mkdirSync(closure, { recursive: true });
mkdirSync(resolve(caseDir, 'src/store-only'), { recursive: true });
// 闭包保持干净：stub 只经 --manual-extractions 内联 content 落到 .src-manual（预置进闭包会被判冲突）
rmSync(resolve(closure, 'stubs'), { recursive: true, force: true });
cpSync(resolve(caseDir, 'harness/Main.kt'), resolve(closure, 'Main.kt'));
const storeSource = resolve(caseDir, 'src/readBookmarkDelegate.ts');
if (existsSync(storeSource)) {
  writeFileSync(resolve(caseDir, 'src/store-only/readBookmarkDelegate.ts'), readFileSync(storeSource, 'utf8'));
}

// 产品 ReaderBookmarkState.ets -> .ts 语料树（cases/read-bookmark-delegate/.tmp/tree，gitignored），供 src/replay.ts 重放。
const tree = resolve(caseDir, '.tmp/tree');
rmSync(resolve(caseDir, '.tmp'), { recursive: true, force: true });
const rel = 'entry/src/main/ets/model/ReaderBookmarkState.ets';
const from = resolve(selfRoot, rel);
if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
mkdirSync(dirname(to), { recursive: true });
const converted = readFileSync(from, 'utf8').replace(
  "import { Bookmark } from '../data/entities/Bookmark';",
  "import type { Bookmark } from '../data/entities/Bookmark.ts';",
);
writeFileSync(to, converted, 'utf8');

console.log(JSON.stringify({
  ok: true,
  closure: closure,
  harness: 'Main.kt',
  stubsInClosure: false,
  productPins: 1,
  tree: tree,
  treeFiles: 1,
  storeOnly: true,
}));
