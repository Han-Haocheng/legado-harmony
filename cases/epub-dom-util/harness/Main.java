package me.ag2s.epublib.epub;

import java.io.StringReader;
import java.util.ArrayList;
import java.util.List;

import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;
import org.xml.sax.InputSource;

/**
 * epub-dom-util 的 JVM harness：epub/DOMUtil.java 全公开面 7 个方法。
 * 7 场景，纯 JDK DOM（DocumentBuilderFactory namespaceAware=true，与 EpubProcessorSupport 同口径），
 * 无时钟读取/无随机；输出 [{scenario, pages:[{text}]}] JSON。
 */
public class Main {

    private static final String OPF = "http://www.idpf.org/2007/opf";
    private static final String DC = "http://purl.org/dc/elements/1.1/";

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static void page(String label, String value) {
        ROWS.add(label + "=" + (value == null ? "<null>" : value));
    }

    private static void flush() {
        if (current == null) {
            return;
        }
        if (OUT.length() > 0) {
            OUT.append(',');
        }
        OUT.append("{\"scenario\":\"").append(esc(current)).append("\",\"pages\":[");
        for (int i = 0; i < ROWS.size(); i++) {
            if (i > 0) {
                OUT.append(',');
            }
            OUT.append("{\"text\":\"").append(esc(ROWS.get(i))).append("\"}");
        }
        OUT.append("]}");
        ROWS.clear();
    }

    private static void scenario(String name) {
        flush();
        current = name;
    }

