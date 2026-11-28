package android.util;

/**
 * 最小替身（stub）：只覆盖 StringUtils 用到的 encodeToString(byte[], int) / decode(String, int) 与 NO_WRAP。
 * 语义按 android.util.Base64 的 NO_WRAP（无换行、标准字母表、带 '=' 填充）实现，底层走 JDK 的 java.util.Base64。
 * 与真实 Android 的差异：Android 的 decode 对空白更宽松；本切片的输入是自产的无空白 base64，
 * 因此该差异不进入 golden（README 已登记「golden 基于 stub」）。
 */
public final class Base64 {
    public static final int DEFAULT = 0;
    public static final int NO_PADDING = 1;
    public static final int NO_WRAP = 2;
    public static final int CRLF = 4;
    public static final int URL_SAFE = 8;

    private Base64() {
    }

    public static String encodeToString(byte[] input, int flags) {
        return java.util.Base64.getEncoder().encodeToString(input);
    }

    public static byte[] decode(String str, int flags) {
        return java.util.Base64.getDecoder().decode(str);
    }
}
