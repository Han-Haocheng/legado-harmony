package android.content;

/** 最小替身：android.content.Intent（action + String extra，覆盖 BookSourceCheckService 用到的面）。 */
public class Intent {
    private String action;
    private final java.util.Map<String, String> extras = new java.util.HashMap<>();

    public Intent() {
    }

    public Intent(String action) {
        this.action = action;
    }

    public Intent(Context context, Class<?> cls) {
        this.action = "";
    }

    public Intent setAction(String action) {
        this.action = action;
        return this;
    }

    public String getAction() {
        return action;
    }

    public Intent putExtra(String key, String value) {
        extras.put(key, value);
        return this;
    }

    public String getStringExtra(String key) {
        return extras.get(key);
    }
}
