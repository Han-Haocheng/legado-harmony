// 与 harness/Main.java 的 5 个场景逐条对应；XML 解析经 XmlDocumentParser 桥注入 replay 侧 mini DOM。
import { NCXDocumentV2, NCXDocumentV3 } from "./epubNcxReader.ts";
import { setXmlDocumentParser } from "./epubXmlBridge.ts";
import { EpubBook, Resources, Resource, Spine, TableOfContents, TOCReference } from "./epubDomain.ts";
import type { DomDocument } from "./epubDomUtil.ts";
import { parseXml } from "./xml.ts";

setXmlDocumentParser({
  parse: (text: string): DomDocument => parseXml(text),
});

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }
const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = "";

function flush(): void {
  if (current === "") return;
  scenarios.push({ scenario: current, pages: rows.map((text: string): Page => ({ text })) });
  rows = [];
}
function scenario(name: string): void {
  flush();
  current = name;
}
function page(label: string, value: string | null): void {
  rows.push(label + "=" + (value === null ? "<null>" : value));
}
function javaStr(v: string | null | undefined): string {
  return v === null || v === undefined ? "null" : v;
}
function res(resources: Resources, href: string): void {
  resources.add(Resource.ofDataHref("<html><body>x</body></html>", href));
}
function makeBook(version: string, tocHref: string, tocXml: string, resources: Resources): EpubBook {
  const book: EpubBook = new EpubBook();
  book.setVersion(version);
  const toc: Resource = Resource.ofDataHref(tocXml, tocHref);
  resources.add(toc);
  book.setResources(resources);
  const spine: Spine = new Spine();
  spine.setTocResource(toc);
  book.setSpine(spine);
  return book;
}
function tocRows(toc: TableOfContents): string {
  const out: string[] = [];
  collectToc(toc.getTocReferences(), 0, out);
  return out.join(";");
}
function collectToc(refs: TOCReference[], depth: number, out: string[]): void {
  for (const r of refs) {
    const resource: Resource | null = r.getResource();
    out.push(String(depth) + "|" + javaStr(r.getTitle()) + "|frag=" + javaStr(r.getFragmentId()) + "|href=" + (resource === null ? "<null>" : resource.getHref() as string) + "|children=" + String(r.getChildren().length));
    collectToc(r.getChildren(), depth + 1, out);
  }
}
function dumpToc(prefix: string, book: EpubBook, returned: Resource | null): void {
  page(prefix + "result", returned === null ? "<null>" : returned.getHref() as string);
  page(prefix + "toc.size", String(book.getTableOfContents().size()));
  page(prefix + "toc.depth", String(book.getTableOfContents().calculateDepth()));
  page(prefix + "toc", tocRows(book.getTableOfContents()));
}

// s1
scenario("s1_v2_tree");
const r1 = new Resources();
res(r1, "OEBPS/text/ch1.xhtml");
res(r1, "OEBPS/text/ch2.xhtml");
res(r1, "OEBPS/text/ch3.xhtml");
const ncx1 = "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\" version=\"2005-1\"><head><meta name=\"dtb:uid\" content=\"x\"/></head><docTitle><text>Book</text></docTitle><navMap><navPoint id=\"np1\"><navLabel><text>Chapter 1</text></navLabel><content src=\"text/ch1.xhtml\"/></navPoint><navPoint id=\"np2\"><navLabel><text>Chapter 2</text></navLabel><content src=\"text/ch2.xhtml#sec1\"/><navPoint id=\"np2-1\"><navLabel><text>Section 2.1</text></navLabel><content src=\"text/ch3.xhtml\"/></navPoint></navPoint><navPoint id=\"np3\"><navLabel><text>Missing</text></navLabel><content src=\"text/nope.xhtml\"/></navPoint></navMap></ncx>";
const b1 = makeBook("2.0", "OEBPS/toc.ncx", ncx1, r1);
dumpToc("s1.", b1, NCXDocumentV2.read(b1, null));

// s2
scenario("s2_v2_missing_cases");
const b2a = new EpubBook();
b2a.setVersion("2.0");
b2a.setResources(new Resources());
b2a.setSpine(new Spine());
dumpToc("s2a.", b2a, NCXDocumentV2.read(b2a, null));
const b2b = makeBook("2.0", "OEBPS/toc.ncx", "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><head/></ncx>", new Resources());
dumpToc("s2b.", b2b, NCXDocumentV2.read(b2b, null));
const b2c = makeBook("2.0", "OEBPS/toc.ncx", "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><navMap></navMap></ncx>", new Resources());
dumpToc("s2c.", b2c, NCXDocumentV2.read(b2c, null));

