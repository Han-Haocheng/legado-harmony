#!/usr/bin/env node
// cases/mobi-b1b2/src/prepare.mjs —— lib/mobi 批 B1+B2 的准备阶段：
//   1) 上游 10 文件闭包就位到 ${refs}/mobi-b1b2/closure（B1 5 + B2 5，pin 2e2c63c3 静态读）；
//   2) 把产品 .ets 按原目录树转成 .ts 放进 cases/mobi-b1b2/.tmp/tree（只改 import 后缀与 @kit 替身），
//      供 replay.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
// fail-closed：上游 pin 漂移、产品钉漂移、任一被测文件缺失都 exit 2。
import { createHash } from "node:crypto";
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
  process.stderr.write("prepare(mobi-b1b2): " + message + "\n");
  process.exit(2);
}

// 0) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）。
//    钉完先于任何写操作；源与钉值不一致即 fail-closed 退 2。
assertProductPins({
  selfRoot,
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/lib/mobi/utils/BitwiseExtensions.ets', 'b0999545eb2d37a0af205a4a3f9ba7dbf511709869ffdc976d09004dda12e887'],
    ['entry/src/main/ets/lib/mobi/utils/ByteBuffer.ets', 'f5829c761acff45abb3cd00878013d3133bf6ad351dfbb60a67af1a7a3ee41e6'],
    ['entry/src/main/ets/lib/mobi/utils/ByteBufferExtensions.ets', '340b1de8991d67bf7e7b5684d05b408871501e6e40897a65b0416a597fd00d6e'],
    ['entry/src/main/ets/lib/mobi/decompress/Decompressor.ets', 'c6e8b765706e54c88d3a6fe39c1e0ff6670a28a771c170a9d1d403f6184d5763'],
    ['entry/src/main/ets/lib/mobi/decompress/PlainDecompressor.ets', 'b416bd0196651510d0fdf26561cf02d611b3c0bfae4e66a95b2464ee7d6d6958'],
    ['entry/src/main/ets/lib/mobi/decompress/Lz77Decompressor.ets', 'eeeed81e482b73be9224a35352e21dd33e24e6eb04f0b437dbeee44ea5356ff0'],
    ['entry/src/main/ets/lib/mobi/entities/PalmDocHeader.ets', 'af0f7f7fad01b4f4e42c746ddd55ce7a1377f357dab4a58ff3812026579d56b4'],
    ['entry/src/main/ets/lib/mobi/entities/MobiHeader.ets', 'a39952a2f1e742f4ed38e3dc5fecf5c8e1a85f7e96b6556cb97ac06e71ba3913'],
    ['entry/src/main/ets/lib/mobi/entities/KF8Header.ets', '7525c47a4fef03e4fb0156e2ef7e99bc787af6fc480ac5376b142d790d6251b9'],
    ['entry/src/main/ets/lib/mobi/entities/MobiEntryHeaders.ets', 'b79de3d5ef4ca0631d52200960388bebc0676ecb67db47f6cdaf9320e20976da'],
    ['entry/src/main/ets/lib/mobi/entities/ExthRecordType.ets', 'fab559820343d780d94f03337858b7b2f3f41c6b56b51865ebccde4350f25ff5'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），必须在本文件第一个写操作之前。
assertUpstreamPin(repo);

// 2) 上游闭包：显式 10 文件（B1 5 + B2 5），不跑 extract-closure（10 文件之间无跨模块依赖，清单固定）。
const ENTRIES = [
  "app/src/main/java/io/legado/app/lib/mobi/utils/BitwiseExtensions.kt",
  "app/src/main/java/io/legado/app/lib/mobi/utils/ByteBufferExtensions.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/Decompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/PlainDecompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/decompress/Lz77Decompressor.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/PalmDocHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/MobiHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Header.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/MobiEntryHeaders.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/ExthRecordType.kt",
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, "mobi-b1b2/closure");
if (!closure.startsWith(refsRoot + "/") || !closure.endsWith("/mobi-b1b2/closure")) {
  fail("闭包路径不在 refs 下或不含 mobi-b1b2/closure: " + closure);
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

// 3) 产品 .ets -> .ts 语料树（cases/mobi-b1b2/.tmp/tree，gitignored）
const tree = resolve(caseDir, ".tmp/tree");
rmSync(resolve(caseDir, ".tmp"), { recursive: true, force: true });

function stubRel(dstRel, file) {
  const dir = dstRel.slice(0, dstRel.lastIndexOf("/"));
  const baseParts = "entry/src/main/ets".split("/").length;
  const depth = dir.split("/").length - baseParts;
  return "../".repeat(depth) + "stubs/" + file;
}

function toRunnable(text, dstRel) {
  return text.replace(/(\bfrom\s+['"])([^'"]+)(['"])/g, (m, pre, spec, post) => {
    let next = spec;
    if (next === "@kit.ArkTS") {
      next = stubRel(dstRel, "KitArkTs.ts");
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
  "entry/src/main/ets/lib/mobi/entities/PalmDocHeader.ets",
  "entry/src/main/ets/lib/mobi/entities/MobiHeader.ets",
  "entry/src/main/ets/lib/mobi/entities/KF8Header.ets",
  "entry/src/main/ets/lib/mobi/entities/MobiEntryHeaders.ets",
  "entry/src/main/ets/lib/mobi/entities/ExthRecordType.ets",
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

// @kit.ArkTS util.TextDecoder 的 Node 替身（只影响重放，不进产品编译；可证/失效见 README）。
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
