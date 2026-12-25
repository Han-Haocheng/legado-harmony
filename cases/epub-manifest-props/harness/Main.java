import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.domain.ManifestItemProperties;
import me.ag2s.epublib.domain.ManifestItemRefProperties;
import me.ag2s.epublib.domain.ManifestProperties;

/**
 * epub-manifest-props 的 JVM harness：对三个 Manifest *Properties 类型
 * （接口 ManifestProperties + 枚举 ManifestItemProperties / ManifestItemRefProperties）
 * 的全部公开面（枚举常量表 + getName）用确定性输入跑一遍，
 * 输出 [{scenario, pages:[{text}]}] JSON。
 * 无时间戳、无随机、无绝对路径；所有输入是字面量。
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

    private static String nameOf(ManifestProperties p) {
        return p == null ? "<null>" : p.getName();
    }

    private static String enumName(Enum<?> e) {
        return e == null ? "<null>" : e.name();
    }

    public static void main(String[] args) {
        // s1: ManifestItemProperties 常量表（声明序）
        scenario("s1_item_props_values");
        for (ManifestItemProperties p : ManifestItemProperties.values()) {
            page("item." + enumName(p) + ".name", nameOf(p));
        }

        // s2: ManifestItemRefProperties 常量表（声明序）
        scenario("s2_ref_props_values");
        for (ManifestItemRefProperties p : ManifestItemRefProperties.values()) {
            page("ref." + enumName(p) + ".name", nameOf(p));
        }

        // s3: valueOf 正查 + 非法值异常
        scenario("s3_value_of");
        page("item.COVER_IMAGE", enumName(ManifestItemProperties.valueOf("COVER_IMAGE")));
        page("item.SCRIPTED", enumName(ManifestItemProperties.valueOf("SCRIPTED")));
        page("ref.PAGE_SPREAD_LEFT", enumName(ManifestItemRefProperties.valueOf("PAGE_SPREAD_LEFT")));
        try {
            ManifestItemProperties.valueOf("NOPE");
            page("item.NOPE", "no-exception");
        } catch (RuntimeException e) {
            page("item.NOPE", e.getClass().getSimpleName());
        }

        // s4: 接口多态（枚举实例经 ManifestProperties 引用取 name）
        scenario("s4_interface_polymorphism");
        ManifestProperties[] all = {
                ManifestItemProperties.COVER_IMAGE,
                ManifestItemProperties.NAV,
                ManifestItemRefProperties.PAGE_SPREAD_RIGHT,
        };
        for (ManifestProperties p : all) {
            page("poly." + p.getClass().getSimpleName(), nameOf(p));
        }
        page("poly.ordinal.COVER_IMAGE", String.valueOf(ManifestItemProperties.COVER_IMAGE.ordinal()));
        page("poly.ordinal.PAGE_SPREAD_RIGHT", String.valueOf(ManifestItemRefProperties.PAGE_SPREAD_RIGHT.ordinal()));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
