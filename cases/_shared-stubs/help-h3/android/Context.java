package android.content;

import java.io.File;

/** 边界替身：android.content.Context（Java 类，保留 MODE_PRIVATE 静态字段，Kotlin 才能 import android.content.Context.MODE_PRIVATE） */
public class Context {
    public static final int MODE_PRIVATE = 0;

    public File getFilesDir() { return new File("."); }

    public Object getResources() { return new Object(); }

    public SharedPreferences getSharedPreferences(String name, int mode) { return new InMemorySharedPreferences(); }

    public File getExternalFilesDir(String type) { return null; }
}