    private static String esc(String s) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"': b.append("\\\""); break;
                case '\\': b.append("\\\\"); break;
                case '\n': b.append("\\n"); break;
                case '\r': b.append("\\r"); break;
                case '\t': b.append("\\t"); break;
                default:
                    if (c < 0x20) {
                        b.append(String.format("\\u%04x", (int) c));
                    } else {
                        b.append(c);
                    }
            }
        }
        return b.toString();
    }

    private static Document parse(String xml) throws Exception {
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        f.setNamespaceAware(true);
        f.setValidating(false);
        return f.newDocumentBuilder().parse(new InputSource(new StringReader(xml)));
    }

    private static String list(List<String> values) {
        if (values == null) {
            return "<null>";
        }
        StringBuilder b = new StringBuilder();
        b.append("n=").append(values.size()).append(';');
        for (int i = 0; i < values.size(); i++) {
            if (i > 0) {
                b.append('|');
            }
            b.append(values.get(i));
        }
        return b.toString();
    }

    private static String describeNodes(NodeList nodes) {
        if (nodes == null) {
            return "<null>";
        }
        StringBuilder b = new StringBuilder();
        b.append("n=").append(nodes.getLength()).append(';');
        for (int i = 0; i < nodes.getLength(); i++) {
            Element el = (Element) nodes.item(i);
            if (i > 0) {
                b.append('|');
            }
            b.append(el.getTagName()).append('[').append(el.getAttribute("id")).append(']');
        }
        return b.toString();
    }

    private static String describeFirst(Element el) {
        if (el == null) {
            return "<null>";
        }
        return el.getTagName() + "|id=" + el.getAttribute("id");
    }

    public static void main(String[] args) throws Exception {
        // s1: getAttribute 的 NS 优先 + 无命名空间回退
        scenario("s1_getAttribute");
        Document d1 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf"><opf:item opf:href="h1" plain="p1" empty=""/><item href="h2" opf:title="T"/></package>
""");
        Element i1 = (Element) d1.getElementsByTagName("opf:item").item(0);
        Element i2 = (Element) d1.getElementsByTagName("item").item(0);
        page("i1.ns.href", DOMUtil.getAttribute(i1, OPF, "href"));
        page("i1.fallback.plain", DOMUtil.getAttribute(i1, OPF, "plain"));
        page("i1.empty", DOMUtil.getAttribute(i1, OPF, "empty"));
        page("i1.missing", DOMUtil.getAttribute(i1, OPF, "missing"));
        page("i2.fallback.href", DOMUtil.getAttribute(i2, OPF, "href"));
        page("i2.ns.title", DOMUtil.getAttribute(i2, OPF, "title"));
        page("i2.rawNS.href", i2.getAttributeNS(OPF, "href"));
        page("i2.rawAttr.title", i2.getAttribute("title"));
        page("i2.rawAttr.qualified", i2.getAttribute("opf:title"));

        // s2: getElementsTextChild（后代 NS 命中 + 直接文本子节点 trim）
        scenario("s2_getElementsTextChild");
        Document d2 = parse("""
<metadata xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Alpha</dc:title><dc:title> Beta </dc:title><dc:title></dc:title><dc:creator><dc:title>Inner</dc:title>Tail</dc:creator><dc:description>中文 描述</dc:description></metadata>
""");
        Element meta2 = d2.getDocumentElement();
        page("title", list(DOMUtil.getElementsTextChild(meta2, DC, "title")));
        page("creator", list(DOMUtil.getElementsTextChild(meta2, DC, "creator")));
        page("description", list(DOMUtil.getElementsTextChild(meta2, DC, "description")));
        page("missing", list(DOMUtil.getElementsTextChild(meta2, DC, "missing")));
        page("wrongNS", list(DOMUtil.getElementsTextChild(meta2, "urn:none", "title")));

        // s3: getFindAttributeValue（忽略大小写 + 结果属性空白跳过）
        scenario("s3_getFindAttributeValue");
        Document d3 = parse("""
<package xmlns="http://www.idpf.org/2007/opf"><meta name="cover" content=""/><meta name="Cover" content="real-cover"/><meta name="creator" content="author"/><meta name="empty" content="   "/><item id="cover-id" href="img/cover.jpg"/></package>
""");
        page("cover", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "cover", "content"));
        page("CREATOR", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "CREATOR", "content"));
        page("emptyContent", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "empty", "content"));
        page("none", DOMUtil.getFindAttributeValue(d3, OPF, "meta", "name", "none", "content"));
        page("itemById", DOMUtil.getFindAttributeValue(d3, OPF, "item", "id", "cover-id", "href"));
        Document d3b = parse("""
<package xmlns="http://www.idpf.org/2007/opf"><meta name="cover" content=" "/><meta name="cover" content="second"/></package>
""");
        page("skipBlank", DOMUtil.getFindAttributeValue(d3b, OPF, "meta", "name", "cover", "content"));

        // s4: getElementsByTagNameNS(Element) 两重载之 Element
        scenario("s4_getElementsByTagNameNS_Element");
        Document d4 = parse("""
<manifest xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf"><item id="a" href="a.xhtml"/><opf:item id="b" opf:href="b.xhtml"/><plain xmlns="" id="c"/></manifest>
""");
        Element manifest4 = d4.getDocumentElement();
        page("nsItem", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4, OPF, "item")));
        page("fallbackItem", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4, "urn:none", "item")));
        page("none", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4, OPF, "glossary")));
        Document d4b = parse("""
<manifest><item id="x"/><opf:item xmlns:opf="urn:opf" id="y"/></manifest>
""");
        Element manifest4b = d4b.getDocumentElement();
        page("noNsFallback", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4b, OPF, "item")));
        page("urnOpfItem", describeNodes(DOMUtil.getElementsByTagNameNS(manifest4b, "urn:opf", "item")));

        // s5: getElementsByTagNameNS(Document) 两重载之 Document
        scenario("s5_getElementsByTagNameNS_Document");
        page("doc.nsItem", describeNodes(DOMUtil.getElementsByTagNameNS(d4, OPF, "item")));
        page("doc.fallbackItem", describeNodes(DOMUtil.getElementsByTagNameNS(d4, "urn:none", "item")));
        page("doc.none", describeNodes(DOMUtil.getElementsByTagNameNS(d4, OPF, "none")));
        page("doc.rootTop", describeNodes(DOMUtil.getElementsByTagNameNS(d4, OPF, "manifest")));

        // s6: getFirstElementByTagNameNS
        scenario("s6_getFirstElementByTagNameNS");
        Document d6 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:x="urn:x"><metadata><dc:title>T</dc:title></metadata><manifest><opf:item xmlns:opf="http://www.idpf.org/2007/opf" id="first-ns"/><item id="second-default"/></manifest><x:item id="x-item"/></package>
""");
        Element root6 = d6.getDocumentElement();
        page("dcTitle", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, DC, "title")));
        page("opfItem", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, OPF, "item")));
        page("xItem", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, "urn:x", "item")));
        page("fallbackItem", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, "urn:none", "item")));
        page("missing", describeFirst(DOMUtil.getFirstElementByTagNameNS(root6, "urn:none", "nope")));

        // s7: getTextChildrenContent（null/直接文本/嵌套忽略/中文/CDATA/实体）
        scenario("s7_getTextChildrenContent");
        Document d7 = parse("""
<root><a>Hello</a><b>  A <c>B</c> C  </b><d><c>B</c></d><e>中 文</e><f><![CDATA[  raw  ]]></f><g>X&amp;Y</g></root>
""");
        Element root7 = d7.getDocumentElement();
        page("null", DOMUtil.getTextChildrenContent(null));
        page("a", "[" + DOMUtil.getTextChildrenContent((Element) root7.getElementsByTagName("a").item(0)) + "]");
        page("b", "[" + DOMUtil.getTextChildrenContent((Element) root7.getElementsByTagName("b").item(0)) + "]");
        page("d", "[" + DOMUtil.getTextChildrenContent((Element) root7.getElementsByTagName("d").item(0)) + "]");
        page("e", "[" + DOMUtil.getTextChildrenContent((Element) root7.getElementsByTagName("e").item(0)) + "]");
        page("f", "[" + DOMUtil.getTextChildrenContent((Element) root7.getElementsByTagName("f").item(0)) + "]");
        page("g", "[" + DOMUtil.getTextChildrenContent((Element) root7.getElementsByTagName("g").item(0)) + "]");

        flush();
        System.out.println("[" + OUT + "]");
    }
}
