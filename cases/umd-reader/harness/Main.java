import java.io.ByteArrayInputStream;
import java.io.OutputStream;
import java.io.PrintStream;
import java.util.ArrayList;
import java.util.List;

import me.ag2s.umdlib.domain.UmdBook;
import me.ag2s.umdlib.tool.UmdUtils;
import me.ag2s.umdlib.umd.UmdReader;

/**
 * UMD 读方向 golden harness。
 *
 * 契约：stdout 只输出 JSON 数组 [{scenario, pages:[{text}]}]；场景与页序完全确定。
 *
 * 闭包里的 UmdReader/StreamReader/UmdChapters 会往 System.out 打调试行（"块标识:"、"总长度:" 等）。
 * 这些行是实现细节的日志，不属于 golden 契约；harness 在跑场景期间把 System.out 指到 null，
 * 场景跑完再恢复，只让最终 JSON 进 stdout。转写侧不复制这些日志（s-tier 允许「日志不同」）。
 */
public final class Main {

    public static void main(String[] args) throws Exception {
        PrintStream real = System.out;
        List<String> scenarios = new ArrayList<String>();
        System.setOut(new PrintStream(OutputStream.nullOutputStream(), true));
        try {
            for (int i = 0; i < Fixtures.NAMES.length; i++) {
                scenarios.add(renderScenario(Fixtures.NAMES[i], hexToBytes(Fixtures.HEX[i])));
            }
        } finally {
            System.setOut(real);
        }
        StringBuilder out = new StringBuilder();
        out.append("[\n");
        for (int i = 0; i < scenarios.size(); i++) {
            if (i > 0) {
                out.append(",\n");
            }
            out.append("  ").append(scenarios.get(i));
        }
        out.append("\n]\n");
        System.out.print(out.toString());
    }

    private static String renderScenario(String name, byte[] bytes) {
        List<String> pages = observe(bytes);
        StringBuilder sb = new StringBuilder();
        sb.append("{\"scenario\":").append(jsonString(name)).append(",\"pages\":[");
        for (int i = 0; i < pages.size(); i++) {
            if (i > 0) {
                sb.append(",");
            }
            sb.append("{\"text\":").append(jsonString(pages.get(i))).append("}");
        }
        sb.append("]}");
        return sb.toString();
    }

    private static List<String> observe(byte[] bytes) {
        List<String> pages = new ArrayList<String>();
        UmdReader reader = new UmdReader();
        UmdBook book;
        try {
            book = reader.read(new ByteArrayInputStream(bytes));
        } catch (Throwable error) {
            pages.add("readError|" + error.getClass().getSimpleName() + "|" + String.valueOf(error.getMessage()));
            return pages;
        }
        pages.add("header|" + book.getHeader().toString());
        pages.add("book|num=" + book.getNum()
                + "|totalContentLen=" + book.getChapters().getTotalContentLen()
                + "|contentLengths=" + joinInts(book.getChapters().contentLengths)
                + "|contentsSize=" + book.getChapters().contents.size()
                + "|titleCount=" + book.getChapters().getTitles().size());
        StringBuilder titles = new StringBuilder("titles|");
        for (int i = 0; i < book.getChapters().getTitles().size(); i++) {
            if (i > 0) {
                titles.append('\u0001');
            }
            titles.append(book.getChapters().getTitle(i));
        }
        pages.add(titles.toString());
        byte[] cover = book.getCover() == null ? null : book.getCover().getCoverData();
        pages.add("cover|" + (cover == null ? "null" : String.valueOf(cover.length))
                + "|" + (cover == null ? "null" : UmdUtils.toHex(cover)));
        pages.add("raw|" + UmdUtils.toHex(book.getChapters().contents.toByteArray()));
        for (int i = 0; i < book.getChapters().getTitles().size(); i++) {
            try {
                byte[] content = book.getChapters().getContent(i);
                pages.add("content|" + i + "|" + content.length + "|" + book.getChapters().getContentString(i));
            } catch (Throwable error) {
                pages.add("content|" + i + "|ERROR|" + error.getClass().getSimpleName());
            }
        }
        return pages;
    }

    private static String joinInts(List<Integer> values) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < values.size(); i++) {
            if (i > 0) {
                sb.append(',');
            }
            sb.append(values.get(i).intValue());
        }
        return sb.toString();
    }

    private static byte[] hexToBytes(String hex) {
        int length = hex.length() / 2;
        byte[] out = new byte[length];
        for (int i = 0; i < length; i++) {
            out[i] = (byte) Integer.parseInt(hex.substring(i * 2, i * 2 + 2), 16);
        }
        return out;
    }

    /** 最小 JSON 字符串转义：双引号、反斜杠、换行、回车、制表符，以及所有控制字符按四位十六进制转义。 */
    private static String jsonString(String value) {
        StringBuilder sb = new StringBuilder();
        sb.append('"');
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            switch (c) {
                case '"':
                    sb.append("\\\"");
                    break;
                case '\\':
                    sb.append("\\\\");
                    break;
                case '\n':
                    sb.append("\\n");
                    break;
                case '\r':
                    sb.append("\\r");
                    break;
                case '\t':
                    sb.append("\\t");
                    break;
                default:
                    if (c < 0x20) {
                        sb.append(String.format("\\u%04X", Integer.valueOf(c)));
                    } else {
                        sb.append(c);
                    }
            }
        }
        sb.append('"');
        return sb.toString();
    }

    private Main() {
    }
}
