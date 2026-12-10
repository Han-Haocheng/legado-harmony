import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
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

const entries = [
  "modules/book/src/main/java/me/ag2s/epublib/Constants.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/TableOfContents.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/TOCReference.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/TitledResourceReference.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/ResourceReference.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/Resource.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/MediaType.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/MediaTypes.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/IOUtil.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/BOMInputStream.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/ProxyInputStream.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/ByteOrderMark.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/IOConsumer.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/XmlStreamReader.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/XmlStreamReaderException.java",
];

const caseDir = resolve(import.meta.dirname, ".");
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, "closure");

// 删除前先确认目标就是本次要重建的闭包目录（防止 --refs 误传导致删错树）。
if (!closure.startsWith(refsRoot + "/") || !closure.endsWith("/closure")) {
  console.error("prepare: refs 解析异常：" + closure);
  process.exit(2);
}
rmSync(closure, { recursive: true, force: true });
rmSync(resolve(refsRoot, "closure/.src-manual"), { recursive: true, force: true });

// 闭包 = extract-closure 实测的 14 文件（TableOfContents 族 + Resource/MediaType/MediaTypes + util 4 件，
// includeLoc 3463 / coupledLoc 383（Resource 的 XmlStreamReader 字段）/ manualExtractions 1 / unresolved 全 external）。
// 按上游真实源码逐文件就位（与 pin commit 的 blob 逐字节一致已另行核过）。
const copied = [];
for (const entry of entries) {
  const upstream = resolve(repo, entry);
  if (!existsSync(upstream)) {
    console.error("prepare: 上游入口不存在：" + upstream);
    process.exit(2);
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  copyFileSync(upstream, target);
  copied.push({ entry, bytes: readFileSync(upstream).length });
}

// harness 就位（闭包根，--main 必须在 --src 内）。
copyFileSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));

// 唯一的边界替身：BOMInputStream.java:161 的 android.os.Build 判定。Timsort（JDK 9+，JDK 27 同序）
// 与 Collections.sort 是同一排序算法，语义恒等，所以直接给 false 与上游行为逐位一致。
// 这是**行为等价的替身**：golden 证明的是「该替身下的排序结果」，与真机 SDK_INT 分支在 JDK27 上不可区分。
// 位置：manual-extractions.json 的 replacements（gen-golden 应用到 .src-manual 临时副本），闭包本体保持干净。
const bomPath = resolve(closure, "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/BOMInputStream.java");
const bomSrc = readFileSync(bomPath, "utf8");
const needle = "        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {\n            list.sort(ByteOrderMarkLengthComparator);\n        }";
const replace = "        {\n            list.sort(ByteOrderMarkLengthComparator);\n        }";
const manualContent = bomSrc.replace(needle, replace);
if (manualContent === bomSrc) {
  console.error("prepare: BOMInputStream 的 android.os.Build 分支未被替换（上游已变？）");
  process.exit(2);
}
const manualExtractions = {
  version: 1,
  stubs: [
    {
      symbol: "android.os.Build",
      path: "android/os/Build.java",
      content: "package android.os;\n\n/** 边界替身：仅为本闭包提供 Build.VERSION.SDK_INT / VERSION_CODES.N 符号（唯一调用点被 replacements 改为常量 false，本类不参与行为）。 */\npublic final class Build {\n    public static class VERSION {\n        public static final int SDK_INT = 0;\n    }\n    public static class VERSION_CODES {\n        public static final int N = 24;\n    }\n}\n",
    },
  ],
  replacements: [
    {
      symbol: "android.os.Build(import)",
      file: "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/BOMInputStream.java",
      find: "import android.os.Build;",
      replace: "",
      count: 1,
    },
    {
      symbol: "android.os.Build(branch)",
      file: "modules/book/src/main/java/me/ag2s/epublib/util/commons/io/BOMInputStream.java",
      find: "if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {",
      replace: "if (false) {",
      count: 1,
    },
  ],
};
writeFileSync(resolve(caseDir, "manual-extractions.json"), JSON.stringify(manualExtractions, null, 2) + "\n");

// adapt-arkts 只吃转写主体：replay.ts 会被算成 inline-object-type 假红，故单独放 store-only/。
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
copyFileSync(resolve(caseDir, "src/epubTocDomain.ts"), resolve(caseDir, "src/store-only/epubTocDomain.ts"));

const totalLines = entries
  .map((e) => readFileSync(resolve(repo, e), "utf8").split("\n").length)
  .reduce((a, b) => a + b, 0);
console.log(JSON.stringify({
  ok: true,
  refs,
  closure,
  files: copied.length,
  totalLines,
  harness: "Main.java",
  stubsInClosure: false,
  manualExtraction: "BOMInputStream: android.os.Build.VERSION.SDK_INT 分支 -> 常量 false（JDK27 Timsort 语义恒等）",
  storeOnly: true,
}));
