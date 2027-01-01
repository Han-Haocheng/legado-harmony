package android.graphics;

import java.io.OutputStream;

/**
 * 最小替身（stub）：Bitmap 以 PNG 字节字符串 data 承载（ACache.Utils.bitmap2Bytes → compress(PNG,100,out)）。
 * 失效范围：不是真实图像编解码；只验证字节通路与 Drawable→Bitmap→字节的调用链。
 */
public class Bitmap {
    public String data = "";

    public enum CompressFormat {
        PNG, JPEG
    }

    public enum Config {
        ARGB_8888, RGB_565
    }

    public static Bitmap createBitmap(int width, int height, Config config) {
        return new Bitmap();
    }

    public boolean compress(CompressFormat format, int quality, OutputStream out) {
        try {
            out.write(data.getBytes("UTF-8"));
            out.flush();
            return true;
        } catch (Exception e) {
            throw new RuntimeException(e);
        }
    }
}
