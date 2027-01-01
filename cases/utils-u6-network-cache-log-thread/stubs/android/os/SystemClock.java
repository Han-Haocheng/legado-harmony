package android.os;

/** 最小替身（stub）：虚拟单调时钟（Debounce/Handler 共用）。 */
public class SystemClock {
    public static long now = 1000L;

    public static long uptimeMillis() {
        return now;
    }
}
