package android.util;

import java.util.ArrayList;
import java.util.List;

/** 最小替身（stub）：android.util.Log 调用记录器（DebugLog 只用到 e/d/i/w 的四组重载）。 */
public class Log {
    public static final List<String> events = new ArrayList<>();

    public static void clear() {
        events.clear();
    }

    public static int e(String tag, String msg) {
        events.add("e|" + tag + "|" + msg);
        return 0;
    }

    public static int e(String tag, String msg, Throwable t) {
        events.add("e|" + tag + "|" + msg + "|t=" + (t != null));
        return 0;
    }

    public static int d(String tag, String msg) {
        events.add("d|" + tag + "|" + msg);
        return 0;
    }

    public static int d(String tag, String msg, Throwable t) {
        events.add("d|" + tag + "|" + msg + "|t=" + (t != null));
        return 0;
    }

    public static int i(String tag, String msg) {
        events.add("i|" + tag + "|" + msg);
        return 0;
    }

    public static int i(String tag, String msg, Throwable t) {
        events.add("i|" + tag + "|" + msg + "|t=" + (t != null));
        return 0;
    }

    public static int w(String tag, String msg) {
        events.add("w|" + tag + "|" + msg);
        return 0;
    }

    public static int w(String tag, String msg, Throwable t) {
        events.add("w|" + tag + "|" + msg + "|t=" + (t != null));
        return 0;
    }
}
