import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.util.StringUtil;

/**
 * epub-string-util 的 JVM harness：对 me.ag2s.epublib.util.StringUtil 的每个公开方法
 * 用确定性输入跑一遍，输出 [{scenario, pages:[{text}]}] JSON。
 * 无时间戳、无随机、无绝对路径；所有输入是字面量。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static String repr(String s) {
        return s == null ? "<null>" : s;
    }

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

    private static void collapse(String raw) {
        try {
            page("collapse(" + repr(raw) + ")", repr(StringUtil.collapsePathDots(raw)));
        } catch (RuntimeException e) {
            page("collapse(" + repr(raw) + ")", "throws:" + e.getClass().getSimpleName());
        }
    }

    public static void main(String[] args) {
        // s1 collapsePathDots
        scenario("s1_collapse_path_dots");
        String[] paths = {
                "X/foo/../Y", "a//b", ".", "/a/b/../c/", "a/b/", "/", "",
                "..", "a/./b", "//a", "a/b/../../c", "/a/", "a/b/c", "x/././y",
                "a/b/c/../d", "a/../b", "/a/../b", "a/", "/a", "a//", "a/./",
        };
        for (String p : paths) {
            collapse(p);
        }

        // s2 isBlank / isNotBlank
        scenario("s2_is_blank");
        String[] blanks = {null, "", " ", "\t\n", "  x  ", "\u00a0", "\u3000", "\u001c", "x", "\u000b\f\r"};
        for (String t : blanks) {
            page("isBlank(" + repr(t) + ")", bool(StringUtil.isBlank(t)));
            page("isNotBlank(" + repr(t) + ")", bool(StringUtil.isNotBlank(t)));
        }

        // s3 isEmpty
        scenario("s3_is_empty");
        String[] empties = {null, "", " ", "a", "\u00a0"};
        for (String t : empties) {
            page("isEmpty(" + repr(t) + ")", bool(StringUtil.isEmpty(t)));
        }

        // s4 endsWithIgnoreCase
        scenario("s4_ends_with_ignore_case");
        String[][] ends = {
                {"books", "books"}, {"books", "ks"}, {"books", "KS"}, {"books", ""},
                {"", ""}, {"", "x"}, {"a", "abc"}, {"aBcDe", "CDE"}, {"中文书", "书"},
                {"abc", "abcd"}, {"a", "A"}, {null, "a"}, {"a", null},
        };
        for (String[] e : ends) {
            page("ends(" + repr(e[0]) + "," + repr(e[1]) + ")", bool(StringUtil.endsWithIgnoreCase(e[0], e[1])));
        }

        // s5 startsWithIgnoreCase
        scenario("s5_starts_with_ignore_case");
        String[][] starts = {
                {"books", "boo"}, {"books", "BOO"}, {"books", ""}, {"", ""},
                {"", "x"}, {"a", "abc"}, {"aBcDe", "abc"}, {"中文书", "中"},
                {"abc", "abcd"}, {"a", "A"}, {null, "a"}, {"a", null},
        };
        for (String[] e : starts) {
            page("starts(" + repr(e[0]) + "," + repr(e[1]) + ")", bool(StringUtil.startsWithIgnoreCase(e[0], e[1])));
        }

        // s6 defaultIfNull
        scenario("s6_default_if_null");
        page("default1(null)", repr(StringUtil.defaultIfNull(null)));
        page("default1(x)", repr(StringUtil.defaultIfNull("x")));
        page("default2(null,null)", repr(StringUtil.defaultIfNull(null, null)));
        page("default2(null,d)", repr(StringUtil.defaultIfNull(null, "d")));
        page("default2(x,d)", repr(StringUtil.defaultIfNull("x", "d")));

        // s7 equals
        scenario("s7_equals");
        page("eq(null,null)", bool(StringUtil.equals(null, null)));
        page("eq(null,empty)", bool(StringUtil.equals(null, "")));
        page("eq(a,null)", bool(StringUtil.equals("a", null)));
        page("eq(a,a)", bool(StringUtil.equals("a", "a")));
        page("eq(a,b)", bool(StringUtil.equals("a", "b")));

        // s8 toString
        scenario("s8_to_string");
        // 零参调用 `StringUtil.toString()` / `StringUtil.hashCode()` 会解析到 Object 的实例方法而编译失败
        // （varargs 与 Object 的零参方法重载决议），只能显式传空数组。
        page("toString(emptyArray)", repr(StringUtil.toString(new Object[0])));
        page("toString(k,v)", repr(StringUtil.toString("k", "v")));
        page("toString(a,1,b,null,c)", repr(StringUtil.toString("a", 1, "b", null, "c")));
        page("toString(null,null)", repr(StringUtil.toString(null, null)));
        page("toString(k,obj)", repr(StringUtil.toString("k", Integer.valueOf(7))));

        // s9 hashCode
        scenario("s9_hash_code");
        page("hash(emptyArray)", String.valueOf(StringUtil.hashCode(new String[0])));
        page("hash(a)", String.valueOf(StringUtil.hashCode("a")));
        page("hash(a,b)", String.valueOf(StringUtil.hashCode("a", "b")));
        page("hash(null)", String.valueOf(StringUtil.hashCode((String) null)));
        page("hash('中文','abc')", String.valueOf(StringUtil.hashCode("中文", "abc")));
        page("hash('')", String.valueOf(StringUtil.hashCode("")));

        // s10 substringBefore / BeforeLast
        scenario("s10_substring_before");
        String[] seps = {"a/b/c", "abc", "", "/abc", "abc/", "a/b/c/d"};
        for (String t : seps) {
            page("before(" + repr(t) + ")", repr(StringUtil.substringBefore(t, '/')));
            page("beforeLast(" + repr(t) + ")", repr(StringUtil.substringBeforeLast(t, '/')));
        }
        page("before(null)", repr(StringUtil.substringBefore(null, '/')));

        // s11 substringAfter / AfterLast
        scenario("s11_substring_after");
        for (String t : seps) {
            page("after(" + repr(t) + ")", repr(StringUtil.substringAfter(t, '/')));
            page("afterLast(" + repr(t) + ")", repr(StringUtil.substringAfterLast(t, '/')));
        }
        page("after(null)", repr(StringUtil.substringAfter(null, '/')));
        page("afterLast(null)", repr(StringUtil.substringAfterLast(null, '/')));

        // s12 formatHtml
        scenario("s12_format_html");
        String[] htmls = {
                "hello",
                "  hello  \n\nworld",
                "<img src=\"a.jpg\"/>",
                "<IMG SRC='a.jpg'>",
                "text\n<img src=\"b.png\" />\nmore",
                "\t \n  ",
                "<img src=a>",
                "a\r\nb",
                "a\rb",
                "  <img src=\"c.png\">  ",
                "<img\nsrc=\"d.png\">",
                "",
                "p1\n\np2\n\np3",
        };
        for (String h : htmls) {
            page("format(" + repr(h) + ")", repr(StringUtil.formatHtml(h)));
        }

        flush();
        byte[] bytes = ("[" + OUT + "]").getBytes(StandardCharsets.UTF_8);
        System.out.write(bytes, 0, bytes.length);
        System.out.flush();
    }
}
