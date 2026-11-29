import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

import me.ag2s.epublib.domain.Relator;

/**
 * epub-relator 的 JVM harness：把 Java enum Relator 的常量表逐项钉死
 * （name() / getCode() / getName() / ordinal() 各 220 行 = 880 项），
 * 再钉 values() 形状、code/name 唯一性、byCode 的大小写与未命中语义、Enum 隐式 API。
 * 输出 [{scenario, pages:[{text}]}] JSON。无时间戳、无随机、无绝对路径。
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

    /** null 用 <null> 表示，等价 TS 侧的 repr。 */
    private static String repr(Relator r) {
        return r == null ? "<null>" : r.name();
    }

    private static void table(int from, int to) {
        Relator[] all = Relator.values();
        for (int i = from; i < to; i++) {
            Relator r = all[i];
            page("r" + i + ".name()", r.name());
            page("r" + i + ".getCode()", r.getCode());
            page("r" + i + ".getName()", r.getName());
            page("r" + i + ".ordinal()", String.valueOf(r.ordinal()));
        }
    }

    private static String joinCodes(Relator[] all, int from, int to) {
        StringBuilder b = new StringBuilder();
        for (int i = from; i < to; i++) {
            b.append(all[i].getCode());
        }
        return b.toString();
    }

    public static void main(String[] args) {
        Relator[] all = Relator.values();

        // s1 / s2 常量表逐项（顺序 = 声明顺序 = values() 顺序）
        scenario("s1_table_1");
        table(0, 110);
        scenario("s2_table_2");
        table(110, 220);

        // s3 形状
        scenario("s3_shape");
        page("values.length", String.valueOf(all.length));
        boolean allCodeLen3 = true;
        boolean allCodeLowerAscii = true;
        boolean allNameNonEmpty = true;
        boolean allEnumNameUpper = true;
        for (Relator r : all) {
            if (r.getCode().length() != 3) {
                allCodeLen3 = false;
            }
            for (int i = 0; i < r.getCode().length(); i++) {
                char c = r.getCode().charAt(i);
                if (c < 'a' || c > 'z') {
                    allCodeLowerAscii = false;
                }
            }
            if (r.getName().isEmpty()) {
                allNameNonEmpty = false;
            }
            if (!r.name().equals(r.name().toUpperCase(Locale.ROOT))) {
                allEnumNameUpper = false;
            }
        }
        page("codes_all_length3", bool(allCodeLen3));
        page("codes_all_lower_ascii", bool(allCodeLowerAscii));
        page("names_all_non_empty", bool(allNameNonEmpty));
        page("enum_names_all_upper", bool(allEnumNameUpper));

        // s4 唯一性
        scenario("s4_uniqueness");
        Set<String> exactCodes = new HashSet<>();
        Set<String> lowerCodes = new HashSet<>();
        Set<String> names = new HashSet<>();
        Set<String> enumNames = new HashSet<>();
        StringBuilder dupLower = new StringBuilder();
        for (Relator r : all) {
            exactCodes.add(r.getCode());
            names.add(r.getName());
            enumNames.add(r.name());
            if (!lowerCodes.add(r.getCode().toLowerCase(Locale.ROOT))) {
                if (dupLower.length() > 0) {
                    dupLower.append(';');
                }
                dupLower.append(r.getCode());
            }
        }
        page("distinct_codes_exact", String.valueOf(exactCodes.size()));
        page("distinct_codes_lowercase", String.valueOf(lowerCodes.size()));
        page("distinct_names", String.valueOf(names.size()));
        page("distinct_enum_names", String.valueOf(enumNames.size()));
        page("duplicate_codes_ignore_case", dupLower.length() == 0 ? "<none>" : dupLower.toString());

        // s5 byCode 语义（equalsIgnoreCase + 未命中 null）
        scenario("s5_by_code");
        String[] probes = {
                "act", "ACT", "Act", "aCt", "adp", "tch", "TCH", "wam",
                "zzz", "", " act", "act ", "ac", "actt",
        };
        for (String p : probes) {
            page("byCode(" + p + ")", repr(Relator.byCode(p)));
        }
        page("byCode(null)", repr(Relator.byCode(null)));

        // s6 Enum 隐式 API
        scenario("s6_enum_api");
        Relator first = all[0];
        Relator last = all[all.length - 1];
        page("first.toString()", first.toString());
        page("first.name()", first.name());
        page("first.getName()", first.getName());
        page("first.getCode()", first.getCode());
        page("first.ordinal()", String.valueOf(first.ordinal()));
        page("last.toString()", last.toString());
        page("last.name()", last.name());
        page("last.getName()", last.getName());
        page("last.getCode()", last.getCode());
        page("last.ordinal()", String.valueOf(last.ordinal()));
        page("values0 == Relator.ACTOR", bool(all[0] == Relator.ACTOR));
        page("byCode(act) == values0", bool(Relator.byCode("act") == all[0]));

        // s7 顺序摘要（顺序敏感的全表指纹，配合 s1/s2 的逐项断言）
        scenario("s7_order_digest");
        String joined = joinCodes(all, 0, all.length);
        page("codes_joined_length", String.valueOf(joined.length()));
        page("codes_joined_head", joined.substring(0, 60));
        page("codes_joined_tail", joined.substring(joined.length() - 60));
        int dashNames = 0;
        for (Relator r : all) {
            if (r.getName().indexOf('-') >= 0) {
                dashNames += 1;
            }
        }
        page("names_with_dash", String.valueOf(dashNames));

        flush();
        byte[] bytes = ("[" + OUT + "]").getBytes(java.nio.charset.StandardCharsets.UTF_8);
        System.out.write(bytes, 0, bytes.length);
        System.out.flush();
    }
}
