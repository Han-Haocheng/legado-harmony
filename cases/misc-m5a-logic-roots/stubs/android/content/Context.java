package android.content;

import android.content.pm.PackageManager;

/** 最小替身：android.content.Context（AppConst 的 packageManager/contentResolver + 服务启动投递）。 */
public class Context {
    private final ContentResolver resolver = new ContentResolver();

    public ContentResolver getContentResolver() {
        return resolver;
    }

    public PackageManager getPackageManager() {
        return new PackageManager();
    }

    public String getPackageName() {
        return "io.legato.kazusa";
    }

    public String getString(int id, Object... args) {
        return probe.Probe.getString(id, args);
    }

    public void startForegroundService(Intent intent) {
        probe.Probe.record("context.startForegroundService:" + intent.getAction());
    }

    public void startService(Intent intent) {
        probe.Probe.record("context.startService:" + intent.getAction());
    }
}
