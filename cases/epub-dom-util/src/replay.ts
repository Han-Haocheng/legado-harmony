// 与 harness/Main.java 的 7 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
// DOM 由 replay 侧平台替身 src/xml.ts（命名空间感知最小解析器）构造；golden 侧是 JDK DocumentBuilder。
import { DOMUtil } from "./epubDomUtil.ts";
import type { DomElement, DomNodeList } from "./epubDomUtil.ts";
import { parseXml, XmlDocument, XmlElement } from "./xml.ts";

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }

const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = "";

function flush(): void {
  if (current === "") {
    return;
  }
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

function list(values: string[] | null): string {
  if (values === null) {
    return "<null>";
  }
  const parts: string[] = [];
  for (const v of values) {
    parts.push(v);
  }
  return "n=" + String(values.length) + ";" + parts.join("|");
}

function describeNodes(nodes: DomNodeList | null): string {
  if (nodes === null) {
    return "<null>";
  }
  const parts: string[] = [];
  for (let i = 0; i < nodes.getLength(); i++) {
    const el = nodes.nodeAt(i) as XmlElement;
    parts.push(el.getTagName() + "[" + el.getAttribute("id") + "]");
  }
  return "n=" + String(nodes.getLength()) + ";" + parts.join("|");
}

function describeFirst(el: DomElement | null): string {
  if (el === null) {
    return "<null>";
  }
  return el.getTagName() + "|id=" + el.getAttribute("id");
}

const OPF: string = "http://www.idpf.org/2007/opf";
const DC: string = "http://purl.org/dc/elements/1.1/";

// s1
scenario("s1_getAttribute");
const d1: XmlDocument = parseXml("<package xmlns=\"http://www.idpf.org/2007/opf\" xmlns:opf=\"http://www.idpf.org/2007/opf\"><opf:item opf:href=\"h1\" plain=\"p1\" empty=\"\"/><item href=\"h2\" opf:title=\"T\"/></package>");
const i1 = d1.getElementsByTagName("opf:item").nodeAt(0) as XmlElement;
const i2 = d1.getElementsByTagName("item").nodeAt(0) as XmlElement;
page("i1.ns.href", DOMUtil.getAttribute(i1, OPF, "href"));
page("i1.fallback.plain", DOMUtil.getAttribute(i1, OPF, "plain"));
page("i1.empty", DOMUtil.getAttribute(i1, OPF, "empty"));
page("i1.missing", DOMUtil.getAttribute(i1, OPF, "missing"));
page("i2.fallback.href", DOMUtil.getAttribute(i2, OPF, "href"));
page("i2.ns.title", DOMUtil.getAttribute(i2, OPF, "title"));
page("i2.rawNS.href", i2.getAttributeNS(OPF, "href"));
page("i2.rawAttr.title", i2.getAttribute("title"));
page("i2.rawAttr.qualified", i2.getAttribute("opf:title"));

// s2
scenario("s2_getElementsTextChild");
const d2: XmlDocument = parseXml("<metadata xmlns=\"http://www.idpf.org/2007/opf\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>Alpha</dc:title><dc:title> Beta </dc:title><dc:title></dc:title><dc:creator><dc:title>Inner</dc:title>Tail</dc:creator><dc:description>中文 描述</dc:description></metadata>");
const meta2 = d2.getDocumentElement() as XmlElement;
page("title", list(DOMUtil.getElementsTextChild(meta2, DC, "title")));
page("creator", list(DOMUtil.getElementsTextChild(meta2, DC, "creator")));
page("description", list(DOMUtil.getElementsTextChild(meta2, DC, "description")));
page("missing", list(DOMUtil.getElementsTextChild(meta2, DC, "missing")));
page("wrongNS", list(DOMUtil.getElementsTextChild(meta2, "urn:none", "title")));

// s3
scenario("s3_getFindAttributeValue");
const d3: XmlDocument = parseXml("<package xmlns=\"http://www.idpf.org/2007/opf\"><meta name=\"cover\" content=\"\"/><meta name=\"Cover\" content=\"real-cover\"/><meta name=\"creator\" content=\"author\"/><meta name=\"empty\" content=\"   \"/><item id=\"cover-id\" href=\"img/cover.jpg\"/></package>");
page("cover", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "cover", "content"));
page("CREATOR", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "CREATOR", "content"));
page("emptyContent", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "empty", "content"));
page("none", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "none", "content"));
page("itemById", DOMUtil.getFindAttributeValue(d3, OPF, "item", "id", "cover-id", "href"));
const d3b: XmlDocument = parseXml("<package xmlns=\"http://www.idpf.org/2007/opf\"><meta name=\"cover\" content=\" \"/><meta name=\"cover\" content=\"second\"/></package>");
page("skipBlank", DOMUtil.getFindAttributeValue(d3b, OPF, "meta", "name", "cover", "content"));

