package android.text;

/**
 * 最小替身（stub）：本切片只用 TextUtils.isEmpty(CharSequence)。
 * Android 语义：null 或长度 0 即为空。断言见 StringUtils.trim。
 */
public final class TextUtils {
    private TextUtils() {
    }

    public static boolean isEmpty(CharSequence str) {
        return str == null || str.length() == 0;
    }
}
