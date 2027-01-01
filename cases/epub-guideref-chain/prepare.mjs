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
const EPUB = "modules/book/src/main/java/me/ag2s/epublib";
const entries = [
  "modules/book/src/main/java/me/ag2s/epublib/Constants.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/GuideReference.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/MediaType.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/MediaTypes.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/Resource.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/ResourceReference.java",
  "modules/book/src/main/java/me/ag2s/epublib/domain/TitledResourceReference.java",
  "modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java",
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

function fail(msg) {
  console.error("prepare: " + msg);
  process.exit(2);
}
function trimImport(rel, needle) {
  const f = resolve(closure, rel);
  const src = readFileSync(f, "utf8");
  const out2 = src.split(needle + "\n").join("");
  if (out2 === src) fail(rel + " 的 import 未命中（上游已变？）：" + needle);
  writeFileSync(f, out2);
}
function trimCtor(rel, signature, bodyLines) {
  const f = resolve(closure, rel);
  const lines = readFileSync(f, "utf8").split("\n");
  const si = lines.findIndex((l) => l.trim() === signature);
  if (si < 0) fail(rel + " 构造器签名未命中（上游已变？）：" + signature);
  const ei = si + 1 + bodyLines;
  if (lines[ei].trim() !== "}") fail(rel + " 构造器收尾行不匹配：" + lines[ei]);
  const decl = signature.slice(0, -1);
  lines.splice(si, ei - si + 1, "    " + decl + " { throw new IOException(\"trimmed IO surface\"); }");
  writeFileSync(f, lines.join("\n"));
}
function trimBlock(rel, signature, bodyLines, replacement) {
  const f = resolve(closure, rel);
  const lines = readFileSync(f, "utf8").split("\n");
  const si = lines.findIndex((l) => l.trim() === signature);
  if (si < 0) fail(rel + " 块签名未命中（上游已变？）：" + signature);
  const ei = si + 1 + bodyLines;
  if (lines[ei].trim() !== "}") fail(rel + " 块收尾行不匹配：" + lines[ei]);
  lines.splice(si, ei - si + 1, replacement);
  writeFileSync(f, lines.join("\n"));
}

// getReader 的 IO 面裁剪（同 epub-assembly-family / epub-spineref-linear 口径）：
// XmlStreamReader/IOUtil 六文件链出闭包。GuideReference 场景零 IO 触达。
const resRel = EPUB + "/domain/Resource.java";
trimBlock(resRel, "public Reader getReader() throws IOException {", 2, "    public Reader getReader() throws IOException { throw new IOException(\"trimmed IO surface\"); }");
trimImport(resRel, "import me.ag2s.epublib.util.IOUtil;");
trimImport(resRel, "import me.ag2s.epublib.util.commons.io.XmlStreamReader;");
trimCtor(resRel, "public Resource(Reader in, String href) throws IOException {", 3);
trimCtor(resRel, "public Resource(InputStream in, String href) throws IOException {", 2);

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
copyFileSync(resolve(caseDir, "src/epubGuideRefChain.ts"), resolve(caseDir, "src/store-only/epubGuideRefChain.ts"));

const totalLines = entries
  .map((e) => readFileSync(resolve(closure, e), "utf8").split("\n").length)
  .reduce((a, b) => a + b, 0);
console.log(JSON.stringify({
  ok: true,
  refs,
  closure,
  files: copied.length,
  totalLines,
  harness: "Main.java",
  stubsInClosure: false,
  getReaderTrim: "Resource.getReader 3 行 -> throw（零调用 IO 面，XmlStreamReader 链出闭包）",
  storeOnly: true,
}));
