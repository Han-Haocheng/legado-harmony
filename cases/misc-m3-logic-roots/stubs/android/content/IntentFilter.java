package android.content;

import java.util.ArrayList;
import java.util.List;

/** 最小替身：android.content.IntentFilter（只记录 addAction 的动作序列）。 */
public class IntentFilter {
    public final List<String> actions = new ArrayList<String>();

    public IntentFilter addAction(String action) {
        actions.add(action);
        return this;
    }
}
