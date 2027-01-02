package org.apache.commons.lang3.time;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * 边界替身：org.apache.commons.lang3.time.FastDateFormat。
 * 上游 AppConst 用的 3 个模式都是纯数值记号（HH:mm / yyyy/MM/dd HH:mm / yy-MM-dd-HH-mm-ss），
 * 与 JDK SimpleDateFormat 对这些记号的输出一致；使用默认时区（harness 先设为 UTC）。
 */
public class FastDateFormat {
    private final String pattern;
    private final SimpleDateFormat delegate;

    private FastDateFormat(String pattern) {
        this.pattern = pattern;
        this.delegate = new SimpleDateFormat(pattern, Locale.ROOT);
    }

    public static FastDateFormat getInstance(String pattern) {
        return new FastDateFormat(pattern);
    }

    public String getPattern() {
        return pattern;
    }

    public String format(Date date) {
        return delegate.format(date);
    }
}
