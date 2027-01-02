package android.os;

/** 最小替身：android.os.Build（AppConst.appInfo 读 VERSION.SDK_INT / VERSION_CODES.P）。 */
public class Build {
    public static class VERSION {
        public static int SDK_INT = 30;
    }

    public static class VERSION_CODES {
        public static final int P = 28;
    }
}
