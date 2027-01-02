package android.content;

import java.util.HashMap;
import java.util.Map;

/** 最小替身：android.content.Intent（action + int extras，getIntExtra 缺省返回 default）。 */
public class Intent {
    public static final String ACTION_TIME_TICK = "android.intent.action.TIME_TICK";
    public static final String ACTION_BATTERY_CHANGED = "android.intent.action.BATTERY_CHANGED";

    private String action;
    private final Map<String, Integer> extras = new HashMap<String, Integer>();

    public Intent() {
    }

    public Intent(String action) {
        this.action = action;
    }

    public String getAction() {
        return action;
    }

    public Intent putExtra(String name, int value) {
        extras.put(name, Integer.valueOf(value));
        return this;
    }

    public int getIntExtra(String name, int defaultValue) {
        Integer value = extras.get(name);
        return value == null ? defaultValue : value.intValue();
    }
}
