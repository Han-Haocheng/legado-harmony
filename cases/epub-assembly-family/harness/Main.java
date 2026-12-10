import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import me.ag2s.epublib.Constants;
import me.ag2s.epublib.domain.Guide;
import me.ag2s.epublib.domain.GuideReference;
import me.ag2s.epublib.domain.MediaType;
import me.ag2s.epublib.domain.MediaTypes;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.ResourceReference;
import me.ag2s.epublib.domain.Resources;
import me.ag2s.epublib.domain.ResourceReference;
import me.ag2s.epublib.domain.Spine;
import me.ag2s.epublib.domain.SpineReference;
import me.ag2s.epublib.domain.TOCReference;
import me.ag2s.epublib.domain.TableOfContents;
import me.ag2s.epublib.domain.TitledResourceReference;

/**
 * epub-assembly-family 的 JVM harness（入口 = Resources/Spine/Guide 装配族）：每个公开入口用确定性输入跑一遍，
 * 输出 [{scenario, pages:[{text}]}] JSON。无时间戳、无随机、无绝对路径、无 identityHashCode、无 Iterator 序
 * （遍历一律经 dumpResources 的 Java HashMap 桶序模拟器，与 replay.ts 的 javaHashMapOrder 同一规则）。
 * 所有输入是字面量。JSON 转义用字符码构造，避免源码里出现多层反斜杠。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static String repr(String s) {
        return s == null ? "<null>" : s;
    }

    private static void page(String label, String value) {
        ROWS.add(label + "=" + value);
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
            if (c == 0x22) {
                b.append((char) 0x5c).append((char) c);
            } else if (c == 0x5c) {
                b.append((char) 0x5c).append((char) 0x5c);
            } else if (c < 0x20) {
                b.append(String.format("\\u%04x", (int) c));
            } else {
                b.append(c);
            }
        }
        return b.toString();
    }

    /** 确定性遍历：按 Java HashMap 桶序模拟器重排 resources.values()（与 replay.ts 同规则）。 */
    private static List<Resource> dumpResources(Resources resources) {
        Map<String, Resource> map = resources.getResourceMap();
        List<String> keys = new ArrayList<>(map.keySet());
        int capacity = 16;
        while (keys.size() > capacity * 0.75) {
            capacity *= 2;
        }
        List<List<String>> buckets = new ArrayList<>();
        for (int i = 0; i < capacity; i++) {
            buckets.add(new ArrayList<>());
        }
        for (String key : keys) {
            int h = key.hashCode();
            h = h ^ (h >>> 16); // HashMap 桶下标用扰动后的 hash（JDK8+ HashMap.hash）
            buckets.get(h & (capacity - 1)).add(key);
        }
        List<Resource> result = new ArrayList<>();
        for (List<String> bucket : buckets) {
            for (String key : bucket) {
                result.add(map.get(key));
            }
        }
        return result;
    }

    private static String dumpHrefs(Resources resources) {
        StringBuilder b = new StringBuilder();
        List<Resource> ordered = dumpResources(resources);
        for (int i = 0; i < ordered.size(); i++) {
            if (i > 0) {
                b.append('|');
            }
            b.append(ordered.get(i).getHref()).append('(').append(repr(ordered.get(i).getId())).append(')');
        }
        return b.toString();
    }

    public static void main(String[] args) {
        // s1 add + id/href 自动修复（blank id 从 href 派生；非法首字符加 item_ 前缀；重复 id 自增）
        scenario("s1_add_and_fix_id");
        Resources res1 = new Resources();
        res1.add(new Resource(null, new byte[0], "text/chapter1.xhtml", MediaTypes.XHTML));
        res1.add(new Resource(null, new byte[0], "images/cover.jpg", MediaTypes.JPG));
        res1.add(new Resource(null, new byte[0], "text/chapter2.xhtml", MediaTypes.XHTML));
        Resource dup = new Resource(null, new byte[0], "text/chapter3.xhtml", MediaTypes.XHTML);
        dup.setId("chapter1");
        res1.add(dup);
        Resource bad = new Resource(null, new byte[0], "style.css", MediaTypes.CSS);
        bad.setId("1style");
        res1.add(bad);
        page("dump", dumpHrefs(res1));
        page("size", String.valueOf(res1.size()));
        page("containsId.chapter1", String.valueOf(res1.containsId("chapter1")));
        page("containsId.blank", String.valueOf(res1.containsId("")));
        page("containsId.null", String.valueOf(res1.containsId(null)));

        // s2 href 自动生成（blank href + MediaType -> image_N / item_N + 扩展名；冲突自增）
        scenario("s2_fix_href_generated");
        Resources res2 = new Resources();
        Resource img = new Resource(new byte[0], MediaTypes.JPG);
        res2.add(img);
        Resource img2 = new Resource(new byte[0], MediaTypes.PNG);
        res2.add(img2);
        Resource item = new Resource(new byte[0], MediaTypes.XHTML);
        res2.add(item);
        page("img.href", repr(img.getHref()));
        page("img.id", repr(img.getId()));
        page("img2.href", repr(img2.getHref()));
        page("item.href", repr(item.getHref()));
        page("dump", dumpHrefs(res2));
        Resource noMtNoHref = new Resource(null, new byte[0], null, null);
        try {
            res2.add(noMtNoHref);
            page("noMtNoHref", "no-exception");
        } catch (IllegalArgumentException e) {
            page("noMtNoHref", "IAE:" + e.getMessage());
        }

        // s3 查找族（getById / getByHref 含 fragment 剥离 / getByIdOrHref / getByProperties / remove）
        scenario("s3_lookups");
        Resources res3 = new Resources();
        Resource a = res3.add(new Resource("chap1", new byte[0], "c1.xhtml", MediaTypes.XHTML));
        Resource b = res3.add(new Resource("chap2", new byte[0], "c2.xhtml", MediaTypes.XHTML));
        b.setProperties("nav");
        page("getById.chap1", repr(res3.getById("chap1").getHref()));
        page("getById.missing", repr(res3.getById("zzz") == null ? null : "found"));
        page("getById.blank", repr(res3.getById("") == null ? null : "found"));
        page("getByHref.frag", repr(res3.getByHref("c1.xhtml#frag").getHref()));
        page("getByHref.missing", repr(res3.getByHref("zzz.xhtml") == null ? null : "found"));
        page("getByIdOrHref.id", repr(res3.getByIdOrHref("chap2").getHref()));
        page("getByIdOrHref.href", repr(res3.getByIdOrHref("c1.xhtml").getHref()));
        page("getByProperties.nav", repr(res3.getByProperties("nav").getHref()));
        page("getByProperties.missing", repr(res3.getByProperties("zzz") == null ? null : "found"));
        Resource removed = res3.remove("c1.xhtml");
        page("remove", repr(removed.getHref()));
        page("afterRemove.dump", dumpHrefs(res3));
        page("afterRemove.getByIdOrHref", repr(res3.getByIdOrHref("chap1") == null ? null : "found"));
        page("isEmpty", String.valueOf(res3.isEmpty()));
        page("size", String.valueOf(res3.size()));

        // s4 notContainsByHref / containsByHref（fragment 剥离 + blank 语义）
        scenario("s4_contains_by_href");
        Resources res4 = new Resources();
        res4.add(new Resource("chap1", new byte[0], "c1.xhtml", MediaTypes.XHTML));
        page("notContains.exact", String.valueOf(res4.notContainsByHref("c2.xhtml")));
        page("notContains.frag", String.valueOf(res4.notContainsByHref("c1.xhtml#x")));
        page("contains.exact", String.valueOf(res4.containsByHref("c1.xhtml")));
        page("notContains.blank", String.valueOf(res4.notContainsByHref("")));
        page("notContains.null", String.valueOf(res4.notContainsByHref(null)));

        // s5 media type 查找族（findFirst 静态/实例 + getResourcesByMediaType(s) + getAllHrefs）
        scenario("s5_mediatype_queries");
        Resources res5 = new Resources();
        res5.add(new Resource("i1", new byte[0], "a.jpg", MediaTypes.JPG));
        res5.add(new Resource("i2", new byte[0], "b.png", MediaTypes.PNG));
        res5.add(new Resource("i3", new byte[0], "c.jpg", MediaTypes.JPG));
        res5.add(new Resource("t1", new byte[0], "d.xhtml", MediaTypes.XHTML));
        page("findFirst.jpg", repr(res5.findFirstResourceByMediaType(MediaTypes.JPG).getHref()));
        page("findFirstStatic.png", repr(Resources.findFirstResourceByMediaType(res5.getAll(), MediaTypes.PNG).getHref()));
        page("findFirst.missing", repr(res5.findFirstResourceByMediaType(MediaTypes.MP3) == null ? null : "found"));
        page("findFirstStatic.empty", repr(Resources.findFirstResourceByMediaType(new ArrayList<Resource>(), MediaTypes.JPG) == null ? null : "found"));
        StringBuilder byType = new StringBuilder();
        for (Resource r : res5.getResourcesByMediaType(MediaTypes.JPG)) {
            byType.append(dumpPos(res5, r)).append(',');
        }
        page("byMediaType.jpg", byType.toString());
        StringBuilder byTypes = new StringBuilder();
        for (Resource r : res5.getResourcesByMediaTypes(new MediaType[]{MediaTypes.JPG, MediaTypes.PNG})) {
            byTypes.append(dumpPos(res5, r)).append(',');
        }
        page("byMediaTypes.jpgpng", byTypes.toString());
        page("byMediaType.null", String.valueOf(res5.getResourcesByMediaType(null).size()));
        page("byMediaTypes.null", String.valueOf(res5.getResourcesByMediaTypes(null).size()));
        page("allHrefs", dumpHrefs(res5));

        // s6 data-URI getByHref（Base64 替身面：mediaType 解析 + 内容还原）
        scenario("s6_data_uri");
        Resources res6 = new Resources();
        Resource dataRes = res6.getByHref("data:image/png;base64,aGVsbG8=");
        page("dataUri.href", repr(dataRes.getHref()));
        page("dataUri.hrefIsNull", String.valueOf(dataRes.getHref() == null));
        page("dataUri.mediaType", dataRes.getMediaType().getName());
        page("dataUri.defaultExtension", dataRes.getMediaType().getDefaultExtension());
        byte[] data;
        try {
            data = dataRes.getData();
        } catch (java.io.IOException e2) {
            throw new RuntimeException(e2);
        }
        StringBuilder sb = new StringBuilder();
        for (byte b0 : data) {
            sb.append((char) (b0 & 0xff));
        }
        page("dataUri.data", sb.toString());
        page("dataUri.size", String.valueOf(dataRes.getSize()));
        page("dataUri.regularFallback", repr(res6.getByHref("data-no-match") == null ? null : "found"));
        page("dataUri.blank", repr(res6.getByHref("") == null ? null : "found"));

        // s7 Spine（Spine(TableOfContents) 构造 + getResource 边界 + findFirstResourceById + index 查找 + isEmpty）
        scenario("s7_spine");
        TableOfContents toc7 = new TableOfContents();
        Resource r7a = new Resource("s1", new byte[0], "s1.xhtml", MediaTypes.XHTML);
        Resource r7b = new Resource("s2", new byte[0], "s2.xhtml", MediaTypes.XHTML);
        Resource r7c = new Resource(null, new byte[0], "s3.xhtml", MediaTypes.XHTML);
        toc7.addSection(r7a, new String[]{"Chapter 1"});
        toc7.addSection(r7b, new String[]{"Chapter 2"});
        toc7.addSection(r7c, new String[]{"Chapter 3"});
        Spine spine7 = new Spine(toc7);
        page("size", String.valueOf(spine7.size()));
        page("isEmpty", String.valueOf(spine7.isEmpty()));
        page("getResource.0", repr(spine7.getResource(0).getHref()));
        page("getResource.2", repr(spine7.getResource(2).getHref()));
        page("getResource.-1", repr(spine7.getResource(-1) == null ? null : "found"));
        page("getResource.3", repr(spine7.getResource(3) == null ? null : "found"));
        page("findFirst.s2", String.valueOf(spine7.findFirstResourceById("s2")));
        page("findFirst.missing", String.valueOf(spine7.findFirstResourceById("zz")));
        page("findFirst.blank", String.valueOf(spine7.findFirstResourceById("")));
        page("findFirst.null", String.valueOf(spine7.findFirstResourceById(null)));
        SpineReference ref0 = spine7.getSpineReferences().get(0);
        page("ref0.linear", String.valueOf(ref0.isLinear()));
        ref0.setLinear(false);
        page("ref0.linearAfter", String.valueOf(ref0.isLinear()));
        page("ref0.resourceId", repr(ref0.getResourceId()));
        page("index.byResource", String.valueOf(spine7.getResourceIndex(spine7.getResource(1))));
        page("index.byHref", String.valueOf(spine7.getResourceIndex("s3.xhtml")));
        page("index.byHrefMissing", String.valueOf(spine7.getResourceIndex("zz.xhtml")));
        page("index.byBlank", String.valueOf(spine7.getResourceIndex("")));
        page("index.byNullResource", String.valueOf(spine7.getResourceIndex((Resource) null)));
        Spine emptySpine = new Spine();
        page("empty.isEmpty", String.valueOf(emptySpine.isEmpty()));
        emptySpine.addResource(r7a);
        page("empty.afterAdd.size", String.valueOf(emptySpine.size()));
        Spine listSpine = new Spine(new ArrayList<>());
        listSpine.addSpineReference(new SpineReference(r7b, false));
        page("list.size", String.valueOf(listSpine.size()));
        page("list.linear", String.valueOf(listSpine.getSpineReferences().get(0).isLinear()));
        page("list.setRef.size", String.valueOf(listSpine.getSpineReferences().size()));
        Spine tocSpine = new Spine(new TableOfContents());
        tocSpine.setTocResource(r7a);
        page("tocResource", repr(tocSpine.getTocResource().getHref()));

        // s8 Guide（references + cover 缓存 + setCoverReference 置换 + byType 查询）
        scenario("s8_guide");
        Guide guide = new Guide();
        Resource g1 = new Resource("g1", new byte[0], "g1.xhtml", MediaTypes.XHTML);
        Resource g2 = new Resource("g2", new byte[0], "g2.xhtml", MediaTypes.XHTML);
        Resource g3 = new Resource("g3", new byte[0], "g3.xhtml", MediaTypes.XHTML);
        page("empty.coverPage", repr(guide.getCoverPage() == null ? null : "found"));
        guide.addReference(new GuideReference(g1, GuideReference.TEXT, "Text"));
        page("afterText.coverPage", repr(guide.getCoverPage() == null ? null : guide.getCoverPage().getHref()));
        guide.setCoverPage(g2);
        page("afterSetCover.coverPage", repr(guide.getCoverPage().getHref()));
        page("afterSetCover.index0", repr(guide.getReferences().get(0).getType()));
        page("afterSetCover.title", repr(guide.getReferences().get(0).getTitle()));
        page("coverReference.type", repr(guide.getCoverReference().getType()));
        guide.setCoverPage(g3);
        page("afterSecondSet.size", String.valueOf(guide.getReferences().size()));
        page("afterSecondSet.coverPage", repr(guide.getCoverPage().getHref()));
        StringBuilder types = new StringBuilder();
        for (GuideReference gr : guide.getGuideReferencesByType("COVER")) {
            types.append(gr.getResource().getHref()).append(',');
        }
        page("byType.cover", types.toString());
        page("byType.caseInsensitive", String.valueOf(guide.getGuideReferencesByType("cOvEr").size()));
        page("byType.missing", String.valueOf(guide.getGuideReferencesByType("glossary").size()));
        GuideReference titleRef = new GuideReference(g1, "Title-Page", "Title Page");
        page("typeLowered", repr(titleRef.getType()));
        GuideReference blankTypeRef = new GuideReference(g1, "", "T");
        page("typeBlank", repr(blankTypeRef.getType()));
        GuideReference nullTypeRef = new GuideReference(g1, null, "T2");
        page("typeNull", repr(nullTypeRef.getType()));
        page("typeConst.cover", GuideReference.COVER);
        page("typeConst.loi", GuideReference.LOI);
        page("defaultCoverTitle", Guide.DEFAULT_COVER_TITLE);
        List<GuideReference> refs = new ArrayList<>();
        refs.add(new GuideReference(g1, GuideReference.INDEX, "Index"));
        guide.setReferences(refs);
        page("afterSetReferences.size", String.valueOf(guide.getReferences().size()));
        page("afterSetReferences.coverPage", repr(guide.getCoverPage() == null ? null : "found"));

        // s9 TableOfContents 装配面（addSection(String[]) + addTOCReference + 建树 + unique resources + size/depth）
        scenario("s9_toc_assembly");
        TableOfContents toc9 = new TableOfContents();
        Resource t9a = new Resource("t1", new byte[0], "t1.xhtml", MediaTypes.XHTML);
        Resource t9b = new Resource("t2", new byte[0], "t2.xhtml", MediaTypes.XHTML);
        Resource t9c = new Resource("t3", new byte[0], "t3.xhtml", MediaTypes.XHTML);
        toc9.addSection(t9a, new String[]{"Part 1", "Chapter 1"});
        toc9.addSection(t9b, new String[]{"Part 1", "Chapter 2"});
        toc9.addSection(t9c, new String[]{"Part 2"});
        page("size", String.valueOf(toc9.size()));
        page("depth", String.valueOf(toc9.calculateDepth()));
        StringBuilder uniq = new StringBuilder();
        for (Resource r : toc9.getAllUniqueResources()) {
            uniq.append(r.getHref()).append(',');
        }
        page("uniqueResources", uniq.toString());
        TOCReference added = toc9.addTOCReference(new TOCReference("Solo", t9a, "frag1"));
        page("added.title", repr(added.getTitle()));
        page("added.completeHref", repr(added.getCompleteHref()));
        page("added.childrenEmpty", String.valueOf(added.getChildren().size()));
        page("sizeAfter", String.valueOf(toc9.size()));
        StringBuilder uniq2 = new StringBuilder();
        for (Resource r : toc9.getAllUniqueResources()) {
            uniq2.append(r.getHref()).append(',');
        }
        page("uniqueAfterAdd", uniq2.toString());
        TableOfContents empty9 = new TableOfContents();
        page("empty.size", String.valueOf(empty9.size()));
        page("empty.depth", String.valueOf(empty9.calculateDepth()));
        page("empty.unique", String.valueOf(empty9.getAllUniqueResources().size()));

        // s10 EpubBook 装配消费面的无 Metadata 等价（coverPage/spine/toc/guide 的交叉检索）
        scenario("s10_cross_family");
        Resources res10 = new Resources();
        TableOfContents toc10 = new TableOfContents();
        Spine spine10 = new Spine();
        Guide guide10 = new Guide();
        Resource c10a = new Resource(null, new byte[0], "cover.xhtml", MediaTypes.XHTML);
        Resource c10b = new Resource(null, new byte[0], "ch1.xhtml", MediaTypes.XHTML);
        Resource c10c = new Resource(null, new byte[0], "ch2.xhtml", MediaTypes.XHTML);
        Resource c10d = new Resource(null, new byte[0], "glossary.xhtml", MediaTypes.XHTML);
        res10.add(c10a);
        res10.add(c10b);
        res10.add(c10c);
        res10.add(c10d);
        ResourceReference coverRef10 = new GuideReference(c10a, GuideReference.COVER, Guide.DEFAULT_COVER_TITLE);
        guide10.addReference((GuideReference) coverRef10);
        toc10.addSection(c10b, new String[]{"Chapter 1"});
        toc10.addSection(c10c, new String[]{"Chapter 2"});
        spine10 = new Spine(toc10);
        spine10.addResource(c10d);
        page("res.dump", dumpHrefs(res10));
        page("guide.coverPage", repr(guide10.getCoverPage().getHref()));
        page("spine.size", String.valueOf(spine10.size()));
        page("spine.0", repr(spine10.getResource(0).getHref()));
        page("spine.1", repr(spine10.getResource(1).getHref()));
        page("spine.firstById.ch1", String.valueOf(spine10.findFirstResourceById(res10.getByIdOrHref("ch1.xhtml").getId())));
        page("toc.uniqueCount", String.valueOf(toc10.getAllUniqueResources().size()));
        StringBuilder contents = new StringBuilder();
        List<Resource> reachable = new ArrayList<>();
        Resource coverPage = guide10.getCoverPage();
        if (coverPage != null) {
            reachable.add(coverPage);
        }
        for (SpineReference sr : spine10.getSpineReferences()) {
            if (!reachable.contains(sr.getResource())) {
                reachable.add(sr.getResource());
            }
        }
        for (Resource r : toc10.getAllUniqueResources()) {
            if (!reachable.contains(r)) {
                reachable.add(r);
            }
        }
        for (GuideReference gr : guide10.getReferences()) {
            if (!reachable.contains(gr.getResource())) {
                reachable.add(gr.getResource());
            }
        }
        for (Resource r : reachable) {
            contents.append(r.getHref()).append(',');
        }
        page("reachable", contents.toString());
        page("res.containsCoverFrag", String.valueOf(res10.containsByHref("cover.xhtml#top")));
        page("res.notContainsFrag", String.valueOf(res10.notContainsByHref("missing.xhtml#top")));

        flush();
        System.out.println("[" + OUT + "]");
    }

    private static int dumpPos(Resources resources, Resource target) {
        List<Resource> ordered = dumpResources(resources);
        for (int i = 0; i < ordered.size(); i++) {
            if (ordered.get(i) == target) {
                return i;
            }
        }
        return -1;
    }
}
