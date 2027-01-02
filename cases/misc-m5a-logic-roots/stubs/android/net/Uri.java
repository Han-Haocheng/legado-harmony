package android.net;

/** 最小替身：android.net.Uri（只承载字符串形式；BaseRuleViewModel 用它做 Uri 类型与 openOutputStream 键）。 */
public class Uri {
    private final String text;

    public Uri(String text) {
        this.text = text;
    }

    @Override
    public String toString() {
        return text;
    }
}