// s4
scenario("s4_getElementsByTagNameNS_Element");
const d4: XmlDocument = parseXml("<manifest xmlns=\"http://www.idpf.org/2007/opf\" xmlns:opf=\"http://www.idpf.org/2007/opf\"><item id=\"a\" href=\"a.xhtml\"/><opf:item id=\"b\" opf:href=\"b.xhtml\"/><plain xmlns=\"\" id=\"c\"/></manifest>");
const manifest4 = d4.getDocumentElement() as XmlElement;
page("nsItem", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4, OPF, "item")));
page("fallbackItem", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4, "urn:none", "item")));
page("none", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4, OPF, "glossary")));
const d4b: XmlDocument = parseXml("<manifest><item id=\"x\"/><opf:item xmlns:opf=\"urn:opf\" id=\"y\"/></manifest>");
const manifest4b = d4b.getDocumentElement() as XmlElement;
page("noNsFallback", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4b, OPF, "item")));
page("urnOpfItem", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4b, "urn:opf", "item")));

// s5
scenario("s5_getElementsByTagNameNS_Document");
page("doc.nsItem", describeNodes(DOMUtil.getElementsByTagNameNS(d4, OPF, "item")));
page("doc.fallbackItem", describeNodes(DOMUtil.getElementsByTagNameNS(d4, "urn:none", "item")));
page("doc.none", describeNodes(DOMUtil.getElementsByTagNameNS(d4, OPF, "none")));
page("doc.rootTop", describeNodes(DOMUtil.getElementsByTagNameNS(d4, OPF, "manifest")));

// s6
scenario("s6_getFirstElementByTagNameNS");
const d6: XmlDocument = parseXml("<package xmlns=\"http://www.idpf.org/2007/opf\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:x=\"urn:x\"><metadata><dc:title>T</dc:title></metadata><manifest><opf:item xmlns:opf=\"http://www.idpf.org/2007/opf\" id=\"first-ns\"/><item id=\"second-default\"/></manifest><x:item id=\"x-item\"/></package>");
const root6 = d6.getDocumentElement() as XmlElement;
page("dcTitle", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, DC, "title")));
page("opfItem", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, OPF, "item")));
page("xItem", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, "urn:x", "item")));
page("fallbackItem", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, "urn:none", "item")));
page("missing", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, "urn:none", "nope")));

// s7
scenario("s7_getTextChildrenContent");
const d7: XmlDocument = parseXml("<root><a>Hello</a><b>  A <c>B</c> C  </b><d><c>B</c></d><e>中 文</e><f><![CDATA[  raw  ]]></f><g>X&amp;Y</g></root>");
const root7 = d7.getDocumentElement() as XmlElement;
function el7(name: string): XmlElement {
  return root7.getElementsByTagName(name).nodeAt(0) as XmlElement;
}
page("null", DOMUtil.getTextChildrenContent(null));
page("a", "[" + DOMUtil.getTextChildrenContent(el7("a")) + "]");
page("b", "[" + DOMUtil.getTextChildrenContent(el7("b")) + "]");
page("d", "[" + DOMUtil.getTextChildrenContent(el7("d")) + "]");
page("e", "[" + DOMUtil.getTextChildrenContent(el7("e")) + "]");
page("f", "[" + DOMUtil.getTextChildrenContent(el7("f")) + "]");
page("g", "[" + DOMUtil.getTextChildrenContent(el7("g")) + "]");

flush();
process.stdout.write(JSON.stringify(scenarios));
