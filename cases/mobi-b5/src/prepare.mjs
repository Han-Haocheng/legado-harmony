#!/usr/bin/env node
// cases/mobi-b5/src/prepare.mjs —— lib/mobi 批 B5 的准备阶段：
//   1) 上游 34 文件整域闭包就位到 ${refs}/mobi-b5/closure（B5 6 文件 + 其依赖 B1–B4 20 文件 + B6 8 文件仅作闭包编译用；pin 2e2c63c3 静态读）；
//   2) 把产品 .ets 按原目录树转成 .ts 放进 cases/mobi-b5/.tmp/tree（只改 import 后缀与 @kit 替身），
//      供 replay.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）；
//   3) 为 B6 尚未移植的 KF6Book/KF8Book 写仅重放用的占位子类（继承产品 MobiBook，不含任何被测逻辑；见 README 转写面）。
// fail-closed：上游 pin 漂移、产品钉漂移、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { assertUpstreamPin } from "../../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../../scripts/case-refs.mjs";
import { assertProductPins } from "../../../scripts/case-product-pin.mjs";

const args = process.argv.slice(2);
function arg(name, fallback) {
  const i = args.indexOf("--" + name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
}

const refs = caseRefs(arg("refs", undefined));
const repo = arg("repo", process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3");
const caseDir = resolve(import.meta.dirname, "..");
const selfRoot = resolve(caseDir, "../..");

function fail(message) {
  process.stderr.write("prepare(mobi-b5): " + message + "\n");
  process.exit(2);
}

// 0) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）。
assertProductPins({
  selfRoot,
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/lib/mobi/utils/BitwiseExtensions.ets', 'b0999545eb2d37a0af205a4a3f9ba7dbf511709869ffdc976d09004dda12e887'],
    ['entry/src/main/ets/lib/mobi/utils/ByteBuffer.ets', '50c537ef1b42393fbf236923aeb1c7791a7b586cc5cf730949b83daf7a601bbe'],
    ['entry/src/main/ets/lib/mobi/utils/ByteBufferExtensions.ets', '340b1de8991d67bf7e7b5684d05b408871501e6e40897a65b0416a597fd00d6e'],
    ['entry/src/main/ets/lib/mobi/decompress/Decompressor.ets', 'c6e8b765706e54c88d3a6fe39c1e0ff6670a28a771c170a9d1d403f6184d5763'],
    ['entry/src/main/ets/lib/mobi/decompress/PlainDecompressor.ets', 'b416bd0196651510d0fdf26561cf02d611b3c0bfae4e66a95b2464ee7d6d6958'],
    ['entry/src/main/ets/lib/mobi/decompress/Lz77Decompressor.ets', 'eeeed81e482b73be9224a35352e21dd33e24e6eb04f0b437dbeee44ea5356ff0'],
    ['entry/src/main/ets/lib/mobi/decompress/CDICData.ets', '3488b93f04cacdf4436afb61f0ad1a5244004101c5acff6d06e4023b0b5ab0c2'],
    ['entry/src/main/ets/lib/mobi/decompress/HuffcdicDecompressor.ets', '02fcda0c4d7aede3c8d9f14f44bf003e1c924184a835fdf8bd3d0b6b61b5069a'],
    ['entry/src/main/ets/lib/mobi/entities/PalmDocHeader.ets', 'af0f7f7fad01b4f4e42c746ddd55ce7a1377f357dab4a58ff3812026579d56b4'],
    ['entry/src/main/ets/lib/mobi/entities/MobiHeader.ets', 'a39952a2f1e742f4ed38e3dc5fecf5c8e1a85f7e96b6556cb97ac06e71ba3913'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Header.ets', '7525c47a4fef03e4fb0156e2ef7e99bc787af6fc480ac5376b142d790d6251b9'],
    ['entry/src/main/ets/lib/mobi/entities/MobiEntryHeaders.ets', 'b79de3d5ef4ca0631d52200960388bebc0676ecb67db47f6cdaf9320e20976da'],
    ['entry/src/main/ets/lib/mobi/entities/ExthRecordType.ets', 'fab559820343d780d94f03337858b7b2f3f41c6b56b51865ebccde4350f25ff5'],
    ['entry/src/main/ets/lib/mobi/entities/IndxHeader.ets', '2ab518cd7f7bb898749f1d142f7fb084e0ef6e1ffae1008e648fbb28ecfb38fe'],
    ['entry/src/main/ets/lib/mobi/entities/TagxHeader.ets', '6193ec2af5012f7a94125738742609d0e5e9677140a8e7fb247c0c280a531c3a'],
    ['entry/src/main/ets/lib/mobi/entities/TagxTag.ets', '14afbf0dd4593d5738990012fc286c078974da2afd63079daac5e6c9d02bae01'],
    ['entry/src/main/ets/lib/mobi/entities/Ptagx.ets', '5c6dbed9e60f27775b4876af19f8c3ba35bea98686f74e8be31fc1d26fc29d33'],
    ['entry/src/main/ets/lib/mobi/entities/IndexTag.ets', '3d0807109cd1bafb1db270c8aa651c5e42f2fee63fc8a628feec84580afda3f8'],
    ['entry/src/main/ets/lib/mobi/entities/IndexEntry.ets', '10833c8979649ebaae06c781b4f5e686e2a1c7a571b7ae10ad0603bb4f70bb3e'],
    ['entry/src/main/ets/lib/mobi/entities/IndexData.ets', 'b677c842c0f4d94a8fecf4ffae91e7d3ab71709ed29214d38a9b8f87784e8818'],
    ['entry/src/main/ets/lib/mobi/entities/Skeleton.ets', '3d9f8cace93b116d2060a7f3963a46a2c309ec3eb07eecbaaa7a4f40140bf82b'],
    ['entry/src/main/ets/lib/mobi/entities/Fragment.ets', '1efe51860c95d21f3235e06c3d6464d855edb156827b8b4be1dfcd9db6878cf5'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Pos.ets', 'b5b7eee03d0b5a0be816769b408371b8f6f5d370b46c731d0d07fb9ce8cc6c8e'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Resource.ets', '03010872c6222cf15bfdab4535b8ce500b35289bb53d4bbcfc37d98de2d32a68'],
    ['entry/src/main/ets/lib/mobi/entities/NCX.ets', 'adaaf9f7e224ad247f2ef6e2bd7b94f49d2a82ed9a5fa07c3fe23e596271899d'],
    ['entry/src/main/ets/lib/mobi/entities/TOC.ets', 'd26ae4ce07adc1279c692cc715e7dcc505c7fb3474458cfe6814a58c895e42d7'],
    ['entry/src/main/ets/lib/mobi/entities/MobiMetadata.ets', 'f1015b38c795708d404b07fec1e345fc67607c33e8a11d86ad85684901a1749c'],
    ['entry/src/main/ets/lib/mobi/PDBFile.ets', '02402d2efa84658821316f884c72d324d709b928fbd564a4d33f96f69a4b4f43'],
    ['entry/src/main/ets/lib/mobi/MobiBook.ets', '0ad39afc174065a7fc7a7aaf544c26b9052d9597e66f8286a50f235a1501424d'],
    ['entry/src/main/ets/lib/mobi/MobiReader.ets', 'c14ea9539c1f116928786200cb7382d1d7e15205b92cd2028d4f1e49af45a097'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），必须在本文件第一个写操作之前。
assertUpstreamPin(repo);

// 2) 上游闭包：显式 34 文件（整域；B5 的 MobiReader 静态引用 KF6Book/KF8Book 属于 B6，故闭包覆盖 34 文件）。
const ENTRIES = [
  "app/src/main/java/io/legado/app/lib/mobi/KF6Book.kt",
  "app/src/main/java/io/legado/app/lib/mobi/KF8Book.kt",
  "app/src/main/java/io/legado/app/lib/mobi/MobiBook.kt",
  "app/src/main/java/io/legado/app/lib/mobi/MobiReader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/PDBFile.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/CDICData.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/Decompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/HuffcdicDecompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/Lz77Decompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/PlainDecompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/ExthRecordType.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/FdstHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/Fragment.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndexData.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndexEntry.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndexTag.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndxHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF6Section.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Header.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Pos.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Resource.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Section.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/MobiEntryHeaders.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/MobiHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/MobiMetadata.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/NCX.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/PalmDocHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/Ptagx.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/Skeleton.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/TOC.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/TagxHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/TagxTag.kt",
  "app/src/main/java/io/legado/app/lib/mobi/utils/BitwiseExtensions.kt",
  "app/src/main/java/io/legado/app/lib/mobi/utils/ByteBufferExtensions.kt",
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, "mobi-b5/closure");
if (!closure.startsWith(refsRoot + "/") || !closure.endsWith("/mobi-b5/closure")) {
  fail("闭包路径不在 refs 下或不含 mobi-b5/closure: " + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
  const upstream = resolve(repo, entry);
  if (!existsSync(upstream)) {
    fail("上游入口不存在：" + upstream);
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  copyFileSync(upstream, target);
  copied.push({ entry, bytes: readFileSync(upstream).length });
}
copyFileSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 3) 产品 .ets -> .ts 语料树（cases/mobi-b5/.tmp/tree，gitignored）
const tree = resolve(caseDir, ".tmp/tree");
rmSync(resolve(caseDir, ".tmp"), { recursive: true, force: true });

function stubRel(dstRel, file) {
  const dir = dstRel.slice(0, dstRel.lastIndexOf("/"));
  const depth = dir.split("/").length - "entry/src/main/ets".split("/").length;
  return "../".repeat(depth) + "stubs/" + file;
}

function toRunnable(text, dstRel) {
  return text.replace(/(\bfrom\s+['"])([^'"]+)(['"])/g, (m, pre, spec, post) => {
    let next = spec;
    if (next === "@kit.ArkTS") {
      next = stubRel(dstRel, "KitArkTs.ts");
    } else if (next === "@kit.CoreFileKit") {
      next = stubRel(dstRel, "CoreFileKit.ts");
    } else if (next.startsWith(".")) {
      next = next.replace(/\.ets$/, ".ts");
      if (!/\.ts$/.test(next)) {
        next += ".ts";
      }
    }
    return pre + next + post;
  });
}

const productFiles = [
  "entry/src/main/ets/lib/mobi/utils/BitwiseExtensions.ets",
  "entry/src/main/ets/lib/mobi/utils/ByteBuffer.ets",
  "entry/src/main/ets/lib/mobi/utils/ByteBufferExtensions.ets",
  "entry/src/main/ets/lib/mobi/decompress/Decompressor.ets",
  "entry/src/main/ets/lib/mobi/decompress/PlainDecompressor.ets",
  "entry/src/main/ets/lib/mobi/decompress/Lz77Decompressor.ets",
  "entry/src/main/ets/lib/mobi/decompress/CDICData.ets",
  "entry/src/main/ets/lib/mobi/decompress/HuffcdicDecompressor.ets",
  "entry/src/main/ets/lib/mobi/entities/PalmDocHeader.ets",
  "entry/src/main/ets/lib/mobi/entities/MobiHeader.ets",
  "entry/src/main/ets/lib/mobi/entities/KF8Header.ets",
  "entry/src/main/ets/lib/mobi/entities/MobiEntryHeaders.ets",
  "entry/src/main/ets/lib/mobi/entities/ExthRecordType.ets",
  "entry/src/main/ets/lib/mobi/entities/IndxHeader.ets",
  "entry/src/main/ets/lib/mobi/entities/TagxHeader.ets",
  "entry/src/main/ets/lib/mobi/entities/TagxTag.ets",
  "entry/src/main/ets/lib/mobi/entities/Ptagx.ets",
  "entry/src/main/ets/lib/mobi/entities/IndexTag.ets",
  "entry/src/main/ets/lib/mobi/entities/IndexEntry.ets",
  "entry/src/main/ets/lib/mobi/entities/IndexData.ets",
  "entry/src/main/ets/lib/mobi/entities/Skeleton.ets",
  "entry/src/main/ets/lib/mobi/entities/Fragment.ets",
  "entry/src/main/ets/lib/mobi/entities/KF8Pos.ets",
  "entry/src/main/ets/lib/mobi/entities/KF8Resource.ets",
  "entry/src/main/ets/lib/mobi/entities/NCX.ets",
  "entry/src/main/ets/lib/mobi/entities/TOC.ets",
  "entry/src/main/ets/lib/mobi/entities/MobiMetadata.ets",
  "entry/src/main/ets/lib/mobi/PDBFile.ets",
  "entry/src/main/ets/lib/mobi/MobiBook.ets",
  "entry/src/main/ets/lib/mobi/MobiReader.ets",
  "entry/src/main/ets/utils/Charsets.ets",
];
for (const rel of productFiles) {
  const src = resolve(selfRoot, rel);
  if (!existsSync(src)) {
    fail("被测产品文件缺失：" + rel);
  }
  const dstRel = rel.replace(/\.ets$/, ".ts");
  const dst = resolve(tree, dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  writeFileSync(dst, toRunnable(readFileSync(src, "utf8"), dstRel));
}

// 重放侧 @kit.ArkTS util.TextDecoder -> Node TextDecoder（与 cases/mobi-b1b2 同一替身）
const stubsDir = resolve(tree, "entry/src/main/ets/stubs");
mkdirSync(stubsDir, { recursive: true });
writeFileSync(resolve(stubsDir, "KitArkTs.ts"), [
  "// case 替身：@kit.ArkTS util.TextDecoder -> Node 全局 TextDecoder（ICU 全量）。",
  "// 可证：UTF-8 / windows-1252 解码在 Node ICU 下与 JVM Charset 同值（本 case 固定语料）。",
  "// 失效：OHOS util.TextDecoder 运行时行为不在 Node 重放面上（设备另测）。",
  "export const util = {",
  "  TextDecoder: {",
  "    create(encoding: string, options?: { ignoreBOM?: boolean }): { decodeToString(bytes: Uint8Array): string } {",
  "      const decoder: TextDecoder = new TextDecoder(encoding, { ignoreBOM: options?.ignoreBOM === true });",
  "      return {",
  "        decodeToString(bytes: Uint8Array): string {",
  "          return decoder.decode(bytes);",
  "        },",
  "      };",
  "    },",
  "  },",
  "};",
  "",
].join("\n"));

// 重放侧 @kit.CoreFileKit fileIo -> Node fs（只实现 PDBFile 用到的 openSync/readSync/statSync/closeSync/OpenMode）
writeFileSync(resolve(stubsDir, "CoreFileKit.ts"), [
  "// case 替身：@kit.CoreFileKit fileIo -> Node fs（仅重放，不进产品编译）。",
  "// 可证：openSync(READ_ONLY)/readSync(fd, ArrayBuffer, {offset,length})/statSync(path).size/closeSync。",
  "// 失效：OHOS fileIo 的权限/沙箱/错误码语义不在 Node 重放面上。",
  "import { closeSync, openSync, readSync as nodeReadSync, statSync as nodeStatSync } from 'node:fs';",
  "export const fileIo = {",
  "  OpenMode: { READ_ONLY: 0 },",
  "  openSync(path: string, _mode: number): { fd: number } {",
  "    return { fd: openSync(path, 'r') };",
  "  },",
  "  readSync(fd: number, buffer: ArrayBuffer, options?: { offset?: number; length?: number }): number {",
  "    const view: Uint8Array = new Uint8Array(buffer);",
  "    const length: number = options?.length !== undefined ? options.length : view.length;",
  "    const position: number | null = options?.offset !== undefined ? options.offset : null;",
  "    return nodeReadSync(fd, view, 0, length, position);",
  "  },",
  "  statSync(path: string): { size: number } {",
  "    return { size: nodeStatSync(path).size };",
  "  },",
  "  closeSync(file: { fd: number }): void {",
  "    closeSync(file.fd);",
  "  },",
  "};",
  "",
].join("\n"));

// 仅重放用的 B6 占位子类：产品 KF6Book/KF8Book 尚未移植（属 B6），
// 这里只提供继承产品 MobiBook 的构造直通，让 MobiReader 的 B5 分派/头解析在重放面可执行；
// 不含任何 B6 行为，也不作为 B6 覆盖证据（见 README 转写面）。
const mobiDir = resolve(tree, "entry/src/main/ets/lib/mobi");
writeFileSync(resolve(mobiDir, "KF6Book.ts"), [
  "import { MobiBook } from './MobiBook.ts';",
  "import type { PDBFile } from './PDBFile.ts';",
  "import type { MobiEntryHeaders } from './entities/MobiEntryHeaders.ts';",
  "export class KF6Book extends MobiBook {",
  "  constructor(pdbFile: PDBFile, headers: MobiEntryHeaders, kf8BoundaryOffset: number, resourceStart: number) {",
  "    super(pdbFile, headers, kf8BoundaryOffset, resourceStart);",
  "  }",
  "}",
  "",
].join("\n"));
writeFileSync(resolve(mobiDir, "KF8Book.ts"), [
  "import { MobiBook } from './MobiBook.ts';",
  "import type { PDBFile } from './PDBFile.ts';",
  "import type { MobiEntryHeaders } from './entities/MobiEntryHeaders.ts';",
  "export class KF8Book extends MobiBook {",
  "  constructor(pdbFile: PDBFile, headers: MobiEntryHeaders, kf8BoundaryOffset: number, resourceStart: number) {",
  "    super(pdbFile, headers, kf8BoundaryOffset, resourceStart);",
  "  }",
  "}",
  "",
].join("\n"));

function upperLines(text) {
  return text.split("\n").length - (text.endsWith("\n") ? 1 : 0);
}
const totalLines = ENTRIES
  .map((e) => upperLines(readFileSync(resolve(repo, e), "utf8")))
  .reduce((a, b) => a + b, 0);
console.log(JSON.stringify({
  ok: true,
  refs: refsRoot,
  closure,
  files: copied.length,
  totalLines,
  harness: "Main.kt",
  stubsInClosure: false,
  productTree: tree,
  productFiles: productFiles.length,
}));
