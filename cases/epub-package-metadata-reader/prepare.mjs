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
const repo = arg("repo", process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3");
assertUpstreamPin(repo);
const EPUB = "modules/book/src/main/java/me/ag2s/epublib";
const entries = [
  EPUB + "/epub/PackageDocumentMetadataReader.java",
  EPUB + "/epub/DOMUtil.java",
  EPUB + "/epub/PackageDocumentBase.java",
  EPUB + "/util/StringUtil.java",
  EPUB + "/domain/Metadata.java",
  EPUB + "/domain/Author.java",
  EPUB + "/domain/Date.java",
  EPUB + "/domain/Identifier.java",
  EPUB + "/domain/Relator.java",
  EPUB + "/domain/MediaType.java",
  EPUB + "/domain/MediaTypes.java",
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
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
for (const f of ["epubDomUtil.ts", "epubMetadataReader.ts", "metadata.ts", "relator.ts"]) {
  copyFileSync(resolve(caseDir, "src", f), resolve(caseDir, "src/store-only", f));
}
const totalLines = entries
  .map((e) => readFileSync(resolve(repo, e), "utf8").split("\n").length)
  .reduce((a, b) => a + b, 0);
console.log(JSON.stringify({
  ok: true, refs, closure, files: copied.length, totalLines,
  harness: "Main.java", stubsInClosure: false, storeOnly: true,
}));
