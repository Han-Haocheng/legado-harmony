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
const repo = arg("repo", process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3");
assertUpstreamPin(repo);
const entries = [
  "modules/book/src/main/java/me/ag2s/epublib/util/URLEncodeUtil.java",
];

const caseDir = resolve(import.meta.dirname, ".");
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, "closure");
if (!closure.startsWith(refsRoot + "/") || !closure.endsWith("/closure")) {
  console.error("prepare: refs 解析异常：" + closure);
  process.exit(2);
}
rmSync(closure, { recursive: true, force: true });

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

copyFileSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));

// 唯一的边界替身（manual-extractions replacement，闭包本体保持干净）：
// URLEncodeUtil.java:8 的 kotlin.text.Charsets 是 JVM 单例别名，encode(s) 默认参只取 UTF_8。
// java.nio.charset.StandardCharsets.UTF_8 与之逐位同 Charset，JDK27 实测同值；
// 失效范围：仅当未来代码引用 Charsets 其它常量（ISO_8859_1/US_ASCII 等）时须重评。
const manualExtractions = {
  version: 1,
  stubs: [],
  replacements: [
    {
      symbol: "kotlin.text.Charsets(import)",
      file: "modules/book/src/main/java/me/ag2s/epublib/util/URLEncodeUtil.java",
      find: "import kotlin.text.Charsets;",
      replace: "import java.nio.charset.StandardCharsets;",
      count: 1,
    },
    {
      symbol: "kotlin.text.Charsets.UTF_8(use)",
      file: "modules/book/src/main/java/me/ag2s/epublib/util/URLEncodeUtil.java",
      find: "Charsets.UTF_8",
      replace: "StandardCharsets.UTF_8",
      count: 1,
    },
  ],
};
writeFileSync(resolve(caseDir, "manual-extractions.json"), JSON.stringify(manualExtractions, null, 2) + "\n");

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
copyFileSync(resolve(caseDir, "src/epubUrlEncodeUtil.ts"), resolve(caseDir, "src/store-only/epubUrlEncodeUtil.ts"));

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
  storeOnly: true,
}));