// s3
scenario("s3_v2_root_and_dots");
const r3a = new Resources();
res(r3a, "ch1.xhtml");
const ncx3a = "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><navMap><navPoint><navLabel><text>RootOne</text></navLabel><content src=\"ch1.xhtml#a\"/></navPoint></navMap></ncx>";
const b3a = makeBook("2.0", "toc.ncx", ncx3a, r3a);
dumpToc("s3a.", b3a, NCXDocumentV2.read(b3a, null));
const r3b = new Resources();
res(r3b, "OEBPS/text/ch1.xhtml");
const ncx3b = "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><navMap><navPoint><navLabel><text>DotDot</text></navLabel><content src=\"../text/ch1.xhtml\"/></navPoint><navPoint><navLabel><text>DotSelf</text></navLabel><content src=\"./text/./ch1.xhtml\"/></navPoint></navMap></ncx>";
const b3b = makeBook("2.0", "OEBPS/nav/toc.ncx", ncx3b, r3b);
dumpToc("s3b.", b3b, NCXDocumentV2.read(b3b, null));
const r3c = new Resources();
res(r3c, "OEBPS/text/ch 中.xhtml");
const ncx3c = "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><navMap><navPoint><navLabel><text>Encoded</text></navLabel><content src=\"text/ch%20%E4%B8%AD.xhtml#frag%201\"/></navPoint></navMap></ncx>";
const b3c = makeBook("2.0", "OEBPS/toc.ncx", ncx3c, r3c);
dumpToc("s3c.", b3c, NCXDocumentV2.read(b3c, null));

// s4
scenario("s4_v3_nav_tree");
const r4 = new Resources();
res(r4, "OEBPS/text/ch1.xhtml");
res(r4, "OEBPS/text/ch2.xhtml");
res(r4, "OEBPS/text/ch3.xhtml");
const nav4 = "<html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\"><head><title>Nav</title></head><body><nav epub:type=\"toc\"><h1>Contents</h1><ol><li><a href=\"text/ch1.xhtml\">Chapter One</a></li><li><a href=\"text/ch2.xhtml#p1\">Chapter Two</a><ol><li><a href=\"text/ch3.xhtml\">Nested Three</a></li></ol></li><li><a href=\"text/ch3.xhtml\">   </a><span>Span Label</span><ol><li><a href=\"text/ch2.xhtml\">Child B</a></li></ol></li><li><a href=\"text/nope.xhtml\">Missing</a></li></ol></nav></body></html>";
const b4 = makeBook("3.0", "OEBPS/nav.xhtml", nav4, r4);
dumpToc("s4.", b4, NCXDocumentV3.read(b4, null));

// s5
scenario("s5_v3_fallbacks");
const ncx5 = "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><navMap><navPoint><navLabel><text>V2Title</text></navLabel><content src=\"text/ch1.xhtml\"/></navPoint></navMap></ncx>";
const r5a = new Resources();
res(r5a, "OEBPS/text/ch1.xhtml");
const b5a = makeBook("3.0", "OEBPS/toc.ncx", ncx5, r5a);
dumpToc("s5a.", b5a, NCXDocumentV3.read(b5a, null));
const r5b = new Resources();
res(r5b, "OEBPS/text/ch1.xhtml");
const b5b = makeBook("3.0", "OEBPS/toc.xhtml", ncx5, r5b);
dumpToc("s5b.", b5b, NCXDocumentV3.read(b5b, null));
const b5c = new EpubBook();
b5c.setVersion("3.0");
b5c.setResources(new Resources());
b5c.setSpine(new Spine());
dumpToc("s5c.", b5c, NCXDocumentV3.read(b5c, null));
const noOl = "<html xmlns=\"http://www.w3.org/1999/xhtml\"><head><title>NoOl</title></head><body><nav><h1>No list</h1></nav></body></html>";
const b5d = makeBook("3.0", "OEBPS/nav.xhtml", noOl, new Resources());
dumpToc("s5d.", b5d, NCXDocumentV3.read(b5d, null));

flush();
process.stdout.write(JSON.stringify(scenarios));
