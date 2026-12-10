package android.util;

/**
 * 边界替身：只覆盖 Resources.getByHref 的 data-URI 分支用到的 decode(String, int) 与 DEFAULT。
 * 语义按 android.util.Base64.DEFAULT（标准字母表、带 '=' 填充）；JDK decode 不接受换行空白，
 * 本切片输入是无空白 base64 字面量，差异不进入 golden（README「边界替身」已登记）。
 */
public final class Base64 {
    public static final int DEFAULT = 0;
    public static final int NO_PADDING = 1;
    public static final int NO_WRAP = 2;
    public static final int CRLF = 4;
    public static final int URL_SAFE = 8;

    private Base64() {
    }

    public static byte[] decode(String str, int flags) {
        return java.util.Base64.getDecoder().decode(str);
    }
}
