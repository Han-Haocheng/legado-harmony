import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import me.ag2s.epublib.util.commons.io.ByteOrderMark;

/**
 * epub-bom 的 JVM harness：对 me.ag2s.epublib.util.commons.io.ByteOrderMark 的
 * 全部公开面（5 个常量 + UTF_BOM + 构造校验 + getCharsetName/length/get/getBytes +
 * equals + toString）用确定性输入跑一遍，输出 [{scenario, pages:[{text}]}] JSON。
 *
 * 证据边界：hashCode() 里含 getClass().hashCode()（JVM identity hash），逐次运行不同，
 * 属于不可确定性来源，故不纳入 golden（详见 README「证据边界」）。
 * 无时间戳、无随机、无绝对路径；所有输入是字面量。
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

    /** int[] 原样打印（get 返回未掩码的原值）。 */
    private static String ints(int[] values) {
        StringBuilder b = new StringBuilder("[");
        for (int i = 0; i < values.length; i++) {
            if (i > 0) {
                b.append(',');
            }
            b.append(values[i]);
        }
        return b.append(']').toString();
    }

    /** byte[] 按有符号整数打印（getBytes 的 Cast 结果）。 */
    private static String signedBytes(byte[] values) {
        StringBuilder b = new StringBuilder("[");
        for (int i = 0; i < values.length; i++) {
            if (i > 0) {
                b.append(',');
            }
            b.append((int) values[i]);
        }
        return b.append(']').toString();
    }

    private static String simple(Throwable t) {
        return t.getClass().getSimpleName();
    }

    private static String msg(RuntimeException e) {
        return e.getMessage() == null ? "<null>" : e.getMessage();
    }

    /** 构造器结果：成功记 name/len/bytes，失败记异常简单类名 + message。 */
    private static void ctor(String label, String charsetName, int... bytes) {
        try {
            ByteOrderMark bom = new ByteOrderMark(charsetName, bytes);
            page(label, "ok name=" + bom.getCharsetName() + " len=" + bom.length()
                    + " bytes=" + signedBytes(bom.getBytes()));
        } catch (RuntimeException e) {
            page(label, "throws " + simple(e) + ": " + msg(e));
        }
    }

    private static void dump(String name, ByteOrderMark bom) {
        page(name + ".charsetName", bom.getCharsetName());
        page(name + ".length", String.valueOf(bom.length()));
        for (int i = 0; i < bom.length(); i++) {
            page(name + ".get(" + i + ")", String.valueOf(bom.get(i)));
        }
        page(name + ".getBytes", signedBytes(bom.getBytes()));
    }

    private static void eq(String label, ByteOrderMark a, ByteOrderMark b) {
        page(label, bool(a.equals(b)));
    }

    private static void getOutOfBand(String label, ByteOrderMark bom, int pos) {
        try {
            page(label, "ok " + bom.get(pos));
        } catch (RuntimeException e) {
            page(label, "throws " + simple(e));
        }
    }

    private static boolean isPrefix(ByteOrderMark a, ByteOrderMark b) {
        if (a.length() > b.length()) {
            return false;
        }
        for (int i = 0; i < a.length(); i++) {
            if (a.get(i) != b.get(i)) {
                return false;
            }
        }
        return true;
    }

    public static void main(String[] args) {
        ByteOrderMark[] all = {
                ByteOrderMark.UTF_8, ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_16LE,
                ByteOrderMark.UTF_32BE, ByteOrderMark.UTF_32LE,
        };
        String[] names = {"UTF_8", "UTF_16BE", "UTF_16LE", "UTF_32BE", "UTF_32LE"};

        // s1 常量表：名字/长度/逐字节原值/getBytes 有符号值
        scenario("s1_bom_constants");
        for (int i = 0; i < all.length; i++) {
            dump(names[i], all[i]);
        }

        // s2 UTF_BOM 字符常量
        scenario("s2_utf_bom_char");
        page("UTF_BOM.codePoint", String.valueOf((int) ByteOrderMark.UTF_BOM));
        page("UTF_BOM.hex", "0x" + Integer.toHexString(ByteOrderMark.UTF_BOM).toUpperCase(Locale.ROOT));

        // s3 构造校验：空名/空 bytes/正常
        scenario("s3_ctor_validation");
        ctor("new('',[0x41])", "", 0x41);
        ctor("new(null,[0x41])", null, 0x41);
        ctor("new(null,[])", null);
        ctor("new('X',[])", "X");
        ctor("new('X',[0x41])", "X", 0x41);
        ctor("new('UTF-32BE',[0,0,0xFE,0xFF])", "UTF-32BE", 0x00, 0x00, 0xFE, 0xFF);

        // s4 equals 矩阵：命中/不命中、大小端混淆、前缀截断、非 BOM 对象
        scenario("s4_equals_matrix");
        eq("UTF_8.eq(UTF_8)", ByteOrderMark.UTF_8, ByteOrderMark.UTF_8);
        eq("UTF_8.eq(new('UTF-8',EF,BB,BF))", ByteOrderMark.UTF_8,
                new ByteOrderMark("UTF-8", 0xEF, 0xBB, 0xBF));
        eq("UTF_8.eq(new('X',EF,BB,BF))", ByteOrderMark.UTF_8, new ByteOrderMark("X", 0xEF, 0xBB, 0xBF));
        eq("UTF_8.eq(new('UTF-8',EF,BB))", ByteOrderMark.UTF_8, new ByteOrderMark("UTF-8", 0xEF, 0xBB));
        eq("UTF_16BE.eq(UTF_16LE)", ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_16LE);
        eq("UTF_16LE.eq(UTF_16BE)", ByteOrderMark.UTF_16LE, ByteOrderMark.UTF_16BE);
        eq("UTF_16BE.eq(UTF_32BE)", ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_32BE);
        eq("UTF_16LE.eq(UTF_32LE)", ByteOrderMark.UTF_16LE, ByteOrderMark.UTF_32LE);
        eq("UTF_32BE.eq(UTF_32LE)", ByteOrderMark.UTF_32BE, ByteOrderMark.UTF_32LE);
        eq("new('P',FF,FE).eq(UTF_16LE)", new ByteOrderMark("P", 0xFF, 0xFE), ByteOrderMark.UTF_16LE);
        eq("new('P',0,0).eq(UTF_32BE)", new ByteOrderMark("P", 0x00, 0x00), ByteOrderMark.UTF_32BE);
        page("UTF_8.eq(null)", bool(ByteOrderMark.UTF_8.equals(null)));
        page("UTF_8.eq(String x)", bool(ByteOrderMark.UTF_8.equals("x")));
        page("UTF_8.eq(Integer 7)", bool(ByteOrderMark.UTF_8.equals(Integer.valueOf(7))));
        eq("Y.eq(UTF_8) same bytes", new ByteOrderMark("Y", 0xEF, 0xBB, 0xBF), ByteOrderMark.UTF_8);

        // s5 toString
        scenario("s5_to_string");
        for (int i = 0; i < all.length; i++) {
            page(names[i] + ".toString", all[i].toString());
        }
        page("new('X',[0x00]).toString", new ByteOrderMark("X", 0x00).toString());
        page("new('N',[-1]).toString", new ByteOrderMark("N", -1).toString());
        page("new('N',[0x1FF]).toString", new ByteOrderMark("N", 0x1FF).toString());
        page("new('N',[0x0A,0xBC]).toString", new ByteOrderMark("N", 0x0A, 0xBC).toString());

        // s6 拷贝语义：入参拷贝、getBytes 返回拷贝
        scenario("s6_copy_semantics");
        int[] src = {0x41};
        ByteOrderMark copyBom = new ByteOrderMark("A", src);
        page("after_ctor.get(0)", String.valueOf(copyBom.get(0)));
        src[0] = 0x42;
        page("input_after_mutate", String.valueOf(src[0]));
        page("bom_after_input_mutate.get(0)", String.valueOf(copyBom.get(0)));
        byte[] returned = copyBom.getBytes();
        returned[0] = 0x7F;
        page("bom_after_returned_mutate.get(0)", String.valueOf(copyBom.get(0)));
        page("returned_after_mutate", String.valueOf(returned[0]));

        // s7 掩码与符号：get 返回原 int，getBytes/toString 掩 0xFF
        scenario("s7_byte_masking");
        ByteOrderMark wide = new ByteOrderMark("W", 0x1FF, -1, 0x100, 0xFF, 0x00);
        page("W.length", String.valueOf(wide.length()));
        for (int i = 0; i < wide.length(); i++) {
            page("W.get(" + i + ")", String.valueOf(wide.get(i)));
        }
        page("W.getBytes", signedBytes(wide.getBytes()));
        page("W.toString", wide.toString());
        page("W.rawInts", ints(new int[]{wide.get(0), wide.get(1)}));

        // s8 get 越界
        scenario("s8_get_out_of_bounds");
        getOutOfBand("UTF_8.get(3)", ByteOrderMark.UTF_8, 3);
        getOutOfBand("UTF_8.get(-1)", ByteOrderMark.UTF_8, -1);
        getOutOfBand("UTF_16BE.get(2)", ByteOrderMark.UTF_16BE, 2);
        getOutOfBand("new('X',[0x41]).get(1)", new ByteOrderMark("X", 0x41), 1);

        // s9 前缀碰撞：短 BOM 是否为长 BOM 的字节前缀（BOM 探测的真实歧义面）
        scenario("s9_prefix_collision");
        for (int i = 0; i < all.length; i++) {
            for (int j = 0; j < all.length; j++) {
                if (i != j) {
                    page("prefix(" + names[i] + "," + names[j] + ")", bool(isPrefix(all[i], all[j])));
                }
            }
        }

        // s10 getBytes 往返：有符号 byte 回灌构造器后 equals 不再成立
        scenario("s10_bytes_roundtrip");
        for (int i = 0; i < all.length; i++) {
            byte[] raw = all[i].getBytes();
            int[] asInt = new int[raw.length];
            for (int k = 0; k < raw.length; k++) {
                asInt[k] = raw[k];
            }
            ByteOrderMark back = new ByteOrderMark(all[i].getCharsetName(), asInt);
            page(names[i] + ".roundtrip.get(0)", String.valueOf(back.get(0)));
            page(names[i] + ".roundtrip.equals", bool(back.equals(all[i])));
            page(names[i] + ".roundtrip.toString", back.toString());
        }

        flush();
        byte[] bytes = ("[" + OUT + "]").getBytes(java.nio.charset.StandardCharsets.UTF_8);
        System.out.write(bytes, 0, bytes.length);
        System.out.flush();
    }
}
