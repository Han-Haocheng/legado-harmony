package android.content.pm;

/** 最小替身：android.content.pm.Signature（toByteArray 返回构造时给的字节）。 */
public class Signature {
    private final byte[] bytes;

    public Signature(byte[] bytes) {
        this.bytes = bytes;
    }

    public byte[] toByteArray() {
        return bytes;
    }
}
