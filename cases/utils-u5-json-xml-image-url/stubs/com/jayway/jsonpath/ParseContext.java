package com.jayway.jsonpath;

import com.google.gson.JsonElement;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;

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
}
