#!/usr/bin/env node
// cases/mobi-b34/src/prepare.mjs —— lib/mobi 批 B3+B4 的准备阶段：
//   1) 上游 13 文件闭包就位到 ${refs}/mobi-b34/closure（B3 7 + B4 6，pin 2e2c63c3 静态读）；
//   2) 把产品 .ets 按原目录树转成 .ts 放进 cases/mobi-b34/.tmp/tree（只改 import 后缀），
//      供 replay.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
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
  process.stderr.write("prepare(mobi-b34): " + message + "\n");
  process.exit(2);
}

// 0) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）。
//    钉完先于任何写操作；源与钉值不一致即 fail-closed 退 2。
assertProductPins({
  selfRoot,
  caseDir,
  fail,
  pins: [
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
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），必须在本文件第一个写操作之前。
assertUpstreamPin(repo);

// 2) 上游闭包：显式 13 文件（B3 7 + B4 6），不跑 extract-closure（13 文件之间无跨模块依赖，清单固定）。
const ENTRIES = [
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndxHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/TagxHeader.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/TagxTag.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/Ptagx.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndexTag.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndexEntry.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/IndexData.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/Skeleton.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/Fragment.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Pos.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/KF8Resource.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/NCX.kt",
  "app/src/main/java/io/legado/app/lib/mobi/entities/TOC.kt",
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, "mobi-b34/closure");
if (!closure.startsWith(refsRoot + "/") || !closure.endsWith("/mobi-b34/closure")) {
  fail("闭包路径不在 refs 下或不含 mobi-b34/closure: " + closure);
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

// 3) 产品 .ets -> .ts 语料树（cases/mobi-b34/.tmp/tree，gitignored）
const tree = resolve(caseDir, ".tmp/tree");
rmSync(resolve(caseDir, ".tmp"), { recursive: true, force: true });

function toRunnable(text) {
  return text.replace(/(\bfrom\s+['"])([^'"]+)(['"])/g, (m, pre, spec, post) => {
    let next = spec;
    if (next.startsWith(".")) {
      next = next.replace(/\.ets$/, ".ts");
      if (!/\.ts$/.test(next)) {
        next += ".ts";
      }
    }
    return pre + next + post;
  });
}

const productFiles = [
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
];
for (const rel of productFiles) {
  const src = resolve(selfRoot, rel);
  if (!existsSync(src)) {
    fail("被测产品文件缺失：" + rel);
  }
  const dstRel = rel.replace(/\.ets$/, ".ts");
  const dst = resolve(tree, dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  writeFileSync(dst, toRunnable(readFileSync(src, "utf8")));
}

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
