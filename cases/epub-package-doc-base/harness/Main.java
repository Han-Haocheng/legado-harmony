import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.epub.PackageDocumentBase;

/**
 * epub-package-doc-base 的 JVM harness：PackageDocumentBase 的 7 个 public 常量
 * （BOOK_ID_ID / NAMESPACE_OPF / NAMESPACE_DUBLIN_CORE / PREFIX_DUBLIN_CORE /
 * PREFIX_OPF / version / dateFormat）用确定性输出跑一遍。
 * protected 接口表（DCTags/DCAttributes/OPFTags/OPFAttributes/OPFValues）
 * 在 default-package harness 不可达，登记为证据缺口（见 README）。
 * 无时间戳、无随机、无绝对路径。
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

    public static void main(String[] args) {
        scenario("s1_public_constants");
        page("BOOK_ID_ID", PackageDocumentBase.BOOK_ID_ID);
        page("NAMESPACE_OPF", PackageDocumentBase.NAMESPACE_OPF);
        page("NAMESPACE_DUBLIN_CORE", PackageDocumentBase.NAMESPACE_DUBLIN_CORE);
        page("PREFIX_DUBLIN_CORE", PackageDocumentBase.PREFIX_DUBLIN_CORE);
        page("PREFIX_OPF", "[" + PackageDocumentBase.PREFIX_OPF + "]");
        page("version", PackageDocumentBase.version);
        page("dateFormat", PackageDocumentBase.dateFormat);

        flush();
        System.out.println("[" + OUT + "]");
    }
}
