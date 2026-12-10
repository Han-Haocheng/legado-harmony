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
// issue #8：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repo);

// 装配族闭包（extract-closure --entry Resources.java 实测 13 文件；拆分依据见 README「拆分裁定」）：
// 本体 10 文件 + StringUtil + Constants + Base64 stub；Spine/Guide 与 Resources 合并成一个 case
// 才不超「≤16 文件 / ≤4,100 行」上限（EpubBook 单独超限，登记在未覆盖清单）。
const EPUB = "modules/book/src/main/java/me/ag2s/epublib";
const entries = [
  EPUB + "/Constants.java",
  EPUB + "/domain/MediaType.java",
  EPUB + "/domain/MediaTypes.java",
  EPUB + "/domain/Resource.java",
  EPUB + "/domain/Resources.java",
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

// harness 就位（闭包根，--main 必须在 --src 内）。
copyFileSync(resolve(import.meta.dirname, "harness/Main.java"), resolve(closure, "Main.java"));

// getReader 的 IO 面裁剪（唯一触点 Resource.getReader，行号 278-281）：剥离 import 与 3 行方法体，
// 换成同签名 throw（getReader 零调用场景，golden 不触）。XmlStreamReader/BOMInputStream/ByteOrderMark/
// IOConsumer/XmlStreamReaderException/IOUtil 六文件随之出闭包（-3,162 行）。
// 这是**行为等价的替身**：无场景触达的 IO 面，替身后行为面恒等（空集）。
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
function trimLine(rel, needle) {
  const f = resolve(closure, rel);
  const src = readFileSync(f, "utf8");
  const out = src.split(needle + "\n").join("");
  if (out === src) fail(rel + " 的方法体行未命中（上游已变？）：" + needle);
  writeFileSync(f, out);
}
function trimCtor(rel, signature, bodyLines) {
  const f = resolve(closure, rel);
  const lines = readFileSync(f, "utf8").split("\n");
  const si = lines.findIndex((l) => l.trim() === signature);
  if (si < 0) fail(rel + " 构造器签名未命中（上游已变？）：" + signature);
  const ei = si + 1 + bodyLines; // 签名 + 体行 + 收尾 '    }'
  if (lines[ei].trim() !== "}") fail(rel + " 构造器收尾行不匹配：" + lines[ei]);
  const decl = signature.slice(0, -1); // 保留 throws IOException 声明（javadoc @throws 契约不变）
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
const resRel = EPUB + "/domain/Resource.java";
trimImport(resRel, "import me.ag2s.epublib.util.commons.io.XmlStreamReader;");
trimBlock(resRel, "public Reader getReader() throws IOException {", 2, "    public Reader getReader() throws IOException { throw new IOException(\"trimmed IO surface\"); }");
trimImport(resRel, "import me.ag2s.epublib.util.IOUtil;");
trimCtor(resRel, "public Resource(Reader in, String href) throws IOException {", 3);
trimCtor(resRel, "public Resource(InputStream in, String href) throws IOException {", 2);

// adapt-arkts 只吃转写主体：replay.ts 会被算成 inline-object-type 假红，故单独放 store-only/。
mkdirSync(resolve(import.meta.dirname, "src/store-only"), { recursive: true });
copyFileSync(resolve(import.meta.dirname, "src/epubAssemblyFamily.ts"), resolve(import.meta.dirname, "src/store-only/epubAssemblyFamily.ts"));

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
  getReaderTrim: "Resource.getReader 3 行 -> throw（零调用 IO 面，XmlStreamReader 链出闭包）",
  storeOnly: true,
}));
