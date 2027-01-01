package android.content;

import java.io.File;

/** 最小替身（stub）：Context.externalCacheDir 可写（LogUtils.init 只读它）。 */
public class Context {
    public File externalCacheDir = null;

    public File getExternalCacheDir() {
        return externalCacheDir;
    }
}
