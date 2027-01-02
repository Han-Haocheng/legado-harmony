#!/usr/bin/env node
// cases/mobi-import-wire/prepare.mjs —— #765 MOBI 导入接线（#345 收口）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①）：下列产品 sha 漂移即 fail-closed 退 2；
//   2) 把 MobiBookParser / MobiFile / lib/mobi/** / utils/Charsets 按原目录树转成 .ts 放进
//      cases/mobi-import-wire/.tmp/tree（只改 import 路径与 @kit 替身），供 replay-import.ts 跑合成 PDB smoke；
//   3) ImportService 的 Node 重放由 replay-plan.json + cases/_shared/runner.mjs 组装（stubs/ 下的替身）。
// 0 真实 .mobi/.azw3 样本：fixture 复用 cases/mobi-b6/fixtures.json#kf6_basic 与 cases/mobi-b5/fixtures.json#exth。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, relative, resolve, sep } from 'node:path';
import { assertProductPins } from '../../scripts/case-product-pin.mjs';

const caseDir = resolve(import.meta.dirname, '.');
const selfRoot = resolve(caseDir, '../..');
function fail(msg) { process.stderr.write('prepare(mobi-import-wire): ' + msg + '\n'); process.exit(2); }

const PRODUCT_PINS = [
    ['entry/src/main/ets/service/ImportService.ets',
     '5a0a9475bad305e671c3b1e9cd55e037bf4113e75081013e1928495d1ede3ad0'],
    ['entry/src/main/ets/service/MobiBookParser.ets',
     '65dd3a13be8e749c05d690e22123960c4c075536321936ecbbf86bb93a91aef9'],
    ['entry/src/main/ets/di/AppModule.ets',
     'b23e99bafaab28e7339f8b9c91fd4be0219ae3c213f56759f377cb9bc613c076'],
    ['entry/src/main/ets/service/localBook/import/ImportPlatform.ets',
     '35271040578b9f73db45dd573554146c8d8928b6bb3d4ea864c315097f0f9a9d'],
    ['entry/src/main/ets/help/book/BookExtensions.ets',
     '300f2597ff5ef85dc16827f4fb4b3d8a4605cd0108e49a31a6be456fe81ee92b'],
    ['entry/src/main/ets/service/localBook/import/Models.ets',
     'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
    ['entry/src/main/ets/service/localBook/import/Utils.ets',
     'ff3e4a65939addedf35a3288db68ba8b9652692d837dd2b1fecc4cc8e9b9777d'],
    ['entry/src/main/ets/model/localBook/MobiFile.ets',
     '8811e7fa26f79be186f7b04669dcd1b4b981b9acccdf582786e2054febfa2e32'],
    ['entry/src/main/ets/utils/Charsets.ets',
     'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/lib/mobi/decompress/CDICData.ets',
     '3488b93f04cacdf4436afb61f0ad1a5244004101c5acff6d06e4023b0b5ab0c2'],
    ['entry/src/main/ets/lib/mobi/decompress/Decompressor.ets',
     'c6e8b765706e54c88d3a6fe39c1e0ff6670a28a771c170a9d1d403f6184d5763'],
    ['entry/src/main/ets/lib/mobi/decompress/HuffcdicDecompressor.ets',
     '02fcda0c4d7aede3c8d9f14f44bf003e1c924184a835fdf8bd3d0b6b61b5069a'],
    ['entry/src/main/ets/lib/mobi/decompress/Lz77Decompressor.ets',
     'eeeed81e482b73be9224a35352e21dd33e24e6eb04f0b437dbeee44ea5356ff0'],
    ['entry/src/main/ets/lib/mobi/decompress/PlainDecompressor.ets',
     'b416bd0196651510d0fdf26561cf02d611b3c0bfae4e66a95b2464ee7d6d6958'],
    ['entry/src/main/ets/lib/mobi/entities/ExthRecordType.ets',
     'fab559820343d780d94f03337858b7b2f3f41c6b56b51865ebccde4350f25ff5'],
    ['entry/src/main/ets/lib/mobi/entities/FdstHeader.ets',
     'd7d01d7c861e89b9eefb638cc64cc0b42305e537dcff752e1b39897b839180ec'],
    ['entry/src/main/ets/lib/mobi/entities/Fragment.ets',
     '1efe51860c95d21f3235e06c3d6464d855edb156827b8b4be1dfcd9db6878cf5'],
    ['entry/src/main/ets/lib/mobi/entities/IndexData.ets',
     'b677c842c0f4d94a8fecf4ffae91e7d3ab71709ed29214d38a9b8f87784e8818'],
    ['entry/src/main/ets/lib/mobi/entities/IndexEntry.ets',
     '10833c8979649ebaae06c781b4f5e686e2a1c7a571b7ae10ad0603bb4f70bb3e'],
    ['entry/src/main/ets/lib/mobi/entities/IndexTag.ets',
     '3d0807109cd1bafb1db270c8aa651c5e42f2fee63fc8a628feec84580afda3f8'],
    ['entry/src/main/ets/lib/mobi/entities/IndxHeader.ets',
     '2ab518cd7f7bb898749f1d142f7fb084e0ef6e1ffae1008e648fbb28ecfb38fe'],
    ['entry/src/main/ets/lib/mobi/entities/KF6Section.ets',
     '3d1353021c9698c4e83ee4e2b86d2c7914864af5937237fae565b5937a02fa25'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Header.ets',
     '7525c47a4fef03e4fb0156e2ef7e99bc787af6fc480ac5376b142d790d6251b9'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Pos.ets',
     'b5b7eee03d0b5a0be816769b408371b8f6f5d370b46c731d0d07fb9ce8cc6c8e'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Resource.ets',
     '03010872c6222cf15bfdab4535b8ce500b35289bb53d4bbcfc37d98de2d32a68'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Section.ets',
     '20fdccc88d484fd675b34fad92403cf8942f9f8d212a1cfc8d23b2352a77c757'],
    ['entry/src/main/ets/lib/mobi/entities/MobiEntryHeaders.ets',
     'b79de3d5ef4ca0631d52200960388bebc0676ecb67db47f6cdaf9320e20976da'],
    ['entry/src/main/ets/lib/mobi/entities/MobiHeader.ets',
     'a39952a2f1e742f4ed38e3dc5fecf5c8e1a85f7e96b6556cb97ac06e71ba3913'],
    ['entry/src/main/ets/lib/mobi/entities/MobiMetadata.ets',
     'f1015b38c795708d404b07fec1e345fc67607c33e8a11d86ad85684901a1749c'],
    ['entry/src/main/ets/lib/mobi/entities/NCX.ets',
     'adaaf9f7e224ad247f2ef6e2bd7b94f49d2a82ed9a5fa07c3fe23e596271899d'],
    ['entry/src/main/ets/lib/mobi/entities/PalmDocHeader.ets',
     'af0f7f7fad01b4f4e42c746ddd55ce7a1377f357dab4a58ff3812026579d56b4'],
    ['entry/src/main/ets/lib/mobi/entities/Ptagx.ets',
     '5c6dbed9e60f27775b4876af19f8c3ba35bea98686f74e8be31fc1d26fc29d33'],
    ['entry/src/main/ets/lib/mobi/entities/Skeleton.ets',
     '3d9f8cace93b116d2060a7f3963a46a2c309ec3eb07eecbaaa7a4f40140bf82b'],
    ['entry/src/main/ets/lib/mobi/entities/TagxHeader.ets',
     '6193ec2af5012f7a94125738742609d0e5e9677140a8e7fb247c0c280a531c3a'],
    ['entry/src/main/ets/lib/mobi/entities/TagxTag.ets',
     '14afbf0dd4593d5738990012fc286c078974da2afd63079daac5e6c9d02bae01'],
    ['entry/src/main/ets/lib/mobi/entities/TOC.ets',
     'd26ae4ce07adc1279c692cc715e7dcc505c7fb3474458cfe6814a58c895e42d7'],
    ['entry/src/main/ets/lib/mobi/KF6Book.ets',
     'cde0be9c1967111110655d74d7716e2eba0ae518a4fbb93fd8c4403fd429c232'],
    ['entry/src/main/ets/lib/mobi/KF8Book.ets',
     '5ac26696e0b2ed2c3785b8fdb4300c75242a829df6ee5da24cf9e8c43cc48753'],
    ['entry/src/main/ets/lib/mobi/MobiBook.ets',
     '0ad39afc174065a7fc7a7aaf544c26b9052d9597e66f8286a50f235a1501424d'],
    ['entry/src/main/ets/lib/mobi/MobiReader.ets',
     'c14ea9539c1f116928786200cb7382d1d7e15205b92cd2028d4f1e49af45a097'],
    ['entry/src/main/ets/lib/mobi/PDBFile.ets',
     '02402d2efa84658821316f884c72d324d709b928fbd564a4d33f96f69a4b4f43'],
    ['entry/src/main/ets/lib/mobi/utils/BitwiseExtensions.ets',
     'b0999545eb2d37a0af205a4a3f9ba7dbf511709869ffdc976d09004dda12e887'],
    ['entry/src/main/ets/lib/mobi/utils/ByteBuffer.ets',
     '50c537ef1b42393fbf236923aeb1c7791a7b586cc5cf730949b83daf7a601bbe'],
    ['entry/src/main/ets/lib/mobi/utils/ByteBufferExtensions.ets',
     '340b1de8991d67bf7e7b5684d05b408871501e6e40897a65b0416a597fd00d6e'],
];

assertProductPins({
  selfRoot,
  caseDir,
  fail,
  pins: PRODUCT_PINS,
});

const TREE = resolve(caseDir, '.tmp/tree');
rmSync(resolve(caseDir, '.tmp'), { recursive: true, force: true });

const SMOKE_EXTRA = [
  'entry/src/main/ets/model/localBook/MobiFile.ets',
  'entry/src/main/ets/service/MobiBookParser.ets',
  'entry/src/main/ets/utils/Charsets.ets',
];
const COPY_SET = new Set([
  ...SMOKE_EXTRA,
  ...PRODUCT_PINS.map((p) => p[0]).filter((p) => p.startsWith('entry/src/main/ets/lib/mobi/')),
]);

function toRunnable(text, srcRel, dstRel) {
  const srcAbs = resolve(selfRoot, srcRel);
  const dstAbs = resolve(TREE, dstRel);
  return text.replace(/(from\s+['"])([^'"]+)(['"])/g, (m, pre, spec, post) => {
    let target = null;
    if (spec === '@kit.CoreFileKit') target = resolve(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts');
    else if (spec === '@kit.ImageKit') target = resolve(TREE, 'entry/src/main/ets/stubs/KitImage.ts');
    else if (spec === '@kit.ArkTS') target = resolve(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts');
    else if (spec.startsWith('.')) {
      const resolved = resolve(dirname(srcAbs), spec.replace(/\.ets$/, '') + '.ets');
      const relRepo = relative(selfRoot, resolved).split(sep).join('/');
      target = COPY_SET.has(relRepo)
        ? resolve(TREE, relRepo.replace(/\.ets$/, '.ts'))
        : resolve(TREE, 'entry/src/main/ets/stubs/SmokeStubs.ts');
    }
    if (target === null) return m;
    let rel = relative(dirname(dstAbs), target).split(sep).join('/');
    if (!rel.startsWith('.')) rel = './' + rel;
    return pre + rel + post;
  });
}

for (const rel of COPY_SET) {
  const src = resolve(selfRoot, rel);
  if (!existsSync(src)) fail('被测产品文件缺失：' + rel);
  const dstRel = rel.replace(/\.ets$/, '.ts');
  const dst = resolve(TREE, dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  writeFileSync(dst, toRunnable(readFileSync(src, 'utf8'), rel, dstRel));
}

const stubsDir = resolve(caseDir, 'smoke-stubs');
const treeStubs = resolve(TREE, 'entry/src/main/ets/stubs');
mkdirSync(treeStubs, { recursive: true });
for (const name of ['KitCoreFile.ts', 'KitImage.ts', 'KitArkTs.ts', 'SmokeStubs.ts']) {
  const src = resolve(stubsDir, name);
  if (!existsSync(src)) fail('smoke stub 缺失：' + name);
  copyFileSync(src, resolve(treeStubs, name));
}

writeFileSync(resolve(TREE, 'entry/src/main/ets/stubs/.keep'), '');
process.stdout.write(JSON.stringify({ ok: true, pins: PRODUCT_PINS.length, smokeFiles: COPY_SET.size, tree: TREE }) + '\n');
