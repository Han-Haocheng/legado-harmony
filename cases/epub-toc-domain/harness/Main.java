import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.Constants;
import me.ag2s.epublib.domain.MediaType;
import me.ag2s.epublib.domain.MediaTypes;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.ResourceReference;
import me.ag2s.epublib.domain.TOCReference;
import me.ag2s.epublib.domain.TableOfContents;
import me.ag2s.epublib.domain.TitledResourceReference;
import me.ag2s.epublib.util.StringUtil;

/**
 * epub-toc-domain 的 JVM harness（主类 = TableOfContents）：TableOfContents / TOCReference / TitledResourceReference /
 * ResourceReference / Resource(identifier/title/href) 的每个公开入口用确定性输入跑一遍，
 * 输出 [{scenario, pages:[{text}]}] JSON。无时间戳、无随机、无绝对路径、无 identityHashCode；
 * 所有输入是字面量。JSON 转义用字符码构造（0x22 / 0x5c），避免源码里出现多层反斜杠。
 */
public class Main extends TableOfContents {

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
            switch (c) {
                case 0x22:
                    b.append((char) 0x5c).append((char) c);
                    break;
                case 0x5c:
                    b.append((char) 0x5c).append((char) 0x5c);
                    break;
                case '\n':
                    b.append('\\').append('n');
                    break;
                case '\r':
                    b.append('\\').append('r');
                    break;
                case '\t':
                    b.append('\\').append('t');
                    break;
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

    private static Resource res(String href) {
        return new Resource(href);
    }

    public static void main(String[] args) {
        // s1 addSection(String[] path)：按标题建树，缺的建占位（resource=null），叶子 setResource
        scenario("s1_add_section_path");
        TableOfContents toc1 = new TableOfContents();
        Resource r1a = res("c1.xhtml");
        TOCReference ret1 = toc1.addSection(r1a, new String[]{"Chapter 1"});
        page("addSection.path=Chapter 1", "title=" + repr(ret1.getTitle()) + " href=" + repr(ret1.getResource().getHref()));
        Resource r1b = res("c1s1.xhtml");
        TOCReference ret2 = toc1.addSection(r1b, new String[]{"Chapter 1", "Section 1"});
        page("addSection.path=Chapter 1/Section 1", "title=" + repr(ret2.getTitle()) + " href=" + repr(ret2.getResource().getHref()));
        Resource r1c = res("c1s2.xhtml");
        TOCReference ret3 = toc1.addSection(r1c, new String[]{"Chapter 1", "Section 2"});
        page("addSection.path=Chapter 1/Section 2", "title=" + repr(ret3.getTitle()) + " href=" + repr(ret3.getResource().getHref()));
        page("size", String.valueOf(toc1.size()));
        page("depth", String.valueOf(toc1.calculateDepth()));
        Resource r1d = res("c2.xhtml");
        toc1.addSection(r1d, new String[]{"Chapter 2"});
        page("afterSecondRoot.size", String.valueOf(toc1.size()));
        page("afterSecondRoot.depth", String.valueOf(toc1.calculateDepth()));

        // s2 addSection 复用同名标题：第二次命中已有 TOCReference 并改指新 resource
        scenario("s2_add_section_reuses_title");
        TableOfContents toc2 = new TableOfContents();
        toc2.addSection(res("old.xhtml"), new String[]{"Dup"});
        TOCReference reused = toc2.addSection(res("new.xhtml"), new String[]{"Dup"});
        page("reuse.title", repr(reused.getTitle()));
        page("reuse.href", repr(reused.getResource().getHref()));
        page("reuse.size", String.valueOf(toc2.size()));
        page("reuse.rootCount", String.valueOf(toc2.getTocReferences().size()));

        // s3 addSection 空路径与默认分隔符
        scenario("s3_add_section_empty_path");
        TableOfContents toc3 = new TableOfContents();
        TOCReference empty1 = toc3.addSection(res("a.xhtml"), new String[0]);
        page("addSection(empty).returnsNull", String.valueOf(empty1 == null));
        TOCReference nullPath = toc3.addSection(res("b.xhtml"), (String[]) null);
        page("addSection(null).returnsNull", String.valueOf(nullPath == null));
        TOCReference sep = toc3.addSection(res("c.xhtml"), "Part1/Ch1", "/");
        page("addSection(path,sep).title", repr(sep.getTitle()));
        page("addSection(path,sep).href", repr(sep.getResource().getHref()));
        page("addSection(path,sep).size", String.valueOf(toc3.size()));

        // s4 addSection(int[] path, prefix, separator)：按索引填充 + 自动编号标题
        scenario("s4_add_section_indexed");
        TableOfContents toc4 = new TableOfContents();
        TOCReference i1 = toc4.addSection(res("i0.xhtml"), new int[]{0, 0}, "Section ", ".");
        page("indexed[0,0].title", repr(i1.getTitle()));
        TOCReference i2 = toc4.addSection(res("i1.xhtml"), new int[]{0, 1}, "Section ", ".");
        page("indexed[0,1].title", repr(i2.getTitle()));
        TOCReference i3 = toc4.addSection(res("i2.xhtml"), new int[]{1, 0}, "Section ", ".");
        page("indexed[1,0].title", repr(i3.getTitle()));
        page("indexed.size", String.valueOf(toc4.size()));
        page("indexed.depth", String.valueOf(toc4.calculateDepth()));

        // s5 addTOCReference：直接挂根（含 tocReferences=null 重建分支）
        scenario("s5_add_toc_reference");
        TOCReference bare = new TOCReference("bare", null);
        page("bare.childrenEmpty", String.valueOf(bare.getChildren().isEmpty()));
        TableOfContents toc5 = new TableOfContents();
        TOCReference back = toc5.addTOCReference(bare);
        page("addTOCReference.sameInstance", String.valueOf(back == bare));
        page("addTOCReference.size", String.valueOf(toc5.size()));
        page("addTOCReference.rootCount", String.valueOf(toc5.getTocReferences().size()));

        // s6 getTocReferences / setTocReferences
        scenario("s6_get_set_toc_references");
        TableOfContents toc6 = new TableOfContents();
        page("default.tocReferencesEmpty", String.valueOf(toc6.getTocReferences().isEmpty()));
        List<TOCReference> external = new ArrayList<TOCReference>();
        external.add(new TOCReference("x", res("x.xhtml")));
        toc6.setTocReferences(external);
        page("setTocReferences.sameList", String.valueOf(toc6.getTocReferences() == external));
        page("setTocReferences.size", String.valueOf(toc6.size()));
        toc6.getTocReferences().add(new TOCReference("y", null));
        page("externalListMutates", String.valueOf(external.size()));

        // s7 TOCReference / TitledResourceReference：fragmentId 与 getCompleteHref
        scenario("s7_titled_reference_complete_href");
        TOCReference plain = new TOCReference("p", res("p.xhtml"));
        page("completeHref.noFragment", repr(plain.getCompleteHref()));
        TOCReference frag = new TOCReference("f", res("f.xhtml"), "sec1");
        page("completeHref.fragment", repr(frag.getCompleteHref()));
        TOCReference blankFrag = new TOCReference("bf", res("bf.xhtml"), "  ");
        page("completeHref.blankFragment", repr(blankFrag.getCompleteHref()));
        page("frag.getFragmentId", repr(frag.getFragmentId()));
        page("frag.title", repr(frag.getTitle()));
        ResourceReference rr = new ResourceReference(res("r.xhtml"));
        page("resourceRef.href", repr(rr.getResource().getHref()));
        page("resourceRef.resourceId", repr(rr.getResourceId()));
        page("resourceRef.nullResource", repr(new ResourceReference(null).getResourceId()));

        // s8 TitledResourceReference.getResource() 副作用：把 title 写回 Resource.title
        scenario("s8_get_resource_writes_title");
        Resource side = res("side.xhtml");
        TitledResourceReference tr = new TitledResourceReference(side, "Side Title");
        page("before.resourceTitle", repr(side.getTitle()));
        Resource got = tr.getResource();
        page("after.resourceTitle", repr(side.getTitle()));
        page("got.sameInstance", String.valueOf(got == side));
        Resource nullTitle = res("nt.xhtml");
        Resource gotNull = new TitledResourceReference(nullTitle, null).getResource();
        page("nullTitle.resourceTitle", repr(nullTitle.getTitle()));
        page("nullTitle.sameInstance", String.valueOf(gotNull == nullTitle));
        TitledResourceReference none = new TitledResourceReference(null, "t");
        page("nullResource.getResource", String.valueOf(none.getResource() == null));

        // s9 setResource 家族：TRT.setResource 清 fragmentId，setResource(r, frag) 设置；RR.setResource 清 fragmentId 语义
        scenario("s9_set_resource_family");
        TitledResourceReference s9 = new TitledResourceReference(res("a.xhtml"), "t", "frag1");
        s9.setResource(res("b.xhtml"));
        page("setResource.fragmentId", repr(s9.getFragmentId()));
        page("setResource.completeHref", repr(s9.getCompleteHref()));
        s9.setResource(res("c.xhtml"), "frag2");
        page("setResource2.fragmentId", repr(s9.getFragmentId()));
        page("setResource2.completeHref", repr(s9.getCompleteHref()));
        TOCReference s9t = new TOCReference("t", null);
        TOCReference added = s9t.addChildSection(new TOCReference("child", res("child.xhtml")));
        page("addChildSection.sameInstance", String.valueOf(added.getTitle().equals("child")));
        page("addChildSection.childrenSize", String.valueOf(s9t.getChildren().size()));
        s9t.setChildren(new ArrayList<TOCReference>());
        page("setChildren.size", String.valueOf(s9t.getChildren().size()));
        s9t.setChildren(null);
        page("setChildren.null", String.valueOf(s9t.getChildren() == null));

        // s10 getAllUniqueResources：按 href 去重保序、跳 null resource、递归子层
        scenario("s10_all_unique_resources");
        TableOfContents toc10 = new TableOfContents();
        toc10.addSection(res("dup.xhtml"), new String[]{"A"});
        toc10.addSection(res("dup.xhtml"), new String[]{"B"});
        toc10.addSection(res("s.xhtml"), new String[]{"C", "C1"});
        toc10.addSection(res("s.xhtml"), new String[]{"C", "C2"});
        toc10.addSection(res("null.xhtml"), new String[]{"N"}).setResource(null);
        List<Resource> uniq = toc10.getAllUniqueResources();
        page("unique.count", String.valueOf(uniq.size()));
        for (int i = 0; i < uniq.size(); i++) {
            page("unique[" + i + "]", repr(uniq.get(i).getHref()));
        }

        // s11 size / calculateDepth：多层树读数
        scenario("s11_size_depth");
        TableOfContents toc11 = new TableOfContents();
        page("empty.size", String.valueOf(toc11.size()));
        page("empty.depth", String.valueOf(toc11.calculateDepth()));
        toc11.addSection(res("a.xhtml"), new String[]{"A"});
        toc11.addSection(res("b.xhtml"), new String[]{"A", "B"});
        toc11.addSection(res("c.xhtml"), new String[]{"A", "B", "C"});
        toc11.addSection(res("d.xhtml"), new String[]{"A2"});
        page("deep.size", String.valueOf(toc11.size()));
        page("deep.depth", String.valueOf(toc11.calculateDepth()));

        // s12 Resource 基础面：href 构造 → determineMediaType（经 MediaTypes 表）/ id/title 存取 / setTitle
        scenario("s12_resource_basics");
        Resource xh = res("page.xhtml");
        page("resource.xhtml.mediaType", repr(xh.getMediaType() == null ? null : xh.getMediaType().getName()));
        Resource jpg = res("img.JPG");
        page("resource.JPG.mediaType", repr(jpg.getMediaType() == null ? null : jpg.getMediaType().getName()));
        Resource noExt = res("blob");
        page("resource.noext.mediaType", repr(noExt.getMediaType() == null ? "null" : noExt.getMediaType().getName()));
        Resource idr = res("i.xhtml");
        page("initial.id", repr(idr.getId()));
        page("initial.title", repr(idr.getTitle()));
        idr.setId("id-1");
        idr.setTitle("T1");
        page("after.id", repr(idr.getId()));
        page("after.title", repr(idr.getTitle()));
        idr.setHref("moved.xhtml");
        page("after.href", repr(idr.getHref()));
        page("getSize", String.valueOf(idr.getSize()));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
