package android.content;

import android.content.pm.PackageManager;

/** 最小替身：android.content.Context。记录 registerReceiver/unregisterReceiver 调用供 harness 读数。 */
public class Context {
    public int registerReceiverCount = 0;
    public int unregisterReceiverCount = 0;
    public BroadcastReceiver lastReceiver = null;
    public IntentFilter lastFilter = null;

    public Intent registerReceiver(BroadcastReceiver receiver, IntentFilter filter) {
        registerReceiverCount++;
        lastReceiver = receiver;
        lastFilter = filter;
        return null;
    }

    public void unregisterReceiver(BroadcastReceiver receiver) {
        unregisterReceiverCount++;
    }

    /** 上游 appCtx.getString(R.string.no_books_dir)：返回上游 values/strings.xml:1572 的默认英文串（忽略 id）。 */
    public String getString(int resId) {
        return "There is no book save location set!";
    }

    public ContentResolver getContentResolver() {
        return new ContentResolver();
    }

    public PackageManager getPackageManager() {
        return new PackageManager();
    }

    public String getPackageName() {
        return "io.legato.kazusa";
    }
}
