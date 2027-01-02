package android.content.pm;

/** 最小替身：android.content.pm.PackageInfo（AppConst.appInfo 读 versionName/versionCode；signatures 供签名判定路径编译）。 */
public class PackageInfo {
    public String versionName;
    public long longVersionCode;
    public int versionCode;
    public Signature[] signatures;
}
