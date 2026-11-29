package android.util;

// [case-glue] 边界替身：android.util.Log 是平台 API，JVM 闭包内不存在。
// 上游 PackageDocumentMetadataReader 仅用 Log.e(TAG, msg) 记日志（:41/:173/:203），
// 日志内容不进 Metadata、不进 Author，故这里全部返回 0、不出任何输出。
public class Log {
    public static int e(String tag, String msg) {
        return 0;
    }

    public static int d(String tag, String msg) {
        return 0;
    }

    public static int i(String tag, String msg) {
        return 0;
    }

    public static int w(String tag, String msg) {
        return 0;
    }
}
