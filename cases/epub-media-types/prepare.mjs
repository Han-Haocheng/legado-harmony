import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
function arg(name, fallback) {
  const i = args.indexOf("--" + name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
}

const refs = caseRefs(arg("refs", undefined));
// 独立仓（2026-11-29）：上游仓可重定位（APK2HAP_UPSTREAM_ROOT），绝对路径兜底
const repo = arg("repo", process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3");
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repo);

// 闭包 = extract-closure 实测的 3 文件（MediaTypes.java + MediaType.java + util/StringUtil.java，
// includeLoc 480 / coupledLoc 0 / manualExtractions 0 / unresolved 只有 java.util·java.io）。
const entries = [
  "modules/book/src/main/java/me/ag2s/epublib/domain/MediaTypes.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/MediaType.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java",
];

const caseDir = resolve(import.meta.dirname, ".");
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, "epub-media-types/closure");

// 0b) 产品依赖显式钉（#459 分片 A）：钉形①跨行写法（路径一行、sha 下一行），判据脚本
//      scripts/check-case-pin-drift.mjs；断言实现单源 scripts/case-product-pin.mjs。
//      src/mediaTypes.ts 与产品真身逐字节相同，故同一条 sha256 同时断言产品文件与 case 镜像。
assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  pins: [
    ['entry/src/main/ets/lib/epublib/MediaTypes.ets',
     '47a16214e84ea3de6346f677e79367055a01ec01fc231c6ac47bde4cd858e711'],
  ],
  mirrors: { 'entry/src/main/ets/lib/epublib/MediaTypes.ets': 'src/mediaTypes.ts' },
});

// 删除前先确认目标就是本次要重建的闭包目录（防止 --refs 误传导致删错树）。
if (!closure.startsWith(refsRoot + "/") || !closure.endsWith("/epub-media-types/closure")) {
  console.error("prepare: 闭包路径不在 refs 下或不含 epub-media-types/closure: " + closure);
  process.exit(2);
}

// 闭包必须干净：stub 只经 --manual-extractions 内联 content 落到 .src-manual，
// 留在闭包里会被 gen-golden 判成「与真实源码冲突」而 fail-closed（exit 2）。
rmSync(closure, { recursive: true, force: true });

const lines = {};
for (const entry of entries) {
  const upstream = resolve(repo, entry);
  if (!existsSync(upstream)) {
    console.error("prepare: 上游入口不存在：" + upstream);
    process.exit(2);
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  copyFileSync(upstream, target);
  lines[entry] = readFileSync(upstream, "utf8").split("\n").length;
}

copyFileSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));

// adapt-arkts 只吃转写主体：replay.ts 会被算成 inline-object-type 假红，故单独放 store-only/。
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
copyFileSync(resolve(caseDir, "src/mediaTypes.ts"), resolve(caseDir, "src/store-only/mediaTypes.ts"));

console.log(JSON.stringify({
  ok: true,
  refs: refsRoot,
  closure,
  files: entries.length,
  upstreamLines: lines,
  harness: "Main.java",
  stubsInClosure: false,
  storeOnly: true,
}));
