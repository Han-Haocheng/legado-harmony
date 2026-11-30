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
const entry = arg("entry", "modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java");

const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "epub-string-util/closure");
const upstream = resolve(repo, entry);

if (!existsSync(upstream)) {
  console.error("prepare: 上游入口不存在：" + upstream);
  process.exit(2);
}

// 闭包必须干净：stub 只经 --manual-extractions 内联 content 落到 .src-manual，
// 留在闭包里会被 gen-golden 判成「与真实源码冲突」而 fail-closed（exit 2）。
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });

// 本案闭包 = minimal 1 文件（extract-closure 实测 includeLoc=305 / unresolved 3 个均为 external
// java.util）。prepare 按同一相对路径就位，使案例在无 .refs 残留时也能复现。
const target = resolve(closure, entry);
mkdirSync(dirname(target), { recursive: true });
copyFileSync(upstream, target);
copyFileSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));

// adapt-arkts 只吃转写主体：replay.ts 会被算成 inline-object-type 假红，故单独放 store-only/。
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
copyFileSync(resolve(caseDir, "src/epubStringUtil.ts"), resolve(caseDir, "src/store-only/epubStringUtil.ts"));

const loc = readFileSync(upstream, "utf8").split("\n").length;
console.log(JSON.stringify({
  ok: true,
  refs,
  closure,
  upstream,
  upstreamLines: loc,
  harness: "Main.java",
  stubsInClosure: false,
  storeOnly: true,
}));
