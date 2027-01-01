package com.jayway.jsonpath;

import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonNull;
import com.google.gson.JsonObject;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;
import com.google.gson.JsonPrimitive;
import java.util.List;
import java.util.Map;

/** 边界替身：ParseContext.parse(String) → ReadContext（json-smart 解析 → Gson JSON 树）。 */
public class ParseContext {
    private final Configuration configuration;

    ParseContext(Configuration configuration) {
        this.configuration = configuration;
    }

    public ReadContext parse(String json) {
        if (json == null || json.isEmpty()) {
            throw new IllegalArgumentException("json string can not be null or empty");
        }
        JsonElement root;
        try {
            root = JsonParser.parseString(json);
        } catch (JsonParseException error) {
            throw new IllegalArgumentException("InvalidJsonException: " + error.getMessage());
        }
        return new ReadContext(root, configuration);
    }

    /** 边界替身：Jayway ParseContext.parse(Object json)（Map/List/标量 → JSON 树）。 */
    public ReadContext parse(Object json) {
        return new ReadContext(toJsonElement(json), configuration);
    }

    private static JsonElement toJsonElement(Object value) {
        if (value == null) return JsonNull.INSTANCE;
        if (value instanceof JsonElement) return (JsonElement) value;
        if (value instanceof Map) {
            JsonObject object = new JsonObject();
            for (Map.Entry<?, ?> entry : ((Map<?, ?>) value).entrySet()) {
                object.add(String.valueOf(entry.getKey()), toJsonElement(entry.getValue()));
            }
            return object;
        }
        if (value instanceof List) {
            JsonArray array = new JsonArray();
            for (Object item : (List<?>) value) {
                array.add(toJsonElement(item));
            }
            return array;
        }
        if (value instanceof Boolean) return new JsonPrimitive((Boolean) value);
        if (value instanceof Number) return new JsonPrimitive((Number) value);
        return new JsonPrimitive(String.valueOf(value));
    }
}
