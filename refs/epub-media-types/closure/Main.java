import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

import me.ag2s.epublib.domain.MediaType;
import me.ag2s.epublib.domain.MediaTypes;
import me.ag2s.epublib.util.StringUtil;

/**
 * epub-media-types 的 JVM harness：对 me.ag2s.epublib.domain.MediaTypes / MediaType 的每个公开入口
 * 用确定性输入跑一遍，输出 [{scenario, pages:[{text}]}] JSON。
 * 无时间戳、无随机、无绝对路径、无 identityHashCode；所有输入是字面量，表的完整性用逐项枚举断言。
 * JSON 转义用字符码构造（0x22 / 0x5c），避免源码里出现多层反斜杠。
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

    private static void scenario(String name) {
        flush();
        current = name;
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

    private static String esc(String s) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case 0x22:
                    b.append((char) 0x5c).append((char) 0x22);
                    break;
                case 0x5c:
                    b.append((char) 0x5c).append((char) 0x5c);
                    break;
                case 0x0a:
                    b.append((char) 0x5c).append('n');
                    break;
                case 0x0d:
                    b.append((char) 0x5c).append('r');
                    break;
                case 0x09:
                    b.append((char) 0x5c).append('t');
                    break;
                default:
                    if (c < 0x20) {
                        b.append(String.format((char) 0x5c + "u%04x", (int) c));
                    } else {
                        b.append(c);
                    }
            }
        }
        return b.toString();
    }

    /** 扩展名集合按迭代序展开：'.htm|.html|.xhtml'；空扩展名输出空串。 */
    private static String exts(MediaType mediaType) {
        StringBuilder b = new StringBuilder();
        for (String extension : mediaType.getExtensions()) {
            if (b.length() > 0) {
                b.append('|');
            }
            b.append(repr(extension));
        }
        return b.toString();
    }

    private static String nameOf(MediaType mediaType) {
        return mediaType == null ? "<null>" : repr(mediaType.getName());
    }

    /** 逐项枚举用：第 i 个常量按上游 mediaTypes 数组顺序给出，用来断言数组正好是这 20 个常量。 */
    private static MediaType constFor(int index) {
        switch (index) {
            case 0: return MediaTypes.XHTML;
            case 1: return MediaTypes.EPUB;
            case 2: return MediaTypes.JPG;
            case 3: return MediaTypes.PNG;
            case 4: return MediaTypes.GIF;
            case 5: return MediaTypes.WEBP;
            case 6: return MediaTypes.CSS;
            case 7: return MediaTypes.SVG;
            case 8: return MediaTypes.TTF;
            case 9: return MediaTypes.NCX;
            case 10: return MediaTypes.XPGT;
            case 11: return MediaTypes.OPENTYPE;
            case 12: return MediaTypes.WOFF;
            case 13: return MediaTypes.SMIL;
            case 14: return MediaTypes.PLS;
            case 15: return MediaTypes.JAVASCRIPT;
            case 16: return MediaTypes.MP3;
            case 17: return MediaTypes.MP4;
            case 18: return MediaTypes.OGG;
            case 19: return MediaTypes.UNKNOWN;
            default: return null;
        }
    }

    public static void main(String[] args) {
        MediaType[] table = MediaTypes.mediaTypes;

        // s1 表注册表逐项枚举（20 项）：name / defaultExtension / extensions 顺序 + 数组项就是该常量 +
        // LinkedHashMap 插入序必须等于数组序（byName.order 里再断言 value 同一性）。
        scenario("s1_table_registry");
        page("table.length", String.valueOf(table.length));
        page("byName.size", String.valueOf(MediaTypes.mediaTypesByName.size()));
        for (int i = 0; i < table.length; i++) {
            MediaType mediaType = table[i];
            page("types[" + i + "]", nameOf(mediaType)
                    + "|default=" + repr(mediaType.getDefaultExtension())
                    + "|exts=" + exts(mediaType)
                    + "|isConst=" + bool(mediaType == constFor(i)));
        }
        int ordered = 0;
        for (String key : MediaTypes.mediaTypesByName.keySet()) {
            page("byName.order[" + ordered + "]", repr(key)
                    + "|sameValue=" + bool(MediaTypes.mediaTypesByName.get(key) == table[ordered]));
            ordered++;
        }
        page("byName.order.count", String.valueOf(ordered));

        // s2 正查：逐个「类型 x 扩展名」对（共 25 对）建文件名再查，断言命中同一实例。
        scenario("s2_determine_by_extension");
        int pairs = 0;
        for (MediaType mediaType : table) {
            for (String extension : mediaType.getExtensions()) {
                String filename = "book" + extension;
                MediaType got = MediaTypes.determineMediaType(filename);
                page("determine(" + filename + ")", nameOf(got)
                        + "|expected=" + nameOf(mediaType)
                        + "|same=" + bool(got == mediaType));
                pairs++;
            }
        }
        page("determine.pairs", String.valueOf(pairs));

        // s3 反查：20 个 name 逐个查回同一实例；再打未知 / 大小写 / 带参数 / 前后空格。
        scenario("s3_by_name_reverse");
        for (MediaType mediaType : table) {
            String name = mediaType.getName();
            MediaType got = MediaTypes.getMediaTypeByName(name);
            page("byName(" + repr(name) + ")", nameOf(got) + "|same=" + bool(got == mediaType));
        }
        String[] unknownNames = {
                null, "", "text/plain", "APPLICATION/EPUB+ZIP", " text/css", "text/css ",
                "application/xhtml+xml;charset=utf-8",
        };
        for (String name : unknownNames) {
            page("byName(unknown:" + repr(name) + ")", nameOf(MediaTypes.getMediaTypeByName(name)));
        }

        // s4 大小写 / 点号前缀 / 目录前缀 / 后缀边界
        scenario("s4_case_and_dot_prefix");
        String[] caseNames = {
                "BOOK.HTML", "book.Html", "a.JPEG", "x.PNG", "b.Gif", "c.WEBP", "d.CSS", "e.SVG",
                "f.TTF", "g.NCX", "h.XPGT", "i.OTF", "j.WOFF", "k.SMIL", "l.PLS", "m.JS",
                "n.MP3", "o.MP4", "p.OGG", "q.EPUB", "书.HTML", "书.Htm",
                ".jpg", ".JPG", ".xhtml", "XHTML", "html", "htm",
                "dir/sub/book.html", "a.b.c.xhtml", "book.JpEg", "book.HTM",
        };
        for (String filename : caseNames) {
            page("determine(" + filename + ")", nameOf(MediaTypes.determineMediaType(filename)));
        }

        // s5 未知扩展名 / 无扩展名：全部应落到 UNKNOWN（扩展名为 "" 的上游事实），并打印 isUnknown。
        scenario("s5_unknown_and_no_extension");
        String[] oddNames = {
                "a.txt", "a.zip", "a.md", "a.htmlx", "a.htmx", "book", "book.", "BOOK.",
                "a.jpg.png", "a.png.jpg", "a.xhtml5", "a.js2", "", "   ", ".", "..",
                "a.b", "a.htm ", "  a.htm", "a/htm", "a\\htm", "no_ext_no_dot",
        };
        for (String filename : oddNames) {
            MediaType got = MediaTypes.determineMediaType(filename);
            page("determine(" + repr(filename) + ")", nameOf(got) + "|isUnknown=" + bool(got == MediaTypes.UNKNOWN));
        }

        // s6 同名多扩展名：同一类型的多个扩展名映射到同一实例 + 构造器形态
        scenario("s6_multi_extension_same_type");
        String[] xhtmlExtensions = {".htm", ".html", ".xhtml"};
        for (String extension : xhtmlExtensions) {
            page("xhtml(" + extension + ")", nameOf(MediaTypes.determineMediaType("chapter" + extension))
                    + "|isXHTML=" + bool(MediaTypes.determineMediaType("chapter" + extension) == MediaTypes.XHTML));
        }
        String[] jpgExtensions = {".jpg", ".jpeg"};
        for (String extension : jpgExtensions) {
            page("jpg(" + extension + ")", nameOf(MediaTypes.determineMediaType("plate" + extension))
                    + "|isJPG=" + bool(MediaTypes.determineMediaType("plate" + extension) == MediaTypes.JPG));
        }
        page("xhtml.exts", exts(MediaTypes.XHTML));
        page("xhtml.extCount", String.valueOf(MediaTypes.XHTML.getExtensions().size()));
        page("xhtml.default", repr(MediaTypes.XHTML.getDefaultExtension()));
        page("xhtml.defaultInExts", bool(MediaTypes.XHTML.getExtensions().contains(MediaTypes.XHTML.getDefaultExtension())));
        page("jpg.exts", exts(MediaTypes.JPG));
        page("jpg.extCount", String.valueOf(MediaTypes.JPG.getExtensions().size()));
        page("jpg.default", repr(MediaTypes.JPG.getDefaultExtension()));
        page("jpg.defaultInExts", bool(MediaTypes.JPG.getExtensions().contains(MediaTypes.JPG.getDefaultExtension())));
        page("css.exts", exts(MediaTypes.CSS));
        page("css.extCount", String.valueOf(MediaTypes.CSS.getExtensions().size()));
        MediaType ctor2 = new MediaType("text/x-ctor2", ".ctor2");
        page("ctor2.exts", exts(ctor2));
        page("ctor2.extCount", String.valueOf(ctor2.getExtensions().size()));
        page("ctor2.default", repr(ctor2.getDefaultExtension()));
        MediaType ctor3 = new MediaType("text/x-ctor3", ".c3a", new String[]{".c3a", ".c3b", ".c3c"});
        page("ctor3.exts", exts(ctor3));
        page("ctor3.extCount", String.valueOf(ctor3.getExtensions().size()));
        page("ctor3.default", repr(ctor3.getDefaultExtension()));
        page("ctor3.notInTable", nameOf(MediaTypes.determineMediaType("a.c3b")));

        // s7 空串 / null 边界 + 支撑判定 endsWithIgnoreCase 的原始行为（suffix 先判空）
        scenario("s7_empty_null_primitives");
        page("determine(null)", nameOf(MediaTypes.determineMediaType(null))
                + "|isUnknown=" + bool(MediaTypes.determineMediaType(null) == MediaTypes.UNKNOWN));
        page("determine(empty)", nameOf(MediaTypes.determineMediaType(""))
                + "|isUnknown=" + bool(MediaTypes.determineMediaType("") == MediaTypes.UNKNOWN));
        page("byName(null)", nameOf(MediaTypes.getMediaTypeByName(null)));
        page("byName(empty)", nameOf(MediaTypes.getMediaTypeByName("")));
        Object[][] primitiveInputs = {
                {null, ""}, {"", ""}, {null, ".a"}, {"", "x"}, {"a", ""}, {"a", null},
                {"A", "a"}, {"a", "A"}, {"a.b", ".B"}, {".htm", ".htm"}, {"htm", ".htm"},
                {"book.html", "html"}, {"book.html", ".html"}, {"book.htm", ".html"},
        };
        for (Object[] input : primitiveInputs) {
            String source = (String) input[0];
            String suffix = (String) input[1];
            page("endsWith(" + repr(source) + "," + repr(suffix) + ")",
                    bool(StringUtil.endsWithIgnoreCase(source, suffix)));
        }

        // s8 共轭判定：20 项逐个过 isBitmapImage / isImage + null + 同名不同实例
        scenario("s8_image_predicates");
        for (MediaType mediaType : table) {
            page("isBitmap(" + nameOf(mediaType) + ")", bool(MediaTypes.isBitmapImage(mediaType)));
            page("isImage(" + nameOf(mediaType) + ")", bool(MediaTypes.isImage(mediaType)));
        }
        page("isBitmap(null)", bool(MediaTypes.isBitmapImage(null)));
        page("isImage(null)", bool(MediaTypes.isImage(null)));
        MediaType lookalike = new MediaType("image/jpeg", ".jpg");
        page("isBitmap(lookalike)", bool(MediaTypes.isBitmapImage(lookalike)));
        page("isImage(lookalike)", bool(MediaTypes.isImage(lookalike)));

        // s9 值对象：getName / getDefaultExtension / getExtensions / hashCode / toString 逐项 + equals 语义
        scenario("s9_value_object");
        for (int i = 0; i < table.length; i++) {
            MediaType mediaType = table[i];
            String name = mediaType.getName();
            page("getName[" + i + "]", repr(mediaType.getName()));
            page("getDefault[" + i + "]", repr(mediaType.getDefaultExtension()));
            page("getExtensions[" + i + "]", exts(mediaType));
            page("hash[" + i + "]", String.valueOf(mediaType.hashCode()));
            page("hashEqName[" + i + "]", bool(mediaType.hashCode() == (name == null ? 0 : name.hashCode())));
            page("toString[" + i + "]", repr(mediaType.toString()));
        }
        MediaType xhtml = MediaTypes.XHTML;
        page("eq(same)", bool(xhtml.equals(xhtml)));
        page("eq(copySameName)", bool(xhtml.equals(new MediaType("application/xhtml+xml", ".x", new String[]{".x"}))));
        page("eq(diffName)", bool(xhtml.equals(MediaTypes.EPUB)));
        page("eq(null)", bool(xhtml.equals(null)));
        page("eq(string)", bool(xhtml.equals("application/xhtml+xml")));
        MediaType nullName = new MediaType(null, ".n");
        page("nullName.hash", String.valueOf(nullName.hashCode()));
        page("nullName.default", repr(nullName.getDefaultExtension()));
        page("nullName.exts", exts(nullName));
        page("nullName.getName", repr(nullName.getName()));
        page("nullName.toString", repr(nullName.toString()));
        try {
            page("nullName.equals", bool(nullName.equals(xhtml)));
        } catch (RuntimeException e) {
            page("nullName.equals", "throws:" + e.getClass().getSimpleName());
        }
        MediaType chinese = new MediaType("中文/类型", ".cn");
        page("cn.hash", String.valueOf(chinese.hashCode()));
        page("cn.toString", repr(chinese.toString()));
        page("cn.eqSameName", bool(chinese.equals(new MediaType("中文/类型", ".other"))));
        List<String> shared = new ArrayList<>(Arrays.asList(".s1"));
        MediaType byCollection = new MediaType("text/x-coll", ".s1", shared);
        page("coll.exts", exts(byCollection));
        page("coll.sameRef", bool(byCollection.getExtensions() == shared));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
