import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.domain.MediaTypes;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.SpineReference;

/**
 * epub-spineref-linear 的 JVM harness：SpineReference 的公开面（linear 默认 true /
 * setLinear / 继承 getResource / setResource）+ ResourceReference 继承面，
 * 输出 [{scenario, pages:[{text}]}] JSON。确定性字面量输入；Resource 用非 IO 构造器。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static String bool(boolean b) {
        return b ? "true" : "false";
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

    public static void main(String[] args) {
        // s1: 单参构造 linear 默认 true；setLinear 往返
        scenario("s1_linear_default_and_set");
        Resource r1 = new Resource("chapter1.xhtml");
        SpineReference sr1 = new SpineReference(r1);
        page("s1.linear.default", bool(sr1.isLinear()));
        sr1.setLinear(false);
        page("s1.linear.afterSetFalse", bool(sr1.isLinear()));
        sr1.setLinear(true);
        page("s1.linear.afterSetTrue", bool(sr1.isLinear()));

        // s2: 双参构造显式 linear
        scenario("s2_explicit_linear");
        Resource r2 = new Resource("id2", new byte[0], "chap2.xhtml", MediaTypes.XHTML);
        SpineReference sr2 = new SpineReference(r2, false);
        page("s2.linear.false", bool(sr2.isLinear()));
        SpineReference sr3 = new SpineReference(r2, true);
        page("s2.linear.true", bool(sr3.isLinear()));

        // s3: getResource / setResource 继承面（同一引用往返）
        scenario("s3_getset_resource");
        Resource got = sr3.getResource();
        page("s3.href", got.getHref());
        page("s3.id", got.getId());
        Resource r4 = new Resource("id4", new byte[0], "chap4.xhtml", MediaTypes.XHTML);
        sr3.setResource(r4);
        page("s3.afterHref", sr3.getResource().getHref());

        // s4: 多 Resource 混排 + 各自 linear 状态
        scenario("s4_multiple_refs");
        Resource ra = new Resource("a.xhtml");
        Resource rb = new Resource("b.xhtml");
        SpineReference sra = new SpineReference(ra);
        SpineReference srb = new SpineReference(rb, false);
        page("s4.a.linear", bool(sra.isLinear()));
        page("s4.b.linear", bool(srb.isLinear()));
        page("s4.a.href", sra.getResource().getHref());
        page("s4.b.href", srb.getResource().getHref());
        sra.setLinear(false);
        srb.setLinear(true);
        page("s4.a.linear.after", bool(sra.isLinear()));
        page("s4.b.linear.after", bool(srb.isLinear()));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
