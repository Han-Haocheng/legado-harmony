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
  EPUB + "/util/commons/io/XmlStreamReader.java",
  EPUB + "/epub/EpubProcessorSupport.java",
  EPUB + "/util/commons/io/BOMInputStream.java",
  EPUB + "/util/commons/io/ProxyInputStream.java",
  EPUB + "/util/commons/io/ByteOrderMark.java",
  EPUB + "/util/commons/io/XmlStreamReaderException.java",
  EPUB + "/util/commons/io/IOConsumer.java",
  EPUB + "/util/IOUtil.java",
  EPUB + "/Constants.java",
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
// 写面裁剪：EpubProcessorSupport.createXmlSerializer(OutputStream/Writer) 依赖 org.xmlpull，归写出批（D）。
{
  const f = resolve(closure, EPUB + "/epub/EpubProcessorSupport.java");
  let src = readFileSync(f, "utf8");
  src = src.split("import org.xmlpull.v1.XmlPullParserFactory;\n").join("");
  src = src.split("import org.xmlpull.v1.XmlSerializer;\n").join("");
  const start = src.indexOf("    public static XmlSerializer createXmlSerializer(OutputStream out)");
  const end = src.indexOf("    /**\n     * Gets an EntityResolver");
  if (start < 0 || end < 0 || end <= start) {
    console.error("prepare: EpubProcessorSupport 写面裁剪标记未命中");
    process.exit(2);
  }
  writeFileSync(f, src.substring(0, start) + src.substring(end));
}
copyFileSync(resolve(caseDir, "harness/Main.java"), resolve(closure, "Main.java"));
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
for (const f of ["xmlStreamReader.ts", "epubProcessorSupport.ts", "xmlDom.ts", "epubBomProxy.ts", "byteOrderMark.ts", "ioUtil.ts", "javaIo.ts"]) {
  copyFileSync(resolve(caseDir, "src", f), resolve(caseDir, "src/store-only", f));
}
const totalLines = entries
  .map((e) => readFileSync(resolve(repo, e), "utf8").split("\n").length)
  .reduce((a, b) => a + b, 0);
console.log(JSON.stringify({
  ok: true, refs, closure, files: copied.length, totalLines,
  harness: "Main.java", stubsInClosure: false, storeOnly: true,
}));
