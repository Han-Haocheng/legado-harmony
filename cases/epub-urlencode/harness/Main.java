import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.util.URLEncodeUtil;

/**
 * epub-urlencode 的 JVM harness：URLEncodeUtil.encode(String[, Charset]) 全行为面
 * （dontNeedEncoding 表 + 代理对成组 + percent 大写十六进制 + needToChange 短路）。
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
        Charset utf8 = StandardCharsets.UTF_8;
        // s1: dontNeedEncoding 集合逐类（字母数字 + mark + reversed + 空格/百分号必转）
        scenario("s1_charset_classes");
        String marks = "-_.!~*'()";
        String reversed = ";/?:@&=+$,#";
        for (int i = 0; i < marks.length(); i++) {
            String one = String.valueOf(marks.charAt(i));
            page("mark." + one, URLEncodeUtil.encode(one, utf8));
        }
        for (int i = 0; i < reversed.length(); i++) {
            String one = String.valueOf(reversed.charAt(i));
            page("rev." + one, URLEncodeUtil.encode(one, utf8));
        }
        page("space", URLEncodeUtil.encode(" ", utf8));
        page("percent", URLEncodeUtil.encode("%", utf8));
        page("alnum", URLEncodeUtil.encode("azAZ09", utf8));

        // s2: 多字节 UTF-8（CJK）+ 单字符独立
        scenario("s2_cjk");
        page("zh-book", URLEncodeUtil.encode("书", utf8));
        page("zh-src", URLEncodeUtil.encode("书籍", utf8));
        page("mixed", URLEncodeUtil.encode("a书b", utf8));

        // s3: 代理对（非 BMP：U+1F600）
        scenario("s3_surrogate_pair");
        page("emoji", URLEncodeUtil.encode("\uD83D\uDE00", utf8));
        page("emoji-plus", URLEncodeUtil.encode("a\uD83D\uDE00b", utf8));

        // s4: 全 safe 短路（needToChange=false 原样返回）与空串
        scenario("s4_nochange_shortcut");
        String safe = "abcXYZ018-_.!~*()";
        String encoded = URLEncodeUtil.encode(safe, utf8);
        page("sameRef", String.valueOf(encoded == safe));
        page("value", encoded);
        page("empty", URLEncodeUtil.encode("", utf8));

        // s5: 单参 encode 走 UTF-8（与显式 UTF-8 同值）
        scenario("s5_default_utf8");
        page("oneArg", URLEncodeUtil.encode("书 %"));
        page("twoArg", URLEncodeUtil.encode("书 %", StandardCharsets.UTF_8));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
