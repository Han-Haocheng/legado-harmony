package android.os;

/** 最小替身：android.os.Build。VERSION.SDK_INT 可写，供 harness 驱动 NetworkChangedListener 的 N 分支。 */
public class Build {
    public static class VERSION {
        public static int SDK_INT = 30;
    }

    public static class VERSION_CODES {
        public static final int N = 24;
        public static final int P = 28;
    }
}
