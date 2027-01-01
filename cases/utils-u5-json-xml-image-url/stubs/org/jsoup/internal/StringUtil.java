package org.jsoup.internal;

/** 边界替身：org.jsoup.internal.StringUtil（borrow/releaseBuilder + appendNormalisedWhitespace）。 */
public final class StringUtil {
    private StringUtil() {
    }

    public static StringBuilder borrowBuilder() {
        return new StringBuilder();
    }

    public static String releaseBuilder(StringBuilder sb) {
        String text = sb.toString();
        sb.setLength(0);
        return text;
    }

    private static boolean isActuallyWhitespace(int c) {
        return c == ' ' || c == '\t' || c == '\n' || c == '\f' || c == '\r' || c == 160;
    }

    private static boolean isInvisibleChar(int c) {
        return c == 8203 || c == 173;
    }

    public static void appendNormalisedWhitespace(StringBuilder accum, String string, boolean stripLeading) {
        boolean lastWasWhite = false;
        boolean reachedNonWhite = false;
        int len = string.length();
        int i = 0;
        while (i < len) {
            int c = string.codePointAt(i);
            int width = Character.charCount(c);
            if (isActuallyWhitespace(c)) {
                if ((stripLeading && !reachedNonWhite) || lastWasWhite) {
                    i += width;
                    continue;
                }
                accum.append(' ');
                lastWasWhite = true;
            } else if (!isInvisibleChar(c)) {
                accum.appendCodePoint(c);
                lastWasWhite = false;
                reachedNonWhite = true;
            }
            i += width;
        }
    }
}
