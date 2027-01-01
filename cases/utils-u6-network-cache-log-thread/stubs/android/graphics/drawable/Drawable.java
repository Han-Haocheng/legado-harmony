package android.graphics.drawable;

/** 最小替身（stub）：Drawable 以 content 字符串承载，draw(canvas) 写进绑定 Bitmap。 */
public class Drawable {
    public String content = "";
    public int intrinsicWidth = 1;
    public int intrinsicHeight = 1;
    public int opacity = android.graphics.PixelFormat.OPAQUE;

    public void setBounds(int left, int top, int right, int bottom) {
    }

    public void draw(android.graphics.Canvas canvas) {
        canvas.bitmap.data = content;
    }
}
