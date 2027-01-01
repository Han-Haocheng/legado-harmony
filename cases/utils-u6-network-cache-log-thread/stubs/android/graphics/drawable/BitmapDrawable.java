package android.graphics.drawable;

import android.graphics.Bitmap;

/** 最小替身（stub）：BitmapDrawable 持有 Bitmap（ACache.bitmap2Drawable）。 */
public class BitmapDrawable extends Drawable {
    public final Bitmap bitmap;

    public BitmapDrawable(android.content.res.Resources resources, Bitmap bitmap) {
        this.bitmap = bitmap;
        this.content = bitmap.data;
    }
}
