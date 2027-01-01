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
const BASE = "modules/book/src/main/java/me/ag2s/base";
const entries = [
  EPUB + "/epub/EpubReader.java",
  EPUB + "/epub/BookProcessor.java",
  EPUB + "/epub/PackageDocumentReader.java",
  EPUB + "/epub/PackageDocumentMetadataReader.java",
  EPUB + "/epub/DOMUtil.java",
  EPUB + "/epub/PackageDocumentBase.java",
  EPUB + "/epub/EpubProcessorSupport.java",
  EPUB + "/epub/NCXDocumentV2.java",
  EPUB + "/epub/NCXDocumentV3.java",
  EPUB + "/epub/ResourcesLoader.java",
  EPUB + "/util/ResourceUtil.java",
  EPUB + "/util/StringUtil.java",
  EPUB + "/util/URLEncodeUtil.java",
  EPUB + "/util/IOUtil.java",
  EPUB + "/util/CollectionUtil.java",
  EPUB + "/util/commons/io/XmlStreamReader.java",
  EPUB + "/util/commons/io/BOMInputStream.java",
  EPUB + "/util/commons/io/ByteOrderMark.java",
  EPUB + "/util/commons/io/ProxyInputStream.java",
  EPUB + "/util/commons/io/XmlStreamReaderException.java",
  EPUB + "/util/commons/io/IOConsumer.java",
  EPUB + "/util/zip/AndroidZipFile.java",
  EPUB + "/util/zip/AndroidZipEntry.java",
  EPUB + "/util/zip/ZipConstants.java",
  EPUB + "/util/zip/ZipException.java",
  EPUB + "/util/zip/ZipEntryWrapper.java",
  EPUB + "/util/zip/ZipFileWrapper.java",
  BASE + "/PfdHelper.java",
  BASE + "/ThrowableUtils.java",
  EPUB + "/domain/EpubBook.java",
  EPUB + "/domain/Resources.java",
  EPUB + "/domain/Resource.java",
  EPUB + "/domain/ResourceInputStream.java",
  EPUB + "/domain/LazyResource.java",
  EPUB + "/domain/LazyResourceProvider.java",
  EPUB + "/domain/EpubResourceProvider.java",
  EPUB + "/domain/Spine.java",
  EPUB + "/domain/SpineReference.java",
  EPUB + "/domain/Guide.java",
  EPUB + "/domain/GuideReference.java",
  EPUB + "/domain/ResourceReference.java",
  EPUB + "/domain/TitledResourceReference.java",
  EPUB + "/domain/TableOfContents.java",
  EPUB + "/domain/TOCReference.java",
  EPUB + "/domain/MediaType.java",
  EPUB + "/domain/MediaTypes.java",
  EPUB + "/domain/Metadata.java",
  EPUB + "/domain/Author.java",
  EPUB + "/domain/Date.java",
  EPUB + "/domain/Identifier.java",
  EPUB + "/domain/Relator.java",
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
function cutFromMarker(rel, marker, tail) {
  const f = resolve(closure, rel);
  const src = readFileSync(f, "utf8");
  const idx = src.indexOf(marker);
  if (idx < 0) {
    console.error("prepare: 写面裁剪标记未命中：" + rel);
    process.exit(2);
  }
  writeFileSync(f, src.substring(0, idx) + tail);
}
cutFromMarker(EPUB + "/epub/NCXDocumentV2.java", "    @SuppressWarnings(\"unused\")\n    public static void write(EpubWriter epubWriter, EpubBook book,", "}\n");
cutFromMarker(EPUB + "/epub/NCXDocumentV3.java", "    public static Resource createNCXResource(EpubBook book)", "}\n");
for (const rel of [EPUB + "/epub/NCXDocumentV2.java", EPUB + "/epub/NCXDocumentV3.java"]) {
  const f = resolve(closure, rel);
  const src = readFileSync(f, "utf8");
  writeFileSync(f, src.split("import org.xmlpull.v1.XmlSerializer;\n").join(""));
}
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
for (const f of [
  "epubDomUtil.ts", "epubXmlBridge.ts", "epubResourceUtil.ts", "epubReaderTypes.ts",
  "epubDomain.ts", "metadata.ts", "relator.ts", "epubMetadataReader.ts",
  "epubPackageDocReader.ts", "epubPackageDocReaderTypes.ts", "epubNcxReader.ts",
  "epubUrlEncodeUtil.ts", "epubZip.ts", "epubReader.ts",
]) {
  copyFileSync(resolve(caseDir, "src", f), resolve(caseDir, "src/store-only", f));
}
const totalLines = entries
  .map((e) => readFileSync(resolve(repo, e), "utf8").split("\n").length)
  .reduce((a, b) => a + b, 0);
console.log(JSON.stringify({
  ok: true, refs, closure, files: copied.length, totalLines,
  harness: "Main.java", stubsInClosure: false, storeOnly: true,
}));
