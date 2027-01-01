package android.content;

import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.Map;

/** 边界替身：纯 Java 内存 SharedPreferences（避免 javac 阶段引用 Kotlin 符号） */
public class InMemorySharedPreferences implements SharedPreferences {
    public final LinkedHashMap<String, Object> data = new LinkedHashMap<>();

    @Override
    public String getString(String key, String defValue) {
        if (!data.containsKey(key)) return defValue;
        Object value = data.get(key);
        return value == null ? null : String.valueOf(value);
    }

    @Override
    public int getInt(String key, int defValue) {
        Object value = data.get(key);
        return value instanceof Integer ? ((Integer) value) : defValue;
    }

    @Override
    public long getLong(String key, long defValue) {
        Object value = data.get(key);
        if (value instanceof Long) return ((Long) value);
        if (value instanceof Integer) return ((Integer) value).longValue();
        return defValue;
    }

    @Override
    public boolean getBoolean(String key, boolean defValue) {
        Object value = data.get(key);
        return value instanceof Boolean ? ((Boolean) value) : defValue;
    }

    @Override
    public boolean contains(String key) { return data.containsKey(key); }

    @Override
    public Map<String, ?> getAll() { return new LinkedHashMap<>(data); }

    @Override
    public Editor edit() {
        return new Editor() {
            private final LinkedHashMap<String, Object> pending = new LinkedHashMap<>();
            private final LinkedHashSet<String> removed = new LinkedHashSet<>();

            @Override public Editor putString(String key, String value) { pending.put(key, value); removed.remove(key); return this; }
            @Override public Editor putInt(String key, int value) { pending.put(key, value); removed.remove(key); return this; }
            @Override public Editor putLong(String key, long value) { pending.put(key, value); removed.remove(key); return this; }
            @Override public Editor putBoolean(String key, boolean value) { pending.put(key, value); removed.remove(key); return this; }
            @Override public Editor remove(String key) { pending.remove(key); removed.add(key); return this; }
            @Override public Editor clear() { pending.clear(); removed.addAll(data.keySet()); return this; }
            @Override public void apply() {
                for (String key : removed) data.remove(key);
                for (Map.Entry<String, Object> entry : pending.entrySet()) data.put(entry.getKey(), entry.getValue());
                pending.clear();
                removed.clear();
            }
            @Override public boolean commit() { apply(); return true; }
        };
    }
}