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

// 批 C 闭包：EpubBook 全量 + 登记族（Metadata/Author/Relator/Date/Identifier）+ 装配族消费面（批 A/B 已转写的类原样在场）
// + StringUtil/Constants/PackageDocumentBase（Date 的 dateFormat）。21 文件，IO 面裁剪后 ~4,296 行。
// 拆分裁定：EpubBook 的字段类型闭包不可再缩根（stub 内部语义类违反 s-tier 条件 2），超 16f 参考线的说明见 README。
const EPUB = "modules/book/src/main/java/me/ag2s/epublib";
const entries = [
  EPUB + "/Constants.java",
  EPUB + "/epub/PackageDocumentBase.java",
  EPUB + "/domain/EpubBook.java",
  EPUB + "/domain/Metadata.java",
  EPUB + "/domain/Author.java",
  EPUB + "/domain/Relator.java",
  EPUB + "/domain/Date.java",
  EPUB + "/domain/Identifier.java",
  EPUB + "/domain/Resource.java",
  EPUB + "/domain/Resources.java",
  EPUB + "/domain/MediaType.java",
  EPUB + "/domain/MediaTypes.java",
  EPUB + "/domain/ResourceReference.java",
  EPUB + "/domain/TitledResourceReference.java",
  EPUB + "/domain/TOCReference.java",
  EPUB + "/domain/TableOfContents.java",
  EPUB + "/domain/Spine.java",
  EPUB + "/domain/SpineReference.java",
  EPUB + "/domain/Guide.java",
  EPUB + "/domain/GuideReference.java",
  EPUB + "/util/StringUtil.java",
];

const closure = resolve(refs, "closure");
rmSync(closure, { recursive: true, force: true });
rmSync(resolve(refs, "closure/.src-manual"), { recursive: true, force: true });
mkdirSync(closure, { recursive: true });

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

copyFileSync(resolve(import.meta.dirname, "harness/Main.java"), resolve(closure, "Main.java"));

function fail(msg) {
  console.error("prepare: " + msg);
  process.exit(2);
}
function trimImport(rel, needle) {
  const f = resolve(closure, rel);
  const src = readFileSync(f, "utf8");
  const out = src.split(needle + "\n").join("");
  if (out === src) fail(rel + " 的 import 未命中（上游已变？）：" + needle);
  writeFileSync(f, out);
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
function trimCtor(rel, signature, bodyLines) {
  const f = resolve(closure, rel);
  const lines = readFileSync(f, "utf8").split("\n");
  const si = lines.findIndex((l) => l.trim() === signature);
  if (si < 0) fail(rel + " 构造器签名未命中（上游已变？）：" + signature);
  const ei = si + 1 + bodyLines;
  if (lines[ei].trim() !== "}") fail(rel + " 构造器收尾行不匹配：" + lines[ei]);
  const decl = signature.slice(0, -1); // 保留 throws IOException 声明
  lines.splice(si, ei - si + 1, "    " + decl + " { throw new IOException(\"trimmed IO surface\"); }");
  writeFileSync(f, lines.join("\n"));
}
// Resource 的 IO 面裁剪（与批 B 同口径）：getReader + Reader/InputStream 构造器换同签名 throw，
// XmlStreamReader/BOMInputStream/ByteOrderMark/IOConsumer/XmlStreamReaderException/IOUtil 六文件出闭包。
const resRel = EPUB + "/domain/Resource.java";
trimBlock(resRel, "public Reader getReader() throws IOException {", 2, "    public Reader getReader() throws IOException { throw new IOException(\"trimmed IO surface\"); }");
trimCtor(resRel, "public Resource(Reader in, String href) throws IOException {", 3);
trimCtor(resRel, "public Resource(InputStream in, String href) throws IOException {", 2);
trimImport(resRel, "import me.ag2s.epublib.util.IOUtil;");
trimImport(resRel, "import me.ag2s.epublib.util.commons.io.XmlStreamReader;");

mkdirSync(resolve(import.meta.dirname, "src/store-only"), { recursive: true });
copyFileSync(resolve(import.meta.dirname, "src/epubEpubBook.ts"), resolve(import.meta.dirname, "src/store-only/epubEpubBook.ts"));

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
  getReaderTrim: "Resource.getReader/Reader-ctor/InputStream-ctor -> 同签名 throw（零调用 IO 面）",
  storeOnly: true,
}));
