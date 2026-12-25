import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.domain.GuideReference;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.TitledResourceReference;

/**
 * epub-guideref-chain 的 JVM harness：GuideReference 全公开面（16 个 type 常量 +
 * 4 构造器 + getType/setType）+ 继承链 TitledResourceReference（title/fragmentId/
 * getCompleteHref/getResource title 回写）+ ResourceReference（getResource/setResource）。
 * Resource 用非 IO 构造器；无时间戳、无随机、无绝对路径。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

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
                case '"':
                    b.append("\\\"");
                    break;
                case '\\':
                    b.append("\\\\");
                    break;
                case '\n':
                    b.append("\\n");
                    break;
                case '\r':
                    b.append("\\r");
                    break;
                case '\t':
                    b.append("\\t");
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

    private static String str(Object o) {
        return o == null ? "<null>" : o.toString();
    }

    public static void main(String[] args) {
        // s1: 16 个 type 常量逐个
        scenario("s1_type_constants");
        page("COVER", GuideReference.COVER);
        page("TITLE_PAGE", GuideReference.TITLE_PAGE);
        page("TOC", GuideReference.TOC);
        page("INDEX", GuideReference.INDEX);
        page("GLOSSARY", GuideReference.GLOSSARY);
        page("ACKNOWLEDGEMENTS", GuideReference.ACKNOWLEDGEMENTS);
        page("BIBLIOGRAPHY", GuideReference.BIBLIOGRAPHY);
        page("COLOPHON", GuideReference.COLOPHON);
        page("COPYRIGHT_PAGE", GuideReference.COPYRIGHT_PAGE);
        page("DEDICATION", GuideReference.DEDICATION);
        page("EPIGRAPH", GuideReference.EPIGRAPH);
        page("FOREWORD", GuideReference.FOREWORD);
        page("LOI", GuideReference.LOI);
        page("LOT", GuideReference.LOT);
        page("NOTES", GuideReference.NOTES);
        page("PREFACE", GuideReference.PREFACE);
        page("TEXT", GuideReference.TEXT);

        // s2: type 归一（大写转小写 / blank → null / null → null）
        scenario("s2_type_normalization");
        Resource r1 = new Resource("ch1.xhtml");
        GuideReference g1 = new GuideReference(r1, "Cover", "封面");
        page("g1.type", str(g1.getType()));
        page("g1.title", str(g1.getTitle()));
        GuideReference g2 = new GuideReference(r1, "TOC", "目录");
        page("g2.type", str(g2.getType()));
        GuideReference g3 = new GuideReference(r1, "", null);
        page("g3.type.blank", str(g3.getType()));
        GuideReference g4 = new GuideReference(r1, "   ", null);
        page("g4.type.spaces", str(g4.getType()));
        GuideReference g5 = new GuideReference(r1, null, null);
        page("g5.type.null", str(g5.getType()));

        // s3: 单参/双参构造（type=null）与 setType
        scenario("s3_ctor_and_settype");
        GuideReference g6 = new GuideReference(r1);
        page("g6.type", str(g6.getType()));
        page("g6.title", str(g6.getTitle()));
        GuideReference g7 = new GuideReference(r1, "título");
        page("g7.title", str(g7.getTitle()));
        page("g7.type", str(g7.getType()));
        g7.setType("Text");
        page("g7.type.after", str(g7.getType()));

        // s4: getCompleteHref（fragmentId blank → href；非 blank → href#frag）
        scenario("s4_complete_href");
        Resource r2 = new Resource("id2", new byte[0], "chapter2.xhtml", me.ag2s.epublib.domain.MediaTypes.XHTML);
        GuideReference g8 = new GuideReference(r2, "TOC", "目录2", "sect-1");
        page("g8.completeHref", str(g8.getCompleteHref()));
        page("g8.fragmentId", str(g8.getFragmentId()));
        GuideReference g9 = new GuideReference(r2, null, "目录2b");
        page("g9.completeHref", str(g9.getCompleteHref()));
        page("g9.fragmentId", str(g9.getFragmentId()));

        // s5: getResource title 回写 + setResource(resource, fragmentId)
        scenario("s5_title_writeback");
        Resource r3 = new Resource("id3", new byte[0], "chapter3.xhtml", me.ag2s.epublib.domain.MediaTypes.XHTML);
        TitledResourceReference t1 = new GuideReference(r3, null, "第三章");
        Resource got = t1.getResource();
        page("t1.res.title", str(got.getTitle()));
        page("t1.res.href", str(got.getHref()));
        t1.setResource(r2, "frag-x");
        page("t1.after.href", str(t1.getResource().getHref()));
        page("t1.after.frag", str(t1.getFragmentId()));
        TitledResourceReference t2 = new GuideReference(null, null, null);
        page("t2.res", str(t2.getResource()));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
