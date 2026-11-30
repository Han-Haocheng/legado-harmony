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
const caseId = "epub-metadata";

const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, caseId, "closure");
// 闭包根 = modules/book（extract-closure 的 --root），故文件在闭包内的路径是 src/main/java/...
const bookRoot = "modules/book";
const base = "src/main/java/me/ag2s/epublib";

// 闭包 = extract-closure 的 8 个 include 文件 + Relator.java。
// Relator.java 是抽取器的已知缺口：Author 用 `Relator` 作字段类型与静态成员（Relator.AUTHOR /
// Relator.byCode），抽取器不计入 include，javac 实测报 7 处「找不到符号」，故按真实源码补进闭包。
// 补的是**上游真实源码**，不是 stub：闭包内 stub 数为 0。
const files = [
  base + "/domain/Metadata.java",
  base + "/domain/Identifier.java",
  base + "/domain/Author.java",
  base + "/domain/Relator.java",
  base + "/domain/Date.java",
  base + "/domain/MediaType.java",
  base + "/domain/MediaTypes.java",
  base + "/epub/PackageDocumentBase.java",
  base + "/util/StringUtil.java",
];

// 闭包必须干净：stub 只经 --manual-extractions 内联 content 落到 .src-manual，
// 留在闭包里会被 gen-golden 判成「与真实源码冲突」而 fail-closed（exit 2）。
rmSync(closure, { recursive: true, force: true });
mkdirSync(closure, { recursive: true });

const placed = [];
let upstreamLines = 0;
for (const rel of files) {
  const upstream = resolve(repo, bookRoot, rel);
  if (!existsSync(upstream)) {
    console.error("prepare: 上游文件不存在：" + upstream);
    process.exit(2);
  }
  const target = resolve(closure, rel);
  mkdirSync(dirname(target), { recursive: true });
  copyFileSync(upstream, target);
  upstreamLines += readFileSync(upstream, "utf8").split("\n").length;
  placed.push(rel);
}

copyFileSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));

// adapt-arkts 只吃转写主体：replay.ts 会被算成 inline-object-type 假红，故单独放 store-only/。
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
for (const ts of ["metadata.ts", "relator.ts"]) {
  const from = resolve(caseDir, "src", ts);
  if (existsSync(from)) {
    copyFileSync(from, resolve(caseDir, "src/store-only", ts));
  }
}

console.log(JSON.stringify({
  ok: true,
  refs,
  closure,
  files: placed.length,
  upstreamLines,
  harness: "Main.java",
  stubsInClosure: false,
}));
