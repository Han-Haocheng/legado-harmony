package org.json;

import java.util.ArrayList;
import java.util.List;

/** 最小替身（stub）：org.json.JSONArray 的分量面（ACache 只调构造/toString；harness 用 put/length/get）。 */
public class JSONArray {
    private final List<Object> list = new ArrayList<>();

    public JSONArray() {
    }

    public JSONArray(String json) {
        Object parsed = JsonStub.parse(json);
        if (!(parsed instanceof List)) {
            throw new JSONException("A JSONArray text must begin with '['");
        }
        list.addAll((List<?>) parsed);
    }

    public JSONArray put(Object value) {
        list.add(value);
        return this;
    }

    public int length() {
        return list.size();
    }

    public Object get(int index) {
        return list.get(index);
    }

    @Override
    public String toString() {
        return JsonStub.stringify(list);
    }
}
