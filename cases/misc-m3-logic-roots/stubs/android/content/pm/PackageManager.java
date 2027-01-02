package android.content.pm;

/** 最小替身：android.content.pm.PackageManager（只承载 AppConst 用到的两个 flag 与 getPackageInfo）。 */
public class PackageManager {
    public static final int GET_ACTIVITIES = 1;
    public static final int GET_SIGNATURES = 64;

    public PackageInfo getPackageInfo(String packageName, int flags) throws NameNotFoundException {
        PackageInfo info = new PackageInfo();
        info.versionName = "1.2.3";
        info.longVersionCode = 123L;
        info.versionCode = 123;
        info.signatures = new Signature[] { new Signature(new byte[] { 0x01, 0x02 }) };
        return info;
    }

    public static class NameNotFoundException extends Exception {
    }
}
