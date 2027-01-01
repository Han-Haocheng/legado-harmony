package com.jayway.jsonpath;

import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonNull;
import com.google.gson.JsonPrimitive;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 边界替身：ReadContext（Jayway 最小路径子集 $ / $.a.b / $['k'] / $[n] + read 类型映射 + jsonString）。
 * 行为按真实 json-path 3.0.0 探针对齐：缺失/null → null；String 读取标量转文本、对象/数组 → null；
 * Integer/Long 读取数字截断、数字字符串解析、非法字符串抛 MappingException；Boolean 仅布尔可读。
 */
public class ReadContext {
    private final JsonElement root;
    private final boolean suppress;

    ReadContext(JsonElement root, Configuration configuration) {
        this.root = root;
        this.suppress = configuration.hasOption(Option.SUPPRESS_EXCEPTIONS);
    }

    private IllegalStateException invalid(String message) {
        return new IllegalStateException(message);
    }

    private JsonElement resolve(String path) {
        if (path == null || path.isEmpty() || path.charAt(0) != '$') {
            if (suppress) return null;
            throw invalid("InvalidPathException: " + path);
        }
        JsonElement cur = root;
        int i = 1;
        while (i < path.length()) {
            if (cur == null || cur.isJsonNull()) return null;
            char c = path.charAt(i);
            if (c == '.') {
                i++;
                int start = i;
                while (i < path.length() && path.charAt(i) != '.' && path.charAt(i) != '[') i++;
                String key = path.substring(start, i);
                if (key.isEmpty()) {
                    if (suppress) return null;
                    throw invalid("InvalidPathException: " + path);
                }
                if (!cur.isJsonObject()) {
                    if (suppress) return null;
                    throw invalid("InvalidPathException: not an object");
                }
                cur = cur.getAsJsonObject().get(key);
            } else if (c == '[') {
                int close = path.indexOf(']', i);
                if (close < 0) {
                    if (suppress) return null;
                    throw invalid("InvalidPathException: " + path);
                }
                String inner = path.substring(i + 1, close);
                i = close + 1;
                if ((inner.startsWith("'") && inner.endsWith("'")) || (inner.startsWith("\"") && inner.endsWith("\""))) {
                    String key = inner.substring(1, inner.length() - 1);
                    if (!cur.isJsonObject()) {
                        if (suppress) return null;
                        throw invalid("InvalidPathException: not an object");
                    }
                    cur = cur.getAsJsonObject().get(key);
                } else {
                    int idx;
                    try {
                        idx = Integer.parseInt(inner);
                    } catch (NumberFormatException error) {
                        if (suppress) return null;
                        throw invalid("InvalidPathException: " + path);
                    }
                    if (!cur.isJsonArray()) {
                        if (suppress) return null;
                        throw invalid("InvalidPathException: not an array");
                    }
                    JsonArray arr = cur.getAsJsonArray();
                    cur = (idx >= 0 && idx < arr.size()) ? arr.get(idx) : null;
                }
            } else {
                if (suppress) return null;
                throw invalid("InvalidPathException: " + path);
            }
        }
        return cur;
    }

    /** 边界替身：Jayway ReadContext.read(String path)（根/子路径 → Java Map/List/标量）。 */
    @SuppressWarnings("unchecked")
    public <T> T read(String path) {
        JsonElement value = resolve(path);
        return (T) toJava(value);
    }

    private static Object toJava(JsonElement value) {
        if (value == null || value.isJsonNull()) return null;
        if (value.isJsonArray()) {
            List<Object> list = new ArrayList<Object>();
            JsonArray arr = value.getAsJsonArray();
            for (int i = 0; i < arr.size(); i++) list.add(toJava(arr.get(i)));
            return list;
        }
        if (value.isJsonObject()) {
            Map<String, Object> map = new LinkedHashMap<String, Object>();
            for (Map.Entry<String, JsonElement> entry : value.getAsJsonObject().entrySet()) {
                map.put(entry.getKey(), toJava(entry.getValue()));
            }
            return map;
        }
        JsonPrimitive primitive = value.getAsJsonPrimitive();
        if (primitive.isBoolean()) return Boolean.valueOf(primitive.getAsBoolean());
        if (primitive.isNumber()) return primitive.getAsNumber();
        return primitive.getAsString();
    }

    @SuppressWarnings("unchecked")
    public <T> T read(String path, Class<T> type) {
        JsonElement value = resolve(path);
        if (value == null || value.isJsonNull()) return null;
        if (type == String.class) {
            if (value.isJsonPrimitive()) return (T) value.getAsString();
            return null;
        }
        if (type == Boolean.class || type == boolean.class) {
            if (value.isJsonPrimitive() && value.getAsJsonPrimitive().isBoolean()) {
                return (T) Boolean.valueOf(value.getAsBoolean());
            }
            throw new IllegalStateException("MappingException: can not map " + value + " to Boolean");
        }
        if (type == Integer.class || type == int.class) {
            if (value.isJsonPrimitive()) {
                JsonPrimitive primitive = value.getAsJsonPrimitive();
                if (primitive.isNumber()) return (T) Integer.valueOf((int) primitive.getAsNumber().doubleValue());
                if (primitive.isString()) {
                    try {
                        return (T) Integer.valueOf(Integer.parseInt(primitive.getAsString()));
                    } catch (NumberFormatException error) {
                        throw new IllegalStateException("MappingException: " + error);
                    }
                }
            }
            throw new IllegalStateException("MappingException: can not map " + value + " to Integer");
        }
        if (type == Long.class || type == long.class) {
            if (value.isJsonPrimitive()) {
                JsonPrimitive primitive = value.getAsJsonPrimitive();
                if (primitive.isNumber()) return (T) Long.valueOf((long) primitive.getAsNumber().doubleValue());
                if (primitive.isString()) {
                    try {
                        return (T) Long.valueOf(Long.parseLong(primitive.getAsString()));
                    } catch (NumberFormatException error) {
                        throw new IllegalStateException("MappingException: " + error);
                    }
                }
            }
            throw new IllegalStateException("MappingException: can not map " + value + " to Long");
        }
        throw new IllegalStateException("MappingException: unsupported type " + type.getName());
    }

    public String jsonString() {
        if (root == null || root.isJsonNull()) return "null";
        return root.toString();
    }
}
