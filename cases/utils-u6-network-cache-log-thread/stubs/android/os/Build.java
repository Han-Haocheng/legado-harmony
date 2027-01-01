package android.os;

/** 最小替身（stub）：Build.VERSION.SDK_INT 与 Build 设备字段可写（harness 控制分支/输出）。 */
public class Build {
    public static String MANUFACTURER = "unknown";
    public static String BRAND = "unknown";
    public static String MODEL = "unknown";
    public static String RELEASE = "unknown";

    public static class VERSION {
        public static int SDK_INT = 30;
        public static String RELEASE = "unknown";
    }
}
