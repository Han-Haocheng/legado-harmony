package android.graphics;

/** 最小替身（stub）：decodeByteArray 把字节按 UTF-8 装回 Bitmap.data；空数组返回 null。 */
public class BitmapFactory {
    public static Bitmap decodeByteArray(byte[] data, int offset, int length) {
        if (length <= 0) {
            return null;
        }
        Bitmap bitmap = new Bitmap();
        try {
            bitmap.data = new String(data, offset, length, "UTF-8");
        } catch (Exception e) {
            throw new RuntimeException(e);
        }
        return bitmap;
    }
}
