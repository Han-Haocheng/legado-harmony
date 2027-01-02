package android.provider;

import android.content.ContentResolver;

/** 最小替身：android.provider.Settings（System.getString 返回 null，AppConst.androidId 回落 "null"）。 */
public class Settings {
    public static class System {
        public static String getString(ContentResolver resolver, String name) {
            return null;
        }
    }

    public static class Secure {
        public static final String ANDROID_ID = "android_id";
    }
}
