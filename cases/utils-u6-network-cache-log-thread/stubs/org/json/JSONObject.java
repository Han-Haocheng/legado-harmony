package org.json;

import java.util.LinkedHashMap;
import java.util.Map;

/** 最小替身（stub）：org.json.JSONObject 的分量面（ACache 只调构造/toString；harness 用 put/getInt）。 */
public class JSONObject {
    private final Map<String, Object> map = new LinkedHashMap<>();

    public JSONObject() {
    }

    @SuppressWarnings("unchecked")
    public JSONObject(String json) {
        Object parsed = JsonStub.parse(json);
        if (!(parsed instanceof Map)) {
            throw new JSONException("A JSONObject text must begin with '{'");
        }
        map.putAll((Map<String, Object>) parsed);
    }

    public JSONObject put(String key, Object value) {
        map.put(key, value);
        return this;
    }

    public Object get(String key) {
        return map.get(key);
    }

    public int getInt(String key) {
        Object v = map.get(key);
        if (v instanceof Number) {
            return ((Number) v).intValue();
        }
        if (v instanceof String) {
            return Integer.parseInt((String) v);
        }
        throw new JSONException("not int: " + key);
    }

    public String getString(String key) {
        Object v = map.get(key);
        if (v instanceof String) {
            return (String) v;
        }
        throw new JSONException("not string: " + key);
    }

    public boolean has(String key) {
        return map.containsKey(key);
    }

    @Override
    public String toString() {
        return JsonStub.stringify(map);
    }
}
